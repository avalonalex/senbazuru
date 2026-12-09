-- |
-- Tests for choosing the paper a fold moves: 'selectLayers', for the flap
-- containing a seed.
--
-- A __seed__ is a point of the unfolded sheet on the paper that is to move.
-- The rule cuts the folded model along the fold line and keeps the piece the
-- seed is on ("Senbazuru.Origami.ThroughLayers", \"Choosing which paper a fold
-- moves\").
--
-- __The square folded in half__ comes first because every answer on it can be
-- worked out by looking. Its two faces are the triangles either side of the
-- diagonal from (1, 0) to (0, 1). Face 0 holds the sheet's corner (0, 0) and
-- stays where it is; face 1 holds (1, 1) and is folded over onto it, so both
-- corners lie at (0, 0) in the model and the fold is its long edge. A line
-- across such a model has three ways to lie: beside the fold, across it, and
-- along it. Each gives a different answer, and each case below is the one a
-- particular wrong rule gets wrong.
--
-- __The crane__ is the evidence the design asks for
-- (@PRDs\/decisions.md@, D8). A wing of the folded crane is four faces lying
-- on the body, and a book folds it down about a line the body's layers also
-- lie under. The rule has to find the wing's faces among the 16 the line
-- crosses at folded y = 1\/4, or the 40 it crosses at the wing's root, and
-- which faces those are was known before this was written: the study
-- @CraneWing@ lists them by hand.
--
-- __A choice that cannot fold by itself__ is the second half: 'uncoupled',
-- which refuses faces that are __coupled__, still joined to paper that stays
-- once only they are cut along the line (@docs\/glossary.md@). It is asked
-- on the same square and the same crane, on the square base, and on two
-- sheets drawn here for the two cases no folded fixture separates.
--
-- __The nearest layers under a line__ is the third: 'NearestLayers', what an
-- author's \"top 2 layers\" asks for. It needs the model's __layer order__,
-- which of two faces lying on one another is above (@docs\/glossary.md@).
-- None of these files records one, so each fixture wears the first order the
-- solver finds, as a run's does.
module Senbazuru.Origami.SelectLayersSpec (spec) where

import CraneWing (wingRoot)
import Data.Bifunctor (first)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.List (nub, subsequences)
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Crossings (withPlanarFaces)
import Senbazuru.Fold.Load (decodeFile, renderLoadError)
import Senbazuru.Fold.Query (Face (..), frameFaces)
import Senbazuru.Fold.Types (FaceId (..), Frame (..), keyFrame)
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.Polygon (distanceOutside, signedArea)
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flat (FlatError (..))
import Senbazuru.Origami.Folding (Folded (..), foldFrameWith)
import Senbazuru.Origami.Stacking (solveStacking)
import Senbazuru.Origami.ThroughLayers
import Senbazuru.Origami.Visible (CoverError (..), CoverStretch (..), orderedCover)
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

-- | The square folded in half along its diagonal.
half :: IO Folded
half = sheetFrom "test/fixtures/diagonal-cp.fold" >>= folding

-- | The crane, folded, and the folded height of its wing's root.
--
-- The height comes from the study's own search and is never typed in. A line
-- a hundred-millionth of the sheet lower crosses 48 faces where this one
-- crosses 40: eight faces, 56 to 63, lie below the root with one corner on it.
crane :: IO (Folded, Double)
crane = do
  fr <- sheetFrom "examples/crane.fold"
  folded <- folding fr
  root <- either (fail . T.unpack) pure (wingRoot fr)
  pure (folded, root)

-- | The faces of the pattern that hold a point of the sheet, edges and corners
-- included: what a seed there picks. For a point inside a face that is one
-- face; for a corner of the sheet it is every face meeting there.
facesAt :: Folded -> V2 -> [FaceId]
facesAt folded m = case frameFaces (foldedPattern folded) of
  Left _ -> []
  Right faces -> [faceId f | f <- faces, distanceOutside (anticlockwise [V2 x y | V3 x y _ <- faceCorners f]) m <= 1e-9]
  where
    anticlockwise ring = if signedArea ring > 0 then ring else reverse ring

-- | The flap containing a seed, about the line through two points of the
-- folded model, as face numbers.
flapAt :: Folded -> V2 -> (V2, V2) -> Either SelectLayersError [Int]
flapAt folded seed line = map unFaceId . S.toList <$> selectLayers (FlapContaining seed (facesAt folded seed)) line folded

-- | The square base: a square collapsed along its diagonals and midlines to
-- a square a quarter the size, four flaps of two layers each. The file
-- records no faces, so they are traced, as a run traces them.
--
-- Folded, the sheet's four corners lie together at (0, 0) and its centre is
-- at (1\/2, 1\/2). The eight faces are triangles, and four of them, 0, 1, 6
-- and 7, lie on one another over the triangle (0, 0), (1\/2, 0),
-- (1\/2, 1\/2).
squareBase :: IO Folded
squareBase = sheetFrom "examples/square-base.fold" >>= traced >>= folding

-- | A pattern with its faces worked out from its creases.
traced :: Frame -> IO Frame
traced fr = either (fail . T.unpack . explain) pure (withPlanarFaces fr)

-- | A flat sheet drawn here: corners, then creases as pairs of corners. No
-- crease is folded, so the folded model is the sheet and every answer can be
-- read off the drawing.
drawn :: [(Double, Double)] -> [(Int, Int)] -> IO Folded
drawn corners creases = do
  let bytes =
        BC.pack $
          "{\"file_spec\": 1.2, \"vertices_coords\": "
            <> show [[x, y] | (x, y) <- corners]
            <> ", \"edges_vertices\": "
            <> show [[a, b] | (a, b) <- creases]
            <> ", \"edges_assignment\": "
            <> show (map (const ("F" :: String)) creases)
            <> ", \"edges_foldAngle\": "
            <> show (map (const (0 :: Int)) creases)
            <> "}"
  case decodeFile "drawn.fold" bytes of
    Left err -> fail (show (renderLoadError err))
    Right f -> traced (keyFrame f) >>= folding

-- | Four columns' worth of paper, 3 wide and 2 tall, with the level line
-- y = 1 to fold along:
--
-- > (0,2)-----(1,2)-----(2,2)-----(3,2)
-- >   |         |  above  |         |
-- >   |  left   +---------+  right  |      the line y = 1
-- >   |         |  below  |         |
-- > (0,0)-----(1,0)-----(2,0)-----(3,0)
--
-- @left@ and @right@ are whole columns the line crosses. @below@ and @above@
-- are the two halves of the middle column, already parted by a crease lying
-- on the line.
columns :: IO Folded
columns =
  drawn
    [(0, 0), (1, 0), (2, 0), (3, 0), (0, 2), (1, 2), (2, 2), (3, 2), (1, 1), (2, 1)]
    [(0, 1), (1, 2), (2, 3), (4, 5), (5, 6), (6, 7), (0, 4), (3, 7), (1, 8), (8, 5), (2, 9), (9, 6), (8, 9)]

-- | A unit square with a thin spike of paper standing on its bottom edge,
-- 0.1 wide at the foot, its tip at the centre:
--
-- > (0,1)-----------(1,1)
-- >   | \\   top   // |
-- >   |   \\     //   |
-- >   | west  (P)  east |      P = (1/2, 1/2)
-- >   |      /   \\     |
-- > (0,0)---A-----B---(1,0)    A = (0.45, 0), B = (0.55, 0)
--
-- The spike is the triangle A, B, P. A level line a little below P passes
-- over a width of spike a fifth of its distance below P.
spike :: IO Folded
spike =
  drawn
    [(0, 0), (0.45, 0), (0.55, 0), (1, 0), (1, 1), (0, 1), (0.5, 0.5)]
    [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0), (1, 6), (2, 6), (4, 6), (5, 6)]

