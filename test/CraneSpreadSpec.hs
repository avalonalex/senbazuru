-- | A flexible wing must remain part of the original crane, including its
-- tucked tail. Test material and contacts independently of solver convergence.
module CraneSpreadSpec (spec) where

import Control.Monad (forM_)
import CraneSpread
import CraneSpreadScreen
import CraneWing (WidestJoin (..), buildCraneWing, buildCraneWingAt, buildCraneWingWith, craneHingeY, craneWidest)
import Data.Either (isLeft)
import Data.IntMap.Strict qualified as IM
import Data.Map.Strict qualified as M
import Data.Set qualified as S
import FoldBending (Hinge (..), HingeRole (..), hingeBends)
import FoldMaterial (componentCount)
import FoldRelaxation
import PaperScreen (Turning (..), sheetChords)
import ScreenReport
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Query (Face (..), frameFaces)
import Senbazuru.Fold.Types
import Senbazuru.Geometry.V3 (V3 (..), polygonNormal)
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Contact
import Senbazuru.Origami.Surface
import Test.Hspec
import Test.Slow (slow)
import WingBending (finalMesh)

-- Under 'slow', so in CI's slow job: a test here reached ten seconds in two
-- of five timed runs, and it settles a crane fixture ("Test.Slow").
spec :: Spec
-- Each example owns its solver state; any shared fixture is immutable.
spec = slow $ parallel $ beforeAll load $ describe "spreading the connected crane wing" $ do
  it "bends the four wing panels while keeping the body, tail and crease angles fixed" $ \source -> do
    fixture <- right (craneSpread source 3 20)
    result <- right (solveSpread (Settings 20 1e-5) fixture)
    mesh <- right (finalMesh result)
    contact <- right (spreadCheck fixture mesh)
    accepted <- right (spreadAccepted fixture result mesh contact)
    accepted `shouldBe` True
    S.size (spreadMoving fixture) `shouldBe` 4
    componentCount mesh `shouldBe` 1
    maxLengthError mesh `shouldSatisfy` (< 1e-6)
    spreadHeldError fixture mesh `shouldBe` 0
    angle <- right (spreadAngleError fixture mesh)
    angle `shouldSatisfy` (< 1e-5)
    let original = refinedMesh (spreadRefined fixture)
        initial = IM.fromList (zip [0 ..] (samples original))
        changed = IM.fromList (zip [0 ..] (samples mesh))
    map sampleMaterial (samples mesh) `shouldBe` map sampleMaterial (samples original)
    triangles mesh `shouldBe` triangles original
    forM_ (S.toList (spreadBody fixture)) $ \i -> IM.lookup i changed `shouldBe` IM.lookup i initial
    length (spreadOrders fixture) `shouldBe` length (faceOrders (surfaceFrame (spreadSource fixture)))
    exported <- right (spreadSurface fixture mesh)
    surfaceSamples exported `shouldBe` samples mesh
    -- Exported orders refer to TRIANGLE faces, but must still pass the same
    -- directional check when interpreted relative to each upper normal.
    faces <- right (frameFaces (surfaceFrame exported))
    let normals = M.fromList [(faceId face, polygonNormal (faceCorners face)) | face <- faces]
        worldOrder order = case M.lookup (orderRelativeTo order) normals of
          Just (V3 _ _ z) -> let a = unFaceId (orderFace order); b = unFaceId (orderRelativeTo order) in if (orderStacking order == Above) == (z > 0) then [(b, a)] else [(a, b)]
          Nothing -> []
    exportedCheck <- right (checkLocalTriangleContact (V3 0 0 1) (concatMap worldOrder (faceOrders (surfaceFrame exported))) mesh)
    contactPassed exportedCheck `shouldBe` True
    rigid <- right (craneSpread source 3 0)
    let paired = zip (samples mesh) (samples (spreadMesh rigid))
    maximum (0 : [norm (position a ^-^ position b) | (a, b) <- paired]) `shouldSatisfy` (> 0.02)

  -- With the hinge at y = 0.376, the tests' stand-in for the wing's root, the
  -- base between the widest point and the hinge is longer than an eighth of
  -- the length from the hinge to the tip, so the root strip is the whole base
  -- ('rootStrip'), held where the flat base lands turned 30 degrees as one
  -- piece. With the hinge at 1/4 the root strip's length is the eighth. Turns
  -- red if the root strip took the eighth where the base is longer, if a base
  -- vertex were not held or not turned with the rest, or if a wing without the
  -- join could be spread.
  it "holds the whole base with the hinge at the root, and sizes the root strip as an eighth at 1/4" $ \source -> do
    quarter <- right (buildCraneWing source)
    rootStrip quarter `shouldBe` 0.25 / 8
    wing <- right (buildCraneWingAt 0.376 source)
    fixture <- right (craneSpreadFromWing WingOnly wing 3 20)
    let hingeY = craneHingeY wing
        widest = craneWidest wing
        turn = 30 * pi / 180
        flat = refinedMesh (spreadRefined fixture)
        corners (a, b, c) = [a, b, c]
        moving = S.fromList [v | (tri, owner) <- zip (triangles flat) (refinedPanels (spreadRefined fixture)), S.member owner (spreadMoving fixture), v <- corners tri]
        base = [(i, p) | (i, p) <- zip [0 ..] (map position (samples flat)), S.member i moving, let V3 _ y _ = p, y >= widest - 1e-9, hingeY - y > 1e-12]
    rootStrip wing `shouldBe` hingeY - widest
    length base `shouldSatisfy` (> 8)
    pinned <- mapM (\(i, p) -> maybe (fail ("base vertex " ++ show i ++ " is not held")) (\q -> pure (p, q)) (IM.lookup i (spreadPins fixture))) base
    -- Held where the flat base lands turned 30 degrees about the hinge: in
    -- the plane through the hinge line at that angle, as far from the line.
    forM_ pinned $ \(V3 _ y _, q@(V3 _ qy qz)) -> do
      abs (qz * cos turn - (qy - hingeY) * sin turn) `shouldSatisfy` (< 1e-12)
      abs (norm (q ^-^ V3 (v3x q) hingeY 0) - (hingeY - y)) `shouldSatisfy` (< 1e-12)
    -- As one piece: no two of its vertices move apart or together.
    maximum [abs (norm (q ^-^ q') - norm (p ^-^ p')) | (p, q) <- pinned, (p', q') <- pinned] `shouldSatisfy` (< 1e-12)
    -- Without the join along the widest point the base is no panel of its
    -- own, so a wing built to compare with a sequence's record cannot be
    -- spread: its start would have layers out of order.
    open <- right (buildCraneWingWith WithoutWidestJoin 0.376 source)
    craneSpreadFromWing WingOnly open 3 20 `shouldSatisfy` isLeft

  it "recovers the rigid 30-degree baseline without adding curvature" $ \source -> do
    fixture <- right (craneSpread source 3 0)
    result <- right (solveSpread (Settings 20 1e-5) fixture)
    mesh <- right (finalMesh result)
    contact <- right (spreadCheck fixture mesh)
    right (spreadAccepted fixture result mesh contact) `shouldReturn` True
    -- Every other gate passes here, so only the contact report can refuse.
    right (spreadAccepted fixture result mesh contact {reversedOrders = [("a", "b", 0.1)]}) `shouldReturn` False
    maximum (0 : zipWith (\a b -> norm (position a ^-^ position b)) (samples mesh) (samples (spreadMesh fixture))) `shouldSatisfy` (< 1e-8)

  it "refuses an upper grip pushed through its partner even if the linear solve succeeds" $ \source -> do
    fixture <- crossedGrip <$> right (craneSpread source 3 20)
    initial <- right (spreadCheck fixture (spreadMesh fixture))
    reversedOrders initial `shouldSatisfy` (not . null)
    result <- right (solveSpread (Settings 2 1e-5) fixture)
    mesh <- right (finalMesh result)
    final <- right (spreadCheck fixture mesh)
    right (spreadAccepted fixture result mesh final) `shouldReturn` False
    spreadHeldError fixture mesh `shouldBe` 0

  -- The rigid wing's start is its solution to within 1e-8 (above), and a
  -- screen reads a pose, not how it was reached, so screening the start
  -- needs no solve.
  it "screens a pose on its own mesh, counting its joins but not the crane's creases" $ \source -> do
    fixture <- right (craneSpread source 3 0)
    let mesh = spreadMesh fixture
    contact <- right (spreadCheck fixture mesh)
    chords <- right (sheetChords (refinedMesh (spreadRefined fixture)))
    bends <- right (hingeBends (spreadHinges fixture) mesh)
    screen <- right (spreadScreen fixture chords contact bends mesh)
    -- The crane's own folds are folded flat, far past 45 degrees, and none
    -- of them is a false crease; no join is bent past 45 degrees. Nor does
    -- the pose fail on strain or the floor, whose pixels are far below one
    -- at any scale a page draws at, so its verdict is that of a finer level
    -- not measured.
    length [() | (h, angle) <- bends, abs angle > pi / 4, SurfaceCrease _ <- [hingeRole h]] `shouldSatisfy` (> 0)
    screenTurning screen `shouldBe` Turning 0 0
    verdictOverall (screenVerdict (PageScale 600) screen) `shouldBe` NotMeasured
    -- Turn every hinge a quarter turn, as no mesh here does: the joins among
    -- them are counted, and only the joins.
    turned <- right (spreadScreen fixture chords contact [(h, pi / 2) | (h, _) <- bends] mesh)
    turningJoins (screenTurning turned) `shouldSatisfy` (\joins -> joins > 0 && joins < length bends)
    -- A pose that crosses takes minutes to solve: crane-root's body control,
    -- with the body beside the root free, in 49 pairs. The incompatible grip
    -- reverses layers without passing through them. So flag a pair by hand,
    -- not a real crossing; the screen counts what its check flags.
    flagged <- right (spreadScreen fixture chords contact {crossingPanels = [("triangle-0", "triangle-1")]} bends mesh)
    (screenCrossings screen, screenCrossings flagged) `shouldBe` (0, 1)
    fmap snd (screenDeepestReach flagged) `shouldBe` Just (0, 1)

  it "keeps source crease ids during local refinement and rejects changed material" $ \source -> do
    fixture <- right (craneSpread source 3 20)
    let refined = spreadRefined fixture
        mesh = refinedMesh refined
        ids = S.fromList (map fst (refinedEdges refined))
    S.size ids `shouldBe` length (edgesVertices (surfaceFrame (spreadSource fixture)))
    length (triangles mesh) `shouldSatisfy` (< 500)
    spreadSurface fixture mesh {triangles = reverse (triangles mesh)} `shouldSatisfy` isLeft
    forM_ [-1, 21, 0 / 0, 1 / 0] $ \angle -> craneSpread source 3 angle `shouldSatisfy` isLeft
    craneSpread source 2 20 `shouldSatisfy` isLeft

load :: IO Frame
load = keyFrame <$> (loadFoldFile "examples/crane.fold" >>= right)

right :: (Show e) => Either e a -> IO a
right = either (fail . show) pure
