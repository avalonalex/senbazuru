-- | Check the actual crane independently of its interval certificate. These
-- measurements sample exported poses; they do not replace the whole-path check.
module CraneWingSpec (spec) where

import Control.Monad (forM_)
import CraneGallery (craneSvg)
import CraneWing
import Data.Aeson (eitherDecode, encode)
import Data.Either (isLeft)
import Data.IntMap.Strict qualified as IM
import Data.List (nub, sort)
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Query (Face (..), frameFaces, frameVertices, ringEdges)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2)
import Senbazuru.Geometry.Rigid (applyRigid)
import Senbazuru.Geometry.V3 (V3 (..), cross, polygonNormal)
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Contact
import Senbazuru.Origami.Flap
import Senbazuru.Origami.Folding
import Senbazuru.Origami.HingeSweep
import Senbazuru.Origami.Stacking (solveStacking)
import Senbazuru.Origami.Surface
import Test.Golden (goldenText)
import Test.Hspec

spec :: Spec
spec = beforeAll load $ describe "checked crane wing" $ do
  it "adds only four wing creases and keeps the original folded crane in place" $ \Fixture {..} -> do
    reference <- right (foldFrameWith (keyFrame source))
    expected <- right (frameVertices (foldedFrame reference))
    let start = foldedFrame (craneStart wing)
    actual <- right (frameVertices start)
    length actual `shouldBe` 63
    length (facesVertices start) `shouldBe` 76
    length (craneHinge wing) `shouldBe` 4
    length (flapMovingFaces (craneOpening wing)) `shouldBe` 4
    zipWith (\a b -> norm (a ^-^ b)) expected actual `shouldSatisfy` all (< 1e-12)
    forM_ [vertex | (i, (u, v)) <- zip (map EdgeId [0 ..]) (edgesVertices start), i `elem` craneHinge wing, vertex <- [u, v]] $ \vid -> do
      p <- require "crease vertex" (lookup vid (zip (map VertexId [0 ..]) actual))
      abs (v3y p - 0.25) `shouldSatisfy` (< 1e-12)

  -- The neck and tail bases, where a crane's wing opens (#455), lie above the
  -- wing's widest point. There the crease also cuts the four triangles folded
  -- inside the wing, and a join along the widest point gives the base between
  -- them faces of its own.
  it "creases every layer of the wing along a line above its widest point" $ \Fixture {..} -> do
    high <- right (buildCraneWingAt 0.376 (keyFrame source))
    let start = foldedFrame (craneStart high)
        joins frame = length (filter (== Join) (edgesAssignment frame))
    actual <- right (frameVertices start)
    craneWidest high `shouldSatisfy` (\y -> y > 0.324 && y < 0.325)
    craneWidest wing `shouldBe` craneWidest high
    length (craneHinge high) `shouldBe` 8
    length (facesVertices start) `shouldBe` 72 + 8 + 4
    joins start - joins (foldedFrame (craneStart wing)) `shouldBe` 4
    length (flapMovingFaces (craneOpening high)) `shouldBe` 12
    forM_ [vertex | (i, (u, v)) <- zip (map EdgeId [0 ..]) (edgesVertices start), i `elem` craneHinge high, vertex <- [u, v]] $ \vid -> do
      p <- require "crease vertex" (lookup vid (zip (map VertexId [0 ..]) actual))
      abs (v3y p - 0.376) `shouldSatisfy` (< 1e-12)
    sweepOutcome (flapCheck (craneOpening high)) `shouldBe` SweepClear
    case prepareFlapAlong (craneHinge high) (craneSide high) (-90) (craneStart high) >>= checkFlap defaultSweepSettings of
      Left (FlapEndpointOrder 0 _) -> pure ()
      other -> expectationFailure (show other)

  it "refuses a crease line that does not cross the wing" $ \Fixture {..} ->
    forM_ [0, 0.5, 0 / 0] $
      \y -> buildCraneWingAt y (keyFrame source) `shouldSatisfy` isLeft

  it "accepts the entire outward turn and refuses departure through the other wing" $ \Fixture {..} -> do
    sweepOutcome (flapCheck (craneOpening wing)) `shouldBe` SweepClear
    sweepIntervals (flapCheck (craneOpening wing)) `shouldSatisfy` (> 0)
    craneRefusal wing `shouldSatisfy` (not . T.null)
    case prepareFlapAlong (craneHinge wing) (craneSide wing) (-90) (craneStart wing) >>= checkFlap defaultSweepSettings of
      Left (FlapEndpointOrder 0 _) -> pure ()
      other -> expectationFailure (show other)

  it "tucks every tail layer between both sides of the body" $ \Fixture {..} -> do
    reference <- right (foldFrameWith (keyFrame source))
    let start = foldedFrame (craneStart wing)
        sourceRings = facesVertices (foldedPattern reference)
        rings = zip (map FaceId [0 ..]) (facesVertices start)
        tailFaces = [fid | (fid, ring) <- rings, VertexId 0 `elem` ring]
        -- Two body panels below the tail and their counterparts above it.
        -- The first pair covers the root below folded y=0.5; the second
        -- covers its remaining strip above that line. Resolve their ids
        -- through unchanged material rings after the new wing is cut.
        bodyFace i = do
          ring <- require "original body panel" (lookup i (zip [0 :: Int ..] sourceRings))
          require "re-traced body panel" (lookup (sort ring) [(sort r, fid) | (fid, r) <- rings])
    below <- traverse bodyFace [27, 65]
    above <- traverse bodyFace [29, 66]
    let required = S.fromList ([(b, t) | b <- below, t <- tailFaces] ++ [(t, a) | t <- tailFaces, a <- above])
    length tailFaces `shouldBe` 8
    -- Check the geometric meaning, not the numeric stacking index or an SVG
    -- colour. The previous default is a valid contact arrangement but fails
    -- this conventional-crane requirement.
    firstOrder <- right (solveStacking start)
    firstPairs <- worldOrder start {faceOrders = firstOrder}
    required `S.isSubsetOf` firstPairs `shouldBe` False
    forM_ states $ \(_, sheet) -> do
      actual <- worldOrder (surfaceFrame sheet)
      required `S.isSubsetOf` actual `shouldBe` True

  it "keeps lengths, shared vertices, crease angles, fixed faces and contact valid" $ \Fixture {..} -> do
    let material = foldedPattern (craneStart wing)
        topology = facesVertices material
        moving = flapMovingFaces (craneOpening wing)
    materialPoints <- zip (map VertexId [0 ..]) <$> right (frameVertices material)
    initial <- zip (map VertexId [0 ..]) <$> right (frameVertices (foldedFrame (craneStart wing)))
    forM_ [0, 0.17, 0.51, 0.83, 1] $ \t -> do
      sheet <- right (flapAt (craneOpening wing) t)
      let fr = surfaceFrame sheet
      facesVertices fr `shouldBe` topology
      -- The unchanged starting fixture already has relative error 1.4e-11
      -- on its shortest edges; the turn must stay below 1e-10.
      materialError sheet `shouldSatisfy` (< 1e-10)
      placed <- zip (map VertexId [0 ..]) <$> right (frameVertices fr)
      tip <- require "moving wing tip" (lookup (VertexId 2) placed)
      let angle = t * pi / 2
          expectedTip = V3 1 (0.25 - 0.25 * cos angle) (negate (0.25 * sin angle))
      norm (tip ^-^ expectedTip) `shouldSatisfy` (< 1e-12)
      folded <- right (foldFrameWith material {edgesFoldAngle = edgesFoldAngle fr, faceOrders = faceOrders fr})
      forM_ (zip (map FaceId [0 ..]) topology) $ \(fid, ring) -> do
        transform <- require "face transform" (IM.lookup (unFaceId fid) (foldedPlacements folded))
        forM_ ring $ \vid -> do
          p <- require "material vertex" (lookup vid materialPoints)
          q <- require "placed vertex" (lookup vid placed)
          norm (applyRigid transform p ^-^ q) `shouldSatisfy` (< 1e-11)
          if fid `elem` moving
            then pure ()
            else do
              was <- require "fixed vertex" (lookup vid initial)
              norm (was ^-^ q) `shouldSatisfy` (< 1e-12)
      faces <- right (frameFaces fr)
      forM_ (zip (edgesVertices fr) (edgesFoldAngle fr)) $ \((a, b), requested) ->
        case [f | f <- faces, a `elem` faceVertexIds f, b `elem` faceVertexIds f] of
          [fixed, flap] -> do
            let (from, to) = if (a, b) `elem` ringEdges (faceVertexIds fixed) then (a, b) else (b, a)
            p <- require "edge start" (lookup from placed)
            q <- require "edge end" (lookup to placed)
            let axis = unit (q ^-^ p)
                n = unit (polygonNormal (faceCorners fixed))
                m = unit (polygonNormal (faceCorners flap))
                difference = negate (180 / pi * atan2 (dot axis (cross n m)) (dot n m)) - requested
            minimum (map abs [difference, difference - 360, difference + 360]) `shouldSatisfy` (< 1e-8)
          _ -> pure ()
      forM_ [(f, g) | f <- faces, g <- faces, faceId f < faceId g] $ \(f, g) -> do
        let orders = [o | o <- faceOrders fr, (orderFace o == faceId f && orderRelativeTo o == faceId g) || (orderFace o == faceId g && orderRelativeTo o == faceId f)]
        (direction, ordered) <- case orders of
          [] -> pure (V3 0 0 1, [])
          o : _ -> do
            relative <- require "order-relative panel" (lookup (orderRelativeTo o) [(faceId h, h) | h <- faces])
            pure (unit (polygonNormal (faceCorners relative)), [if orderStacking o == Above then (name (orderRelativeTo o), name (orderFace o)) else (name (orderFace o), name (orderRelativeTo o))])
        report <- right (checkPanelContact direction ordered [Panel (name (faceId h)) (faceCorners h) | h <- [f, g]])
        contactPassed report `shouldBe` True

  it "round-trips the four illustrations with material coordinates and orders" $ \Fixture {..} -> do
    let file = craneFile states
    eitherDecode (encode file) `shouldBe` Right file
    forM_ (zip (otherFrames file) states) $ \(fr, (_, original)) -> do
      reloaded <- right (surfaceFromFrame fr)
      map sampleMaterial (surfaceSamples reloaded) `shouldBe` map (Just . sampleMaterial) (surfaceSamples original)
      faceOrders (surfaceFrame reloaded) `shouldBe` faceOrders (surfaceFrame original)

  it "renders four reviewed illustrations with one camera and scale" $ \Fixture {..} ->
    right (craneSvg (craneFile states)) >>= goldenText "test/golden/checked-crane.svg"

  -- The wing lowered about its root (owner decisions 34 and 35), built once
  -- for the tests below, and only when one of them runs. It is built from the
  -- crane the outer fixture loaded, so it is 'beforeAllWith', which hands that
  -- fixture in, and each test below takes the two together.
  beforeAllWith withRootWing $ describe "about its root" $ do
    -- The gallery lowers the wing about its root, above the widest point,
    -- where the crease cuts eight faces four layers deep. Its states must
    -- keep their paper unstretched as the 1/4 ones do.
    it "lowers the wing about its root with every state keeping its lengths" $ \(Fixture {..}, (_, root)) -> do
      rooted <- right (craneStates root)
      map fst rooted `shouldBe` map fst states
      forM_ rooted $ \(_, sheet) -> materialError sheet `shouldSatisfy` (< 1e-9)

    -- M4 compares a sequence's record with a build that leaves out the join
    -- along the widest point, since no fold writes it (owner decision 44).
    -- Leaving it out leaves whole the four faces the join would cut in two, and
    -- changes nothing else. The joined build's vertices begin with this one's,
    -- in the same places, the hinge's among them, so faces named by their
    -- vertex ids compare across the two builds. The 76 faces both have keep
    -- all 910 layer orders between them, each read as which lies above which.
    -- Below the widest point no join is drawn either way. Turns red if the
    -- join were drawn anyway, below the widest point too, or if leaving it out
    -- changed the stacking chosen.
    it "leaves out the join along the widest point, as a fold does" $ \(Fixture {..}, (hinge, joined)) -> do
      open <- right (buildCraneWingWith WithoutWidestJoin hinge (keyFrame source))
      let coords w = verticesCoords (foldedPattern (craneStart w))
          shared = S.intersection (S.fromList (faceNames joined)) (S.fromList (faceNames open))
          among = S.filter (\(a, b) -> S.member a shared && S.member b shared)
      length (facesVertices (foldedFrame (craneStart open))) `shouldBe` 72 + 8
      map craneJoined [open, joined] `shouldBe` [False, True]
      take (length (coords open)) (coords joined) `shouldBe` coords open
      S.size shared `shouldBe` 76
      openOrders <- among <$> namedOrders open
      joinedOrders <- among <$> namedOrders joined
      S.size openOrders `shouldBe` 910
      openOrders `shouldBe` joinedOrders
      map (length . faceOrders . foldedFrame . craneStart) [open, joined] `shouldBe` [952, 978]
      map (length . flapMovingFaces . craneOpening) [open, joined] `shouldBe` [8, 12]
      below <- right (buildCraneWingWith WithoutWidestJoin studyHinge (keyFrame source))
      foldedFrame (craneStart below) `shouldBe` foldedFrame (craneStart wing)