-- | A fold wearing the first layer order the solver finds for it.
stacked :: Folded -> IO Folded
stacked folded = do
  orders <- either (fail . T.unpack . explain) pure (solveStacking (foldedFrame folded))
  pure folded {foldedFrame = (foldedFrame folded) {faceOrders = orders}}

-- | The nearest so many layers under a line, as face numbers: from above
-- when the flag is 'True', as 'NearestLayers' reads it.
nearest :: Bool -> Int -> (V2, V2) -> Folded -> Either SelectLayersError [Int]
nearest fromAbove n line folded = map unFaceId . S.toList <$> selectLayers (NearestLayers fromAbove n) line folded

-- | The fewest of the nearest layers that turn about a line by themselves,
-- as face numbers, the moving side named by a point of the sheet.
fewest :: Bool -> V2 -> (V2, V2) -> Folded -> Either SelectLayersError [Int]
fewest fromAbove side line folded = map unFaceId . S.toList <$> selectLayers (FewestLayers fromAbove side (facesAt folded side)) line folded

-- | Whether the flap a seed names can turn about a line towards +z ('True')
-- or −z, with the refusal's point rounded to six places so that it can be
-- compared.
turning :: Bool -> Folded -> V2 -> (V2, V2) -> Either SelectLayersError ()
turning towardsAbove folded seed line = do
  flap <- selectLayers (FlapContaining seed (facesAt folded seed)) line folded
  first rounded (uncovered towardsAbove line flap folded)

-- | A refusal as covered with its point rounded to six places.
rounded :: SelectLayersError -> SelectLayersError
rounded (FlapCovered f g (V2 x y)) = FlapCovered f g (V2 (six x) (six y))
  where
    six v = fromIntegral (round (v * 1e6) :: Integer) / 1e6
rounded err = err

-- | Whether faces chosen by number can fold along a line by themselves, the
-- moving side named by a point of the sheet.
alone :: Folded -> V2 -> (V2, V2) -> [Int] -> Either SelectLayersError ()
alone folded side line faces = uncoupled (side, facesAt folded side) line (S.fromList (map FaceId faces)) folded

-- | The one face of a model holding a point of the sheet.
faceAt :: Folded -> V2 -> IO Int
faceAt folded m = case facesAt folded m of
  [FaceId f] -> pure f
  other -> fail ("expected one face at " <> show m <> ", found " <> show other)

-- | The level line at a folded height. It runs from x = 0 to x = 2, though
-- only its direction matters.
level :: Double -> (V2, V2)
level y = (V2 0 y, V2 2 y)

