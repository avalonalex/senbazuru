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
module Senbazuru.Origami.SelectLayersSpec (spec) where

import CraneWing (wingRoot)
import Data.ByteString qualified as BS
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Load (decodeFile, renderLoadError)
import Senbazuru.Fold.Query (Face (..), frameFaces)
import Senbazuru.Fold.Types (FaceId (..), Frame (..), keyFrame)
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.Polygon (distanceOutside, signedArea)
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flat (FlatError (..))
import Senbazuru.Origami.Folding (Folded (..), foldFrameWith)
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
