-- |
-- Tests for creasing only chosen layers of a folded model:
-- 'creaseLayersThrough'.
--
-- A __share__ is the piece of a drawn line that crosses one face, carried
-- back onto the unfolded sheet ("Senbazuru.Origami.ThroughLayers",
-- \"Creasing only the chosen layers\"). The function writes one crease per
-- share and says where each went.
--
-- Three things are checked, and each has its own evidence.
--
-- __That choosing every face is the function that was already there.__
-- 'creaseThroughLayers' and this are one worker, and the first block runs
-- both on every line "Senbazuru.Origami.ThroughLayersSpec" draws. They are
-- not equal on all of them, and the block says exactly where: see
-- 'sameAsEveryLayer'.
--
-- __That choosing fewer creases fewer.__ The crane's wing is the evidence
-- the design asks for (@PRDs\/05-prd-library-additions.md@, L8). The study
-- @CraneWing@ creases the wing's faces by a recipe written by hand, with its
-- own clipping, and the same faces handed to this must give the same edges.
--
-- __That the letters survive being written flat.__ Under 'AtRest' a new
-- crease is written at angle 0, and still as a mountain on a layer lying face
-- down. That is the line of the module that looks like a typo.
module Senbazuru.Origami.CreaseLayersThroughSpec (spec) where

import CraneWing (CraneWing (..), WidestJoin (..), buildCraneWing, buildCraneWingWith, wingRoot)
import Data.Bifunctor (first)
import Data.ByteString qualified as BS
import Data.Foldable (for_)
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Creasing (NewCreaseAngle (..))
import Senbazuru.Fold.Load (decodeFile, renderLoadError)
import Senbazuru.Fold.Query (CreaseEnd (..))
import Senbazuru.Fold.Types (Assignment (..), EdgeId (..), FaceId (..), Frame (..), VertexId (..), keyFrame)
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.Folding (Folded (..), StartError (..), foldFrameWith)
import Senbazuru.Origami.ThroughLayers
import Test.Hspec

-- | A crease pattern from a file.
sheetFrom :: FilePath -> IO Frame
sheetFrom path = do
  bytes <- BS.readFile path
  case decodeFile path bytes of
    Left err -> fail (show (renderLoadError err))
    Right f -> pure (keyFrame f)

-- | A crease pattern, folded.
folding :: Frame -> IO Folded
folding fr = case foldFrameWith fr of
  Left err -> fail (T.unpack (explain err))
  Right folded -> pure folded

-- | Every face of a fold.
everyFace :: Folded -> S.Set FaceId
everyFace folded = faces [0 .. length (facesVertices (foldedPattern folded)) - 1]

faces :: [Int] -> S.Set FaceId
faces = S.fromList . map FaceId

-- | 'creaseThroughLayers' spelt with the new function: fold, choose every
-- face, crease, keep the pattern.
throughEvery :: V2 -> V2 -> Assignment -> Frame -> Either ThroughError Frame
throughEvery from to assignment fr = do
  folded <- first CannotFold (foldFrameWith fr)
  creasedPattern <$> creaseLayersThrough FlatForAssignment (everyFace folded) (from, to) assignment folded

-- | Whether a file records fold angles, and so whether the two functions can
-- write the same file.
--
-- They are one worker and differ in one thing: 'creaseLayersThrough' checks
-- the fold it was handed with @untouchedFold@ and goes on with the refold
-- that check returns, whose pattern carries the fold's angles. So on a
-- pattern that recorded no @edges_foldAngle@, it writes the array and
-- 'creaseThroughLayers' leaves it absent. Nothing else differs.
data Angles = Recorded | NotRecorded
  deriving stock (Eq, Show)

-- | Every line "Senbazuru.Origami.ThroughLayersSpec" draws, refusals
-- included: the fixture, the two ends, and the kind asked for.
drawnLines :: [(FilePath, Angles, (Double, Double), (Double, Double), Assignment)]
drawnLines =
  [ ("diagonal-cp.fold", Recorded, (0, 0.5), (0.5, 0), Valley),
    ("diagonal-cp.fold", Recorded, (0, 0.5), (0.5, 0), Mountain),
    ("quarter-fold.fold", Recorded, (0.6, 0), (0.6, 0.5), Valley),
    ("crane.fold", NotRecorded, (0.66, 0.25), (1.34, 0.25), Valley),
    ("bird-base.cp", NotRecorded, (-300, 150), (-100, 150), Valley),
    -- The refusals. Each has to be the same refusal.
    ("simple.fold", Recorded, (0, 0), (1, 1), Valley),
    ("diagonal-cp.fold", Recorded, (5, 5), (6, 6), Valley),
    ("diagonal-cp.fold", Recorded, (0, 1), (1, 0), Valley),
    ("diagonal-cp.fold", Recorded, (0.2, 0.2), (2, 0.2), Valley),
    ("diagonal-cp.fold", Recorded, (2, 0.2), (0.2, 0.2), Valley),
    ("diagonal-cp.fold", Recorded, (0.2, 0.2), (0.2, 0.2), Valley),
    ("three-crease.fold", Recorded, (0.2, 0.2), (0.8, 0.8), Valley)
  ]

-- | The angle folding reads for a crease whose file records none.
readAngle :: Assignment -> Double
readAngle = \case
  Mountain -> -180
  Valley -> 180
  _ -> 0

-- | The check the first block makes of one line.
--
-- Where the file records its angles, or the line is refused: the two results
-- are equal, as whole frames. Red if a guard, the turning over of the kind, or
-- the order of the refusals differed between the two.
--
-- Where the file records none: equal once the angle array is taken off the
-- new function's result, and that array is the one folding would have read
-- from the assignments anyway. Red if anything else came to differ, and red
-- too if this difference went away, so that whoever removes it meets this
-- comment.
sameAsEveryLayer :: Frame -> Angles -> V2 -> V2 -> Assignment -> Expectation
sameAsEveryLayer fr angles from to assignment =
  case (throughEvery from to assignment fr, creaseThroughLayers from to assignment fr) of
    (Right ours, Right theirs) | angles == NotRecorded -> do
      edgesFoldAngle theirs `shouldBe` []
      ours {edgesFoldAngle = []} `shouldBe` theirs
      edgesFoldAngle ours `shouldBe` map readAngle (edgesAssignment ours)
    (ours, theirs) -> ours `shouldBe` theirs

-- | The crane, folded, with the folded height of its wing's root, taken from
-- the study's own search and never typed in.
crane :: IO (Frame, Folded, Double)
crane = do
  fr <- sheetFrom "examples/crane.fold"
  folded <- folding fr
  root <- either (fail . T.unpack) pure (wingRoot fr)
  pure (fr, folded, root)

-- | The level line at a folded height, with both ends clear of the crane.
level :: Double -> (V2, V2)
level y = (V2 0 y, V2 2 y)

-- | The square folded in half along its diagonal.
half :: IO Folded
half = sheetFrom "test/fixtures/diagonal-cp.fold" >>= folding

-- | A crease of a pattern as its two ends, lower first, with its kind and
-- angle. Rounded, so an end that landed on 2e-16 compares as the zero it is.
creaseAt :: Frame -> EdgeId -> ((Double, Double), (Double, Double), Assignment, Double)
creaseAt fr (EdgeId e) = case (drop e (edgesVertices fr), drop e (edgesAssignment fr), drop e (edgesFoldAngle fr)) of
  ((u, v) : _, a : _, angle : _) -> (min (at u) (at v), max (at u) (at v), a, angle)
  _ -> ((0, 0), (0, 0), Unassigned, 0 / 0)
  where
    at (VertexId i) = case drop i (verticesCoords fr) of
      (x : y : _) : _ -> (rounded x, rounded y)
      _ -> (0, 0)

rounded :: Double -> Double
rounded x = fromIntegral (round (x * 1e9) :: Integer) / 1e9

right :: Either ThroughError a -> IO a
right = either (fail . T.unpack . explain) pure

spec :: Spec
spec = do
  describe "with every face chosen" $
    for_ drawnLines $ \(name, angles, (x0, y0), (x1, y1), assignment) ->
      it ("is creaseThroughLayers on " <> name <> " from " <> show (x0, y0) <> " to " <> show (x1, y1) <> " as " <> show assignment) $ do
        fr <- sheetFrom ("test/fixtures/" <> name)
        sameAsEveryLayer fr angles (V2 x0 y0) (V2 x1 y1) assignment

  describe "with every face chosen, on paper still in the air" $
    it "is creaseThroughLayers, refusing as it does" $ do
      -- ThroughLayersSpec's one line on a frame no fixture holds: the
      -- diagonal fold folded half way.
      flat <- sheetFrom "test/fixtures/diagonal-cp.fold"
      let halfWay = flat {edgesFoldAngle = map (\a -> if a == 180 then 90 else a) (edgesFoldAngle flat)}
      throughEvery (V2 0.2 0.2) (V2 0.8 0.2) Valley halfWay `shouldBe` creaseThroughLayers (V2 0.2 0.2) (V2 0.8 0.2) Valley halfWay
      case throughEvery (V2 0.2 0.2) (V2 0.8 0.2) Valley halfWay of
        Left (PaperStillInTheAir _) -> pure ()
        other -> expectationFailure ("expected paper in the air, got " <> show (fmap frameClasses other))

  describe "the crane's wing" $ beforeAll crane $ do
    it "is the same paper in the example and the fixture" $ \(fr, _, _) -> do
      -- The block above reads test/fixtures/crane.fold and this one
      -- examples/crane.fold, as the study does. Red if they came apart.
      fixture <- sheetFrom "test/fixtures/crane.fold"
      fixture `shouldBe` fr

    it "creases four faces at folded y = 1/4, as the study's recipe does" $ \(fr, folded, _) -> do
      creased <- right (creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7]) (level 0.25) Unassigned folded)
      wing <- either (fail . T.unpack) pure (buildCraneWing fr)
      -- The line crosses 16 faces here and 4 were chosen. Red if a face that
      -- was not chosen were creased: 12 more shares and 88 faces.
      map shareFace (creasedShares creased) `shouldBe` map FaceId [2, 3, 6, 7]
      length (creasedEdges creased) `shouldBe` 4
      length (facesVertices (creasedPattern creased)) `shouldBe` 76
      -- The study clips the line to each face itself and finds its hinge as
      -- the pattern's only unassigned edges. Red if a share were clipped or
      -- carried back otherwise, or if the ids handed back were not where the
      -- cutting put the creases.
      S.fromList (creasedEdges creased) `shouldBe` S.fromList (craneHinge wing)
      [a | e <- creasedEdges creased, let { (_, _, a, _) = creaseAt (creasedPattern creased) e }] `shouldBe` replicate 4 Unassigned

    it "creases eight at the wing's root, with the triangles folded inside it" $ \(fr, folded, root) -> do
      creased <- right (creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7, 32, 34, 35, 38]) (level root) Unassigned folded)
      wing <- either (fail . T.unpack) pure (buildCraneWingWith WithoutWidestJoin root fr)
      -- Red if a chosen face the line crosses were skipped, or one of the 32
      -- other faces the line crosses here were creased.
      map shareFace (creasedShares creased) `shouldBe` map FaceId [2, 3, 6, 7, 32, 34, 35, 38]
      length (creasedEdges creased) `shouldBe` 8
      length (facesVertices (creasedPattern creased)) `shouldBe` 80
      -- Forty faces lie under this line, so the choice left 32 alone.
      every <- right (creaseLayersThrough FlatForAssignment (everyFace folded) (level root) Unassigned folded)
      length (creasedShares every) `shouldBe` 40
      -- As sets: the study draws the wing's four faces and then the
      -- triangles, and this draws them in the order the fold numbers them.
      S.fromList (creasedEdges creased) `shouldBe` S.fromList (craneHinge wing)

    it "skips a chosen face the line misses" $ \(_, folded, _) -> do
      -- Faces 32, 34, 35 and 38 lie above the wing's widest point and the
      -- line at y = 1/4 passes below them. Red if a chosen face had to be
      -- crossed.
      creased <- right (creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7, 32, 34, 35, 38]) (level 0.25) Unassigned folded)
      map shareFace (creasedShares creased) `shouldBe` map FaceId [2, 3, 6, 7]

    it "lets an end lie inside a face that was not chosen" $ \(fr, folded, _) -> do
      -- At y = 1/4 the wing's faces lie under the line from x = 0.896 to
      -- x = 1.104, and faces 8 to 15, which are not the wing's, from
      -- x = 1.250 to x = 1.284. An end at x = 1.27 is in the middle of
      -- those, which 'creaseThroughLayers' refuses and this does not: they
      -- are not being creased. Red if the ends were judged against every
      -- face.
      let (from, to) = (V2 0.8 0.25, V2 1.27 0.25)
      case creaseThroughLayers from to Unassigned fr of
        Left LineStopsOnTheModel {} -> pure ()
        other -> expectationFailure ("expected every layer to refuse this line, got " <> show (fmap frameClasses other))
      whole <- right (creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7]) (level 0.25) Unassigned folded)
      short <- right (creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7]) (from, to) Unassigned folded)
      -- The same four creases. Compared rounded: a share's ends are worked
      -- out from the ends given, and a line from x = 0.8 clips a face one
      -- unit in the sixteenth place away from where a line from x = 0 does.
      let told c = [(f, place p, place q, a, es) | Share f p q a es <- creasedShares c]
      told short `shouldBe` told whole
      length (facesVertices (creasedPattern short)) `shouldBe` 76
      -- And an end inside a face that /was/ chosen is still refused: x = 0.95
      -- is in the middle of face 2. Red if the ends were not judged at all.
      -- The point carried is the end as given, on the folded model, and not
      -- where face 2 holds it on the unfolded sheet.
      case creaseLayersThrough FlatForAssignment (faces [2, 3, 6, 7]) (V2 0.95 0.25, V2 1.27 0.25) Unassigned folded of
        Left (LineStopsOnTheModel FromEnd at (FaceId 2)) -> at `shouldBe` V2 0.95 0.25
        other -> expectationFailure ("expected an end inside face 2, got " <> show (fmap creasedShares other))

  describe "a square folded in half, creased at rest" $ beforeAll half $ do
    it "writes a valley and a mountain, both at angle 0" $ \folded -> do
      -- The first line of ThroughLayersSpec, which lists the same two
      -- creases at +180 and -180. Face 0 stayed where it was and takes the
      -- valley asked for; face 1 was folded over and lies face down, so its
      -- share is a mountain, and it is a mountain though nothing is folded.
      -- Red if 'AtRest' wrote an angle, if the kind were not turned over on
      -- face 1, or if it were written U for want of an angle.
      creased <- right (creaseLayersThrough AtRest (everyFace folded) (V2 0 0.5, V2 0.5 0) Valley folded)
      map (creaseAt (creasedPattern creased)) (creasedEdges creased)
        `shouldBe` [ ((0, 0.5), (0.5, 0), Valley, 0),
                     ((0.5, 1), (1, 0.5), Mountain, 0)
                   ]
      -- The fold that was there keeps its angle. Red if 'AtRest' flattened
      -- the pattern.
      [c | e <- [0 .. length (edgesVertices (creasedPattern creased)) - 1], let c@(_, _, a, _) = creaseAt (creasedPattern creased) (EdgeId e), a /= Border, EdgeId e `notElem` creasedEdges creased]
        `shouldBe` [((0, 1), (1, 0), Valley, 180)]

    it "says of each share its face, its place on the sheet and its kind" $ \folded -> do
      creased <- right (creaseLayersThrough AtRest (everyFace folded) (V2 0 0.5, V2 0.5 0) Valley folded)
      -- Each share's own record against the edge it says it became. Red if
      -- a share reported the kind asked for where the other was written, the
      -- line's place on the model where the sheet's was wanted, or another
      -- share's edge.
      [ (f, min (place from) (place to), max (place from) (place to), a)
        | Share f from to a _ <- creasedShares creased
        ]
        `shouldBe` [ (FaceId 0, (0, 0.5), (0.5, 0), Valley),
                     (FaceId 1, (0.5, 1), (1, 0.5), Mountain)
                   ]
      for_ (creasedShares creased) $ \share -> do
        length (shareEdges share) `shouldBe` 1
        for_ (shareEdges share) $ \e -> do
          let (p, q, a, _) = creaseAt (creasedPattern creased) e
          (p, q, a) `shouldBe` (min (place (shareFrom share)) (place (shareTo share)), max (place (shareFrom share)) (place (shareTo share)), shareAs share)
      -- From the line's first point: the line was drawn from (0, 1/2), which
      -- face 1's fold carries to (1/2, 1). Red if a share were listed from
      -- its far end.
      [place from | Share _ from _ _ _ <- creasedShares creased] `shouldBe` [(0, 0.5), (0.5, 1)]

    it "creases one layer of the two when one is chosen" $ \folded -> do
      -- Red if the choice were ignored: three faces would be four.
      creased <- right (creaseLayersThrough AtRest (faces [1]) (V2 0 0.5, V2 0.5 0) Valley folded)
      map (creaseAt (creasedPattern creased)) (creasedEdges creased) `shouldBe` [((0.5, 1), (1, 0.5), Mountain, 0)]
      length (facesVertices (creasedPattern creased)) `shouldBe` 3

  describe "what it refuses" $ beforeAll half $ do
    let line = (V2 0 0.5, V2 0.5 0)

    it "a fold with one vertex moved" $ \folded -> do
      -- A millionth of the sheet, on the folded form only: the pattern and
      -- the placements still say where the vertex was. Red if the fold were
      -- taken on trust.
      let nudge = \case
            (x : rest) : others -> (x + 1e-6 : rest) : others
            other -> other
          moved = folded {foldedFrame = (foldedFrame folded) {verticesCoords = nudge (verticesCoords (foldedFrame folded))}}
      moved `shouldNotBe` folded
      creaseLayersThrough AtRest (everyFace folded) line Valley moved `shouldBe` Left (NotTheWorkingFold StartMismatch)

    it "a face the fold does not have" $ \folded ->
      -- Red if an unknown face were skipped as a face the line misses is.
      creaseLayersThrough AtRest (faces [0, 99]) line Valley folded `shouldBe` Left (LayerNotInThisFold (FaceId 99))

    it "no faces at all" $ \folded ->
      -- Red if an empty choice fell through to 'NoPaperUnderTheLine', which
      -- says the line is in the wrong place.
      creaseLayersThrough AtRest S.empty line Valley folded `shouldBe` Left NoLayersChosen

    it "a line that misses every chosen face, though it crosses others" $ \_ -> do
      -- The crane at y = 1/4 again, choosing only the triangles above the
      -- wing's widest point. The line crosses 16 faces and none of these.
      -- Red if the question were asked of the model and not of the choice.
      (_, folded, _) <- crane
      creaseLayersThrough AtRest (faces [32, 34, 35, 38]) (level 0.25) Valley folded `shouldBe` Left NoPaperUnderTheLine

    it "two ends that are the same point, before it looks at the faces" $ \folded ->
      -- Red if the choice were read first: this would be NoLayersChosen.
      creaseLayersThrough AtRest S.empty (V2 0.2 0.2, V2 0.2 0.2) Valley folded `shouldBe` Left LineWithoutLength

    it "in words" $ \_ -> do
      explain (NotTheWorkingFold StartMismatch)
        `shouldBe` ( "the folded model handed over cannot be relied on: this folded"
                       <> " state is not what folding its own pattern by its own angles gives, so it"
                       <> " was changed after it was folded"
                   )
      explain (LayerNotInThisFold (FaceId 99)) `shouldBe` "face 99 was chosen to be creased and is not a face of this fold"
      explain NoLayersChosen `shouldBe` "no layers were chosen to be creased, so there is nothing to crease"
  where
    place (V2 x y) = (rounded x, rounded y)