spec :: Spec
spec = do
  describe "a square folded in half" $ beforeAll half $ do
    -- The line from (1/2, 0) to (0, 1/2) cuts the corner off both layers.
    -- The two corners it cuts off lie on each other and are joined to nothing
    -- but the rest of their own face, which is beyond the cut.
    it "takes one layer where the line lies beside the fold" $ \folded -> do
      let beside = (V2 0.5 0, V2 0 0.5)
      -- Red if the walk steps over whole faces, not halves: the cut face
      -- would carry it across the line and round the fold to face 1.
      flapAt folded (V2 0 0) beside `shouldBe` Right [0]
      -- Red if the seed is read where it is on the sheet, at (1, 1), which is
      -- the other side of this line from where it is folded to, (0, 0).
      flapAt folded (V2 1 1) beside `shouldBe` Right [1]

    it "takes both layers from a seed on the fold's side of that line" $ \folded -> do
      -- (1, 0) is an end of the fold, so the seed picks both faces, and lies
      -- on the boundary of each. Red if a seed had to lie strictly inside
      -- the faces it picks. Not red for any change to the walk: both faces
      -- start it.
      facesAt folded (V2 1 0) `shouldBe` [FaceId 0, FaceId 1]
      flapAt folded (V2 1 0) (V2 0.5 0, V2 0 0.5) `shouldBe` Right [0, 1]
      -- A seed inside face 0 alone reaches face 1 through the fold, whose two
      -- ends are both on the seed's side. Red if an edge wholly on one side
      -- did not join its faces, or if only the picked faces were returned.
      flapAt folded (V2 0.6 0.3) (V2 0.5 0, V2 0 0.5) `shouldBe` Right [0, 1]

    it "takes both layers where the line crosses the fold" $ \folded ->
      -- The line from (0, 0) to (1, 1) cuts both faces and the fold itself.
      -- Red if an edge the line crosses joined its faces on neither side.
      flapAt folded (V2 0.6 0.3) (V2 0 0, V2 1 1) `shouldBe` Right [0, 1]

    it "takes one layer where the line lies along the fold" $ \folded -> do
      -- Nothing is crossed. The fold is a crease already on the line, and the
      -- cut runs along it. Red if such a crease still joined its two faces.
      flapAt folded (V2 0 0) (V2 1 0, V2 0 1) `shouldBe` Right [0]
      flapAt folded (V2 1 1) (V2 1 0, V2 0 1) `shouldBe` Right [1]

    it "takes a crease within a hair of the line as lying along it" $ \folded ->
      -- The same line moved a million-millionth of the sheet off the fold,
      -- which is what rounding does to any line worked out from a folded
      -- model. Red if a crease had to lie exactly on the line to be cut
      -- along: both its ends would be on the seed's side, and join the faces.
      flapAt folded (V2 0 0) (V2 1 1e-12, V2 0 (1 + 1e-12)) `shouldBe` Right [0]

    it "takes everything where the line misses the model" $ \folded ->
      -- Red, like the case above, if an edge wholly on one side did not join.
      flapAt folded (V2 0 0) (V2 2 0, V2 0 2) `shouldBe` Right [0, 1]

    it "reads the two points as a whole line, not the stretch between them" $ \folded ->
      -- The same line as the first case, named by two points beyond the
      -- model. Red if only the stretch between the points cut: it would
      -- cross nothing, and the answer would be both faces.
      flapAt folded (V2 0 0) (V2 2 (-1.5), V2 3 (-2.5)) `shouldBe` Right [0]

    it "gives the same answer whichever way the line runs" $ \folded ->
      -- The first case's line, backwards. Red if the walk always started on
      -- the line's left, which is where that case's seed happens to be.
      flapAt folded (V2 0 0) (V2 0 0.5, V2 0.5 0) `shouldBe` Right [0]

  describe "the folded crane" $ beforeAll crane $ do
    it "picks four faces at each wing's tip" $ \(folded, _) -> do
      -- The tips are the sheet's corners (0, 1) and (1, 0). This reads the
      -- fixture and this file's own 'facesAt', not the rule: red if the
      -- crane's faces were numbered otherwise, which every row below assumes.
      facesAt folded (V2 0 1) `shouldBe` map FaceId [2, 3, 6, 7]
      facesAt folded (V2 1 0) `shouldBe` map FaceId [0, 1, 4, 5]
      facesAt folded (V2 0.02 0.97) `shouldBe` [FaceId 7]
      facesAt folded (V2 0.97 0.02) `shouldBe` [FaceId 5]

    it "finds each wing at folded y = 1/4, where the studies crease it" $ \(folded, _) -> do
      -- Red if the walk steps over whole faces: the line crosses all four
      -- faces of each wing, and beyond it they join the body.
      flapAt folded (V2 0 1) (level 0.25) `shouldBe` Right [2, 3, 6, 7]
      flapAt folded (V2 1 0) (level 0.25) `shouldBe` Right [0, 1, 4, 5]
      -- From a seed inside one face, as the design's Python check ran it. Red
      -- if only the faces the seed picks were returned.
      flapAt folded (V2 0.02 0.97) (level 0.25) `shouldBe` Right [2, 3, 6, 7]
      flapAt folded (V2 0.97 0.02) (level 0.25) `shouldBe` Right [0, 1, 4, 5]

    it "finds each wing at its root, with the four triangles folded inside it" $ \(folded, root) -> do
      -- The reproduction decision D8 asks for. Above the wing's widest
      -- point, at folded y = 0.324, each side of the wing is creased to two
      -- small triangles folded inside it. Those creases run on up across the
      -- root, so a cut there leaves each triangle joined to the wing on the
      -- seed's side. Red if a crease the line crosses joined its faces on
      -- neither side, and red, as at y = 1/4, if the walk steps over whole
      -- faces.
      flapAt folded (V2 0 1) (level root) `shouldBe` Right [2, 3, 6, 7, 32, 34, 35, 38]
      flapAt folded (V2 1 0) (level root) `shouldBe` Right [0, 1, 4, 5, 33, 36, 37, 39]
      flapAt folded (V2 0.02 0.97) (level root) `shouldBe` Right [2, 3, 6, 7, 32, 34, 35, 38]
      flapAt folded (V2 0.97 0.02) (level root) `shouldBe` Right [0, 1, 4, 5, 33, 36, 37, 39]

    it "takes its root from the study, at the height the design gives" $ \(_, root) ->
      -- 1 - (sqrt 2 / 4) (1 + 2 sin 22.5 degrees), the closed form in
      -- PRDs/05-prd-library-additions.md, L11. Red if the study's search for
      -- the root found another line.
      abs (root - (1 - (sqrt 2 / 4) * (1 + 2 * sin (pi / 8)))) `shouldSatisfy` (< 1e-12)

  describe "a choice that cannot fold by itself" $ do
    describe "on the square folded in half" $ beforeAll half $ do
      -- The line from (0, 0) to (1, 1) crosses both layers and the fold
      -- itself, at (1/2, 1/2). The fold joins the layers on both sides of
      -- that point.
      let across = (V2 0 0, V2 1 1)
          side = V2 0.6 0.3
      it "refuses one layer where the line crosses the fold, naming the other" $ \folded -> do
        -- Red if every face under the line is cut, chosen or not: face 1 cut
        -- as well joins nothing across. Red if the far side of a chosen face
        -- is not what is looked for. The second face is red if the chosen
        -- face is named twice.
        alone folded side across [0] `shouldBe` Left (SelectionCoupled (FaceId 0) (FaceId 1))
        alone folded side across [1] `shouldBe` Left (SelectionCoupled (FaceId 1) (FaceId 0))

      it "accepts both layers there" $ \folded ->
        -- Red if the walk starts on both sides of a chosen face, or if
        -- reaching the moving side is what is refused.
        alone folded side across [0, 1] `shouldBe` Right ()

      it "accepts one layer where the line lies beside the fold" $ \folded -> do
        -- The corner it cuts off each layer is joined to nothing else. Red
        -- if a choice smaller than the flap were refused for that alone.
        alone folded (V2 0 0) (V2 0.5 0, V2 0 0.5) [0] `shouldBe` Right ()
        alone folded (V2 0 0) (V2 0.5 0, V2 0 0.5) [1] `shouldBe` Right ()

      it "accepts faces the line does not cross, and no faces" $ \folded -> do
        -- A fold about the crease already there cuts nothing, so there are
        -- no two halves to find joined. Red only if a choice the line cuts
        -- nothing of were refused for that.
        alone folded (V2 0 0) (V2 1 0, V2 0 1) [0] `shouldBe` Right ()
        alone folded side across [] `shouldBe` Right ()

      it "refuses a face the fold does not have" $ \folded ->
        alone folded side across [0, 9] `shouldBe` Left (ChosenFaceNotInFold (FaceId 9))

      it "reads the moving side as selectLayers reads a seed" $ \folded -> do
        -- (0, 0) is on this line. Red if the side were not checked.
        alone folded (V2 0 0) across [0, 1] `shouldBe` Left (SeedOnFoldLine (V2 0 0))
        uncoupled (V2 0 0, []) across (S.fromList [FaceId 0]) folded `shouldBe` Left SeedPicksNoFace

    describe "on the folded crane" $ beforeAll crane $ do
      it "refuses one side of a wing at folded y = 1/4, naming the other side" $ \(folded, _) -> do
        -- The design's row (PRDs/05, L11): faces 6 and 7 are one side of the
        -- wing whose tip is the corner (0, 1), and faces 2 and 3 the other.
        -- Face 6 is creased to face 2 along an edge that runs across the
        -- line. Red if every face under the line is cut: with face 2 cut
        -- too, nothing joins across.
        alone folded (V2 0 1) (level 0.25) [6, 7] `shouldBe` Left (SelectionCoupled (FaceId 6) (FaceId 2))
        alone folded (V2 0 1) (level 0.25) [2, 3] `shouldBe` Left (SelectionCoupled (FaceId 2) (FaceId 6))

      it "accepts the whole wing, and nothing less of it" $ \(folded, _) -> do
        -- Red if the walk starts on both sides of a chosen face.
        alone folded (V2 0 1) (level 0.25) [2, 3, 6, 7] `shouldBe` Right ()
        alone folded (V2 1 0) (level 0.25) [0, 1, 4, 5] `shouldBe` Right ()
        -- Of the sixteen ways to choose among the wing's four faces, the two
        -- that fold are all of them and none of them.
        [faces | faces <- subsequences [2, 3, 6, 7], alone folded (V2 0 1) (level 0.25) faces == Right ()]
          `shouldBe` [[], [2, 3, 6, 7]]

      it "accepts what selectLayers chooses" $ \(folded, root) -> do
        -- At the root the flap is eight faces. Red if a flap found by
        -- cutting every layer could be refused by cutting only its own.
        let wing = [2, 3, 6, 7, 32, 34, 35, 38]
        flapAt folded (V2 0 1) (level root) `shouldBe` Right wing
        alone folded (V2 0 1) (level root) wing `shouldBe` Right ()
        -- The wing without the four triangles folded inside it is coupled
        -- to one of them.
        case alone folded (V2 0 1) (level root) [2, 3, 6, 7] of
          Left (SelectionCoupled (FaceId f) (FaceId g)) -> (f `elem` [2, 3, 6, 7], g `elem` [32, 34, 35, 38]) `shouldBe` (True, True)
          other -> expectationFailure ("expected a coupled choice, got " <> show other)

    describe "on the square base" $ beforeAll squareBase $ do
      -- The kite fold, step 5 of the crane: a flap's raw edge, from (0, 0)
      -- to (1/2, 0), is folded to the centreline, about the line through
      -- (0, 0) that halves the angle between them. The paper that moves is
      -- named by the middle of the sheet's bottom edge, which folds to
      -- (1/2, 0).
      let kite = (V2 0 0, V2 0.5 (0.5 * tan (pi / 8)))
          side = V2 0.5 0
      it "refuses one sheet of a flap, naming the other" $ \folded -> do
        -- The design's row. A flap of the square base is two sheets, faces
        -- 0 and 1, joined along a fold the line crosses. Red if every face
        -- under the line is cut.
        alone folded side kite [1] `shouldBe` Left (SelectionCoupled (FaceId 1) (FaceId 0))
        alone folded side kite [0] `shouldBe` Left (SelectionCoupled (FaceId 0) (FaceId 1))

      it "accepts the flap, which is what selectLayers chooses" $ \folded -> do
        -- Red if the walk starts on both sides of a chosen face.
        flapAt folded side kite `shouldBe` Right [0, 1]
        alone folded side kite [0, 1] `shouldBe` Right ()
        -- The flap behind it, and both together.
        alone folded side kite [6, 7] `shouldBe` Right ()
        alone folded side kite [0, 1, 6, 7] `shouldBe` Right ()

      it "accepts only every layer at the top corner" $ \folded -> do
        -- Step 6 of the crane folds the top corner down, about a line all
        -- eight faces lie under. The front two and the front four are each
        -- joined to paper behind them along the centreline.
        let top = (V2 0.5 (0.5 * tan (pi / 8)), V2 (0.5 * tan (pi / 8)) 0.5)
            corner = V2 0.5 0.5
        alone folded corner top [1, 2] `shouldSatisfy` coupled
        alone folded corner top [0, 1, 2, 3] `shouldSatisfy` coupled
        -- Of all 256 choices, the two that fold are every face and none.
        [faces | faces <- subsequences [0 .. 7], alone folded corner top faces == Right ()]
          `shouldBe` [[], [0 .. 7]]

      it "refuses a chosen face lying wholly beyond the line" $ \folded -> do
        -- Face 2 lies on the far side of the kite line from the flap, with
        -- one corner on the line. Red if the walk started from it: it is
        -- joined to the flap's far halves, and the refusal would call it a
        -- face lying across the line.
        alone folded side kite [0, 1, 2] `shouldBe` Left (ChosenFaceStays (FaceId 2))
        alone folded side kite [2] `shouldBe` Left (ChosenFaceStays (FaceId 2))

    describe "the face it names" $ do
      it "is the one lying across the line, not the first one on the way" $ \() -> do
        -- Choose the left column and move its lower half. The way round to
        -- its upper half is below, right, above: below is whole and wholly
        -- on the moving side, and right is the face that carries the walk
        -- over the line. Red if the first whole face on the way is named.
        folded <- columns
        [left, below, right, above] <- traverse (faceAt folded) [V2 0.5 0.5, V2 1.5 0.5, V2 2.5 0.5, V2 1.5 1.5]
        [left, below, right, above] `shouldBe` nub [left, below, right, above]
        alone folded (V2 0.5 0.5) (level 1) [left] `shouldBe` Left (SelectionCoupled (FaceId left) (FaceId right))
        -- The crease lying on the line parts below from above. Red if a
        -- crease along the line joined its faces: above would then be on the
        -- shortest way, and the choice of both columns would be coupled.
        alone folded (V2 0.5 0.5) (level 1) [left, right] `shouldBe` Right ()
        -- A whole face on the moving side may be chosen, and one beyond the
        -- line may not. Red if the far side were not asked about, and red
        -- the other way if any whole face were refused.
        alone folded (V2 0.5 0.5) (level 1) [left, below, right] `shouldBe` Right ()
        alone folded (V2 0.5 0.5) (level 1) [left, right, above] `shouldBe` Left (ChosenFaceStays (FaceId above))

    describe "a flap round a face the line does not cross" $ beforeAll spike $ do
      -- The level line 3e-9 below the spike's tip passes over 6e-10 of
      -- spike, less than a hair (1e-9), so the spike is not crossed; and its
      -- tip is more than a hair beyond the line, so it has paper on both
      -- sides. West and east are crossed, and the spike joins each of them
      -- on both sides.
      let under = level (0.5 - 3e-9)
      it "is refused by selectLayers, which used to hand back the whole sheet" $ \folded -> do
        [west, thin] <- traverse (faceAt folded) [V2 0.2 0.2, V2 0.5 0.1]
        -- Red if selectLayers does not ask whether its flap is coupled: the
        -- answer was all four faces.
        flapAt folded (V2 0.2 0.2) under `shouldBe` Left (SelectionCoupled (FaceId west) (FaceId thin))

      it "and is an ordinary flap a little lower, where the spike is crossed" $ \folded -> do
        -- 1e-6 below the tip the line passes over 2e-7 of spike. Red if the
        -- refusal above were about the sheet and not the hair.
        [west, thin, east] <- traverse (faceAt folded) [V2 0.2 0.2, V2 0.5 0.1, V2 0.8 0.2]
        fmap S.fromList (flapAt folded (V2 0.2 0.2) (level (0.5 - 1e-6))) `shouldBe` Right (S.fromList [west, thin, east])

    it "says which faces, in a sentence" $
      explain (SelectionCoupled (FaceId 6) (FaceId 2))
        `shouldBe` "the paper chosen cannot fold along this line by itself: the part of face 6 that would turn is still joined to paper that stays, through face 2, which lies across the line and is not cut along it"

  describe "the nearest layers under a line" $ do
    -- The quarter fold is a square folded in half twice: four faces lying on
    -- one another over the quarter from (1/2, 0) to (1, 1/2), which the line
    -- below crosses corner to corner. From above they read 2, 1, 0, 3.
    describe "on the quarter fold" $ beforeAll (sheetFrom "examples/quarter-fold.fold" >>= folding >>= stacked) $ do
      let diagonal = (V2 0.5 0, V2 1 0.5)
      it "counts from the reader's side" $ \folded -> do
        -- Red if the count ran one over or one under, or took every layer.
        nearest True 1 diagonal folded `shouldBe` Right [2]
        nearest True 2 diagonal folded `shouldBe` Right [1, 2]
        nearest True 3 diagonal folded `shouldBe` Right [0, 1, 2]
        -- Red if the reader's side were not read: from below the same count
        -- starts at the other end of the stack.
        nearest False 1 diagonal folded `shouldBe` Right [3]
        nearest False 2 diagonal folded `shouldBe` Right [0, 3]

      it "takes every layer when asked for more than there are" $ \folded -> do
        nearest True 4 diagonal folded `shouldBe` Right [0, 1, 2, 3]
        nearest True 5 diagonal folded `shouldBe` Right [0, 1, 2, 3]

      it "reads the line as a line without end" $ \folded ->
        -- Two points of the same line, both off the paper to one side. Red
        -- if only the stretch between the two points were counted.
        nearest True 1 (V2 1.5 1, V2 2 1.5) folded `shouldBe` Right [2]

      it "refuses a count below one" $ \folded -> do
        -- Red if the guard went: no layer is nearer than the nearest, so the
        -- answer would be no faces, and a fold of nothing.
        nearest True 0 diagonal folded `shouldBe` Left (LayerCountBelowOne 0)
        nearest False (-2) diagonal folded `shouldBe` Left (LayerCountBelowOne (-2))

      it "refuses a model whose layers have no order" $ \folded -> do
        -- The same fold as the file has it, with no layer order recorded.
        -- Red if a missing order were read as \"neither is nearer\".
        let bare = folded {foldedFrame = (foldedFrame folded) {faceOrders = []}}
        case nearest True 1 diagonal bare of
          Left (LayersNotCounted (UnorderedCover {})) -> pure ()
          other -> expectationFailure ("expected layers with no order, got " <> show other)

      it "refuses a line along a crease, where no layer has an inside under it" $ \folded ->
        -- x = 1/2 is one of the two folds. Faces 0 and 3 meet along it, and
        -- every face has an edge on it. Red if the check went: the cover
        -- lists no face there, so the answer would be no faces.
        nearest True 1 (V2 0.5 0, V2 0.5 1) folded `shouldBe` Left (LineAlongACrease (FaceId 0) (FaceId 3))

      it "refuses two points that name no line" $ \folded ->
        nearest True 1 (V2 0.5 0, V2 0.5 0) folded `shouldBe` Left FoldLineWithoutLength

    describe "on the square folded in half" $ beforeAll (half >>= stacked) $ do
      it "takes the layer on the reader's side" $ \folded -> do
        -- Face 1 was folded over onto face 0, so it is the one seen from
        -- above.
        nearest True 1 (level 0.25) folded `shouldBe` Right [1]
        nearest False 1 (level 0.25) folded `shouldBe` Right [0]

      it "refuses the fold line itself" $ \folded ->
        nearest True 1 (V2 1 0, V2 0 1) folded `shouldBe` Left (LineAlongACrease (FaceId 0) (FaceId 1))

    describe "on the square base" $ beforeAll (squareBase >>= stacked) $ do
      it "takes the two sheets of the top flap, from either side" $ \folded -> do
        -- The kite fold's line, as in the coupling check above. Faces 0 and 1
        -- are the two sheets the research note found; 6 and 7 are the flap on
        -- the other side of the model.
        let kite = (V2 0 0, V2 0.5 (0.5 * tan (pi / 8)))
        nearest True 2 kite folded `shouldBe` Right [0, 1]
        nearest False 2 kite folded `shouldBe` Right [6, 7]
        -- And that choice folds by itself, where one sheet of it does not.
        alone folded (V2 0.5 0) kite [0, 1] `shouldBe` Right ()
        nearest True 1 kite folded `shouldBe` Right [1]
        alone folded (V2 0.5 0) kite [1] `shouldSatisfy` coupled

      it "refuses a line along a diagonal of the base" $ \folded ->
        nearest True 1 (V2 0 0, V2 0.5 0.5) folded `shouldBe` Left (LineAlongACrease (FaceId 0) (FaceId 7))

    describe "on a sheet lying flat" $ beforeAll columns $ do
      it "refuses a line along a crease that is not folded" $ \folded -> do
        -- The line y = 1 lies along the crease between the middle column's
        -- two halves. Red if only a folded crease counted: a pre-crease is
        -- a hinge like any other.
        above <- faceAt folded (V2 1.5 1.5)
        below <- faceAt folded (V2 1.5 0.5)
        nearest True 1 (level 1) folded `shouldBe` Left (LineAlongACrease (FaceId (min above below)) (FaceId (max above below)))

      it "but not a line along the edge of the paper" $ \folded ->
        -- y = 0 is the sheet's bottom edge: paper on one side only, so
        -- nothing hinges there. Red if any edge on the line were refused.
        nearest True 1 (level 0) folded `shouldBe` Right []

      it "takes the one layer there is" $ \folded -> do
        left <- faceAt folded (V2 0.5 1.5)
        right <- faceAt folded (V2 2.5 1.5)
        nearest True 1 (V2 0 0.5, V2 3 0.5) folded `shouldSatisfy` either (const False) (\fs -> left `elem` fs && right `elem` fs && length fs == 3)

    -- At the wing's root the line passes under eight layers all the way
    -- along, and the wing's four faces lie over two stretches at different
    -- depths: nearest under one, fifth to eighth under the next.
    describe "on the folded crane, at the wing's root" $ beforeAll (crane >>= \(folded, root) -> (,root) <$> stacked folded) $ do
      it "accepts four layers and eight, and no other count up to eight" $ \(folded, root) -> do
        let accepted fromAbove = [n | n <- [1 .. 8], Right _ <- [nearest fromAbove n (level root) folded]]
        -- Red if a face were taken when it is among the nearest on any one
        -- stretch, or only when on all, without the refusal between.
        accepted True `shouldBe` [4, 8]
        accepted False `shouldBe` [4, 8]
        fmap length (nearest True 4 (level root) folded) `shouldBe` Right 20
        fmap length (nearest True 8 (level root) folded) `shouldBe` Right 40

      it "names a face whose place changes, and where" $ \(folded, root) ->
        case selectLayers (NearestLayers True 1) (level root) folded of
          Left (DepthChangesAlong f (V2 x y) (V2 x' y')) -> do
            -- Both points are on the line, under different stretches of it.
            -- Red if the points were given as fractions of the way along,
            -- or as the ends of the line.
            (y, y') `shouldBe` (root, root)
            abs (x - x') `shouldSatisfy` (> 0.01)
            -- The face is the nearest under the first point, and under the
            -- second it is there and something else is nearer. Read from
            -- the cover itself. Red if the two points were the other way
            -- round, or the face named were not the one the points are for.
            let model = foldedFrame folded
            (start@(V2 x0 _), V2 x1 _) <- either (fail . show) pure (foldLineAcross (level root) folded)
            cover <- either (fail . show) pure (orderedCover True model (faceOrders model) (start, V2 x1 root))
            let under at = [stretchFaces s | let t = (at - x0) / (x1 - x0), s <- cover, stretchFrom s < t, t < stretchTo s]
            fmap (take 1) (under x) `shouldBe` [[f]]
            under x' `shouldSatisfy` \case
              [nearer : rest] -> nearer /= f && f `elem` rest
              _ -> False
          other -> expectationFailure ("expected a depth that changes, got " <> show other)

    it "says each refusal in a sentence" $ do
      explain (LayerCountBelowOne 0) `shouldBe` "the top 0 layers were asked for, and a fold moves at least one"
      explain (LineAlongACrease (FaceId 0) (FaceId 3))
        `shouldBe` "layers cannot be counted along this line: it runs along the crease between faces 0 and 3, and a layer is counted only where the line passes through the inside of a face. Name the paper that moves by a point on it instead"
      explain (DepthChangesAlong (FaceId 2) (V2 0.25 0.5) (V2 0.75 0.5))
        `shouldBe` "face 2 is among the layers asked for where the line passes (0.250000, 0.500000) and is not at (0.750000, 0.500000), so counting layers does not say whether it folds"

  describe "the fewest layers that turn by themselves" $ do
    describe "on the square folded in half" $ beforeAll (half >>= stacked) $ do
      -- The line cuts the corner at (0, 0) off both layers, and the fold is
      -- beyond it. Which side moves is the whole question.
      let beside = (V2 0.5 0, V2 0 0.5)
      it "takes one layer where the corner moves" $ \folded -> do
        -- Each layer's corner is joined to nothing but the rest of its own
        -- face. Red if the count started at two, or took every layer.
        fewest True (V2 0 0) beside folded `shouldBe` Right [1]
        fewest False (V2 0 0) beside folded `shouldBe` Right [0]

      it "takes both where the fold's side moves" $ \folded -> do
        -- (0.6, 0.3) is on the side the fold is on. There the top layer is
        -- joined through the fold to the layer under it, which lies across
        -- the line and would carry paper beyond it round too. Red if the
        -- moving side were not read, or if a walk that steps onto a whole
        -- face lying across the line were let pass.
        fewest True (V2 0.6 0.3) beside folded `shouldBe` Right [0, 1]
        fewest False (V2 0.6 0.3) beside folded `shouldBe` Right [0, 1]
        -- The same said of the choice itself: one layer is coupled on that
        -- side, through the other, and is not on the corner's side.
        alone folded (V2 0.6 0.3) beside [1] `shouldBe` Left (SelectionCoupled (FaceId 1) (FaceId 0))
        alone folded (V2 0 0) beside [1] `shouldBe` Right ()

      it "refuses a line along the fold, as a count does" $ \folded ->
        fewest True (V2 0 0) (V2 1 0, V2 0 1) folded `shouldBe` Left (LineAlongACrease (FaceId 0) (FaceId 1))

      it "refuses a moving side named by a point that picks no face" $ \folded ->
        selectLayers (FewestLayers True (V2 0 0) []) beside folded `shouldBe` Left SeedPicksNoFace

      it "takes nothing where the line misses the paper" $ \folded ->
        fewest True (V2 0 0) (level 5) folded `shouldBe` Right []

    describe "on the square base" $ beforeAll (squareBase >>= stacked) $ do
      let kite = (V2 0 0, V2 0.5 (0.5 * tan (pi / 8)))
      it "takes the top flap's two sheets" $ \folded -> do
        -- Red if one sheet were let pass, which is coupled, or if the count
        -- went on to four.
        fewest True (V2 0.5 0) kite folded `shouldBe` Right [0, 1]
        fewest False (V2 0.5 0) kite folded `shouldBe` Right [6, 7]

      it "takes all four layers from the other side of the line" $ \folded ->
        -- Beyond the line the flap is joined to the rest of the base.
        fewest True (V2 0.5 1) kite folded `shouldBe` Right [0, 1, 6, 7]

    describe "on the quarter fold" $ beforeAll (sheetFrom "examples/quarter-fold.fold" >>= folding >>= stacked) $ do
      let diagonal = (V2 0.5 0, V2 1 0.5)
      it "takes the one loose corner, or everything" $ \folded -> do
        fewest True (V2 1 0) diagonal folded `shouldBe` Right [2]
        fewest False (V2 1 0) diagonal folded `shouldBe` Right [3]
        fewest True (V2 0.3 0.3) diagonal folded `shouldBe` Right [0, 1, 2, 3]

    describe "on the folded crane" $ beforeAll (crane >>= \(folded, root) -> (,root) <$> stacked folded) $ do
      it "takes every layer under the line, not one wing" $ \(folded, _) -> do
        -- The count is taken on every stack the line passes over, so four
        -- layers is the wing with half the tail's eight, and that half is
        -- coupled to the other. Not red for any one change: it is here to
        -- say what the rule does on the model the rule was wanted for.
        fmap length (fewest True (V2 0.02 0.97) (level 0.25) folded) `shouldBe` Right 16
        fmap length (fewest False (V2 0.02 0.97) (level 0.25) folded) `shouldBe` Right 16

      it "passes over the counts that take part of a face" $ \(folded, root) ->
        -- At the wing's root one, two and three layers each take a face at
        -- one place and not at another. Red if that refusal ended the
        -- search and was not a reason to try the next count.
        fmap length (fewest True (V2 0.02 0.97) (level root) folded) `shouldBe` Right 40

    describe "round a face the line does not cross" $ beforeAll spike $ do
      it "finds no count that turns" $ \folded -> do
        -- The spike of the coupling check above: one layer everywhere, and
        -- that layer is joined across the line through the spike, which the
        -- line passes over less than a hair of and so does not cut.
        [west, thin] <- traverse (faceAt folded) [V2 0.2 0.2, V2 0.5 0.1]
        fewest True (V2 0.2 0.2) (level (0.5 - 3e-9)) folded `shouldBe` Left (NoUncoupledFlap 1 (FaceId west) (FaceId thin))

    it "says so in a sentence" $
      explain (NoUncoupledFlap 4 (FaceId 6) (FaceId 2))
        `shouldBe` "no number of layers folds along this line by itself: even all 4 under it leave the part of face 6 that would turn joined to paper that stays, through face 2, which lies across the line and is not cut along it"

  describe "a choice lying under paper that stays" $ do
    -- The quarter fold again: four faces on one another, 2, 1, 0, 3 from +z
    -- down, and the line across the corner all four share.
    describe "on the quarter fold" $ beforeAll (sheetFrom "examples/quarter-fold.fold" >>= folding >>= stacked) $ do
      let diagonal = (V2 0.5 0, V2 1 0.5)
          covering f g = Left (FlapCovered (FaceId f) (FaceId g) (V2 0.75 0.25))
      it "refuses a middle layer whichever way it turns" $ \folded -> do
        -- The seed near (1, 0) names face 0, third from the top. Red if the
        -- layer order were not read, or read from one side only.
        flapAt folded (V2 1 0) diagonal `shouldBe` Right [0]
        turning True folded (V2 1 0) diagonal `shouldBe` covering 0 2
        turning False folded (V2 1 0) diagonal `shouldBe` covering 0 3

      it "lets the top layer turn up and not down" $ \folded -> do
        -- Red if every choice short of all the layers were refused, or if
        -- the side it turns towards were ignored.
        flapAt folded (V2 0 1) diagonal `shouldBe` Right [2]
        turning True folded (V2 0 1) diagonal `shouldBe` Right ()
        turning False folded (V2 0 1) diagonal `shouldBe` covering 2 3

      it "lets the bottom layer turn down and not up" $ \folded -> do
        turning False folded (V2 0 0) diagonal `shouldBe` Right ()
        turning True folded (V2 0 0) diagonal `shouldBe` covering 3 2

      it "lets every layer turn either way" $ \folded -> do
        -- Nothing is left to lie over them.
        turning True folded (V2 0.3 0.3) diagonal `shouldBe` Right ()
        turning False folded (V2 0.3 0.3) diagonal `shouldBe` Right ()

      it "refuses the nearest layer turned away from the reader" $ \folded -> do
        -- Owner decision 94: counted from +z and turned towards −z, every
        -- layer that was not counted is in the way.
        Right one <- pure (selectLayers (NearestLayers True 1) diagonal folded)
        uncovered True diagonal one folded `shouldBe` Right ()
        first rounded (uncovered False diagonal one folded) `shouldBe` covering 2 3
        Right four <- pure (selectLayers (NearestLayers True 4) diagonal folded)
        uncovered False diagonal four folded `shouldBe` Right ()

      it "names the nearest chosen face that has something over it" $ \folded -> do
        -- Faces 2 and 0 chosen, turned up: 2 is on top and free, and 0 has
        -- face 1 over it. Red if the first chosen face in a stack were the
        -- only one looked at, or the nearest face were named as the cover.
        first rounded (uncovered True diagonal (S.fromList [FaceId 2, FaceId 0]) folded) `shouldBe` covering 0 1

      it "does not refuse a line along a crease, as a count does" $ \folded -> do
        -- x = 1/2 is a fold of the quarter fold. The paper hinging there
        -- has no inside under the line, and here nothing else is under it,
        -- so this shows only that the count's refusal is not this one's.
        uncovered True (V2 0.5 0, V2 0.5 1) (S.fromList [FaceId 2]) folded `shouldBe` Right ()
        [() | Left LineAlongACrease {} <- [nearest True 1 (V2 0.5 0, V2 0.5 1) folded]] `shouldBe` [()]

      it "refuses a face the fold does not have" $ \folded ->
        uncovered True diagonal (S.fromList [FaceId 99]) folded `shouldBe` Left (ChosenFaceNotInFold (FaceId 99))

      it "refuses a line of no length" $ \folded ->
        uncovered True (V2 0.5 0, V2 0.5 0) (S.fromList [FaceId 2]) folded `shouldBe` Left FoldLineWithoutLength

    it "cannot say without a layer order, whatever was chosen" $ do
      -- The file records no order, and this fold was not given one.
      folded <- sheetFrom "examples/quarter-fold.fold" >>= folding
      [() | Left (LayersNotCounted UnorderedCover {}) <- [uncovered True (V2 0.5 0, V2 1 0.5) S.empty folded]] `shouldBe` [()]

    describe "on the square base" $ beforeAll (squareBase >>= stacked) $ do
      let kite = (V2 0 0, V2 0.5 (0.5 * tan (pi / 8)))
      it "lets the top flap turn up, and the bottom flap down" $ \folded -> do
        turning True folded (V2 0.5 0) kite `shouldBe` Right ()
        turning False folded (V2 0.5 0) kite `shouldBe` Left (FlapCovered (FaceId 0) (FaceId 6) (V2 0.25 0.103553))
        turning False folded (V2 0 0.5) kite `shouldBe` Right ()
        turning True folded (V2 0 0.5) kite `shouldBe` Left (FlapCovered (FaceId 7) (FaceId 1) (V2 0.25 0.103553))

    describe "on the folded crane" $ beforeAll (crane >>= \(folded, root) -> (,root) <$> stacked folded) $ do
      it "lets each wing turn away from the other and not towards it" $ \(folded, root) -> do
        -- At the wing's root the two wings lie on one another. Red if the
        -- check read one stack of the line and not every one.
        turning False folded (V2 0.02 0.97) (level root) `shouldBe` Right ()
        turning True folded (V2 0.02 0.97) (level root) `shouldBe` Left (FlapCovered (FaceId 6) (FaceId 33) (V2 0.896447 0.375849))
        turning True folded (V2 0.97 0.02) (level root) `shouldBe` Right ()
        turning False folded (V2 0.97 0.02) (level root) `shouldBe` Left (FlapCovered (FaceId 4) (FaceId 34) (V2 0.896447 0.375849))

    it "says which faces and where, in a sentence" $
      explain (FlapCovered (FaceId 0) (FaceId 2) (V2 0.75 0.25))
        `shouldBe` "the paper chosen cannot turn that way: where the fold line passes (0.750000, 0.250000), face 2 was not chosen and lies over face 0, on the side it would turn towards"

  describe "what it refuses" $ beforeAll half $ do
    it "a seed on the fold line" $ \folded ->
      flapAt folded (V2 0.25 0.25) (V2 0.5 0, V2 0 0.5) `shouldBe` Left (SeedOnFoldLine (V2 0.25 0.25))

    it "a seed that folds onto the line from somewhere else on the sheet" $ \folded ->
      -- (0.75, 0.75) is in face 1, which the fold lays over face 0, so it
      -- lies at (0.25, 0.25). Red if the seed's side is read on the sheet.
      case flapAt folded (V2 0.75 0.75) (V2 0.5 0, V2 0 0.5) of
        Left (SeedOnFoldLine (V2 x y)) -> (abs (x - 0.25), abs (y - 0.25)) `shouldSatisfy` (\(dx, dy) -> dx < 1e-12 && dy < 1e-12)
        other -> expectationFailure ("expected the seed on the line, got " <> show other)

    it "a seed with no faces" $ \folded ->
      selectLayers (FlapContaining (V2 0 0) []) (V2 0.5 0, V2 0 0.5) folded `shouldBe` Left SeedPicksNoFace

    it "a seed in a face the fold does not have" $ \folded ->
      selectLayers (FlapContaining (V2 0 0) [FaceId 9]) (V2 0.5 0, V2 0 0.5) folded `shouldBe` Left (SeedFaceNotInFold (FaceId 9))

    it "a seed said to lie in a face that does not hold it" $ \folded ->
      -- (0.2, 0.2) is in face 0, and 0.6 / sqrt 2 short of face 1 across the
      -- diagonal.
      case selectLayers (FlapContaining (V2 0.2 0.2) [FaceId 1]) (V2 0.5 0, V2 0 0.5) folded of
        Left (SeedOutsideFace (FaceId 1) apart) -> abs (apart - 0.6 / sqrt 2) `shouldSatisfy` (< 1e-12)
        other -> expectationFailure ("expected the seed outside its face, got " <> show other)

    it "but not a seed a hair outside it, by the sheet's own measure" $ \folded ->
      -- 1.2e-9 beyond face 0's edge x = 0. The sheet's tolerance is a
      -- billionth of its diagonal, 1.41e-9, and a fold sequence picks a
      -- seed's faces by it; the folded model's hair is 1e-9. Red if the seed
      -- were judged by the hair: the runner's own pick would be refused.
      selectLayers (FlapContaining (V2 (-1.2e-9) 0.8) [FaceId 0]) (V2 0.5 0, V2 0 0.5) folded `shouldBe` Right (S.fromList [FaceId 0, FaceId 1])

    it "two points that name no line" $ \folded ->
      flapAt folded (V2 0 0) (V2 0.5 0, V2 0.5 0) `shouldBe` Left FoldLineWithoutLength

    it "a model with paper still in the air" $ \_ -> do
      -- The same square folded half way: a line drawn on the page of such a
      -- model passes over paper at several heights.
      flat <- sheetFrom "test/fixtures/diagonal-cp.fold"
      halfWay <- folding flat {edgesFoldAngle = map (\a -> if a == 180 then 90 else a) (edgesFoldAngle flat)}
      case flapAt halfWay (V2 0 0) (V2 0.5 0, V2 0 0.5) of
        Left (SelectionNotFlat (PaperInTheAir dz)) -> dz `shouldSatisfy` (> 0)
        other -> expectationFailure ("expected paper in the air, got " <> show other)

-- | Whether an answer is the refusal of a coupled choice.
coupled :: Either SelectLayersError () -> Bool
coupled = \case
  Left (SelectionCoupled _ _) -> True
  _ -> False