-- | What every example here reads: the crane, its wing creased at the
-- study's line, and the four illustrated states of that wing.
--
-- 'beforeAll' builds it, where 'runIO' did (#547). hspec runs a 'runIO'
-- action while it builds the tree of examples, before @--match@ has chosen
-- any, so every filtered run paid the seconds 'buildCraneWing' takes. A
-- 'beforeAll' action runs once, when the first example under it does, and not
-- at all when none is chosen. The price is that the fixture is an argument of
-- each example and no longer a name in scope while the tree is built.
data Fixture = Fixture
  { source :: FoldFile,
    wing :: CraneWing,
    states :: [(T.Text, Surface V2)]
  }

load :: IO Fixture
load = do
  source <- loadFoldFile "examples/crane.fold" >>= right
  wing <- right (buildCraneWing (keyFrame source))
  states <- right (craneStates wing)
  pure Fixture {..}

-- The fixture with the wing's root and the wing built about it, with the join.
withRootWing :: Fixture -> IO (Fixture, (Double, CraneWing))
withRootWing fixture = do
  hinge <- right (wingRoot frame)
  root <- right (buildCraneWingAt hinge frame)
  pure (fixture, (hinge, root))
  where
    frame = keyFrame (source fixture)

-- Each face of a wing's start named by its vertex ids, in order.
faceNames :: CraneWing -> [[VertexId]]
faceNames w = map sort (facesVertices (foldedFrame (craneStart w)))

-- The layer orders of a wing's start as which face lies above which in the
-- world ('worldOrder'), each face named by 'faceNames'.
namedOrders :: CraneWing -> IO (S.Set ([VertexId], [VertexId]))
namedOrders w = do
  pairs <- worldOrder (foldedFrame (craneStart w))
  let named fid = require "named face" (lookup fid (zip (map FaceId [0 ..]) (faceNames w)))
  S.fromList <$> traverse (\(a, b) -> (,) <$> named a <*> named b) (S.toList pairs)

materialError :: Surface V2 -> Double
materialError sheet = maximum (0 : errors)
  where
    points = zip (map VertexId [0 ..]) (surfaceSamples sheet)
    pairs = nub [(a, b) | ring <- facesVertices (surfaceFrame sheet), a <- ring, b <- ring, a < b]
    errors = [abs (norm (position p ^-^ position q) / norm (sampleMaterial p ^-^ sampleMaterial q) - 1) | (a, b) <- pairs, Just p <- [lookup a points], Just q <- [lookup b points]]

-- FOLD signs refer to the second face's normal. Convert to world -z -> +z
-- pairs before asking whether the fixed tail lies between the fixed body.
worldOrder :: Frame -> IO (S.Set (FaceId, FaceId))
worldOrder fr = do
  faces <- right (frameFaces fr)
  S.fromList <$> traverse (pair faces) (faceOrders fr)
  where
    pair faces o = do
      relative <- require "relative face" (lookup (orderRelativeTo o) [(faceId f, f) | f <- faces])
      let above = (orderStacking o == Above) == (v3z (polygonNormal (faceCorners relative)) > 0)
      pure (if above then (orderRelativeTo o, orderFace o) else (orderFace o, orderRelativeTo o))

unit :: V3 -> V3
unit v = (1 / norm v) *^ v

name :: FaceId -> T.Text
name = T.pack . show . unFaceId

require :: String -> Maybe a -> IO a
require label = maybe (fail ("missing " ++ label)) pure

right :: (Show e) => Either e a -> IO a
right = either (fail . show) pure
