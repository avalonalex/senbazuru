-- | A @checkpoint@: a step that replaces the run's paper with a file's
-- ("Senbazuru.Sequence.Run", 'loadCheckpoint').
--
-- A checkpoint stands in for folding the language cannot say yet. The file
-- is a crease pattern of the same sheet, folded by its own angles as a
-- @start folded@ sheet is, with its layer order chosen by the same
-- /relations/ ("Senbazuru.Sequence.StartFoldedSpec" has what those are).
--
-- The fixtures are two patterns of one 3 by 3 square, written by hand. __The
-- thirds__, @thirds-valleys.fold@, has valley creases at x = 1 and x = 2,
-- and folded has two layer orders: either outer third on top. __The half__,
-- @thirds-halved.fold@, has one valley crease at x = 1.5 and one layer
-- order. Points in a sequence are in sheet lengths, the sheet's side being
-- 1, so the thirds' creases are at 1\/3 and 2\/3 there and the half's at
-- 1\/2. @diagonal-cp.fold@ is a 1 by 1 square: another sheet.
module Senbazuru.Sequence.CheckpointSpec (spec) where

import Data.Aeson (object, toJSON, (.=))
import Data.Aeson.KeyMap qualified as KM
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Explain (Explain, explain)
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Query (frameVertices)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flat (Panel (..), Sheet (..), flatSheet)
import Senbazuru.Origami.Surface (surfaceFrame)
import Senbazuru.Render.Sequence (stepNotes)
import Senbazuru.Render.Steps (Arrows (..), noteArrows)
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (HowMany (..), MoveFailure (..), ResolveProblem (..), SequenceError (..), SheetProblem (..), StackingChoiceError (..))
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record
import Senbazuru.Sequence.Run
import Test.Hspec

