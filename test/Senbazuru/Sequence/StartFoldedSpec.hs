-- | A run that starts from folded paper: the header's @start folded@
-- ("Senbazuru.Sequence.Run", 'chooseStacking').
--
-- Folded paper has layers, and a flat-folded model usually has several
-- valid layer orders, each complete one a /stacking/. The header chooses
-- one by /relations/, @layers A above B@: the paper at point A of the sheet
-- lies over the paper at B, as the reader sees it. The relations have to
-- leave exactly one.
--
-- __The thirds__ is the small fixture, @test\/fixtures\/thirds-valleys.fold@:
-- a square with two valley creases, a third and two thirds of the way
-- across. Folded, the left third and the right third both lie on the middle
-- third, and which of the two is on top is not said by the creases: two
-- stackings. Its points are written in sheet lengths, so the left third is
-- around (1\/6, 1\/2), the middle (1\/2, 1\/2) and the right (5\/6, 1\/2).
-- Creasing never renumbers a vertex, so the thirds are told apart by their
-- corners: the left third holds vertex 0, the sheet's south-west corner, and
-- the right third vertex 2, its south-east.
--
-- __The crane__ has five stackings, and the two relations of
-- PRDs\/02-language-semantics.md, §7 leave the one in which its tail is
-- tucked between the two sides of its body. Faces are named there by their
-- numbers in @examples\/crane.fold@; a run numbers them otherwise, the
-- anchor's face first, so here a face is found by its corners.
module Senbazuru.Sequence.StartFoldedSpec (spec) where

import Control.Monad (forM_)
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Text qualified as T
import Senbazuru.Explain (Explain, explain)
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Query (FoldError (..), frameVertices)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flat (Panel (..), Sheet (..), flatSheet)
import Senbazuru.Origami.Stacking (Budget (..), StackingError (..))
import Senbazuru.Origami.Surface (surfaceFrame)
import Senbazuru.Origami.ThroughLayers (SelectLayersError (..))
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (HowMany (..), MoveFailure (..), OpenPair (..), SequenceError (..), SheetProblem (..), StackingChoiceError (..))
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (MaterialPoint (..), MaterialSegment (..), Run (..), recordNewCreases)
import Senbazuru.Sequence.Run
import Test.Hspec
import Test.Slow (slow)

spec :: Spec
spec = describe "a run that starts folded" $ do
  describe "the thirds" $ beforeAll (loadFoldFile thirdsPath >>= right) $ do
    -- Both thirds fold onto the middle: every corner lands over x from 1 to
    -- 2 of the file's 3. Red if the angles were zeroed, as a plain sheet's
    -- are, which leaves the corners at 0 and 3.
    it "starts from the file's creases folded, not laid flat" $ \thirds -> do
      run <- right (onThirds thirds ["start folded { stacking first }"] [])
      landed <- right (frameVertices (surfaceFrame (runStart run)))
      sort [round (x * 1e9) :: Integer | V3 x _ _ <- landed] `shouldBe` map (* 1000000000) [1, 1, 1, 1, 2, 2, 2, 2]
      flat <- right (onThirds thirds [] [])
      laid <- right (frameVertices (surfaceFrame (runStart flat)))
      sort [round (x * 1e9) :: Integer | V3 x _ _ <- laid] `shouldBe` map (* 1000000000) [0, 0, 1, 1, 2, 2, 3, 3]

    -- The one relation that tells the two stackings apart, each way round.
    -- Red if the relation were dropped, or read the same whichever way it
    -- was written.
    it "puts the third the relation names on top" $ \thirds -> do
      leftOver <- right (onThirds thirds ["start folded { layers (1/6, 1/2) above (5/6, 1/2) }"] []) >>= leftAboveRight
      rightOver <- right (onThirds thirds ["start folded { layers (5/6, 1/2) above (1/6, 1/2) }"] []) >>= leftAboveRight
      (leftOver, rightOver) `shouldBe` (True, False)

    -- Under white side up the reader looks from the other side, where the
    -- paper that was on top is underneath. So the same words choose the
    -- other stacking of the paper. Red if the relation went to the solver
    -- as written whichever side is up.
    it "reads a relation from the reader's side under white side up" $ \thirds -> do
      seenFromBehind <- right (onThirds thirds ["white side up", "start folded { layers (1/6, 1/2) above (5/6, 1/2) }"] []) >>= leftAboveRight
      seenFromBehind `shouldBe` False

    -- The fold that follows reads the order chosen: the top layer under the
    -- line x = 1/2 is whichever third is on top, and its loose strip is
    -- creased, at the sheet's x = 1/6 or x = 5/6. A record keeps the crease
    -- in the file's own units, where the sheet is 3 across, so 1/6 is 0.5. With the right third on
    -- top the seed's side holds its fold, and one layer cannot turn alone.
    -- Red if the order chosen were not written on the paper the run folds.
    it "hands the order chosen to the folds that follow" $ \thirds -> do
      let foldTop = ["step { fold in front [(1/2, 0), (1/2, 1)] top layer moving (0.6, 0.5) }"]
      run <- right (onThirds thirds ["start folded { layers (1/6, 1/2) above (5/6, 1/2) }"] foldTop)
      [round (x * 1e9) :: Integer | record <- runRecords run, (MaterialSegment (MaterialPoint (V2 x _)) _, _, _) <- recordNewCreases record] `shouldBe` [500000000]
      case onThirds thirds ["start folded { layers (5/6, 1/2) above (1/6, 1/2) }"] foldTop of
        Left (StepRefused 1 _ _ (SelectLayersRefused SelectionCoupled {})) -> pure ()
        other -> expectationFailure ("expected the fold refused as coupled, got " <> outcome other)

    -- Two stackings and nothing said. Red if the first were taken in
    -- silence, as drawing a model takes it.
    it "refuses to choose among several stackings when no relation is written" $ \thirds ->
      case onThirds thirds ["start folded { }"] [] of
        Left (SheetRefused _ _ (StartStackingRefused (SeveralStackings (Exactly 2) [OpenPair _ points]))) -> points `shouldBe` ("(1/6, 1/2)", "(5/6, 1/2)")
        other -> expectationFailure ("expected several stackings, got " <> outcome other)

    -- The left third is above the middle in both stackings, so saying so
    -- rules neither out. Red if any relation at all were taken as a choice.
    it "refuses relations that leave two stackings" $ \thirds ->
      case onThirds thirds ["start folded { layers (1/6, 1/2) above (1/2, 1/2) }"] [] of
        Left (SheetRefused _ _ (StartStackingRefused (StillAmbiguous (Exactly 2) [_]))) -> pure ()
        other -> expectationFailure ("expected still ambiguous, got " <> outcome other)

    -- Red if the author's stated default were refused like saying nothing.
    -- The three thirds overlap pair by pair, so a whole order has three
    -- entries.
    it "takes the solver's first for stacking first" $ \thirds -> do
      run <- right (onThirds thirds ["start folded { stacking first }"] [])
      length (faceOrders (surfaceFrame (runStart run))) `shouldBe` 3

    -- With a budget of one guess the search stops having found one order of
    -- the two. That is not one order, and not several: the search gave up.
    -- Red if a search cut short were counted as if it had finished.
    it "says the search gave up when the budget cuts it short, not that the paper is ambiguous" $ \thirds ->
      case runWith (defaultRunSettings {runBudget = Budget 1}) thirdsPath thirds ["anchor (1/2, 1/2)", "start folded { }"] of
        Left (SheetRefused _ _ (StartStackingRefused (StackingNotSolved [] (StackingRefused GaveUpStacking {})))) -> pure ()
        other -> expectationFailure ("expected the search to give up, got " <> outcome other)

    -- The solver's own refusals, each with the relation as written. Red if
    -- one reached the author in face numbers alone.
    forM_
      [ ("the middle above a third, which no stacking has", "layers (1/2, 1/2) above (1/6, 1/2)", \case RelationsContradict {} -> True; _ -> False),
        ("two points in one third", "layers (1/6, 1/2) above (1/6, 1/4)", \case RelationOnOneFace {} -> True; _ -> False)
      ]
      $ \(name, relation, expected) -> it ("passes on the solver's refusal, quoting the relation: " <> name) $ \thirds ->
        case onThirds thirds ["start folded { " <> relation <> " }"] [] of
          Left err@(SheetRefused _ _ (StartStackingRefused (StackingNotSolved _ refusal))) -> do
            refusal `shouldSatisfy` expected
            T.unpack (explain err) `shouldContain` T.unpack relation
          other -> expectationFailure ("expected the solver's refusal, got " <> outcome other)

  slow $ beforeAll (loadFoldFile cranePath >>= right) $ describe "the crane" $ do
    -- 02 §7's two relations. In the stacking they leave, each of the eight
    -- tail faces lies above the body's paper on one side, the file's faces
    -- 27 and 65, and below it on the other, 29 and 66. Red if either
    -- relation were dropped, which leaves three; if they went in turned
    -- round, which no stacking satisfies; if the solver's first were taken.
    it "starts with its tail tucked, from the two relations" $ \crane -> do
      run <- right (onCrane crane ["  layers (2/5, 1/8) above (3/8, 5/9)", "  layers (4/9, 3/8) above (1/8, 2/5)"])
      let started = surfaceFrame (runStart run)
      above <- aboveIn started
      tailFaces <- traverse (faceWithCornersOf crane started) [8 .. 15]
      [under, under'] <- traverse (faceWithCornersOf crane started) [27, 65]
      [over, over'] <- traverse (faceWithCornersOf crane started) [29, 66]
      [M.lookup (t, b) above | t <- tailFaces, b <- [under, under']] `shouldBe` replicate 16 (Just True)
      [M.lookup (b, t) above | t <- tailFaces, b <- [over, over']] `shouldBe` replicate 16 (Just True)

    -- Either relation alone leaves three of the five. Of the 87 pairs of
    -- faces the five differ about, the three still differ about 48, and
    -- only those are offered. Red if one relation were enough, or if the
    -- count or the pairs were those of all five.
    forM_ ["  layers (2/5, 1/8) above (3/8, 5/9)", "  layers (4/9, 3/8) above (1/8, 2/5)"] $ \relation ->
      it ("refuses one relation alone as leaving three: " <> T.unpack (T.strip relation)) $ \crane ->
        case onCrane crane [relation] of
          Left (SheetRefused _ _ (StartStackingRefused (StillAmbiguous count open))) -> do
            count `shouldBe` Exactly 3
            length open `shouldBe` 48
          other -> expectationFailure ("expected still ambiguous, got " <> outcome other)

    it "refuses the crane with no relation as five stackings" $ \crane ->
      case onCrane crane [] of
        Left (SheetRefused _ _ (StartStackingRefused (SeveralStackings count open))) -> (count, length open) `shouldBe` (Exactly 5, 87)
        other -> expectationFailure ("expected several stackings, got " <> outcome other)
  where
    thirdsPath = "test/fixtures/thirds-valleys.fold"
    cranePath = "examples/crane.fold"
    -- Anchored in the middle third, which neither flap moves.
    onThirds thirds header steps = runOn thirdsPath thirds (["anchor (1/2, 1/2)"] ++ header ++ steps)
    onCrane crane relations = runOn cranePath crane (["start folded {"] ++ relations ++ ["}"])
    runOn = runWith defaultRunSettings
    runWith settings path file body =
      parseSequence "start.foldseq" (T.unlines (["foldseq 1", "title \"A folded start\"", "sheet \"" <> T.pack path <> "\""] ++ body))
        >>= checkSequence
        >>= runSequence settings (M.singleton path file) . elaborate
    -- Whether the left third lies on the +z side of the right third, at the
    -- run's start.
    leftAboveRight run = do
      let started = surfaceFrame (runStart run)
      above <- aboveIn started
      case ([FaceId i | (i, ring) <- zip [0 ..] (facesVertices started), VertexId 0 `elem` ring], [FaceId i | (i, ring) <- zip [0 ..] (facesVertices started), VertexId 2 `elem` ring]) of
        ([left], [right']) -> maybe (fail "the two thirds are not ordered") pure (M.lookup (left, right') above)
        other -> fail ("expected one face at each of the two corners, got " <> show other)

-- | The face of a run's frame that is face @n@ of the file: the one with the
-- same corners. A run puts the anchor's face first and may wind a face the
-- other way, so the number and the order of the corners both differ.
faceWithCornersOf :: FoldFile -> Frame -> Int -> IO FaceId
faceWithCornersOf file started n = case drop n (facesVertices (keyFrame file)) of
  ring : _ -> case [FaceId i | (i, ring') <- zip [0 ..] (facesVertices started), sort ring' == sort ring] of
    [found] -> pure found
    found -> fail ("face " <> show n <> " of the file is " <> show (length found) <> " faces of the run")
  [] -> fail ("the file has no face " <> show n)

-- | Which of each two ordered faces is on the @+z@ side, read from a folded
-- form's own @faceOrders@, both ways round. FOLD's entry @[f, g, s]@ puts
-- @f@ on the side @g@'s normal points to when @s@ is 'Above', and that
-- normal points to @+z@ when @g@ lies top side up.
aboveIn :: Frame -> IO (M.Map (FaceId, FaceId) Bool)
aboveIn folded = do
  sheet <- either (fail . T.unpack . explain) pure (flatSheet folded)
  let up = M.fromList [(panelId p, panelFaceUp p) | p <- sheetPanels sheet]
  pure . M.fromList . concat $
    [ [((f, g), fAbove), ((g, f), not fAbove)]
      | FaceOrder f g s <- faceOrders folded,
        s /= Unordered,
        let fAbove = (s == Above) == M.findWithDefault True g up
    ]

outcome :: Either SequenceError Run -> String
outcome = either (T.unpack . explain) (const "a run")

right :: (Explain e) => Either e a -> IO a
right = either (fail . T.unpack . explain) pure