spec :: Spec
spec = describe "a checkpoint" $ beforeAll loadAll $ do
  -- The thirds' three faces and eight vertices become the half's two and
  -- six, and the half is folded: every corner lands over x from 0 to 1.5.
  -- Red if the checkpoint kept the paper it had, or laid the file's flat.
  it "replaces the paper with the file's, folded by the file's creases" $ \files -> do
    run <- right (runOn files ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { } }"])
    let loaded = surfaceFrame (recordAfter (theRecord run))
    (length (facesVertices (surfaceFrame (runStart run))), length (facesVertices loaded)) `shouldBe` (3, 2)
    landed <- right (frameVertices loaded)
    sort [round (x * 1e9) :: Integer | V3 x _ _ <- landed] `shouldBe` map (* 1500000000) [0, 0, 0, 0, 1, 1]

  -- The record says what it is and what it does not claim: no path was
  -- checked. Its creases are counted as stretches of the cut patterns, the
  -- half's one against the thirds' two. Red if a checkpoint were recorded as
  -- a checked move, or its creases compared by where they cross rather than
  -- where they run.
  it "records a state and no route, with the creases added and taken away" $ \files -> do
    run <- right (runOn files ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { } }"])
    recordEvidence (theRecord run) `shouldBe` StateOnly
    case recordKind (theRecord run) of
      Loaded path added removed -> (path, map xs added, map xs removed) `shouldBe` ("half.fold", [(1.5, 1.5)], [(1, 1), (2, 2)])
      other -> expectationFailure ("expected a loaded record, got " <> show other)
    (recordHinge (theRecord run), recordMoving (theRecord run), recordNewCreases (theRecord run)) `shouldBe` ([], [], [])

  -- A crease of the run's own, across the thirds, crosses the half's crease
  -- at its middle. That is not the half's crease being there already. Red
  -- if a crease counted as present wherever another crossed its middle.
  it "counts a crease as added though an old one crosses its middle" $ \files -> do
    run <- right (runOn files ["anchor (1/4, 3/4)", "step { fold in front [(0, 1/2), (1, 1/2)] moving (1/4, 1/4) }", "step { checkpoint \"half.fold\" { } }"])
    case map recordKind (runRecords run) of
      [Turn, Loaded _ added _] -> map xs added `shouldBe` [(1.5, 1.5)]
      other -> expectationFailure ("expected a fold and a loaded record, got " <> show other)

  -- The other way round a crease is only partly there. The run halves the
  -- sheet top to bottom, which cuts the thirds' two creases in two, so the
  -- thirds' pattern loaded over it has each of its creases whole where the
  -- paper before had the same crease in two halves, end to end: nothing
  -- added. What is taken away is the fold's own crease, in three stretches.
  -- Red if a stretch had to lie along one stretch of the other paper, or if
  -- lying along part of it were enough.
  it "counts a crease as there when several stretches cover it end to end" $ \files -> do
    run <- right (runOn files ["anchor (1/2, 3/4)", "step { fold in front [(0, 1/2), (1, 1/2)] moving (1/2, 1/4) }", "step { checkpoint \"thirds.fold\" { stacking first } }"])
    case map recordKind (runRecords run) of
      [Turn, Loaded _ added removed] -> (length added, length removed) `shouldBe` (0, 3)
      other -> expectationFailure ("expected a fold and a loaded record, got " <> show other)

  -- The rule itself, on a crease from (1, 0) to (1, 3): covered by two
  -- stretches end to end; not by its lower half alone, which is how a
  -- crease the file stops half-way was once passed over; not by a stretch
  -- crossing its middle. Red if part of a crease stood for all of it.
  it "calls a crease covered only when all of it is" $ \_ -> do
    let crease = (V2 1 0, V2 1 3)
    coveredBy 1e-9 [(V2 1 1.5, V2 1 3), (V2 1 0, V2 1 1.5)] crease `shouldBe` True
    coveredBy 1e-9 [(V2 1 0, V2 1 1.5)] crease `shouldBe` False
    coveredBy 1e-9 [(V2 1 0, V2 1 1), (V2 1 2, V2 1 3)] crease `shouldBe` False
    coveredBy 1e-9 [(V2 0 1.5, V2 3 1.5)] crease `shouldBe` False

  -- A step has one figure, drawn from the paper it starts with, so a
  -- checkpoint shares its step with nothing: not a move before it, not one
  -- after, and not as one of a repeat's copies beside another. Red if a
  -- fold's arrow could be drawn on a figure of paper the fold never
  -- touched, or a repeat's earlier copies be left numbering replaced paper.
  it "refuses a checkpoint that shares its step with another move" $ \files -> do
    let refusedAlone body = case runOn files body of
          Left (StepRefused _ _ _ CheckpointNotAlone) -> pure ()
          other -> expectationFailure ("expected a checkpoint not alone, got " <> outcome other)
    refusedAlone ["anchor (1/4, 3/4)", "step { fold in front [(0, 1/2), (1, 1/2)] moving (1/4, 1/4)", "  checkpoint \"half.fold\" { } }"]
    refusedAlone ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { }", "  fold in front [(3/8, 0), (3/8, 1)] all layers moving (7/16, 1/2) }"]
    -- A repeat's copies are moves of the repeat's one step: the checkpoint
    -- copied first is alone so far, and the fold copied after it is not.
    refusedAlone ["anchor (1/8, 3/4)", "step c { checkpoint \"half.fold\" { } }", "step a { fold in front [(3/8, 0), (3/8, 1)] all layers moving (7/16, 1/2) }", "step { repeat c..a }"]

  -- The written file and the page. The state after is written as any is,
  -- its step's assurance naming the evidence; the page has a figure for it
  -- and draws no arrow to it, since nothing says how the paper moved. Red
  -- if the page inferred a motion between two papers numbered differently.
  it "writes the state and draws a figure with no arrow" $ \files -> do
    run <- right (runOn files ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { } }"])
    states <- right (writtenStates run)
    map (KM.lookup "senbazuru:assurance" . frameExtras . stateFrame) states `shouldBe` [Nothing, Just (toJSON [object ["move" .= (1 :: Int), "evidence" .= ("StateOnly" :: Text)]])]
    notes <- right (stepNotes run)
    map (noteArrows . snd) notes `shouldSatisfy` all (`elem` [NoArrows, GivenArrows []])

  -- The relation that tells the thirds' two orders apart, each way round,
  -- then read by the fold that follows: the top layer under the line is the
  -- third on top. Red if the relation were dropped, or the order chosen not
  -- written on the paper the run goes on with.
  it "chooses the layer order by its relations, and the next fold reads it" $ \files -> do
    leftOver <- right (runOn files ["anchor (1/2, 1/2)", "step { checkpoint \"thirds.fold\" { layers (1/6, 1/2) above (5/6, 1/2) } }"]) >>= leftAboveRight
    rightOver <- right (runOn files ["anchor (1/2, 1/2)", "step { checkpoint \"thirds.fold\" { layers (5/6, 1/2) above (1/6, 1/2) } }"]) >>= leftAboveRight
    (leftOver, rightOver) `shouldBe` (True, False)
    folded <- right (runOn files ["anchor (1/2, 1/2)", "step { checkpoint \"thirds.fold\" { layers (1/6, 1/2) above (5/6, 1/2) } }", "step { fold in front [(1/2, 0), (1/2, 1)] top layer moving (0.6, 0.5) }"])
    [round (x * 1e9) :: Integer | record <- runRecords folded, (MaterialSegment (MaterialPoint (V2 x _)) _, _, _) <- recordNewCreases record] `shouldBe` [500000000]

  -- After a turn over the reader looks at the other side, where the paper
  -- that was on top is underneath, so the same words choose the other
  -- order of the paper. Red if a relation were read from the side the run
  -- started on rather than the side the reader is on now.
  it "reads a relation from the side the reader is on now" $ \files -> do
    turned <- right (runOn files ["anchor (1/2, 1/2)", "step { turn over left-right }", "step { checkpoint \"thirds.fold\" { layers (1/6, 1/2) above (5/6, 1/2) } }"])
    leftAboveRight turned `shouldReturn` False
    -- And the turn-over is kept: the model is still shown from behind.
    map outcomePresentation (runSteps turned) `shouldSatisfy` (\shown -> length shown == 2 && all (== last shown) shown && last shown /= runStartPresentation turned)

  -- The stacking rule is the start's: two orders and nothing said is
  -- refused, at the step. Red if a checkpoint took the solver's first.
  it "refuses a file with two layer orders and no relation, at its step" $ \files ->
    case runOn files ["anchor (1/2, 1/2)", "step { checkpoint \"thirds.fold\" { } }"] of
      Left (StepRefused 1 _ _ (ChoosingStacking (SeveralStackings (Exactly 2) [_]))) -> pure ()
      other -> expectationFailure ("expected several stackings, got " <> outcome other)

  -- Another sheet: a 1 by 1 square is not the 3 by 3. Red if only the
  -- creases were looked at, or nothing was.
  it "refuses a file of a different sheet" $ \files ->
    case runOn files ["step { checkpoint \"other.fold\" { } }"] of
      Left err@(StepRefused 1 _ _ (CheckpointOutlineDiffers "other.fold" _)) -> T.unpack (explain err) `shouldContain` "different sheet"
      other -> expectationFailure ("expected a different outline, got " <> outcome other)

  -- An author can say so in the source. Red if the refusal had no kind.
  it "lets expect refused name the different sheet" $ \files -> do
    run <- right (runOn files ["step { expect refused CheckpointOutlineDiffers { checkpoint \"other.fold\" { } } }"])
    length (runExpected run) `shouldBe` 1

  -- Red if a file the run was never handed were read as some default.
  it "refuses a file it was not handed" $ \files ->
    case runOn files ["step { checkpoint \"missing.fold\" { } }"] of
      Left (StepRefused 1 _ _ (CheckpointRefused "missing.fold" SheetNotLoaded)) -> pure ()
      other -> expectationFailure ("expected the file refused, got " <> outcome other)

  -- The anchor stays: the paper it holds still does not move, so the
  -- sheet's south-west corner, in the anchor's face both before and after,
  -- is where it was. On the half's crease the anchor is in no one face, and
  -- the checkpoint is refused rather than re-anchored somewhere unasked.
  -- Red if a checkpoint took the file's default anchor whatever the run's
  -- was.
  it "keeps the anchor, and refuses one lying on a crease of the file" $ \files -> do
    run <- right (runOn files ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { } }"])
    recordAnchor (theRecord run) `shouldBe` (MaterialPoint (V2 0.375 2.25), MaterialPoint (V2 0.375 2.25))
    case runOn files ["anchor (1/2, 1/2)", "step { checkpoint \"half.fold\" { } }"] of
      Left (ResolveRefused _ _ "the anchor" NotInOneFace {}) -> pure ()
      other -> expectationFailure ("expected the anchor refused, got " <> outcome other)
    -- Anchored in the right half, the right half is what lies as on the
    -- sheet, so the south-east corner stays at x = 3 and the south-west
    -- folds onto it.
    held <- right (runOn files ["anchor (7/8, 3/4)", "step { checkpoint \"half.fold\" { } }"])
    landed <- right (frameVertices (surfaceFrame (recordAfter (theRecord held))))
    sort [round (x * 1e9) :: Integer | V3 x _ _ <- landed] `shouldBe` map (* 1500000000) [1, 1, 2, 2, 2, 2]

  -- The model stays where it stood. Here the run first re-anchors onto the
  -- left third, which lies face down on the middle, so the anchor's face is
  -- no longer placed as it lay on the sheet; then the same file is loaded
  -- again. The paper is the same paper folded the same way, so every corner
  -- is where it was. Red if a checkpoint forgot where the anchor's face was
  -- placed and laid it as on the sheet, which moves the whole model.
  it "leaves the model where it stood, though the anchor's paper lies turned over" $ \files -> do
    let thirdsAgain = "step { checkpoint \"thirds.fold\" { layers (1/6, 1/2) above (5/6, 1/2) } }"
    run <- right (runOn files ["anchor (1/2, 1/2)", thirdsAgain, "step { anchor (1/6, 1/2) }", thirdsAgain])
    states <- right (writtenStates run)
    corners <- traverse (fmap (sort . map (\(V3 x y z) -> map (\c -> round (c * 1e9) :: Integer) [x, y, z])) . right . frameVertices . stateFrame) states
    case corners of
      [_, folded, reanchored, again] -> do
        reanchored `shouldBe` folded
        again `shouldBe` folded
      other -> expectationFailure ("expected four states, got " <> show (length other))

  -- A fold made before the checkpoint is not on the file's paper, whose
  -- edges are numbered its own way. Red if an unfold read the old record's
  -- edge numbers on the new paper, or a hinge of did.
  it "refuses to unfold, or fold about the hinge of, a step made before it" $ \files -> do
    let earlier = ["anchor (1/4, 3/4)", "step a { fold in front [(0, 1/2), (1, 1/2)] moving (1/4, 1/4) }", "step { checkpoint \"half.fold\" { } }"]
    case runOn files (earlier ++ ["step { unfold a }"]) of
      Left (StepRefused 3 _ _ UnfoldAcrossCheckpoint) -> pure ()
      other -> expectationFailure ("expected the unfold refused, got " <> outcome other)
    case runOn files (earlier ++ ["step { fold behind hinge of a moving (1/4, 1/4) }"]) of
      Left (ResolveRefused _ _ _ (HingeOfNotOneMove _ 0)) -> pure ()
      other -> expectationFailure ("expected the hinge refused, got " <> outcome other)
    -- A step made after it unfolds as ever.
    later <- right (runOn files ["anchor (1/8, 3/4)", "step { checkpoint \"half.fold\" { } }", "step b { fold in front [(3/8, 0), (3/8, 1)] all layers moving (7/16, 1/2) }", "step { unfold b }"])
    length (runRecords later) `shouldBe` 3
  where
    loadAll = do
      thirds <- loadFoldFile "test/fixtures/thirds-valleys.fold" >>= right
      half <- loadFoldFile "test/fixtures/thirds-halved.fold" >>= right
      other <- loadFoldFile "test/fixtures/diagonal-cp.fold" >>= right
      pure (M.fromList [("thirds.fold", thirds), ("half.fold", half), ("other.fold", other)])
    -- Every run starts from the thirds laid flat.
    runOn files body =
      parseSequence "checkpoint.foldseq" (T.unlines (["foldseq 1", "title \"A checkpoint\"", "sheet \"thirds.fold\""] ++ body))
        >>= checkSequence
        >>= runSequence defaultRunSettings files . elaborate
    theRecord run = last (runRecords run)
    -- A crease that runs straight up the sheet, by the x of its two ends.
    xs (MaterialSegment (MaterialPoint (V2 a _)) (MaterialPoint (V2 b _))) = (a, b)
    -- Whether the left third lies on the +z side of the right third, where
    -- the run ends. The left third holds the file's vertex 0 and the right
    -- its vertex 2.
    leftAboveRight run = do
      let ended = surfaceFrame (recordAfter (theRecord run))
      above <- aboveIn ended
      case ([FaceId i | (i, ring) <- zip [0 ..] (facesVertices ended), VertexId 0 `elem` ring], [FaceId i | (i, ring) <- zip [0 ..] (facesVertices ended), VertexId 2 `elem` ring]) of
        ([left], [right']) -> maybe (fail "the two thirds are not ordered") pure (M.lookup (left, right') above)
        other -> fail ("expected one face at each of the two corners, got " <> show other)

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
