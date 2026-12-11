-- | Where a run starts: 'sheetState' on the repository's sheets, and on small
-- sheets made here for the cases no fixture has, such as a crease drawn F at
-- an angle or a face wound clockwise.
module Senbazuru.Sequence.RunSpec (spec) where

import Control.Monad (forM_, void)
import Data.Aeson (object, toJSON, (.=))
import Data.Aeson.KeyMap qualified as KM
import Data.List (sort, sortOn)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust)
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Load (loadFile, loadFoldFile)
import Senbazuru.Fold.Query (frameVertices)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..), norm, (^-^))
import Senbazuru.Geometry.Polygon (signedArea)
import Senbazuru.Geometry.Rigid (Mat3 (..), applyRigid, identity, matApply, rigidLinear)
import Senbazuru.Geometry.Rigid qualified as Rigid
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flap (FlapError (..), flapCheck)
import Senbazuru.Origami.HingeSweep (SweepCheck (..), SweepOutcome (..), SweepSettings (..))
import Senbazuru.Origami.Step (motionsBetween, wholeModelMotion)
import Senbazuru.Origami.Surface (Sample (..), Surface, SurfaceError (..), surfaceFrame, surfaceSamples)
import Senbazuru.Sequence.Build
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (CandidateLine (..), FoldedBy (..), MoveFailure (..), Place (..), ResolveProblem (..), SelectionError (..), SequenceError (..), SheetProblem (..), Unsolved (..), refusalKindOf)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (ExpectedRefusal (..), MaterialPoint (..), MaterialSegment (..), MoveKind (..), Presenting (..), ResolvedReference (..), RouteEvidence (..), Run (..), RunStop (..), StepCost (..), WrittenState (..), displayBefore, recordAfter, recordAnchor, recordAngles, recordBefore, recordCost, recordEvidence, recordHinge, recordKind, recordMoving, recordNewCreases, recordPlacement, recordPresentation, recordResolved, recordSense, recordStationary, recordStep, renderRunReport, runRefusal, writtenStates)
import Senbazuru.Sequence.Run
import Senbazuru.Sequence.Syntax (Amount (..), Compass (..), Corner (..), Header (..), Layers (..), Line (..), Located (..), Move (..), Name (..), PageAxis (..), Point (..), RefusalKind (..), Sense (..), Sequence (..), Side (..), Span (..), Turning (..))
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import Test.Hspec
import Test.SequenceExamples (blintz, quarterFold)

spec :: Spec
spec = do
  starting
  running
  quartered
  stopping
  blocked
  pointingElsewhere
  creasing
  precreasing
  holdingToTheFigure
  marking
  turningOver
  rotating
  reanchoring
  reanchoringOntoStandingPaper

running :: Spec
running = describe "running a sequence" $ do
  blintzFile <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  let sheets = M.singleton "examples/blintz-base.fold" blintzFile
      runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings sheets . elaborate
      oneStep moves = sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just centre)) (step_ "s" moves)
  records <- runIO (right (runRecords <$> runOn blintz))

  it "runs the blintz to five records, one a step, its corners about edges 8 to 11" $ do
    map recordStep records `shouldBe` [1 .. 5]
    map (concatMap snd . recordHinge) records `shouldBe` [[EdgeId 8], [EdgeId 9], [EdgeId 10], [EdgeId 11], [EdgeId 8]]

  -- E2: every record's evidence is a turn checked over its whole path, and
  -- the check found it clear.
  it "checks every turn over its whole path, and finds each clear" $
    forM_ records $ \record -> case recordEvidence record of
      SweptHinge turn -> sweepOutcome (flapCheck turn) `shouldBe` SweepClear
      Presented -> expectationFailure "the blintz turns nothing over"
      NoMotion -> expectationFailure "the blintz names no anchor"
      StateOnly -> expectationFailure "the blintz holds no checkpoint"

  -- E2's second half: what each move cost, as counted work, set from a
  -- reviewed run (decisions C89). Each corner, and the reopening, sweeps its
  -- turn clear as one interval, and folds the pattern afresh 8 times: 3
  -- preparing the turn, 2 checking the layer order at its ends, 2 for the
  -- record's surfaces and 1 for the join check; the fold each move starts
  -- from is the last join check's, kept. Turns red if a refold is added or a
  -- kept fold dropped, or if the sweep needs other intervals.
  it "costs each move the work a reviewed run counted" $
    map ((\cost -> (costSweepIntervals cost, costRefolds cost)) . recordCost) records `shouldBe` [(1, 8), (1, 8), (1, 8), (1, 8), (1, 8)]

  -- Behind is away from the reader: with the coloured side up, -180, the
  -- recipe's travel; the unfold takes edge 8 back to 0. Turns red if the
  -- reader's side were read backwards, or a move changed another crease.
  it "turns each corner behind by 180, and the unfold back to flat" $
    forM_ (zip3 records [8, 9, 10, 11, 8] [-180, -180, -180, -180, 180]) $ \(record, e, travel) -> do
      let (anglesBefore, anglesAfter) = recordAngles record
      [i | (i, a, b) <- zip3 [0 :: Int ..] anglesBefore anglesAfter, a /= b] `shouldBe` [e]
      (anglesAfter !! e) - (anglesBefore !! e) `shouldBe` travel

  -- E3, as the records show it: each move starts where the last one ended,
  -- and the centre square, the anchor's face, never moves.
  it "hands each move's paper to the next, the anchor's face held still" $ do
    forM_ (zip records (drop 1 records)) $ \(record, next) -> do
      endPoints <- right (frameVertices (surfaceFrame (recordAfter record)))
      startPoints <- right (frameVertices (surfaceFrame (recordBefore next)))
      and (zipWith (\p q -> p == q || maximum (map abs (zipWith (-) (coords p) (coords q))) < 1e-12) endPoints startPoints) `shouldBe` True
    map recordStationary records `shouldBe` replicate 5 (FaceId 0)

  -- The white side up puts the reader's side at -z, so behind is +z: the
  -- same mountain turns the crease the other way.
  it "reads valley and mountain from the reader's side" $ do
    let coloured = sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just centre)) (step_ "s" (fold mountain (cornerOf SouthEast `onto` centre)))
        whiteUp = coloured {seqHeader = (seqHeader coloured) {hSide = WhiteUp}}
    run <- right (runOn whiteUp)
    case runRecords run of
      [record] -> (snd (recordAngles record) !! 8) `shouldBe` 180
      other -> expectationFailure ("expected one record, got " <> show (length other))

  -- moving P picks the paper for a line that does not say which side moves.
  -- Without one, the refusal offers a seed for each flap the fold can move
  -- (#571), as the author would write it (owner decisions 53 and 55): the
  -- corner beyond the crease, and for the rest of the blintz its lowest, then
  -- leftmost, corner. Nothing is folded, so the rest is one piece of paper,
  -- and every corner of it is in that piece. Turns red if a flap's seed were
  -- missing, if the names were taken from the largest face rather than the
  -- largest piece of paper (the centre's diamond), or if the flaps were
  -- listed by their faces' points rather than by the names offered.
  it "folds the side named by moving P, and refuses a line with none" $ do
    let alongEdge8 = Segment (MidpointOfEdge South) (MidpointOfEdge East)
    run <- right (runOn (oneStep (move (Fold MountainFold ToFlat alongEdge8 FlapOfFirstArgument (Just (CornerOf SouthEast))))))
    map (concatMap snd . recordHinge) (runRecords run) `shouldBe` [[EdgeId 8]]
    case refusal (runOn (oneStep (fold mountain alongEdge8))) of
      Just (Selecting (SeedMissing seeds)) -> seeds `shouldBe` ["corner south-west", "corner south-east"]
      other -> expectationFailure ("expected the line refused with a seed for each side, got " <> show other)

  describe "refuses" $ do
    it "a sheet it was not given" $
      case checkSequence blintz >>= runSequence defaultRunSettings M.empty . elaborate of
        Left (SheetRefused _ "examples/blintz-base.fold" SheetNotLoaded) -> pure ()
        other -> expectationFailure ("expected the sheet refused, got " <> show (fmap (length . runRecords) other))

    -- c1 folds the corner behind, is unfolded, and the corner is then folded
    -- in front: edge 8 is no longer where c1 left it, so unfolding c1 again
    -- would undo the later fold. A second unfold of a flat crease is skipped.
    it "an unfold of a crease folded again since, and skips one lying flat" $ do
      let later = sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just centre)) $ do
            c1 <- step "c1" "a" (fold mountain (cornerOf SouthEast `onto` centre))
            step_ "b" (unfold [c1])
            step_ "c" (unfold [c1])
            step_ "d" (fold valley (cornerOf SouthEast `onto` centre))
            step_ "e" (unfold [c1])
      refusal (runOn later) `shouldBe` Just (UnfoldChangedSince (EdgeId 8))
      let twice = sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just centre)) $ do
            c1 <- step "c1" "a" (fold mountain (cornerOf SouthEast `onto` centre))
            step_ "b" (unfold [c1])
            step_ "c" (unfold [c1])
      fmap (length . runRecords) (runOn twice) `shouldBe` Right 2

    -- Edge south onto the line up the middle: the lines cross at (1/2, 0),
    -- the middle of edge south, so whichever crease is chosen, edge south
    -- lies across it and does not say which side moves.
    it "a line laid onto a line, when the first lies across the fold" $
      case refusal (runOn (oneStep (fold behind (LineOnto (edge South) (Segment (MidpointOfEdge South) (MidpointOfEdge North)) (Just (MidpointOfEdge East)))))) of
        Just (Selecting (SegmentStraddles a b)) -> sortOn coords2 [a, b] `shouldSatisfy` (\ends -> and (zipWith close ends [V2 0 0, V2 1 0]) && length ends == 2)
        other -> expectationFailure ("expected edge south refused as lying across the fold, got " <> show other)

    it "a move it does not make yet, by name" $
      refusal (runOn (sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just centre)) (step "s" "s" (fold behind (LineOnto (edge West) (edge East) Nothing)) >> step_ "posed" (pose [(MidpointOfEdge South, MidpointOfEdge North, 90)])))) `shouldBe` Just (MoveNotRunYet "\"pose\"")
  where
    coords (V3 x y z) = [x, y, z]
    coords2 (V2 x y) = [x, y]
    close (V2 x y) (V2 x' y') = abs (x - x') < 1e-12 && abs (y - y') < 1e-12
    refusal = \case
      Left (StepRefused _ _ _ failure) -> Just failure
      _ -> Nothing

-- The quarter fold, PRD 09's test 1: each fold lays one side of the sheet
-- onto the opposite side, L1 to L2, about creases the sheet has. The fixture
-- holds the states its author folded by hand, so the run's angles have
-- something independent to equal.
quartered :: Spec
quartered = describe "the quarter fold" $ do
  sheet <- runIO (loadFoldFile "examples/quarter-fold-steps.fold" >>= right)
  records <- runIO (right (runRecords <$> (checkSequence quarterFold >>= runSequence defaultRunSettings (M.singleton "examples/quarter-fold-steps.fold" sheet) . elaborate)))

  it "folds in half about edges 8 and 10, then in quarters about 9 and 11" $
    map (sort . concatMap snd . recordHinge) records `shouldBe` [[EdgeId 8, EdgeId 10], [EdgeId 9, EdgeId 11]]

  -- Each fold's two creases lie on two layers and continue one line on the
  -- sheet, the vertical and then the horizontal midline, so each hinge is one
  -- stretch, unlike the helmet base's, whose creases meet at an angle.
  it "makes each hinge one stretch, its creases continuing one line on the sheet" $
    map (map (sort . snd) . recordHinge) records `shouldBe` [[[EdgeId 8, EdgeId 10]], [[EdgeId 9, EdgeId 11]]]

  -- The second fold, one valley fold, writes edge 9 at +180 and edge 11 at
  -- -180: both faces beside edge 11 were turned over by the first (PRD
  -- decisions D5, "the line that looks like a typo").
  it "ends each fold at the angles the fixture's author wrote" $
    map (snd . recordAngles) records `shouldBe` map edgesFoldAngle (otherFrames sheet)

  -- PRD 02 §6.3: the seed is the vertex mean of the face beside the first
  -- line's longest piece, ties to the lowest, then the leftmost. Edge west's
  -- lower half for the first fold; edge north's west half, (1/4, 3/4), for
  -- the second, as §6.3 works it.
  it "keeps as each seed the face beside the first side's lowest, then leftmost, piece" $
    map (map fst . recordMoving) records `shouldBe` [[MaterialPoint (V2 0.25 0.25)], [MaterialPoint (V2 0.25 0.75)]]

-- A run that reaches not modelled stops there and still succeeds, keeping
-- every move made before it, so that the states up to the gap can be
-- written and drawn (PRDs/decisions.md, D21; PRD 04's A18).
stopping :: Spec
stopping = describe "a run that reaches not modelled" $ do
  sheet <- runIO (loadFoldFile "examples/quarter-fold-steps.fold" >>= right)
  let runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings (M.singleton "examples/quarter-fold-steps.fold" sheet) . elaborate
      -- The quarter fold, its second step's moves given, and then its second
      -- fold, which would leave a record of step 3 if a run went on past a
      -- stop at step 2.
      quarterWith second = sequenceOf (header "A square folded into quarters" (sheetFile "examples/quarter-fold-steps.fold") (Just (at (3 / 4) (1 / 4)))) $ do
        _ <- step "half" "Fold the left half behind, onto the right." (fold behind (LineOnto (edge West) (edge East) Nothing))
        _ <- step "quarter" "Fold the top half down in front, onto the bottom." second
        step_ "Fold the top half down in front, onto the bottom." (fold inFront (LineOnto (edge North) (edge South) Nothing))
      quarterStop = RunStop 2 (Just (Name "quarter")) (Just "Fold the top half down in front, onto the bottom.") NoSpan "fold in quarters"

  it "stops at its step, keeping the moves before it and running none after (A18)" $ do
    run <- right (runOn (quarterWith (notModelled "fold in quarters")))
    map recordStep (runRecords run) `shouldBe` [1]
    runStop run `shouldBe` Just quarterStop
    runRefusal run `shouldBe` Just (StepRefused 2 (Just (Name "quarter")) NoSpan (NotModelledStop "fold in quarters"))
    fmap explain (runRefusal run) `shouldSatisfy` maybe False (T.isPrefixOf "step 2 (quarter): \"fold in quarters\" is not modelled")

  -- Stopped before any move, the run has no record, and still succeeds.
  it "stops at the first step with no record made" $ do
    run <- right (runOn (sequenceOf (header "Not yet" (sheetFile "examples/quarter-fold-steps.fold") (Just (at (3 / 4) (1 / 4)))) (step_ "Squash it." (notModelled "squash fold"))))
    runRecords run `shouldBe` []
    runStop run `shouldBe` Just (RunStop 1 Nothing (Just "Squash it.") NoSpan "squash fold")

  it "keeps a move its own step made before the stop" $ do
    run <- right (runOn (quarterWith (fold inFront (LineOnto (edge North) (edge South) Nothing) >> notModelled "squash the corner")))
    map recordStep (runRecords run) `shouldBe` [1, 2]
    fmap stopText (runStop run) `shouldBe` Just "squash the corner"

  -- not modelled names no paper, so no kind matches it, and the expectation
  -- passes it on: the run stops there just the same.
  it "stops inside expect refused too, which cannot name it" $ do
    run <- right (runOn (quarterWith (expectRefused (RefusalKind "FlapCollision") (NotModelled "fold in quarters"))))
    runStop run `shouldBe` Just quarterStop
    runExpected run `shouldBe` []

  it "has no stop and nothing to refuse when it runs to the end" $ do
    run <- right (runOn quarterFold)
    (runStop run, runRefusal run) `shouldBe` (Nothing, Nothing)

-- A nearest P the rules did not need, pointing at the other answer (owner
-- decision 41). On the blintz sheet, the stretch of edge south west of its
-- midpoint, laid onto the vertical midline's lower half, has two answers,
-- both creases the sheet has: x + y = 1/2 lays the stretch onto that half,
-- and x - y = 1/2 onto the line below the paper, so the first is taken.
-- Midpoint of edge east lies on the second. A run resolves the fold line
-- before it chooses the paper that moves, so the refusal reaches the run,
-- and an author can expect it.
pointingElsewhere :: Spec
pointingElsewhere = describe "a nearest P pointing away from the answer taken" $ do
  sheet <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  let runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings (M.singleton "examples/blintz-base.fold" sheet) . elaborate
      stretchOntoHalf = LineOnto (Segment (CornerOf SouthWest) (MidpointOfEdge South)) (Segment (MidpointOfEdge South) Centre) (Just (MidpointOfEdge East))
      foldOnto wrap =
        sequenceOf (header "Onto the midline" (sheetFile "examples/blintz-base.fold") (Just Centre)) $
          step_ "Lay the stretch on the midline." (move (wrap (Fold MountainFold ToFlat stretchOntoHalf FlapOfFirstArgument Nothing)))

  it "is refused as NearestDisagrees at step 1" $
    case runOn (foldOnto id) of
      Left err@(ResolveRefused (InStep 1 Nothing) _ _ (NearestDisagrees pointAt _ _ _)) -> do
        pointAt `shouldBe` V2 1 0.5
        refusalKindOf err `shouldBe` Just (RefusalKind "NearestDisagrees")
      other -> expectationFailure ("expected nearest refused at step 1, got " <> either (show . explain) (show . length . runRecords) other)

  it "and runs, with the outcome kept, when the sequence expects it" $ do
    run <- right (runOn (foldOnto (ExpectRefused (RefusalKind "NearestDisagrees"))))
    runRecords run `shouldBe` []
    runExpected run `shouldBe` [ExpectedRefusal 1 1 (RefusalKind "NearestDisagrees")]

-- A step's moves are all drawn on one figure, the state the step starts
-- from (decisions D22, PRDs/02-language-semantics.md, §6.5), so a move after
-- the first is refused if the paper it turns is not where that figure shows
-- it, as MoveLeavesFigure, and so is any move after a turn-over or a rotate
-- (owner decision 78), as MoveAfterPresentation. The sources are written out
-- as text, the helmet's lines as helmet.foldseq has them.
holdingToTheFigure :: Spec
holdingToTheFigure = describe "a step's moves, held to the step's figure" $ do
  helmetSheet <- runIO (loadFoldFile "examples/helmet-base.fold" >>= right)
  blintzSheet <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  craneSource <- runIO (T.pack <$> readFile "examples/traditional-crane.foldseq")
  let sheets = M.fromList [("examples/helmet-base.fold", helmetSheet), ("examples/blintz-base.fold", blintzSheet)]
      runText lines' = parseSequence "figure.foldseq" (T.unlines lines') >>= checkSequence >>= runSequence defaultRunSettings sheets . elaborate
      helmet steps = runText (["foldseq 1", "title \"The helmet base\"", "sheet \"examples/helmet-base.fold\"", "anchor (3/4, 1/4)"] ++ steps)
      blintz' steps = runText (["foldseq 1", "title \"A blintz\"", "sheet \"examples/blintz-base.fold\"", "anchor centre"] ++ steps)
      square steps = runText (["foldseq 1", "title \"A square\"", "sheet square"] ++ steps)
      diagonal = "fold in front [corner south-west, corner north-east] moving corner north-west"
      firstCorner = "fold in front corner south-west to corner south-east"

  -- Written as one step, the helmet's second fold turns the north-west half,
  -- which its first fold laid across the diagonal: the figure shows that
  -- paper where it lay on the sheet. The point named is the mean of the
  -- corners of the north-west triangle (0, 1/2), (0, 0), (1/2, 1/2) the
  -- second fold turns. Red if a move after the first were not held to the
  -- figure, or the paper were compared where the second fold leaves it.
  it "refuses helmet.foldseq's first two moves written as one step, naming a point of the north-west half" $
    case helmet ["step { " <> diagonal <> "; " <> firstCorner <> " }"] of
      Left err@(StepRefused 1 _ _ (MoveLeavesFigure (V2 x y))) -> do
        norm (V2 x y ^-^ V2 (1 / 6) (1 / 3)) `shouldSatisfy` (< 1e-12)
        refusalKindOf err `shouldBe` Just (RefusalKind "MoveLeavesFigure")
        explain err `shouldSatisfy` T.isInfixOf "start a new step"
      other -> expectationFailure ("expected MoveLeavesFigure at step 1, got " <> either (T.unpack . explain) (const "a run") other)

  -- And so expect refused can name it: the step keeps its first fold's
  -- record and the refusal it expected.
  it "meets expect refused MoveLeavesFigure around the second fold" $ do
    run <- right (helmet ["step { " <> diagonal <> "; expect refused MoveLeavesFigure { " <> firstCorner <> " } }"])
    length (runRecords run) `shouldBe` 1
    runExpected run `shouldBe` [ExpectedRefusal 1 2 (RefusalKind "MoveLeavesFigure")]

  -- The blintz's four corners turn four triangles no other corner moves, and
  -- the crane's two diagonal pre-creases each put their paper back. Red if
  -- the check compared paper by face id, which creasing and re-anchoring
  -- renumber, or by where a record's after leaves it.
  it "runs the blintz's four corners in one step, and the crane's two diagonal pre-creases in one step" $ do
    corners <- right (blintz' ["step c1 { " <> T.intercalate "; " ["fold behind corner " <> c <> " to centre" | c <- ["south-east", "north-east", "north-west", "south-west"]] <> " }", "step { unfold c1 }"])
    [(recordStep r, recordKind r) | r <- runRecords corners] `shouldBe` replicate 4 (1, Turn) ++ replicate 4 (2, Turn)
    crane <- right (square ["step { pre-crease in front [corner south-west, corner north-east] moving corner south-east; pre-crease in front [corner south-east, corner north-west] moving corner south-west }"])
    map recordKind (runRecords crane) `shouldBe` [Precrease, Precrease]

  -- An unfold of two steps is one move that makes two records, and its
  -- second, turning the diagonal back, moves paper its first, turning the
  -- corner back, has just moved. As the step's second move, after an anchor
  -- that moves no paper, it is compared where the move began, which is the
  -- figure. The anchor, (1/6, 5/6), is on the half the diagonal laid over, so
  -- holding it re-anchors and the model is placed afresh inside the step,
  -- while it stays where it stood on the page. Red if each record were
  -- compared in its own before, or the paper were compared as folded rather
  -- than as displayed.
  it "runs an unfold of two steps as a step's second move, though its second record turns paper its first moved" $ do
    run <- right (helmet ["step s1 { " <> diagonal <> " }", "step s2 { " <> firstCorner <> " }", "step { anchor (1/6, 5/6); unfold s1 s2 }"])
    [(recordStep r, recordKind r) | r <- runRecords run] `shouldBe` [(1, Turn), (2, Turn), (3, Anchoring), (3, Turn), (3, Turn)]

  -- The same re-anchoring before a fold: holding (1/6, 5/6) places the
  -- model afresh, and the corner fold's paper is where the figure shows it
  -- once both are displayed. Red if the paper were compared as folded.
  it "runs a fold after an anchor that places the model afresh in the same step" $ do
    run <- right (helmet ["step s1 { " <> diagonal <> " }", "step { anchor (1/6, 5/6); " <> firstCorner <> " }"])
    [(recordStep r, recordKind r) | r <- runRecords run] `shouldBe` [(1, Turn), (2, Anchoring), (2, Turn)]

  -- Owner decision 78: a step may end with one turn-over or rotate, and go on
  -- after none. Red if the rule were dropped, or were read off the paper,
  -- which a turn-over does not move.
  it "lets a step end with a turn-over, and refuses any move after a turn-over or a rotate" $ do
    ended <- right (square ["step { fold in front edge north to edge south; turn over left-right }"])
    map recordKind (runRecords ended) `shouldBe` [Turn, Presentation (TurnedOver LeftRight)]
    forM_
      [ ("turn over left-right", "fold in front edge north to edge south"),
        ("rotate 2/8 turn clockwise", "turn over left-right"),
        ("turn over top-bottom", "anchor (1/4, 1/4)"),
        ("turn over left-right", "expect refused SeedMissing { fold in front [midpoint of edge south, midpoint of edge north] }")
      ]
      $ \(turn, after') -> case square ["step { " <> turn <> "; " <> after' <> " }"] of
        Left err@(StepRefused 1 _ _ (MoveAfterPresentation written)) -> do
          written `shouldBe` turn
          refusalKindOf err `shouldBe` Nothing
        other -> expectationFailure (T.unpack (turn <> "; " <> after') <> ": expected MoveAfterPresentation, got " <> either (T.unpack . explain) (const "a run") other)

  -- The crane's source makes its first three steps, two pairs of
  -- pre-creases and a turn-over, and is refused at the fourth, a macro move,
  -- as it was before either refusal existed. Red if either refused a pair.
  it "still runs the traditional crane to its fourth step" $
    case parseSequence "examples/traditional-crane.foldseq" craneSource >>= checkSequence >>= runSequence defaultRunSettings M.empty . elaborate of
      Left (StepRefused 4 (Just (Name "square-base")) _ (MoveNotRunYet "a macro move")) -> pure ()
      other -> expectationFailure ("expected the crane refused at step 4 as a macro move, got " <> either (T.unpack . explain) (const "a run") other)

-- A pre-crease (#496, owner decision 14): the paper folded along a line,
-- checked over the whole path, and laid flat again, in one move and one
-- record of kind Precrease. The crease it leaves has no direction, U, since a
-- later move may fold it either way; a crease the paper had keeps its letter,
-- since a pre-crease changes nothing but its new crease (PRD 02 §6.4).
precreasing :: Spec
precreasing = describe "a pre-crease" $ do
  blintzSheet <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  let runOn sheets sequence' = checkSequence sequence' >>= runSequence defaultRunSettings sheets . elaborate
      onSquare = runOn M.empty . sequenceOf (header "A square" sheetSquare Nothing)
      onBlintz = runOn (M.singleton "examples/blintz-base.fold" blintzSheet) . sequenceOf (header "A blintz" (sheetFile "examples/blintz-base.fold") (Just Centre))
      diagonals =
        step "diagonals" "Crease both diagonals." $ do
          move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
          move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest)))

  -- The crane's first step, on a plain square: two records, each a
  -- pre-crease ending where it began, each leaving its crease U at 0. Turns
  -- red if the paper were left folded, the crease lettered by the sense, or
  -- the record's after kept the fold's end, which the record keeps instead
  -- as its folded pose ('recordFoldedPose').
  it "creases the crane's diagonals on a plain square, in two records that end where they began" $ do
    run <- right (onSquare (void diagonals))
    let records = runRecords run
    map recordKind records `shouldBe` [Precrease, Precrease]
    forM_ records $ \record -> do
      began <- right (frameVertices (surfaceFrame (recordBefore record)))
      ended <- right (frameVertices (surfaceFrame (recordAfter record)))
      ended `shouldBe` began
      snd (recordAngles record) `shouldSatisfy` all (== 0)
      [letter | (_, _, letter) <- recordNewCreases record] `shouldBe` [Unassigned]
    renderRunReport run `shouldContain` ["  laid flat again: the paper ends where it began"]
    -- The two are creased together before either turns (02 §6.5), so the
    -- square is four triangles meeting at the centre, where the default
    -- anchor is, on both creases. The first move takes it off, to the
    -- lower of the two triangles it leaves still, the west one, at
    -- (1/6, 1/2). The second turns that triangle and re-anchors, to the
    -- lower of the two it leaves still, the east one, at (5/6, 1/2). (02
    -- §2.3 works this through; made one at a time the anchor went to
    -- (1/3, 2/3) and then (1/2, 5/6).) The one refold the creasing cost is
    -- counted on the first record, so the second has one fewer. Turns red
    -- if the creasing's refold went uncounted, or were counted on both.
    map recordCost records `shouldBe` [StepCost 1 10, StepCost 1 9]
    [norm (m ^-^ p) < 1e-12 | (record, p) <- zip records [V2 (1 / 6) 0.5, V2 (5 / 6) 0.5], let { (_, MaterialPoint m) = recordAnchor record }] `shouldBe` [True, True]

  -- A step's pre-creases are creased together, in one call, before either
  -- turns paper (02 §6.5, decisions D22). The paper they leave is the paper
  -- the same two leave as two steps, which are creased one at a time since
  -- nothing is creased together across steps: the same creases and faces
  -- on the sheet at the end, and each record turning about the same line
  -- and drawing the same crease. One thing differs and is meant to: the
  -- first record's paper before its move already shows the second
  -- diagonal, lying flat. That is what turns red if the step were still
  -- creased move by move; the rest turns red if creasing together drew
  -- another crease, gave one move the other's, or lettered or left one
  -- folded.
  it "creases a step's two diagonals together, and leaves the paper two steps leave" $ do
    asOne <- right (onSquare (void diagonals))
    apart <- right . onSquare $ do
      step_ "Crease one diagonal." (move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast))))
      step_ "Crease the other." (move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest))))
    let secondDiagonal surface = [() | (ends, _, _) <- creasesOn surface, all (\(x, y) -> abs (x + y - 1) < 1e-9) ends]
    case (runRecords asOne, runRecords apart) of
      ([first', second'], [alone, after']) -> do
        length (secondDiagonal (recordBefore first')) `shouldBe` 2
        secondDiagonal (recordBefore alone) `shouldBe` []
        creasesOn (recordAfter second') `shouldBe` creasesOn (recordAfter after')
        length (creasesOn (recordAfter second')) `shouldBe` 4
        facesOn (recordAfter second') `shouldBe` facesOn (recordAfter after')
        forM_ [(first', alone), (second', after')] $ \(ours, theirs) -> do
          stretches (map fst (recordHinge ours)) `shouldBe` stretches (map fst (recordHinge theirs))
          [(stretches [segment], letter) | (segment, _, letter) <- recordNewCreases ours] `shouldBe` [(stretches [segment], letter) | (segment, _, letter) <- recordNewCreases theirs]
          length (recordNewCreases ours) `shouldBe` 1
        -- The first diagonal was drawn whole and then cut by the second,
        -- so the first record's one crease is two edges, where alone it is
        -- one. Red if a record kept the edges as they were when drawn.
        [length edges | (_, edges, _) <- recordNewCreases first'] `shouldBe` [2]
        [length edges | (_, edges, _) <- recordNewCreases alone] `shouldBe` [1]
      (ours, theirs) -> expectationFailure ("expected two records each, got " <> show (length ours, length theirs))

  -- A fold after a pre-crease is creased with it, and the fold ends what is
  -- creased together, since the move after it would crease folded paper.
  -- Here a diagonal is pre-creased and the south half folded up: the first
  -- record's paper already shows the midline, and the end is the end of
  -- the same two moves as two steps, the midline a valley folded flat on
  -- both. Red if a fold were left out of the creasing, its crease left
  -- unlettered, or the paper left differently.
  it "creases a fold with the pre-crease before it, and leaves the paper two steps leave" $ do
    let diagonal = move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
        half = move (Fold ValleyFold ToFlat (LineOnto (EdgeOf South) (EdgeOf North) Nothing) FlapOfFirstArgument Nothing)
    asOne <- right (onSquare (step_ "Crease a diagonal, then fold in half." (diagonal >> half)))
    apart <- right (onSquare (step_ "Crease a diagonal." diagonal >> step_ "Fold in half." half))
    let midline surface = [letter | (ends, letter, _) <- creasesOn surface, all (\(_, y) -> abs (y - 0.5) < 1e-9) ends]
    case (runRecords asOne, runRecords apart) of
      ([first', second'], [alone, after']) -> do
        midline (recordBefore first') `shouldBe` [Valley, Valley]
        midline (recordBefore alone) `shouldBe` []
        creasesOn (recordAfter second') `shouldBe` creasesOn (recordAfter after')
        sort [angle | (ends, _, angle) <- creasesOn (recordAfter second'), all (\(_, y) -> abs (y - 0.5) < 1e-9) ends] `shouldBe` [180, 180]
        facesOn (recordAfter second') `shouldBe` facesOn (recordAfter after')
        map recordKind [first', second'] `shouldBe` [Precrease, Turn]
        [(stretches [segment], letter) | (segment, _, letter) <- recordNewCreases second'] `shouldBe` [(stretches [segment], letter) | (segment, _, letter) <- recordNewCreases after']
      (ours, theirs) -> expectationFailure ("expected two records each, got " <> show (length ours, length theirs))

  -- Creased together, both diagonals run through the centre, where the
  -- default anchor is, before either move turns. The anchor is in no one
  -- face there, and the first move has to take it off whichever half it
  -- turns: the paper a run holds still must be a face. Red if a move
  -- finding its creases drawn left the anchor on them.
  it "takes the anchor off creases drawn together, whichever half the first move turns" $
    forM_ [SouthEast, NorthWest] $ \turned -> do
      run <- right . onSquare . step_ "Crease both diagonals." $ do
        move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf turned)))
        move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
      forM_ (runRecords run) $ \record -> do
        let (_, MaterialPoint (V2 x y)) = recordAnchor record
        (turned, min (abs (x - y)) (abs (x + y - 1))) `shouldSatisfy` ((> 0.1) . snd)

  -- Two corners pre-creased to the centre: neither crease passes through
  -- the anchor, so it stays at the centre, and the face holding it is put
  -- first, the face folding holds still, as after one crease. The corner
  -- triangles have three corners and the middle has six, or five where
  -- the two corners are neighbours and their creases meet on the edge
  -- between. Tried for four pairs, since tracing may happen to put the
  -- middle first. Red if creasing together left the faces as traced.
  it "puts the anchor's face first after creasing together" $
    forM_ [(SouthWest, NorthEast), (NorthEast, SouthWest), (SouthEast, NorthWest), (NorthWest, NorthEast)] $ \(one, other) -> do
      run <- right . onSquare . step_ "Crease two corners to the centre." $ do
        move (FoldAndUnfold ValleyFold (Onto (CornerOf one) Centre) FlapOfFirstArgument Nothing)
        move (FoldAndUnfold ValleyFold (Onto (CornerOf other) Centre) FlapOfFirstArgument Nothing)
      case runRecords run of
        [first', second'] -> forM_ [first', second'] $ \record -> do
          (one, other, map length (take 1 (facesVertices (surfaceFrame (recordBefore record))))) `shouldBe` (one, other, [if (one, other) == (NorthWest, NorthEast) then 5 else 6])
          length (facesVertices (surfaceFrame (recordBefore record))) `shouldBe` 3
          let (_, MaterialPoint m) = recordAnchor record
          norm (m ^-^ V2 0.5 0.5) `shouldSatisfy` (< 1e-12)
        records -> expectationFailure ("expected two records, got " <> show (length records))

  -- Creasing together is only a saving, so where it cannot be done the
  -- moves are made one at a time. Here the first pre-crease names the paper
  -- it moves by the point (1/4, 1/2), which lies on the second's crease:
  -- with both drawn that point is in no one face, and creased together the
  -- step would be refused. Made one at a time the point is inside the west
  -- half when it is asked, and the step runs. Each record then counts its
  -- own creasing, ten refolds, where creased together the second counts
  -- nine. Red if a failure of the creasing together were shown, or the
  -- moves after it were not made as they are alone.
  it "makes the moves one at a time when they cannot be creased together" $ do
    let upright = move (FoldAndUnfold ValleyFold (Segment (MidpointOfEdge South) (MidpointOfEdge North)) FlapOfFirstArgument (Just (at (1 / 4) (1 / 2))))
        level = move (FoldAndUnfold ValleyFold (LineOnto (EdgeOf South) (EdgeOf North) Nothing) FlapOfFirstArgument Nothing)
    asOne <- right (onSquare (step_ "Both midlines." (upright >> level)))
    apart <- right (onSquare (step_ "One." upright >> step_ "Other." level))
    map recordCost (runRecords asOne) `shouldBe` [StepCost 1 10, StepCost 1 10]
    case (runRecords asOne, runRecords apart) of
      ([first', second'], [_, after']) -> do
        [() | (ends, _, _) <- creasesOn (recordBefore first'), all (\(_, y) -> abs (y - 0.5) < 1e-9) ends] `shouldBe` []
        creasesOn (recordAfter second') `shouldBe` creasesOn (recordAfter after')
      (ours, theirs) -> expectationFailure ("expected two records each, got " <> show (length ours, length theirs))

  -- A typed point close to a vertex, and not on it, is refused as a near
  -- miss, and that has to hold for a vertex an earlier move of the step
  -- made: the two diagonals make one at the centre, and the third line is
  -- typed from 5/10000 of the sheet beside it. The line is named again when
  -- its move's turn comes, on the paper as it then is, and the refusal is
  -- the one the three give as three steps. Red if a line were named only on
  -- the paper the step started from.
  it "still refuses a typed point near a vertex an earlier move of the step made" $ do
    let one = move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
        other = move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
        beside = move (FoldAndUnfold ValleyFold (Segment (at (5005 / 10000) (1 / 2)) (CornerOf SouthEast)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
        kindOf = either refusalKindOf (const Nothing)
        asOne = kindOf (onSquare (step_ "All three." (one >> other >> beside)))
        apart = kindOf (onSquare (step_ "One." one >> step_ "Other." other >> step_ "Beside." beside))
    asOne `shouldSatisfy` isJust
    asOne `shouldBe` apart

  -- The first move of those creased together may have nothing to draw: on
  -- the blintz, corner south-east's crease is one the sheet has. The two
  -- diagonals after it are still drawn before it turns, through the centre,
  -- where the anchor is, so it is that first move that has to take the
  -- anchor off them, and that counts the creasing's refold. Red if only a
  -- move with a crease of its own were given the creased paper's anchor to
  -- settle.
  it "takes the anchor off creases drawn together when the first move draws none" $ do
    run <- right . onBlintz . step_ "A corner, then both diagonals." $ do
      move (FoldAndUnfold ValleyFold (Onto (CornerOf SouthEast) Centre) FlapOfFirstArgument Nothing)
      move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
      move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
    map (length . recordNewCreases) (runRecords run) `shouldBe` [0, 1, 1]
    forM_ (runRecords run) $ \record -> do
      let (_, MaterialPoint (V2 x y)) = recordAnchor record
      min (abs (x - y)) (abs (x + y - 1)) `shouldSatisfy` (> 0.1)
    map (costRefolds . recordCost) (take 1 (runRecords run)) `shouldBe` [10]

  -- On the blintz, corner south-east's crease is one the sheet has, a
  -- mountain. Pre-creasing along it draws nothing new and leaves it a
  -- mountain at 0. Turns red if a pre-crease made an existing crease U.
  it "draws no crease along one the paper has, and leaves that crease's letter" $ do
    run <- right (onBlintz (step_ "Pre-crease the corner." (move (FoldAndUnfold ValleyFold (Onto (CornerOf SouthEast) Centre) FlapOfFirstArgument Nothing))))
    record <- case runRecords run of
      [r] -> pure r
      other -> fail ("expected one record, got " <> show (length other))
    recordKind record `shouldBe` Precrease
    recordNewCreases record `shouldBe` []
    let edges' = concatMap snd (recordHinge record)
        letters = edgesAssignment (surfaceFrame (recordAfter record))
    [l | EdgeId e <- edges', l <- take 1 (drop e letters)] `shouldBe` [Mountain]
    snd (recordAngles record) `shouldSatisfy` all (== 0)

  -- A pre-crease is checked as its fold is, so what refuses the fold
  -- refuses it, as the same kind. Moving the centre along the diagonal
  -- through it names paper on the new crease, in no one face. Turns red if a
  -- pre-crease skipped the fold's checks, or were refused another way.
  it "is refused by the same kind as its fold" $ do
    let onTheLine moveOf = onBlintz (step_ "Fold along the diagonal." (move (moveOf (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just Centre))))
        kindOf = either refusalKindOf (const Nothing)
    kindOf (onTheLine (FoldAndUnfold ValleyFold)) `shouldBe` Just (RefusalKind "NotInOneFace")
    kindOf (onTheLine (FoldAndUnfold ValleyFold)) `shouldBe` kindOf (onTheLine (Fold ValleyFold ToFlat))

  -- Its crease is one to fold along later, and its unfold has nothing to
  -- turn while the crease lies flat. Turns red if hinge of could not find
  -- a pre-crease's crease, or an unfold of one made a record.
  it "leaves a crease to fold along later, and an unfold with nothing to do" $ do
    run <- right . onSquare $ do
      p1 <- step "p1" "Crease the horizontal midline." (move (FoldAndUnfold ValleyFold (LineOnto (EdgeOf South) (EdgeOf North) Nothing) FlapOfFirstArgument Nothing))
      step_ "Unfold it, which does nothing." (unfold [p1])
      step_ "Fold the bottom half up along it." (move (Fold ValleyFold ToFlat (hingeOf p1) FlapOfFirstArgument (Just (CornerOf SouthEast))))
    map recordKind (runRecords run) `shouldBe` [Precrease, Turn]
    case runRecords run of
      [made, folded] -> do
        sort (concatMap snd (recordHinge folded)) `shouldBe` sort (concatMap snd (recordHinge made))
        [a | EdgeId e <- concatMap snd (recordHinge folded), a <- take 1 (drop e (snd (recordAngles folded)))] `shouldSatisfy` (\angles -> not (null angles) && all (== 180) angles)
      other -> expectationFailure ("expected two records, got " <> show (length other))

-- @mark A = P@ (PRD 02 §4.5) at M3, named by a point the resolver works out on
-- the sheet: it pins that one point of paper, and moves none.
marking :: Spec
marking = describe "mark A = P" $ do
  quarterSheet <- runIO (loadFoldFile "examples/quarter-fold-steps.fold" >>= right)
  blintzSheet <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  let sheets = M.fromList [("examples/quarter-fold-steps.fold", quarterSheet), ("examples/blintz-base.fold", blintzSheet)]
      runText lines' = parseSequence "mark.foldseq" (T.unlines lines') >>= checkSequence >>= runSequence defaultRunSettings sheets . elaborate
      quarter more = quarter' (["step half { fold mountain edge west to edge east }", "step quarter { fold valley edge north to edge south }"] ++ more)
      quarter' more = runText (["foldseq 1", "title \"A square folded into quarters\"", "sheet \"examples/quarter-fold-steps.fold\"", "anchor (3/4, 1/4)"] ++ more)
      blintz' more = runText (["foldseq 1", "title \"A blintz\"", "sheet \"examples/blintz-base.fold\"", "anchor centre"] ++ more)
      square more = runText (["foldseq 1", "title \"A square\"", "sheet square", "anchor (1/4, 1/4)"] ++ more)
      kinds = map (\r -> (recordStep r, recordKind r)) . runRecords
      framesOf run = map stateFrame <$> writtenStates run
      refusal = \case
        Left (StepRefused _ _ _ failure) -> Just failure
        _ -> Nothing
      resolving = \case
        Left (ResolveRefused _ _ _ problem) -> Just problem
        _ -> Nothing

  -- After step quarter the sheet's four corners all lie at (1, 0), folded
  -- onto one another, and corner south-east, vertex 1, is the one of them
  -- that never moved. A point named on the sheet names one point of paper,
  -- so the mark pins that corner and nothing collects the other three; and
  -- corner north-west, folded twice to lie there, is pinned as itself, (0,
  -- 1), not as the spot it lies on. Red if the mark pinned the position, or
  -- every point of paper lying there.
  it "pins corner south-east's paper after step quarter, though all four corners lie at (1, 0)" $ do
    run <- right (quarter ["step { mark A = corner south-east; mark B = corner north-west }"])
    case reverse (runRecords run) of
      b : r : _ -> do
        recordKind r `shouldBe` Marking (Name "A") (MaterialPoint (V2 1 0))
        recordKind b `shouldBe` Marking (Name "B") (MaterialPoint (V2 0 1))
        let corners = [V2 0 0, V2 1 0, V2 1 1, V2 0 1]
            atCorners = [applyRigid (displayBefore r) (position s) | s <- surfaceSamples (recordBefore r), any (\c -> norm (sampleMaterial s ^-^ c) < 1e-12) corners]
        length atCorners `shouldBe` 4
        atCorners `shouldSatisfy` all (\(V3 x y z) -> abs (x - 1) < 1e-12 && abs y < 1e-12 && abs z < 1e-12)
      _ -> expectationFailure "expected records"

  -- The mark's record holds the paper as the step before left it, held and
  -- shown as it was, with no hinge and no moving paper, and evidence that no
  -- paper moved. A step holding only the mark writes a state, the state
  -- before it again, whose assurance is the mark's NoMotion, as a step
  -- holding only anchor P does; the report says what the mark pinned. Red if
  -- the mark made no record, moved the anchor, the placement or the
  -- presentation, or wrote no state.
  it "moves no paper, keeps its record's paper as it was, and writes a state" $ do
    run <- right (quarter ["step { mark A = corner south-east }"])
    case reverse (runRecords run) of
      r : previous : _ -> do
        (recordStep r, recordEvidence r, recordHinge r, recordMoving r) `shouldBe` (3, NoMotion, [], [])
        (recordBefore r, recordAfter r) `shouldBe` (recordAfter previous, recordAfter previous)
        recordAnchor r `shouldBe` (snd (recordAnchor previous), snd (recordAnchor previous))
        recordPlacement r `shouldBe` (snd (recordPlacement previous), snd (recordPlacement previous))
        recordPresentation r `shouldBe` (snd (recordPresentation previous), snd (recordPresentation previous))
        recordCost r `shouldBe` StepCost 0 0
      _ -> expectationFailure "expected records"
    frames <- right (framesOf run)
    case reverse frames of
      marked : quartered' : _ -> do
        (length frames, verticesCoords marked, facesVertices marked) `shouldBe` (4, verticesCoords quartered', facesVertices quartered')
        KM.lookup "senbazuru:assurance" (frameExtras marked) `shouldBe` Just (toJSON [object ["move" .= (1 :: Int), "evidence" .= ("NoMotion" :: T.Text)]])
      _ -> expectationFailure "expected written states"
    renderRunReport run `shouldContain` ["step 3, move 1: mark A = corner south-east", "  nothing turned: no paper moved", "  mark A: the paper at (1, 0)", "  work: 0 sweep intervals, 0 refolds"]

  -- A mark after a fold in one step moves no paper, so the step's figure
  -- still shows everything; an unfold of the step turns back its fold and
  -- passes over the mark, and hinge of the step is its fold's, since the
  -- mark turned no paper about a hinge. Red if a mark counted as a hinge.
  it "runs after a fold in one step, and leaves the step one hinge to unfold or fold along" $ do
    run <- right (blintz' ["step one { fold valley corner south-west to centre; mark m = corner south-west }", "step { unfold one }"])
    kinds run `shouldBe` [(1, Turn), (1, Marking (Name "m") (MaterialPoint (V2 0 0))), (2, Turn)]
    along <- right (square ["step half { fold valley [midpoint of edge west, midpoint of edge east] moving corner north-east; mark m = centre }", "step { unfold half }", "step { fold mountain hinge of half moving corner north-east }"])
    map snd (kinds along) `shouldBe` [Turn, Marking (Name "m") (MaterialPoint (V2 0.5 0.5)), Turn, Turn]

  -- A point that is not paper names nothing to pin, and paper is named only
  -- lying flat, as an anchor is. Red if the mark were made wherever the
  -- point fell, or on paper standing in the air.
  it "refuses a point off the paper, and paper standing in the air" $ do
    resolving (square ["step { mark A = (5/4, 1/2) }"]) `shouldBe` Just (OffThePaper (V2 1.25 0.5))
    case resolving (quarter' ["step { fold mountain 90° edge west to edge east }", "step { mark A = corner south-east }"]) of
      Just (ConstructionInTheAir _) -> pure ()
      other -> expectationFailure ("expected ConstructionInTheAir, got " <> show other)

  -- A typed point is read as a position reads it, so it names the same
  -- paper in a mark as in a fold: within the sheet's tolerance of a vertex
  -- it is that vertex, exactly, and a little further off it is a near miss,
  -- the vertex almost certainly meant. Red if a mark took a typed point as
  -- written.
  it "reads a typed point near a vertex as a position does" $ do
    snapped <- right (quarter ["step { mark A = (1, 1/10000000000000) }"])
    map recordKind (drop 2 (runRecords snapped)) `shouldBe` [Marking (Name "A") (MaterialPoint (V2 1 0))]
    case resolving (quarter ["step { mark A = (1, 1/2000) }"]) of
      Just (NearMiss _ vertex at' apart) -> (vertex, at', abs (apart - 5e-4) < 1e-12) `shouldBe` (1, V2 1 0, True)
      other -> expectationFailure ("expected a near miss, got " <> show other)

  -- The record keeps the point where it lay in the file's own units, and the
  -- report gives it in sheet lengths, the author's: on the 400-unit square of
  -- bird-base.cp, centred on the origin, corner south-east is (200, -200) in
  -- the file and (1, 0) on the sheet. Red if either were written in the
  -- other's units.
  it "keeps the point in the file's units and reports it in sheet lengths" $ do
    birdSheet <- loadFile "examples/bird-base.cp" >>= right
    run <- right (parseSequence "bird.foldseq" (T.unlines ["foldseq 1", "title \"A bird base\"", "sheet \"examples/bird-base.cp\"", "step { mark A = corner south-east }"]) >>= checkSequence >>= runSequence defaultRunSettings (M.singleton "examples/bird-base.cp" birdSheet) . elaborate)
    map recordKind (runRecords run) `shouldBe` [Marking (Name "A") (MaterialPoint (V2 200 (-200)))]
    renderRunReport run `shouldContain` ["  mark A: the paper at (1, 0)"]

  -- What waits for milestone M4: a point measured where the paper is now,
  -- meet, which can find several layers; in face containing S, which picks
  -- one of them and has nothing to pick beside a point named on the sheet;
  -- and a mark used as a point.
  it "refuses what waits for M4 as not run yet" $ do
    resolving (quarter ["step { mark A = meet edge east edge south }"]) `shouldBe` Just (NotRunYet "\"meet L1 L2\", which is measured where the paper is now,")
    refusal (quarter ["step { mark A = corner south-east in face containing (3/4, 1/4) }"]) `shouldBe` Just (MoveNotRunYet "\"in face containing\", which picks one of the layers at a point measured where the paper is now,")
    resolving (quarter ["step { mark A = corner south-east; mark B = A }"]) `shouldBe` Just (NotRunYet "the mark A")

-- A turn-over (#95, decisions D5): the whole model shown from its other side,
-- about an axis through its own middle. No paper moves; the state's
-- presentation changes, and with it the reader's side and the states a run
-- writes.

turningOver :: Spec
turningOver = describe "a turn-over" $ do
  let runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings M.empty . elaborate
      onSquare side = runOn . sequenceOf ((header "A square" sheetSquare Nothing) {hSide = side})
      corners frame = [V3 x y z | x : y : rest <- take 4 (verticesCoords frame), let z = case rest of c : _ -> c; [] -> 0]
      near (V3 a b c) (V3 x y z) = maximum (map abs [a - x, b - y, c - z]) < 1e-12

  -- The square turned over left-right: one record, presented, its two
  -- surfaces one, written with corner (0, 0) at (1, 0) and its face showing
  -- its back, so classed a folded form; and the page finds no fold between
  -- the two written states, only a turn of the whole model. The corners land
  -- exactly, since a half turn's cosine and sine are -1 and 0 (decisions
  -- C95), and are compared through show. Turns red if the written state were
  -- not presented, the turn were about the origin or took its sine from
  -- sin pi, 1.2e-16, or a turn-over drew an arrow.
  it "shows the model from its other side in one record, and moves no paper" $ do
    run <- right (onSquare ColouredUp (step_ "Turn the paper over." (turnOver LeftRight)))
    record <- case runRecords run of
      [r] -> pure r
      other -> fail ("expected one record, got " <> show (length other))
    (recordKind record, recordEvidence record) `shouldBe` (Presentation (TurnedOver LeftRight), Presented)
    recordAfter record `shouldBe` recordBefore record
    states <- right (writtenStates run)
    (laid, turned) <- case map stateFrame states of
      [a, b] -> pure (a, b)
      other -> fail ("expected two states, got " <> show (length other))
    show (corners turned) `shouldBe` show [V3 1 0 0, V3 0 0 0, V3 0 1 0, V3 1 1 0]
    frameClasses turned `shouldBe` ["foldedForm"]
    motionsBetween laid turned `shouldBe` Right []
    fmap isJust (wholeModelMotion laid turned) `shouldBe` Right True
    renderRunReport run `shouldContain` ["  presented: the whole model shown from its other side; no paper moved"]
    [l | l <- renderRunReport run, "  moving:" `T.isPrefixOf` l] `shouldBe` []

  -- Top-bottom turns about the horizontal line through the middle: corner
  -- (0, 0) goes to (0, 1), exactly, compared through show. Turns red if
  -- top-bottom turned about the vertical line, as left-right does, or landed
  -- a hair off, as a sine from sin pi would.
  it "turns over top-bottom about the line across the middle" $ do
    run <- right (onSquare ColouredUp (step_ "Turn the paper over top to bottom." (turnOver TopBottom)))
    states <- right (writtenStates run)
    case map stateFrame states of
      [_, turned] -> do
        show (corners turned) `shouldBe` show [V3 0 1 0, V3 1 1 0, V3 1 0 0, V3 0 0 0]
        frameClasses turned `shouldBe` ["foldedForm"]
      other -> expectationFailure ("expected two states, got " <> show (length other))
    -- A turn-over moves no paper: it sweeps nothing and folds nothing.
    map recordCost (runRecords run) `shouldBe` [StepCost 0 0]

  -- After a turn-over the reader sees the white side, so in front is -z on
  -- the paper: a valley the reader folds is a mountain from the coloured
  -- side, -180. Turns red if the reader's side ignored the presentation.
  it "reads a later in front from the side turned up" $ do
    run <- right . onSquare ColouredUp $ do
      step_ "Turn the paper over." (turnOver LeftRight)
      step_ "Fold the bottom half up in front." (fold inFront (LineOnto (edge South) (edge North) Nothing))
    case [r | r <- runRecords run, recordStep r == 2] of
      [folded] -> do
        [letter | (_, _, letter) <- recordNewCreases folded] `shouldBe` [Mountain]
        [a | (_, edges') <- recordHinge folded, EdgeId e <- edges', a <- take 1 (drop e (snd (recordAngles folded)))] `shouldSatisfy` (\angles -> not (null angles) && all (== -180) angles)
      other -> expectationFailure ("expected one record at step 2, got " <> show (length other))

  -- The same run as the page reads it: the fold's sense is valley, as the
  -- reader folded it, though its crease is lettered M and its turn is -180
  -- on the paper as folded. Turns red if recordSense gave the raw sense,
  -- the written one negated for the side turned up, which is what creasing
  -- is handed and what lettered the crease.
  it "gives a later in front its written sense, valley, though its crease is a mountain" $ do
    run <- right . onSquare ColouredUp $ do
      step_ "Turn the paper over." (turnOver LeftRight)
      step_ "Fold the bottom half up in front." (fold inFront (LineOnto (edge South) (edge North) Nothing))
    map recordSense (runRecords run) `shouldBe` [Nothing, Just ValleyFold]
    [letter | r <- runRecords run, (_, _, letter) <- recordNewCreases r] `shouldBe` [Mountain]

  -- The crane's first three steps, its diagonals, a turn-over and its
  -- midlines, on a plain square: two pre-creases, the turn, two more.
  it "runs the crane's opening on a plain square" $ do
    run <- right . onSquare ColouredUp $ do
      step_ "Crease both diagonals." $ do
        move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthWest) (CornerOf NorthEast)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
        move (FoldAndUnfold ValleyFold (Segment (CornerOf SouthEast) (CornerOf NorthWest)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
      step_ "Turn the paper over." (turnOver LeftRight)
      step_ "Crease both midlines." $ do
        move (FoldAndUnfold ValleyFold (LineOnto (EdgeOf South) (EdgeOf North) Nothing) FlapOfFirstArgument Nothing)
        move (FoldAndUnfold ValleyFold (LineOnto (EdgeOf West) (EdgeOf East) Nothing) FlapOfFirstArgument Nothing)
    map recordKind (runRecords run) `shouldBe` [Precrease, Precrease, Presentation (TurnedOver LeftRight), Precrease, Precrease]

  -- White side up starts with a turn-over left-right (G3): state 0 is
  -- written turned over, showing its back. Turns red if the start were not
  -- presented.
  it "starts turned over when the sequence starts white side up" $ do
    run <- right (onSquare WhiteUp (step_ "Turn the paper over." (turnOver LeftRight)))
    states <- right (writtenStates run)
    case map stateFrame states of
      start : back : _ -> do
        zipWith near (corners start) [V3 1 0 0, V3 0 0 0, V3 0 1 0, V3 1 1 0] `shouldBe` replicate 4 True
        frameClasses start `shouldBe` ["foldedForm"]
        -- Turned over again, the coloured side is up and the sheet lies as
        -- drawn.
        zipWith near (corners back) [V3 0 0 0, V3 1 0 0, V3 1 1 0, V3 0 1 0] `shouldBe` replicate 4 True
        frameClasses back `shouldBe` ["creasePattern"]
      other -> expectationFailure ("expected two states, got " <> show (length other))

  -- Two turn-overs about the same axis put the model back as it began, each
  -- composed onto the presentation before it. Turns red if a turn-over
  -- replaced the presentation rather than composing with it.
  it "turned over twice, shows the model as it began" $ do
    run <- right . onSquare ColouredUp $ do
      step_ "Turn the paper over." (turnOver LeftRight)
      step_ "Turn it back." (turnOver LeftRight)
    states <- right (writtenStates run)
    case map stateFrame states of
      [start, _, back] -> zipWith near (corners back) (corners start) `shouldBe` replicate 4 True
      other -> expectationFailure ("expected three states, got " <> show (length other))
    fmap (snd . recordPresentation) (take 1 (drop 1 (runRecords run))) `shouldSatisfy` all (\p -> matApply (rigidLinear p) (V3 0 0 1) `near` V3 0 0 1)

-- A rotate (#95): the whole model turned on the page about its own middle,
-- the same side up, by whole quarter turns. On the square, a quarter turn
-- anticlockwise about (1/2, 1/2) takes (x, y) to (1 - y, x).
rotating :: Spec
rotating = describe "a rotate" $ do
  let runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings M.empty . elaborate
      onSquare = runOn . sequenceOf (header "A square" sheetSquare Nothing)
      positions frame = [V3 x y z | x : y : rest <- verticesCoords frame, let z = case rest of c : _ -> c; [] -> 0]
      corners = take 4 . positions
      near (V3 a b c) (V3 x y z) = maximum (map abs [a - x, b - y, c - z]) < 1e-12
      anticlockwise = [V3 1 0 0, V3 1 1 0, V3 0 1 0, V3 0 0 0]
      clockwise = [V3 0 1 0, V3 0 0 0, V3 1 0 0, V3 1 1 0]
      halfTurned = [V3 1 1 0, V3 0 1 0, V3 0 0 0, V3 1 0 0]
      half = sqrt 0.5
      -- The square after one step, as written.
      turnedBy moves = do
        run <- right (onSquare (step_ "Turn the paper." moves))
        states <- right (writtenStates run)
        case map stateFrame states of
          [_, turned] -> pure turned
          other -> fail ("expected two states, got " <> show (length other))

  -- One record, presented, its two surfaces one, written turned and still
  -- showing its front, so classed a crease pattern; and the page finds no
  -- fold between the two written states. Turns red if the turn went the
  -- other way, were about the origin, turned the paper over, or drew an
  -- arrow.
  it "turns the model a quarter turn about its middle, the same side up, and moves no paper" $ do
    run <- right (onSquare (step_ "Turn the paper a quarter turn." (rotate 2 Anticlockwise)))
    record <- case runRecords run of
      [r] -> pure r
      other -> fail ("expected one record, got " <> show (length other))
    (recordKind record, recordEvidence record) `shouldBe` (Presentation (Rotated 2 Anticlockwise), Presented)
    recordAfter record `shouldBe` recordBefore record
    states <- right (writtenStates run)
    (laid, turned) <- case map stateFrame states of
      [a, b] -> pure (a, b)
      other -> fail ("expected two states, got " <> show (length other))
    zipWith near (corners turned) anticlockwise `shouldBe` replicate 4 True
    frameClasses turned `shouldBe` ["creasePattern"]
    motionsBetween laid turned `shouldBe` Right []
    fmap isJust (wholeModelMotion laid turned) `shouldBe` Right True
    renderRunReport run `shouldContain` ["  presented: the whole model turned on the page, the same side up; no paper moved"]
    [l | l <- renderRunReport run, "  moving:" `T.isPrefixOf` l] `shouldBe` []

  -- Clockwise is the other way, and k eighths one way are 8 - k the other:
  -- the same motion, though each record keeps the turn as written. Turns red
  -- if a direction were ignored or a negative count of quarters lost.
  it "turns clockwise the other way, and six eighths one way as two the other" $ do
    two <- turnedBy (rotate 2 Clockwise)
    zipWith near (corners two) clockwise `shouldBe` replicate 4 True
    six <- turnedBy (rotate 6 Anticlockwise)
    zipWith near (corners six) clockwise `shouldBe` replicate 4 True
    sixBack <- turnedBy (rotate 6 Clockwise)
    zipWith near (corners sixBack) anticlockwise `shouldBe` replicate 4 True
    run <- right (onSquare (step_ "Turn the paper." (rotate 6 Anticlockwise)))
    map recordKind (runRecords run) `shouldBe` [Presentation (Rotated 6 Anticlockwise)]

  -- A half turn has no direction: both are the same motion, and only the
  -- record says which the author wrote, which a page draws (PRD 06).
  it "makes a half turn either way alike, and keeps the way written" $ do
    either' <- mapM (turnedBy . rotate 4) [Clockwise, Anticlockwise]
    [zipWith near (corners f) halfTurned | f <- either'] `shouldBe` replicate 2 (replicate 4 True)
    runs <- mapM (right . onSquare . step_ "Turn the paper." . rotate 4) [Clockwise, Anticlockwise]
    map (map recordKind . runRecords) runs `shouldBe` [[Presentation (Rotated 4 Clockwise)], [Presentation (Rotated 4 Anticlockwise)]]

  -- Folded in half, the model is the top half, centred on (1/2, 3/4), one
  -- wide and a half tall; turned a quarter, it is a half wide and one tall
  -- about the same centre. Turns red if the turn were about the sheet's
  -- middle, where the model was not, or about the origin.
  it "turns about the middle of the model as it is, not of the sheet" $ do
    run <- right . onSquare $ do
      step_ "Fold the bottom half up." (fold valley (LineOnto (edge South) (edge North) Nothing))
      step_ "Turn the model a quarter turn." (rotate 2 Anticlockwise)
    states <- right (writtenStates run)
    let box frame = let ps = positions frame in [minimum (map v3x ps), maximum (map v3x ps), minimum (map v3y ps), maximum (map v3y ps)]
        close a b = abs (a - b) < 1e-12
    case map stateFrame states of
      [_, folded, turned] -> do
        zipWith close (box folded) [0, 1, 1 / 2, 1] `shouldBe` replicate 4 True
        zipWith close (box turned) [1 / 4, 3 / 4, 1 / 4, 5 / 4] `shouldBe` replicate 4 True
      other -> expectationFailure ("expected three states, got " <> show (length other))

  -- A rotate keeps the reader's side, so in front is still +z: a valley the
  -- reader folds is a valley from the coloured side, +180. Turns red if a
  -- rotate turned the paper over, as a turn-over does.
  it "leaves a later in front reading from the same side" $ do
    run <- right . onSquare $ do
      step_ "Turn the paper a quarter turn." (rotate 2 Anticlockwise)
      step_ "Fold the bottom half up in front." (fold inFront (LineOnto (edge South) (edge North) Nothing))
    case [r | r <- runRecords run, recordStep r == 2] of
      [folded] -> do
        [letter | (_, _, letter) <- recordNewCreases folded] `shouldBe` [Valley]
        [a | (_, edges') <- recordHinge folded, EdgeId e <- edges', a <- take 1 (drop e (snd (recordAngles folded)))] `shouldSatisfy` (\angles -> not (null angles) && all (== 180) angles)
      other -> expectationFailure ("expected one record at step 2, got " <> show (length other))

  -- After a turn-over the model is shown from behind, and a rotate turns it
  -- as shown: anticlockwise as the reader now sees it. The record's turn,
  -- its presentation after with the one before undone, is the quarter turn
  -- about +z the author wrote, which is how a page reads it (PRD 06). Turns
  -- red if the rotate were made on the paper before its presentation, which
  -- turns it clockwise as the reader sees it.
  it "turns the model as it is shown, after a turn-over" $ do
    run <- right . onSquare $ do
      step_ "Turn the paper over." (turnOver LeftRight)
      step_ "Turn it a quarter turn." (rotate 2 Anticlockwise)
    states <- right (writtenStates run)
    case map stateFrame states of
      [_, _, turned] -> do
        zipWith near (corners turned) [V3 1 1 0, V3 1 0 0, V3 0 0 0, V3 0 1 0] `shouldBe` replicate 4 True
        frameClasses turned `shouldBe` ["foldedForm"]
      other -> expectationFailure ("expected three states, got " <> show (length other))
    case [recordPresentation r | r <- runRecords run, recordStep r == 2] of
      [(shownBefore, shownAfter)] -> matApply (rigidLinear (shownAfter `Rigid.after` Rigid.inverse shownBefore)) (V3 1 0 0) `shouldSatisfy` near (V3 0 1 0)
      other -> expectationFailure ("expected one record at step 2, got " <> show (length other))

  -- A book's diamond view, the crane opening's first step: one eighth
  -- anticlockwise about the middle carries corner south-west, (0, 0), down
  -- to (1/2, 1/2 - √½), and each other corner round to the next point of
  -- the diamond. Still flat and showing its front, so a crease pattern, and
  -- no fold between the states. Turns red if an odd eighth were refused, or
  -- turned the other way or about the origin.
  it "turns the square to a diamond by one eighth about its middle, the same side up" $ do
    run <- right (onSquare (step_ "Turn the paper to a diamond." (rotate 1 Anticlockwise)))
    record <- case runRecords run of
      [r] -> pure r
      other -> fail ("expected one record, got " <> show (length other))
    (recordKind record, recordEvidence record) `shouldBe` (Presentation (Rotated 1 Anticlockwise), Presented)
    states <- right (writtenStates run)
    (laid, turned) <- case map stateFrame states of
      [a, b] -> pure (a, b)
      other -> fail ("expected two states, got " <> show (length other))
    zipWith near (corners turned) [V3 0.5 (0.5 - half) 0, V3 (0.5 + half) 0.5 0, V3 0.5 (0.5 + half) 0, V3 (0.5 - half) 0.5 0] `shouldBe` replicate 4 True
    frameClasses turned `shouldBe` ["creasePattern"]
    motionsBetween laid turned `shouldBe` Right []
    -- The page finds the whole model turned, though by a rounded √½: what
    -- a presentation's arrow is drawn from.
    fmap isJust (wholeModelMotion laid turned) `shouldBe` Right True
    void (writeSequence noFileHeader run) `shouldBe` Right ()

  -- cos 45° and sin 45° are both √½, which no Double holds; the turn takes
  -- both from sqrt, which IEEE 754 rounds correctly everywhere, so its
  -- entries are exactly ±sqrt 0.5 on every platform (owner decision 10).
  -- Each odd eighth is its own entry in the table, so each is turned once:
  -- 3/8 clockwise is 5/8 anticlockwise, and 7/8 is 1/8 clockwise. Turns red
  -- if it were built from cos and sin, whose values at π/4 differ in the
  -- last bit, or with an entry's sign wrong.
  it "turns an odd eighth by exactly sqrt 0.5, the same bits on every platform" $ do
    let turnOf eighths turning = do
          run <- right (onSquare (step_ "Turn the paper." (rotate eighths turning)))
          case map recordPresentation (runRecords run) of
            [(_, shownAfter)] -> pure (rigidLinear shownAfter)
            other -> fail ("expected one record, got " <> show (length other))
    oneEighth <- turnOf 1 Anticlockwise
    oneEighth `shouldBe` Mat3 (V3 half (-half) 0) (V3 half half 0) (V3 0 0 1)
    three <- turnOf 3 Clockwise
    three `shouldBe` Mat3 (V3 (-half) half 0) (V3 (-half) (-half) 0) (V3 0 0 1)
    five <- turnOf 5 Anticlockwise
    five `shouldBe` three
    threeAnticlockwise <- turnOf 3 Anticlockwise
    threeAnticlockwise `shouldBe` Mat3 (V3 (-half) (-half) 0) (V3 half (-half) 0) (V3 0 0 1)
    sevenAnticlockwise <- turnOf 7 Anticlockwise
    sevenAnticlockwise `shouldBe` Mat3 (V3 half half 0) (V3 (-half) half 0) (V3 0 0 1)

  -- An eighth there and back: √½ rounds, so the corners come back within
  -- rounding of where they were, which need not be exactly, as decision 10
  -- accepted. Applied one after the other, the two turns bring corner
  -- (0, 0) back to (0, -5.6e-17). Turns red if the clockwise eighth were not
  -- the anticlockwise one undone.
  it "comes back within rounding from an eighth there and back" $ do
    run <- right . onSquare $ do
      step_ "Turn the paper to a diamond." (rotate 1 Anticlockwise)
      step_ "Turn it back." (rotate 1 Clockwise)
    states <- right (writtenStates run)
    case map stateFrame states of
      [laid, _, back] -> zipWith near (corners back) (corners laid) `shouldBe` replicate 4 True
      other -> expectationFailure ("expected three states, got " <> show (length other))

-- Re-anchoring (#497, owner decision 3): a move that turns the anchor's
-- paper holds still instead the paper beside its hinge that it does not
-- turn, the largest face there, ties to the lowest vertex mean and then the
-- leftmost (PRD 02 §2.3), and the model stays where it stood on the page.
-- The quarter fold is run three ways: anchored where PRD 09's test 1 anchors
-- it, in the quarter neither fold turns; with no anchor; and anchored in the
-- quarter the second fold turns. It is one folding, so each writes one model.
reanchoring :: Spec
reanchoring = describe "re-anchoring" $ do
  sheet <- runIO (loadFoldFile "examples/quarter-fold-steps.fold" >>= right)
  let runOn sequence' = checkSequence sequence' >>= runSequence defaultRunSettings (M.singleton "examples/quarter-fold-steps.fold" sheet) . elaborate
      anchoredAt p = quarterFold {seqHeader = (seqHeader quarterFold) {hAnchor = Located NoSpan <$> p}}
      framesOf run = map stateFrame <$> writtenStates run
      positions frame = [V3 x y (case rest of z : _ -> z; [] -> 0) | x : y : rest <- verticesCoords frame]
      near (V3 a b c) (V3 x y z) = maximum (map abs [a - x, b - y, c - z]) < 1e-12
      -- Layer orders by the faces they relate, each named by its corners, so
      -- that two numberings of one model compare equal.
      ordersOf frame = sortOn show [(sort (cornersOf f), sort (cornersOf g), orderStacking o) | o <- faceOrders frame, let FaceId f = orderFace o, let FaceId g = orderRelativeTo o]
        where
          cornersOf i = concat (take 1 (drop i (facesVertices frame)))
      sameModel a b = length (positions a) == length (positions b) && and (zipWith near (positions a) (positions b)) && ordersOf a == ordersOf b
      corner x y = MaterialPoint (V2 x y)
  anchoredFrames <- runIO (right (runOn quarterFold >>= framesOf))

  -- An anchor inside corner south-east's triangle of the blintz sheet moves
  -- with it; the one face beside that corner's crease is the middle square,
  -- whose vertex mean is (1/2, 1/2). Turns red if the run refused the fold.
  it "moves an anchor the fold carries onto the face beside the hinge" $ do
    blintzSheet <- loadFoldFile "examples/blintz-base.fold" >>= right
    let carried = sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just (at (19 / 20) (1 / 50)))) (step_ "s" (fold mountain (cornerOf SouthEast `onto` centre)))
    run <- right (checkSequence carried >>= runSequence defaultRunSettings (M.singleton "examples/blintz-base.fold" blintzSheet) . elaborate)
    map recordAnchor (runRecords run) `shouldBe` [(corner 0.95 0.02, corner 0.5 0.5)]

  -- With no anchor line the default is the south-west quarter's vertex mean,
  -- (1/4, 1/4), and the first fold turns that quarter. The run re-anchors
  -- onto the south-east quarter, which lies where it lay on the sheet, so
  -- nothing is placed differently (PRD 02 §2.3's worked example). Turns red
  -- if the run refused, re-anchored onto the north-east quarter, or wrote
  -- each state's faces numbered as the runner holds them.
  it "folds the quarter fold with no anchor, holding still the quarter the fold does not turn" $ do
    run <- right (runOn (anchoredAt Nothing))
    map recordAnchor (runRecords run) `shouldBe` [(corner 0.25 0.25, corner 0.75 0.25), (corner 0.75 0.25, corner 0.75 0.25)]
    map recordPlacement (runRecords run) `shouldBe` replicate 2 (identity, identity)
    map (snd . recordAngles) (runRecords run) `shouldBe` map edgesFoldAngle (otherFrames sheet)
    -- Re-anchoring folds the pattern once more, so the first move costs one
    -- refold more than the second. Turns red if that refold went uncounted.
    map recordCost (runRecords run) `shouldBe` [StepCost 1 9, StepCost 1 8]
    frames <- right (framesOf run)
    zipWith sameModel frames anchoredFrames `shouldBe` [True, True, True]
    case frames of
      start : rest -> map facesVertices rest `shouldBe` replicate (length rest) (facesVertices start)
      [] -> expectationFailure "expected written states"
    renderRunReport run `shouldContain` ["  anchor moved: (0.25, 0.25) to (0.75, 0.25), off the paper the move turns"]

  -- Anchored at (3/4, 3/4), in the quarter the second fold turns. The first
  -- fold has laid the south-west quarter face down on the south-east one;
  -- the second holds both still, they tie on area and height, and the
  -- leftmost is the south-west, face down. Its placement, a half turn about
  -- the line x = 1/2, is taken on, so the model stands where the anchored
  -- run's does, and in front is still towards the reader, which on the paper
  -- folded from that face is -z. Turns red if the placement were dropped,
  -- or the reader's side ignored it. The half turn leaves the second fold's
  -- line, y = 1/2, where it lay, so this test cannot tell whether that line
  -- is carried; the pleat's can.
  it "re-anchors onto paper lying face down, and the model stands where it stood" $ do
    run <- right (runOn (anchoredAt (Just (at (3 / 4) (3 / 4)))))
    map (snd . recordAngles) (runRecords run) `shouldBe` map edgesFoldAngle (otherFrames sheet)
    frames <- right (framesOf run)
    zipWith sameModel frames anchoredFrames `shouldBe` [True, True, True]
    case (runRecords run, frames) of
      ([halved, quartered'], [_, halfway, _]) -> do
        map recordAnchor [halved, quartered'] `shouldBe` [(corner 0.75 0.75, corner 0.75 0.75), (corner 0.75 0.75, corner 0.25 0.25)]
        recordPlacement halved `shouldBe` (identity, identity)
        let (placedBefore, placedAfter) = recordPlacement quartered'
        placedBefore `shouldBe` placedAfter
        matApply (rigidLinear placedAfter) (V3 0 0 1) `shouldSatisfy` near (V3 0 0 (-1))
        -- The second fold's paper before it, shown as its record says, is
        -- where the state before it stands.
        let shown = [applyRigid (displayBefore quartered') p | p <- positions (surfaceFrame (recordBefore quartered'))]
        (length shown, and (zipWith near shown (positions halfway))) `shouldBe` (length (positions halfway), True)
      _ -> expectationFailure ("expected two records and three states, got " <> show (length (runRecords run), length frames))

  -- Turned on the page first, by a quarter turn, which does not commute with
  -- the placement's half turn: the model is placed, then presented, in that
  -- order, in the written states and in a record's display. Turns red if
  -- either composed them the other way round.
  it "places the model, then presents it, when a turn on the page came first" $ do
    let turnedFirst p = sequenceOf (seqHeader (anchoredAt (Just p))) $ do
          step_ "Turn the paper a quarter turn." (rotate 2 Anticlockwise)
          step_ "Fold the left half behind, onto the right." (fold behind (LineOnto (edge West) (edge East) Nothing))
          step_ "Fold the top half down in front, onto the bottom." (fold inFront (LineOnto (edge North) (edge South) Nothing))
    held <- right (runOn (turnedFirst (at (3 / 4) (1 / 4))))
    moved <- right (runOn (turnedFirst (at (3 / 4) (3 / 4))))
    heldFrames <- right (framesOf held)
    movedFrames <- right (framesOf moved)
    zipWith sameModel movedFrames heldFrames `shouldBe` replicate 4 True
    case ([r | r <- runRecords moved, recordStep r == 3], movedFrames) of
      ([refolded], [_, _, halfway, _]) -> do
        let shown = [applyRigid (displayBefore refolded) p | p <- positions (surfaceFrame (recordBefore refolded))]
        (length shown, and (zipWith near shown (positions halfway))) `shouldBe` (length (positions halfway), True)
      _ -> expectationFailure "expected one record at step 3 and four states"

  -- Turned over after re-anchoring onto the quarter lying face down: the
  -- axis goes through the middle of the model as shown, where it stands,
  -- not as folded from the new anchor's face, which lies half a sheet away.
  -- Turns red if a turn-over found the middle on the paper as folded.
  it "turns the model over about its middle as it stands, after re-anchoring" $ do
    let turnedAfter p = sequenceOf (seqHeader (anchoredAt (Just p))) $ do
          step_ "Fold the left half behind, onto the right." (fold behind (LineOnto (edge West) (edge East) Nothing))
          step_ "Fold the top half down in front, onto the bottom." (fold inFront (LineOnto (edge North) (edge South) Nothing))
          step_ "Turn the paper over." (turnOver LeftRight)
    held <- right (runOn (turnedAfter (at (3 / 4) (1 / 4))) >>= framesOf)
    moved <- right (runOn (turnedAfter (at (3 / 4) (3 / 4))) >>= framesOf)
    zipWith sameModel moved held `shouldBe` replicate 4 True

  -- A pleat on the square: the left half folded over the right, then its
  -- outer quarter folded back, which lays that quarter two flips from the
  -- right half, about parallel creases, so moved half a sheet along. Folding
  -- the stack over at x = 7/8 turns the anchor's paper and re-anchors onto
  -- the strip beyond, whichever face held it. Anchored on the quarter, that
  -- strip's h is a move half a sheet back: of the h a fold re-anchors by in
  -- these tests, the only one that is neither the identity nor a half turn,
  -- and so the only one that is not its own inverse. The fold line is found
  -- at x = 3/8 as folded from the quarter, and carried by h's inverse to
  -- x = 7/8 as folded from the strip, where the record says it is at either
  -- anchor. Turns red if it were carried by h, to x = -1/8, or not at all,
  -- leaving it at 3/8: either is off the paper, and the run is refused. And
  -- red if the record kept the line where it was found.
  it "carries the fold line by the inverse of h when h is a move along, not a half turn" $ do
    let pleat holdingAt = sequenceOf (header "A pleat" sheetSquare (Just (at (5 / 8) (1 / 2)))) $ do
          step_ "Pre-crease the quarters and an eighth." $ do
            move (FoldAndUnfold ValleyFold (Segment (at (1 / 4) 0) (at (1 / 4) 1)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
            move (FoldAndUnfold ValleyFold (Segment (at (3 / 4) 0) (at (3 / 4) 1)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
            move (FoldAndUnfold ValleyFold (Segment (at (7 / 8) 0) (at (7 / 8) 1)) FlapOfFirstArgument (Just (CornerOf SouthEast)))
          step_ "Fold the left half over." (move (Fold ValleyFold ToFlat (Segment (at (1 / 2) 0) (at (1 / 2) 1)) FlapOfFirstArgument (Just (CornerOf SouthWest))))
          step_ "Fold the outer quarter back." (move (Fold ValleyFold ToFlat (Segment (at (1 / 4) 0) (at (1 / 4) 1)) FlapOfFirstArgument (Just (at (1 / 8) (1 / 2)))))
          mapM_ (step_ "Hold the quarter still from now on." . anchor) holdingAt
          step_ "Fold the stack over." (move (Fold ValleyFold ToFlat (Segment (at (7 / 8) 0) (at (7 / 8) 1)) FlapOfFirstArgument (Just (at (1 / 8) (1 / 2)))))
    held <- right (runOn (pleat Nothing))
    moved <- right (runOn (pleat (Just (at (1 / 8) (1 / 2)))))
    map (snd . recordAnchor) (drop 5 (runRecords held)) `shouldBe` [corner (15 / 16) (1 / 2)]
    map recordAnchor (drop 5 (runRecords moved)) `shouldBe` [(corner (5 / 8) (1 / 2), corner (1 / 8) (1 / 2)), (corner (1 / 8) (1 / 2), corner (15 / 16) (1 / 2))]
    let lastLine run = case reverse (runRecords run) of
          stackFold : _ -> [(p, d) | ResolvedLine _ p d <- recordResolved stackFold]
          [] -> []
        close (V2 a b) (V2 x y) = all ((< 1e-12) . abs) [a - x, b - y]
    case (lastLine held, lastLine moved) of
      ([(p, d)], [(p', d')]) -> map (uncurry close) [(p, V2 0.875 0.5), (d, V2 0 1), (p', p), (d', d)] `shouldBe` replicate 4 True
      other -> expectationFailure ("expected one resolved line in each last record, got " <> show other)
    heldFrames <- right (framesOf held)
    movedFrames <- right (framesOf moved)
    case (reverse heldFrames, reverse movedFrames) of
      (heldLast : _, movedLast : _) -> sameModel heldLast movedLast `shouldBe` True
      _ -> expectationFailure "expected written states"

  -- Issue #579's sheet: two by one in the file's units, its top-left corner
  -- creased off, so the rest is one face that is not convex. The fold's line
  -- is 3/10 of a sheet length from the west edge, x = 0.6 in the file, and
  -- leaves an L west of it. Anchored inside the L, the fold turns other
  -- paper, and the turn's mesh refuses the L. Anchored east of the line, the
  -- fold turns the anchor's paper and re-anchors onto the L, whose vertex
  -- mean is its own inside corner; the anchor goes to a point inside the L
  -- instead, and the same turn refuses the L the same way. Which point no
  -- run can show while every turn refuses such a face (#586). Turns red if
  -- re-anchoring refused the L itself, as it did, so that which refusal the
  -- fold got depended on the anchor.
  it "refuses a fold onto a face that is not convex the same way at either anchor" $ do
    let lSheet =
          emptyFrame
            { verticesCoords = [[0, 0], [2, 0], [2, 1], [0, 1], [0, 0.5], [0.3, 0.5], [0.3, 1]],
              edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 6), (6, 3), (3, 4), (4, 0), (4, 5), (5, 6)]],
              edgesAssignment = replicate 6 Border ++ [Valley, Valley]
            }
        sheets = M.singleton "l.fold" squareSheet {keyFrame = lSheet}
        folded heldAt =
          checkSequence (sequenceOf (header "An L-shaped face" (sheetFile "l.fold") (Just heldAt)) (step_ "Fold the right part behind." (move (Fold MountainFold ToFlat (Segment (at (3 / 10) 0) (at (3 / 10) (1 / 2))) FlapOfFirstArgument (Just (at (2 / 5) (3 / 10)))))))
            >>= runSequence defaultRunSettings sheets . elaborate
        refusedAs = \case
          Left (StepRefused 1 _ _ failure) -> Just failure
          _ -> Nothing
    map (refusedAs . folded) [at (1 / 20) (1 / 20), at (3 / 4) (1 / 4)]
      `shouldBe` replicate 2 (Just (FlapRefused (FlapSurface (SurfaceNonConvex (FaceId 0)))))

  -- A square with creases from (0, 0.1) to (0.9, 0.1) to (0.9, 1), folding
  -- edge east or edge west to a line. Folding the east edge creases x = 0.8
  -- first, and the face beside the east edge is then an L whose vertex mean,
  -- (0.9, 11/30), lies on the crease x = 0.9: as a seed it named no one face.
  -- The seed is now a point inside that face (owner decision 51), and the
  -- fold goes on to the turn, which refuses a panel that is not convex as it
  -- does folding the west edge. Turns red if the seed were the vertex mean.
  it "refuses folding either edge to a line the same way, where the face holding the seed is not convex" $ do
    let creased =
          emptyFrame
            { verticesCoords = [[0, 0], [1, 0], [1, 1], [0, 1], [0, 0.1], [0.9, 0.1], [0.9, 1]],
              edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 6), (6, 3), (3, 4), (4, 0), (4, 5), (5, 6)]],
              edgesAssignment = replicate 6 Border ++ [Valley, Valley]
            }
        sheets = M.singleton "creased.fold" squareSheet {keyFrame = creased}
        edgeTo side x =
          checkSequence (sequenceOf (header "Creased" (sheetFile "creased.fold") Nothing) (step_ "Fold the edge to the line." (move (Fold ValleyFold ToFlat (LineOnto (EdgeOf side) (Segment (at x 0) (at x 1)) Nothing) FlapOfFirstArgument Nothing))))
            >>= runSequence defaultRunSettings sheets . elaborate
        refusedAs = \case
          Left (StepRefused 1 _ _ failure) -> Just failure
          _ -> Nothing
    [refusedAs (edgeTo East (3 / 5)), refusedAs (edgeTo West (1 / 5))]
      `shouldBe` replicate 2 (Just (FlapRefused (FlapSurface (SurfaceNonConvex (FaceId 2)))))

  -- Re-anchoring twice, onto paper turned about axes 45° apart, on the
  -- square base. The diagonal fold lays the lower right half behind; the
  -- fold along the middle carries the anchor and re-anchors onto a triangle
  -- the diagonal fold turned, so the placement is a half turn about the
  -- diagonal; swinging the bottom layers back re-anchors again, onto a
  -- triangle turned about the vertical middle from the first. Two half turns
  -- about axes 45° apart compose to a quarter turn on the page, and to the
  -- opposite quarter turn in the other order, so the run refuses unless each
  -- re-anchoring takes on its h after the placement it had. Turns red then.
  it "re-anchors twice, taking each turn on after the placement before it" $ do
    squareBase <- loadFoldFile "examples/square-base.fold" >>= right
    let twice = sequenceOf (header "t" (sheetFile "examples/square-base.fold") (Just (at (1 / 3) (5 / 6)))) $ do
          _ <- step "a" "Fold the lower right half behind along the diagonal." (move (Fold MountainFold ToFlat (Segment (at 0 0) (at 1 1)) FlapOfFirstArgument (Just (at (2 / 3) (1 / 6)))))
          b <- step "b" "Fold the top down in front along the middle." (move (Fold ValleyFold ToFlat (Segment (at 0 (1 / 2)) (at (1 / 2) (1 / 2))) FlapOfFirstArgument (Just (at (1 / 3) (5 / 6)))))
          step_ "Swing the bottom layers back behind." (move (Fold MountainFold ToFlat (hingeOf b) FlapOfFirstArgument (Just (at (1 / 3) (1 / 6)))))
    run <- right (checkSequence twice >>= runSequence defaultRunSettings (M.singleton "examples/square-base.fold" squareBase) . elaborate)
    map (snd . recordAnchor) (runRecords run) `shouldBe` [corner (1 / 3) (5 / 6), corner (1 / 3) (1 / 6), corner (2 / 3) (1 / 6)]
    frames <- right (framesOf run)
    case (runRecords run, frames) of
      ([_, _, swung], [_, _, folded, _]) -> do
        let placed = snd (recordPlacement swung)
        (matApply (rigidLinear placed) (V3 0 0 1), abs (v3z (matApply (rigidLinear placed) (V3 1 0 0)))) `shouldSatisfy` (\(z, tilt) -> near z (V3 0 0 1) && tilt < 1e-12)
        abs (v3x (matApply (rigidLinear placed) (V3 1 0 0))) `shouldSatisfy` (< 1e-12)
        let shown = [applyRigid (displayBefore swung) p | p <- positions (surfaceFrame (recordBefore swung))]
        (length shown, and (zipWith near shown (positions folded))) `shouldBe` (length (positions folded), True)
      _ -> expectationFailure "expected three records and four states"

  -- `anchor P` re-anchors on demand onto the face P lies strictly inside,
  -- with the anchor at P, and moves no paper (PRD 02 §2.3). After the first
  -- fold the south-west quarter lies face down behind the south-east one;
  -- holding it still from then on and folding again writes the model the
  -- anchored quarter fold writes, the state after the anchor being the state
  -- before it. Turns red if the move moved the model on the page, made no
  -- record, or the record's placement were not the new one.
  describe "anchor P" $ do
    let holding p = sequenceOf (seqHeader quarterFold) $ do
          step_ "Fold the left half behind, onto the right." (fold behind (LineOnto (edge West) (edge East) Nothing))
          step_ "Hold that paper still from now on." (anchor p)
          step_ "Fold the top half down in front, onto the bottom." (fold inFront (LineOnto (edge North) (edge South) Nothing))
        refusalOf = \case
          Left (ResolveRefused _ _ _ problem) -> Just problem
          _ -> Nothing

    it "holds the paper it names still from then on, and moves no paper" $ do
      run <- right (runOn (holding (at (1 / 4) (1 / 4))))
      case [r | r <- runRecords run, recordStep r == 2] of
        [r] -> do
          (recordKind r, recordEvidence r) `shouldBe` (Anchoring, NoMotion)
          recordAnchor r `shouldBe` (corner 0.75 0.25, corner 0.25 0.25)
          -- No sweep, and one refold: re-anchoring's, from the fold the
          -- move before kept. Turns red if the runner's refolds were not
          -- added to this record.
          recordCost r `shouldBe` StepCost 0 1
          recordAfter r `shouldBe` recordBefore r
          let (placedBefore, placedAfter) = recordPlacement r
          placedBefore `shouldBe` placedAfter
          matApply (rigidLinear placedAfter) (V3 0 0 1) `shouldSatisfy` near (V3 0 0 (-1))
        other -> expectationFailure ("expected one record at step 2, got " <> show (length other))
      frames <- right (framesOf run)
      case anchoredFrames of
        [start, halved, quartered'] -> zipWith sameModel frames [start, halved, halved, quartered'] `shouldBe` replicate 4 True
        other -> expectationFailure ("expected three anchored states, got " <> show (length other))
      case frames of
        start : rest -> map facesVertices rest `shouldBe` replicate (length rest) (facesVertices start)
        [] -> expectationFailure "expected written states"
      map (KM.lookup "senbazuru:assurance" . frameExtras) (take 1 (drop 2 frames)) `shouldBe` [Just (toJSON [object ["move" .= (1 :: Int), "evidence" .= ("NoMotion" :: T.Text)]])]
      renderRunReport run `shouldContain` ["  nothing turned: no paper moved", "  anchor moved: (0.75, 0.25) to (0.25, 0.25), where the move names it"]
      length [l | l <- renderRunReport run, "  moving:" `T.isPrefixOf` l] `shouldBe` 2

    -- Paper in the face already held still: the anchor moves to it, and
    -- nothing else does. Turns red if re-anchoring onto the first face
    -- renumbered or moved anything.
    it "moves only the anchor when P is in the face already held still" $ do
      run <- right (runOn (holding (at (4 / 5) (1 / 5))))
      case [r | r <- runRecords run, recordStep r == 2] of
        [r] -> (recordAnchor r, recordPlacement r) `shouldBe` ((corner 0.75 0.25, corner 0.8 0.2), (identity, identity))
        other -> expectationFailure ("expected one record at step 2, got " <> show (length other))
      frames <- right (framesOf run)
      case anchoredFrames of
        [start, halved, quartered'] -> zipWith sameModel frames [start, halved, halved, quartered'] `shouldBe` replicate 4 True
        other -> expectationFailure ("expected three anchored states, got " <> show (length other))

    -- A region names paper strictly inside one face; the vertical midline
    -- is a crease, strictly inside none.
    it "refuses a point on a crease, which is in no one face" $ do
      let refused = runOn (holding (at (1 / 2) (1 / 4)))
      case refusalOf refused of
        Just (NotInOneFace _ 0) -> pure ()
        other -> expectationFailure ("expected NotInOneFace, got " <> show other)
      either refusalKindOf (const Nothing) refused `shouldBe` Just (RefusalKind "NotInOneFace")

    -- Paper is named only on paper lying flat, so a half folded up to 90°
    -- leaves nothing an anchor can be named on.
    it "refuses on paper standing in the air, where no paper is named" $ do
      let standing = sequenceOf (seqHeader quarterFold) $ do
            step_ "Fold the left half up." (move (Fold MountainFold (Degrees 90) (LineOnto (edge West) (edge East) Nothing) FlapOfFirstArgument Nothing))
            step_ "Hold the left half still." (anchor (at (1 / 4) (1 / 4)))
      case refusalOf (runOn standing) of
        Just (ConstructionInTheAir _) -> pure ()
        other -> expectationFailure ("expected ConstructionInTheAir, got " <> show other)

  -- Turned back, the second fold first and then the first, across that
  -- re-anchoring. The first fold's paper holds the anchor by then, so
  -- turning it back re-anchors again, onto the south-east quarter, and the
  -- sheet ends where it began. Turns red if an unfold carried the anchor's
  -- face, which moves the model on the page and fails the join check.
  it "turns back across a re-anchoring, and re-anchors again when a turn back carries the anchor" $ do
    let opened = sequenceOf (seqHeader (anchoredAt (Just (at (3 / 4) (3 / 4))))) $ do
          half <- step "half" "Fold the left half behind, onto the right." (fold behind (LineOnto (edge West) (edge East) Nothing))
          quarter <- step "quarter" "Fold the top half down in front, onto the bottom." (fold inFront (LineOnto (edge North) (edge South) Nothing))
          step_ "Unfold the top half." (unfold [quarter])
          step_ "Unfold the left half." (unfold [half])
    run <- right (runOn opened)
    map recordAnchor (runRecords run) `shouldBe` [(corner 0.75 0.75, corner 0.75 0.75), (corner 0.75 0.75, corner 0.25 0.25), (corner 0.25 0.25, corner 0.25 0.25), (corner 0.25 0.25, corner 0.75 0.25)]
    frames <- right (framesOf run)
    case frames of
      [start, _, _, _, end] -> (length (positions end), and (zipWith near (positions end) (positions start))) `shouldBe` (length (positions start), True)
      other -> expectationFailure ("expected five states, got " <> show (length other))

-- A re-anchoring that would hold still a face standing up is refused (PRD 02
-- §2.3): no side of the model would face the reader. On the accordion, four
-- panels in a row: fold the left half behind, which re-anchors onto the
-- third panel; fold the third and second panels over to the right in front,
-- which re-anchors onto the first, lying face down; stand them up again at
-- 90°. Turning the first fold back now carries the anchor, and the face it
-- would hold still, the third panel, stands at 90°. Turns red if the check
-- were dropped: the turn back is then refused for its path instead.
reanchoringOntoStandingPaper :: Spec
reanchoringOntoStandingPaper = describe "re-anchoring onto paper standing up" $ do
  sheet <- runIO (loadFoldFile "examples/accordion.fold" >>= right)
  it "is refused, saying where the face stands" $ do
    let standing = sequenceOf (header "t" (sheetFile "examples/accordion.fold") Nothing) $ do
          a <- step "a" "Fold the left half behind." (move (Fold MountainFold ToFlat (Segment (at (1 / 2) 0) (at (1 / 2) 1)) FlapOfFirstArgument (Just (at (1 / 8) (1 / 2)))))
          b <- step "b" "Fold the middle panel over to the right, in front." (move (Fold ValleyFold ToFlat (Segment (at (3 / 4) 0) (at (3 / 4) 1)) FlapOfFirstArgument (Just (at (5 / 8) (1 / 2)))))
          step_ "Stand it up again." (move (Fold ValleyFold (Degrees 90) (hingeOf b) FlapOfFirstArgument (Just (at (5 / 8) (1 / 2)))))
          step_ "Unfold the left half." (unfold [a])
    case checkSequence standing >>= runSequence defaultRunSettings (M.singleton "examples/accordion.fold" sheet) . elaborate of
      Left err@(StepRefused 4 _ _ (ReanchorNotFlat (V2 x y) tilt)) -> do
        (x, y) `shouldBe` (0.625, 0.5)
        abs (tilt - 90) `shouldSatisfy` (< 1e-9)
        refusalKindOf err `shouldBe` Just (RefusalKind "ReanchorNotFlat")
      other -> expectationFailure ("expected step 4 refused as ReanchorNotFlat, got " <> either show (const "a run") other)

-- A fold along a line where no crease runs (#495). On the flat sheet, every
-- crease at rest, the runner creases each face the line crosses and then
-- turns about the new crease, with any the line found already there. The
-- crease's letter is the fold's sense seen from the coloured side.
creasing :: Spec
creasing = describe "a fold along a line where no crease runs" $ do
  blintzSheet <- runIO (loadFoldFile "examples/blintz-base.fold" >>= right)
  let runOn sheets sequence' = checkSequence sequence' >>= runSequence defaultRunSettings sheets . elaborate
      -- A source's lines, then a fold along a line with no seed: refused,
      -- offering these seeds, each of which, copied from the message into
      -- the source as moving P, parses and folds.
      offersEach sheets earlier along expected =
        let source seed = T.unlines (earlier ++ ["step {", "  fold valley " <> along <> seed, "}"])
            runText text = parseSequence "seeds.foldseq" text >>= runOn sheets
         in case runText (source "") of
              Left (StepRefused _ _ _ (Selecting (SeedMissing seeds))) -> do
                seeds `shouldBe` expected
                forM_ seeds $ \seed -> void (right (runText (source (" moving " <> seed))))
              other -> expectationFailure ("expected " <> T.unpack along <> " refused with a seed for each flap, got " <> either (show . explain) (const "a run") other)
      onSquare anchorAt side = runOn M.empty . sequenceOf ((header "A square" sheetSquare anchorAt) {hSide = side})
      corner = CornerOf
      ends (MaterialSegment (MaterialPoint a) (MaterialPoint b), edges, letter) = ([a, b], edges, letter)
      unordered (pair, edges, letter) = (sort' pair, edges, letter)
      sort' = sortOn (\(V2 x y) -> (x, y))
      -- One fold behind along a line up the square's middle, from an anchor
      -- given, and what such a fold's record says about the paper.
      upTheMiddle anchoredAt line seed = onSquare (Just anchoredAt) ColouredUp (step_ "Fold the right half behind." (move (Fold MountainFold ToFlat line FlapOfFirstArgument seed)))
      facts r = (recordNewCreases r, recordHinge r, recordAngles r)
      -- The square folded along one diagonal, unfolded, then along the
      -- other, unfolded again; then whatever comes after.
      bothDiagonals after' = onSquare (Just (at (3 / 4) (1 / 8))) ColouredUp $ do
        c1 <- step "c1" "Fold the top-left corner onto the bottom-right." (fold valley (Onto (corner NorthWest) (corner SouthEast)))
        step_ "Unfold it." (unfold [c1])
        c2 <- step "c2" "Fold the top-right corner onto the bottom-left." (fold valley (Onto (corner NorthEast) (corner SouthWest)))
        step_ "Unfold it." (unfold [c2])
        after' c1
      -- The square folded along its diagonal and unfolded, then along its
      -- vertical midline, which cuts the south and north sides and so
      -- renumbers the diagonal: its crease, edge 4 when it was made, is
      -- edges 6 and 7 after. Then whatever comes after.
      diagonalThenMidline after' = onSquare (Just (at (3 / 4) (1 / 8))) ColouredUp $ do
        c1 <- step "c1" "Fold the top-left corner onto the bottom-right." (fold valley (Onto (corner NorthWest) (corner SouthEast)))
        step_ "Unfold it." (unfold [c1])
        c2 <- step "c2" "Fold the left half onto the right." (fold valley (LineOnto (edge West) (edge East) Nothing))
        step_ "Unfold it." (unfold [c2])
        after' c1

  -- The issue's own test: a plain square folded along a diagonal runs to one
  -- record, whose hinge is the new crease, a valley at 180 once turned, with
  -- the corner on the moving side landed on the opposite corner. Turns red if
  -- the line were refused as needing a crease, or the crease drawn already
  -- folded.
  it "creases a plain square along a diagonal and turns about it, in one record" $ do
    run <- right (onSquare (Just (at (3 / 4) (1 / 4))) ColouredUp (step_ "Fold the top-left corner onto the bottom-right." (fold valley (Onto (corner NorthWest) (corner SouthEast)))))
    record <- one (runRecords run)
    map ends (recordNewCreases record) `shouldBe` [([V2 0 0, V2 1 1], [EdgeId 4], Valley)]
    concatMap snd (recordHinge record) `shouldBe` [EdgeId 4]
    drop 4 (fst (recordAngles record)) `shouldBe` [0]
    drop 4 (snd (recordAngles record)) `shouldBe` [180]
    landed <- right (frameVertices (surfaceFrame (recordAfter record)))
    case drop 3 landed of
      V3 x y z : _ -> maximum (map abs [x - 1, y, z]) `shouldSatisfy` (< 1e-12)
      [] -> expectationFailure "the square has no corner north-west"
    renderRunReport run `shouldContain` ["  new crease: (0, 0) to (1, 1), valley (internal edge 4)"]
    void (writeSequence noFileHeader run) `shouldBe` Right ()

  -- On a sheet two units across, the report gives the new crease in sheet
  -- lengths, as it gives the line: (0, 0) to (1, 1), not to (2, 2). Turns
  -- red if the crease were printed in the file's own units.
  it "reports the new crease in sheet lengths, as it reports the line" $ do
    let double = squareSheet {keyFrame = (keyFrame squareSheet) {verticesCoords = [[0, 0], [2, 0], [2, 2], [0, 2]]}}
    run <- right (runOn (M.singleton "double.fold" double) (sequenceOf (header "A larger square" (sheetFile "double.fold") (Just (at (3 / 4) (1 / 4)))) (step_ "Fold the top-left corner onto the bottom-right." (fold valley (Onto (corner NorthWest) (corner SouthEast))))))
    renderRunReport run `shouldContain` ["  line corner north-west to corner south-east: through (0.5, 0.5), along (0.707107, 0.707107)"]
    renderRunReport run `shouldContain` ["  new crease: (0, 0) to (1, 1), valley (internal edge 4)"]

  -- Through the centre at right angles to edge south is the line up the
  -- middle, so the fold is the one along [midpoint of edge south, midpoint
  -- of edge north]: the same crease, hinge and angles, whether the anchor
  -- lies on the half held still or on the half that turns, where the move
  -- re-anchors and carries its line with the paper. Both lines run north,
  -- so their creases' ends come in one order. Neither line says which side
  -- moves, so the moving seed, corner south-east, must. Turns red if O4
  -- were refused, or its line drawn along L rather than across it.
  it "folds through a point at right angles to a line as along the same line through two points" $ do
    let o4 = PerpendicularThrough (edge South) centre
        throughTwo = Segment (MidpointOfEdge South) (MidpointOfEdge North)
    forM_ [at (1 / 4) (1 / 4), at (3 / 4) (1 / 4)] $ \anchoredAt -> do
      o4Run <- right (upTheMiddle anchoredAt o4 (Just (corner SouthEast)))
      twoRun <- right (upTheMiddle anchoredAt throughTwo (Just (corner SouthEast)))
      o4Record <- one (runRecords o4Run)
      twoRecord <- one (runRecords twoRun)
      map ends (recordNewCreases o4Record) `shouldBe` [([V2 0.5 0, V2 0.5 1], [EdgeId 6], Mountain)]
      facts o4Record `shouldBe` facts twoRecord
      renderRunReport o4Run `shouldContain` ["  line perpendicular to edge south through centre: through (0.5, 0.5), along (0, 1)"]
    case upTheMiddle (at (1 / 4) (1 / 4)) o4 Nothing of
      Left (StepRefused _ _ _ (Selecting (SeedMissing _))) -> pure ()
      other -> expectationFailure ("expected the line refused as saying no side moves, got " <> either (show . explain) (const "a run") other)

  -- An F crease lies flat and has no direction to fold, so a fold along one
  -- is refused whichever side moves (ExistingHingeFlat), and the refusal of
  -- a fold along it with no seed offers none, and says that none helps.
  -- Turns red if a seed were offered from which the fold does not run, or
  -- the words still asked for one.
  it "offers no seed where no seed makes the fold run" $ do
    let flatMiddle = emptyFrame {verticesCoords = [[0, 0], [1, 0], [1, 1], [0, 1], [0, 0.5], [1, 0.5]], edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 5), (5, 2), (2, 3), (3, 4), (4, 0), (4, 5)]], edgesAssignment = replicate 6 Border ++ [Flat]}
        alongMiddle seed = runOn (M.singleton "flat-middle.fold" squareSheet {keyFrame = flatMiddle}) (sequenceOf (header "A flat crease" (sheetFile "flat-middle.fold") (Just (at (1 / 4) (1 / 4)))) (step_ "Fold along the flat crease." (move (Fold ValleyFold ToFlat (Segment (at 0 (1 / 2)) (at 1 (1 / 2))) FlapOfFirstArgument seed))))
    case alongMiddle Nothing of
      Left err@(StepRefused _ _ _ (Selecting (SeedMissing seeds))) -> do
        seeds `shouldBe` []
        explain err `shouldSatisfy` T.isSuffixOf "this line does not say which side moves, and no moving P makes it fold"
      other -> expectationFailure ("expected the line refused with no seed to offer, got " <> either (show . explain) (const "a run") other)
    case alongMiddle (Just (at (1 / 2) (3 / 4))) of
      Left (StepRefused _ _ _ (Selecting (ExistingHingeFlat _))) -> pure ()
      other -> expectationFailure ("expected the flat crease refused, got " <> either (show . explain) (const "a run") other)

  -- A line an eighth up the square that does not say which side moves is
  -- refused with a seed for each flap, as the author would write it (#571,
  -- owner decision 53): corner south-west below the line, and the centre
  -- above it, which comes before the corners above it. Each, copied from the
  -- message into the source as moving P, parses and folds. Turns red if a
  -- seed were printed in a form the language cannot read, if one were
  -- missing, or if one were offered from which the fold does not run.
  it "offers a seed for each flap, each of which folds as the message prints it" $ do
    let source seed = T.unlines ["foldseq 1", "sheet square", "anchor (1/4, 3/4)", "step {", "  fold valley [(0, 1/8), (1, 1/8)]" <> seed, "}"]
        runText text = parseSequence "seeds.foldseq" text >>= checkSequence >>= runSequence defaultRunSettings M.empty . elaborate
    case runText (source "") of
      Left err@(StepRefused _ _ _ (Selecting (SeedMissing seeds))) -> do
        seeds `shouldBe` ["corner south-west", "centre"]
        explain err `shouldSatisfy` T.isInfixOf "such as corner south-west or centre, one for each flap the fold can move"
        forM_ seeds $ \seed -> right (runText (source (" moving " <> seed))) >>= void . one . runRecords
      other -> expectationFailure ("expected the line refused with a seed for each flap, got " <> either (show . explain) (const "a run") other)

  -- Where several names pick one flap, those in the flap's largest piece of
  -- paper come first, faces folding placed together being one piece (owner
  -- decision 55), and the flaps are listed lowest and then leftmost by the
  -- names offered. Flat paper is one piece, so a crease across it changes
  -- nothing: the square folded at y = 3/4 offers its lowest corner, not the
  -- centre, pre-creased a quarter up or not. A fold from (1/4, 0) to (1, 3/4)
  -- cuts off a triangle whose own point lies lower than the rest's, yet the
  -- rest is offered first, by corner south-west. A corner folded in is a
  -- piece of its own: with corner south-west folded to the centre, the lower
  -- half is offered by corner south-east, and the blintz with its corners
  -- folded behind by the centre, its midlines pre-creased or not. With one
  -- midline pre-creased the centre lies on a crease, in no one face, so no
  -- name in the largest piece picks the flap, and the rest are tried: the
  -- corner folded in. Turns red if the corners were tried lowest first
  -- whatever piece they lie in, if the centre were tried first, if the
  -- largest face stood for the largest piece, if the names outside it were
  -- not tried, or if the flaps were listed by their faces' points.
  it "offers a name in the flap's largest piece of paper first, and lists the flaps by the names offered" $ do
    let onSheets = M.singleton "examples/blintz-base.fold" blintzSheet
        square = ["foldseq 1", "sheet square", "anchor (1/4, 1/4)"]
        quarterUp = ["step {", "  pre-crease valley [(0, 1/4), (1, 1/4)] moving (1/2, 1/8)", "}"]
        -- Folding through layers is M4's, so the line is creased first.
        cornerIn = ["foldseq 1", "sheet square", "anchor (3/4, 3/4)", "step {", "  pre-crease valley [(0, 3/4), (1, 3/4)] moving (1/2, 7/8)", "}", "step {", "  fold valley corner south-west to centre", "}"]
        blintzWith anchorAt creases = ["foldseq 1", "sheet \"examples/blintz-base.fold\"", "anchor " <> anchorAt] ++ creases ++ concat [["step {", "  fold mountain corner " <> corner' <> " to centre", "}"] | corner' <- ["south-east", "north-east", "north-west", "south-west"]]
        midline crease = ["step {", "  pre-crease valley " <> crease, "}"]
        northEast = "[midpoint of edge north, midpoint of edge east]"
    offersEach onSheets square "[(0, 3/4), (1, 3/4)]" ["corner south-west", "corner north-west"]
    offersEach onSheets (square ++ quarterUp) "[(0, 3/4), (1, 3/4)]" ["corner south-west", "corner north-west"]
    offersEach onSheets square "[(1/4, 0), (1, 3/4)]" ["corner south-west", "corner south-east"]
    offersEach onSheets cornerIn "[(0, 3/4), (1, 3/4)]" ["corner south-east", "corner north-west"]
    offersEach onSheets (blintzWith "centre" []) northEast ["centre"]
    offersEach onSheets (blintzWith "(3/8, 5/8)" (midline "edge west to edge east" ++ midline "edge south to edge north")) northEast ["centre"]
    offersEach onSheets (blintzWith "(3/8, 5/8)" (midline "edge west to edge east")) northEast ["corner south-west"]

  -- An octagon has no corner of its box to name, and its centre lies on a
  -- fold up the middle, so each flap's seed is a number (owner decision 53).
  -- Pre-creased a quarter up, each half is a flap of two faces, and offers
  -- its larger face's point, whose coordinates are exact fractions. With its
  -- corners 0.29 in, no fraction with a denominator of 64 or less fits its x,
  -- which is given to six places, while its y is still 1/2. Each, copied from
  -- the message into the source as moving P, parses and folds. Turns red if
  -- a flap offered its smaller face's point, a fraction that does not fit, a
  -- coordinate to six places that has a fraction, or a seed that does not
  -- parse, or does not fold, as printed.
  it "offers a flap's seed with each coordinate an exact fraction where one fits, else to six places" $ do
    let octagon a = emptyFrame {verticesCoords = [[a, 0], [1 - a, 0], [1, a], [1, 1 - a], [1 - a, 1], [a, 1], [0, 1 - a], [0, a]], edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 8)) | i <- [0 .. 7]], edgesAssignment = replicate 8 Border}
        onOctagon a = M.singleton "octagon.fold" squareSheet {keyFrame = octagon a}
        opening = ["foldseq 1", "sheet \"octagon.fold\"", "anchor (1/4, 3/4)"]
        middle = "[(1/2, 0), (1/2, 1)]"
    offersEach (onOctagon 0.3) (opening ++ ["step {", "  pre-crease valley [(1/10, 1/4), (9/10, 1/4)] moving (1/2, 1/8)", "}"]) middle ["(9/40, 7/12)", "(31/40, 7/12)"]
    offersEach (onOctagon 0.29) opening middle ["(0.263333, 1/2)", "(0.736667, 1/2)"]

  -- A line 2e-7 below the top of a sheet a third as tall as it is wide cuts
  -- off a sliver whose point, to six places, lies below the line, in the
  -- paper beneath, and no fraction fits it. Written in, that number would
  -- fold the paper beneath, so it is not offered for the sliver, and the
  -- paper beneath is offered by name. Turns red if a number were offered
  -- without asking which flap it chooses.
  it "offers no number for a flap that, once rounded, it would not choose" $ do
    let low = emptyFrame {verticesCoords = [[0.1, 0], [0.9, 0], [1, 0.1], [1, 0.7 / 3], [0.9, 1 / 3], [0.1, 1 / 3], [0, 0.7 / 3], [0, 0.1]], edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 8)) | i <- [0 .. 7]], edgesAssignment = replicate 8 Border}
        nearTop = 4999997 / 15000000
    case runOn (M.singleton "low.fold" squareSheet {keyFrame = low}) (sequenceOf (header "A low octagon" (sheetFile "low.fold") (Just (at (1 / 2) (1 / 6)))) (step_ "Fold near the top." (move (Fold ValleyFold ToFlat (Segment (at (1 / 2) nearTop) (at (3 / 5) nearTop)) FlapOfFirstArgument Nothing)))) of
      Left (StepRefused _ _ _ (Selecting (SeedMissing seeds))) -> seeds `shouldBe` ["centre"]
      other -> expectationFailure ("expected the fold near the top refused with the paper beneath's seed, got " <> either (show . explain) (const "a run") other)

  -- The blintz with its south-east corner folded behind to the centre, then
  -- folded behind along the corner's crease with no seed. Both flaps lie on
  -- one side of the line as the paper lies now. A fold from the centre is
  -- refused by its layer order, and from the corner flap it unfolds the
  -- corner, so only the corner is offered, by name. Turns red if seeds were
  -- told apart by the side they lie on, or offered without the fold being
  -- run from them.
  it "offers only the seeds from which the fold runs, on folded paper" $ do
    let corner' seed =
          runOn
            (M.singleton "examples/blintz-base.fold" blintzSheet)
            ( sequenceOf (header "The blintz" (sheetFile "examples/blintz-base.fold") (Just centre)) $ do
                step_ "Fold the corner behind." (move (Fold MountainFold ToFlat (Onto (corner SouthEast) Centre) FlapOfFirstArgument Nothing))
                step_ "Fold behind along its crease." (move (Fold MountainFold ToFlat (Segment (MidpointOfEdge South) (MidpointOfEdge East)) FlapOfFirstArgument seed))
            )
    case corner' Nothing of
      Left (StepRefused 2 _ _ (Selecting (SeedMissing seeds))) -> do
        seeds `shouldBe` ["corner south-east"]
        right (corner' (Just (corner SouthEast))) >>= \run -> length (runRecords run) `shouldBe` 2
      other -> expectationFailure ("expected the line refused with the corner's seed, got " <> either (show . explain) (const "a run") other)

  -- The square folded along a diagonal leaves rounding in where its edges
  -- lie, a few times 1e-16; a line shown to the author is not. Turns red if
  -- a line along the folded paper's outline were shown with that residue.
  it "names a line that crosses no paper without the folding's rounding" $ do
    let diagonalThen = onSquare (Just (at (1 / 8) (7 / 8))) ColouredUp $ do
          step_ "Fold along the diagonal." (move (Fold ValleyFold ToFlat (Segment (corner SouthWest) (corner NorthEast)) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Fold along the south edge." (move (Fold ValleyFold ToFlat (edge South) FlapOfFirstArgument (Just (at (1 / 8) (7 / 8)))))
    case diagonalThen of
      Left err@(ResolveRefused _ _ _ (NoSolution (NoCreaseAlong (Just _)))) -> explain err `shouldSatisfy` T.isInfixOf "the fold line is the line through (0.000000, 0.500000) along (0.000000, 1.000000), which crosses no paper"
      other -> expectationFailure ("expected the folded edge refused as crossing no paper, got " <> either (show . explain) (const "a run") other)

  -- Two lines 1.5e-9 apart, just over the sheet's tolerance, lay onto each
  -- other only along the line between them, which lies within the
  -- tolerance of the south side and so crosses no paper (02 §4.3, rule 2).
  -- Turns red if that answer were refused as a line along no crease, which
  -- the construction never looked for.
  it "refuses a construction whose one answer crosses no paper as having none on the paper" $ do
    let hairApart = onSquare (Just (at (1 / 2) (1 / 2))) ColouredUp (step_ "Fold edge south onto a line a hair above it." (move (Fold ValleyFold ToFlat (LineOnto (edge South) (Segment (at (1 / 4) (3 / 2000000000)) (at (3 / 4) (3 / 2000000000))) Nothing) FlapOfFirstArgument Nothing)))
    case hairApart of
      Left (ResolveRefused _ _ _ (NoSolution (NoAnswerOnPaper [CandidateLine _ _ False]))) -> pure ()
      other -> expectationFailure ("expected no answer on the paper, got " <> either (show . explain) (const "a run") other)

  -- The line laid onto another here, the middle across onto the middle up,
  -- has two answers, the diagonals, so L needs a nearest P. The refusal is
  -- named as L's, says where the nearest goes, and keeps its kind, so that
  -- expect refused NeedsNearest still matches it (#570). Turns red if L's
  -- refusal were reported as the whole line's, or lost its kind.
  it "names the line inside it when that line is refused, keeping its refusal's kind" $ do
    let crossing = LineOnto (Segment (at 0 (1 / 2)) (at 1 (1 / 2))) (Segment (at (1 / 2) 0) (at (1 / 2) 1)) Nothing
    case upTheMiddle (at (1 / 4) (1 / 4)) (PerpendicularThrough crossing (at (1 / 4) (1 / 4))) (Just (corner SouthEast)) of
      Left err@(ResolveRefused _ _ written (InsideLine inner (NeedsNearest answers))) -> do
        (written, inner, length answers) `shouldBe` ("perpendicular to ([(0, 1/2), (1, 1/2)] to [(1/2, 0), (1/2, 1)]) through (1/4, 1/4)", "[(0, 1/2), (1, 1/2)] to [(1/2, 0), (1/2, 1)]", 2)
        refusalKindOf err `shouldBe` Just (RefusalKind "NeedsNearest")
        explain err `shouldSatisfy` T.isInfixOf "the line inside it, \"[(0, 1/2), (1, 1/2)] to [(1/2, 0), (1/2, 1)]\", is refused, and a nearest P for it goes right after it, where it is written, not after the whole line: the construction has 2 answers"
      other -> expectationFailure ("expected L refused as needing a nearest P, got " <> either (show . explain) (const "a run") other)

  -- The square folded in half across its middle and unfolded, then folded
  -- at right angles to that hinge through the centre, which is the line up
  -- the middle: a hinge inside another line is found as one standing alone
  -- is (#570). The step that folds in half also turns the paper over, which
  -- turns no paper about a hinge, so the step still has one hinge. Turns
  -- red if a hinge inside another line were refused, or laid in a direction
  -- other than its crease's, or if a turn-over counted as a second hinge.
  it "folds at right angles to a hinge as along the same line through two points" $ do
    let afterHalf lineFrom = onSquare (Just (at (1 / 4) (1 / 4))) ColouredUp $ do
          half <- step "half" "Fold the top half down, and turn the paper over." $ do
            move (Fold ValleyFold ToFlat (Segment (MidpointOfEdge West) (MidpointOfEdge East)) FlapOfFirstArgument (Just (corner NorthEast)))
            turnOver LeftRight
          step_ "Unfold it." (unfold [half])
          step_ "Fold the right half behind." (move (Fold MountainFold ToFlat (lineFrom half) FlapOfFirstArgument (Just (corner SouthEast))))
    o4Run <- right (afterHalf (\half -> PerpendicularThrough (hingeOf half) centre))
    twoRun <- right (afterHalf (const (Segment (MidpointOfEdge South) (MidpointOfEdge North))))
    length (runRecords o4Run) `shouldBe` 4
    map facts (runRecords o4Run) `shouldBe` map facts (runRecords twoRun)

  -- A step that only turns the paper over turned no paper about a hinge,
  -- and is refused as having made none, not as a line along no crease.
  -- Turns red if its turn-over were taken for a move with a hinge.
  it "refuses the hinge of a step that turned no paper" $ do
    let overThen = onSquare (Just (at (1 / 4) (1 / 4))) ColouredUp $ do
          flipped <- step "flipped" "Turn the paper over." (turnOver LeftRight)
          step_ "Fold the right half behind." (move (Fold MountainFold ToFlat (PerpendicularThrough (hingeOf flipped) centre) FlapOfFirstArgument (Just (corner SouthEast))))
    case overThen of
      Left (ResolveRefused _ _ _ (InsideLine "hinge of flipped" (HingeOfNotOneMove (Name "flipped") 0))) -> pure ()
      other -> expectationFailure ("expected the hinge refused as of no turn, got " <> either (show . explain) (const "a run") other)

  -- Pre-creases across x = 1/4 and y = 1/4 so the last fold runs along
  -- creases the paper has; the square folded in half across its middle and
  -- unfolded; then the north-east corner folded over, which carries the
  -- east end of that crease round to run north-south: its piece from
  -- (3/4, 1/2) to (1, 1/2) now runs from (3/4, 1/2) to (3/4, 1/4). The
  -- crease the half fold turned about no longer lies on one line. Taking its
  -- first piece, the fold at right angles to it ran up x = 1/4 or along
  -- y = 1/4, by which way the half fold's line had been written. So it is
  -- refused with a kind an expect refused can name, naming every piece where
  -- the paper lies, in sheet lengths, the same however the crease was
  -- written (owner decision 52), on a sheet two long as on the unit square.
  -- Turns red if a bent hinge gave a line, alone or inside another, if it
  -- had no kind, if a piece went unnamed or the order followed the writing,
  -- or if the pieces were not in sheet lengths.
  it "refuses a hinge a later fold has bent, however its crease was written" $ do
    let bentThen onSheet halfLine lineFrom = onSheet $ do
          step_ "Pre-crease x = 1/4." (move (FoldAndUnfold ValleyFold (Segment (at (1 / 4) 0) (at (1 / 4) 1)) FlapOfFirstArgument (Just (corner SouthWest))))
          step_ "Pre-crease y = 1/4." (move (FoldAndUnfold ValleyFold (Segment (at 0 (1 / 4)) (at 1 (1 / 4))) FlapOfFirstArgument (Just (corner SouthWest))))
          half <- step "half" "Fold the top half down." (move (Fold ValleyFold ToFlat halfLine FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Unfold it." (unfold [half])
          step_ "Fold the north-east corner down." (move (Fold ValleyFold ToFlat (Segment (at (1 / 4) 1) (at 1 (1 / 4))) FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Fold along the half crease, or across it." (move (Fold ValleyFold ToFlat (lineFrom half) FlapOfFirstArgument (Just (corner SouthWest))))
        unitSquare = onSquare (Just (at (1 / 2) (3 / 8))) ColouredUp
        twoLong = runOn (M.singleton "two.fold" squareSheet {keyFrame = emptyFrame {verticesCoords = [[0, 0], [2, 0], [2, 2], [0, 2]], edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 4)) | i <- [0 .. 3]], edgesAssignment = replicate 4 Border}}) . sequenceOf (header "A square two long" (sheetFile "two.fold") (Just (at (1 / 2) (3 / 8))))
        piecesOf = \case
          ResolveRefused _ _ _ (InsideLine "hinge of half" (HingeNotStraight (Name "half") pieces)) -> Just pieces
          ResolveRefused _ _ _ (HingeNotStraight (Name "half") pieces) -> Just pieces
          _ -> Nothing
        named = [(V2 0 0.5, V2 0.25 0.5), (V2 0.25 0.5, V2 0.75 0.5), (V2 0.75 0.25, V2 0.75 0.5)]
        samePieces pieces = length pieces == length named && and (zipWith (\(a, b) (c, d) -> norm (a ^-^ c) < 1e-12 && norm (b ^-^ d) < 1e-12) pieces named)
    forM_ [unitSquare, twoLong] $ \onSheet ->
      forM_ [Segment (MidpointOfEdge West) (MidpointOfEdge East), Segment (MidpointOfEdge East) (MidpointOfEdge West)] $ \halfLine ->
        forM_ [\half -> PerpendicularThrough (hingeOf half) (at (1 / 4) (1 / 4)), hingeOf] $ \lineFrom ->
          case bentThen onSheet halfLine lineFrom of
            Left err
              | refusalKindOf err == Just (RefusalKind "HingeNotStraight"),
                Just pieces <- piecesOf err,
                samePieces pieces ->
                  pure ()
            other -> expectationFailure ("expected the bent hinge refused, naming its pieces, got " <> either (show . explain) (const "a run") other)

  -- The half crease cut by a later fold 2e-9 off vertical, whose short piece
  -- is tilted by that much: a hair, within the tolerance, so the crease
  -- still lies on one line, which a fold along it then finds the folded
  -- paper's creases do not share. The first piece's line made that depend on
  -- how the crease was written: accepted written west to east, and refused
  -- as bent, or as crossing folded paper, written east to west. Turns red if
  -- the outcome depended on the writing.
  it "judges a hinge a hair off one line the same way however its crease was written" $ do
    let nearlyStraight halfLine = onSquare (Just (at (1 / 4) (1 / 4))) ColouredUp $ do
          half <- step "half" "Fold the top half down." (move (Fold ValleyFold ToFlat halfLine FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Unfold it." (unfold [half])
          step_ "Fold the east strip over, a hair off north." (move (Fold ValleyFold ToFlat (Segment (at (9 / 10) 0) (at (450000001 / 500000000) 1)) FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Fold along the half crease." (move (Fold ValleyFold ToFlat (hingeOf half) FlapOfFirstArgument (Just (corner SouthWest))))
        outcome = either (fmap (\(RefusalKind kind) -> kind) . refusalKindOf) (const (Just "a run"))
    map (outcome . nearlyStraight) [Segment (MidpointOfEdge West) (MidpointOfEdge East), Segment (MidpointOfEdge East) (MidpointOfEdge West)]
      `shouldBe` replicate 2 (Just "FlapUnalignedCrease")

  -- The square folded in half and unfolded, then folded at right angles to
  -- that hinge through the centre, which creases the line up the middle.
  -- The hinge's line points east whichever way the half fold's line was
  -- written, so the new crease, and every record, is the same. Turns red if
  -- the hinge's line pointed the way its crease was written.
  it "folds at right angles to a hinge the same way however its crease was written" $ do
    let across halfLine = onSquare (Just (at (1 / 4) (1 / 4))) ColouredUp $ do
          half <- step "half" "Fold the top half down." (move (Fold ValleyFold ToFlat halfLine FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Unfold it." (unfold [half])
          step_ "Fold the right half behind." (move (Fold MountainFold ToFlat (PerpendicularThrough (hingeOf half) centre) FlapOfFirstArgument (Just (corner SouthEast))))
    westToEast <- right (across (Segment (MidpointOfEdge West) (MidpointOfEdge East)))
    eastToWest <- right (across (Segment (MidpointOfEdge East) (MidpointOfEdge West)))
    map facts (drop 2 (runRecords eastToWest)) `shouldBe` map facts (drop 2 (runRecords westToEast))

  -- A crease made through two layers lies on one line only while they are
  -- stacked. The square's diagonal folded, its corner folded over through
  -- both layers as step q, then both unfolded: q's crease runs along
  -- x = 3/4 below the diagonal and y = 3/4 above it, with no later fold, and
  -- is refused naming both. And a hinge made through two layers and bent
  -- with both still stacked has each of its two stretches twice, one a
  -- layer, which are named once each. Turns red if layers lying apart gave a
  -- line, or a stretch were named once a layer.
  it "refuses a hinge made through layers that no longer lie together, naming each stretch once" $ do
    let opened = onSquare (Just (at (1 / 2) (1 / 8))) ColouredUp $ do
          step_ "Pre-crease x = 3/4." (move (FoldAndUnfold ValleyFold (Segment (at (3 / 4) 0) (at (3 / 4) 1)) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Pre-crease y = 3/4." (move (FoldAndUnfold ValleyFold (Segment (at 0 (3 / 4)) (at 1 (3 / 4))) FlapOfFirstArgument (Just (corner NorthWest))))
          d <- step "d" "Fold along the diagonal." (move (Fold ValleyFold ToFlat (Segment (corner SouthWest) (corner NorthEast)) FlapOfFirstArgument (Just (corner NorthWest))))
          q <- step "q" "Fold the corner over, both layers." (move (Fold ValleyFold ToFlat (Segment (at (3 / 4) 0) (at (3 / 4) (3 / 4))) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Unfold it." (unfold [q])
          step_ "Unfold the diagonal." (unfold [d])
          step_ "Along the hinge." (move (Fold ValleyFold ToFlat (hingeOf q) FlapOfFirstArgument (Just (corner SouthEast))))
        stacked = onSquare (Just (at (1 / 8) (3 / 8))) ColouredUp $ do
          step_ "Pre-crease x = 1/2." (move (FoldAndUnfold ValleyFold (Segment (MidpointOfEdge South) (MidpointOfEdge North)) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Pre-crease one slant." (move (FoldAndUnfold ValleyFold (Segment (at (1 / 4) 1) (at 1 (1 / 4))) FlapOfFirstArgument (Just (corner NorthEast))))
          step_ "Pre-crease its mirror." (move (FoldAndUnfold ValleyFold (Segment (at (1 / 4) 0) (at 1 (3 / 4))) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Fold the top half down." (move (Fold ValleyFold ToFlat (Segment (MidpointOfEdge West) (MidpointOfEdge East)) FlapOfFirstArgument (Just (corner NorthEast))))
          q <- step "q" "Fold the right half over, both layers." (move (Fold ValleyFold ToFlat (Segment (at (1 / 2) 0) (at (1 / 2) (1 / 2))) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Unfold it." (unfold [q])
          step_ "Fold the corner up, both layers." (move (Fold ValleyFold ToFlat (Segment (at (1 / 4) 0) (at (3 / 4) (1 / 2))) FlapOfFirstArgument (Just (corner SouthEast))))
          step_ "Along the hinge." (move (Fold ValleyFold ToFlat (hingeOf q) FlapOfFirstArgument (Just (corner SouthEast))))
        pieces = \case
          Left (ResolveRefused _ _ _ (HingeNotStraight (Name "q") named)) -> Just named
          _ -> Nothing
        near' named expected = length named == length expected && and (zipWith (\(a, b) (c, d) -> norm (a ^-^ c) < 1e-12 && norm (b ^-^ d) < 1e-12) named expected)
    fmap (`near'` [(V2 0 0.75, V2 0.75 0.75), (V2 0.75 0, V2 0.75 0.75)]) (pieces opened) `shouldBe` Just True
    fmap (`near'` [(V2 0.25 0.25, V2 0.5 0.25), (V2 0.5 0.25, V2 0.5 0.5)]) (pieces stacked) `shouldBe` Just True

  -- A point typed 1/2000 above the middle of the south side is that far from
  -- (1/2, 0), the end of the crease each fold here makes, and is near no
  -- vertex the paper had before. So each fold runs at every anchor, and
  -- makes the same crease, hinge and angles at each. The two-point line and
  -- the one at right angles move the east half; laying one point onto
  -- another moves the west, where its first point is, so the anchors west
  -- and east of the middle swap roles. The third anchor is on the new
  -- crease, and moves off it (decisions C19). A point as near a corner the
  -- paper already has is a near miss at every anchor. Turns red if a move
  -- that re-anchors measured near misses against its own new crease, or if
  -- no move measured them.
  it "decides a near miss on the paper as it was before the move, at every anchor" $ do
    let nearSouth = at (1 / 2) (1 / 2000)
        west = at (1 / 4) (1 / 4)
        onCrease = at (1 / 2) (1 / 4)
        east = at (3 / 4) (1 / 4)
        close (V2 a b) (V2 x y) = all ((< 1e-12) . abs) [a - x, b - y]
    forM_
      [ (Segment nearSouth (at (1 / 2) 1), Just (corner SouthEast)),
        (PerpendicularThrough (edge South) nearSouth, Just (corner SouthEast)),
        (Onto (at (2498 / 5000) (1 / 5000)) (at (2502 / 5000) (1 / 5000)), Nothing)
      ]
      $ \(line, seed) -> do
        let recordAt anchoredAt = right (upTheMiddle anchoredAt line seed) >>= one . runRecords
        westward <- recordAt west
        onIt <- recordAt onCrease
        eastward <- recordAt east
        (facts onIt, facts eastward) `shouldBe` (facts westward, facts westward)
        case map ends (recordNewCreases westward) of
          [([a, b], _, Mountain)] -> (close a (V2 0.5 0), close b (V2 0.5 1)) `shouldBe` (True, True)
          other -> expectationFailure ("expected one new mountain crease, got " <> show other)
    forM_ [west, onCrease, east] $ \anchoredAt -> case upTheMiddle anchoredAt (Segment (at (1 / 2) 0) (at (1 / 2000) 1)) (Just (corner SouthEast)) of
      Left (ResolveRefused _ _ _ (NearMiss _ 3 _ _)) -> pure ()
      other -> expectationFailure ("expected a near miss of corner north-west, vertex 3, got " <> either (show . explain) (const "a run") other)

  -- The square's default anchor is its centre, on the diagonal. Folding
  -- corner south-east up onto corner north-west turns the lower triangle,
  -- so the anchor moves to the upper one's vertex mean, (1/3, 2/3), and the
  -- record says so (decisions C19). The upper triangle is the higher of the
  -- two, so the rule that breaks ties, lowest first, would pick the turning
  -- one: turns red if the anchor's new face ignored what the move turns, or
  -- the anchor stayed on the crease.
  it "moves an anchor the new crease runs through to the face the fold holds still" $ do
    run <- right (onSquare Nothing ColouredUp (step_ "Fold the bottom-right corner onto the top-left." (fold valley (Onto (corner SouthEast) (corner NorthWest)))))
    record <- one (runRecords run)
    case recordAnchor record of
      (MaterialPoint was, MaterialPoint now) -> do
        was `shouldBe` V2 0.5 0.5
        norm (now ^-^ V2 (1 / 3) (2 / 3)) `shouldSatisfy` (< 1e-12)
    landed <- right (frameVertices (surfaceFrame (recordAfter record)))
    case drop 1 landed of
      V3 x y z : _ -> maximum (map abs [x, y - 1, z]) `shouldSatisfy` (< 1e-12)
      [] -> expectationFailure "the square has no corner south-east"
    renderRunReport run `shouldContain` ["  anchor moved: (0.5, 0.5) to (0.333333, 0.666667), off the new crease"]
    -- One refold creasing the square and one moving the anchor, on top of a
    -- blintz move's 8. Turns red if either went uncounted.
    recordCost record `shouldBe` StepCost 1 10

  -- On the blintz, anchored at its centre, the diagonal crosses the central
  -- square through the anchor. Folding the south-east corner over turns the
  -- square's south-east half, so the anchor moves to the vertex mean of its
  -- north-west half, (0, 1/2), (1/4, 1/4), (3/4, 3/4), (1/2, 1).
  it "moves the blintz's anchor off a diagonal through its centre" $ do
    run <- right (runOn (M.singleton "examples/blintz-base.fold" blintzSheet) (sequenceOf (header "t" (sheetFile "examples/blintz-base.fold") (Just Centre)) (step_ "Fold the bottom-right corner over." (move (Fold ValleyFold ToFlat (Segment (corner SouthWest) (corner NorthEast)) FlapOfFirstArgument (Just (corner SouthEast)))))))
    record <- one (runRecords run)
    case recordAnchor record of
      (MaterialPoint was, MaterialPoint now) -> do
        was `shouldBe` V2 0.5 0.5
        norm (now ^-^ V2 0.375 0.625) `shouldSatisfy` (< 1e-12)

  -- White side up, a valley towards the reader is a mountain from the
  -- coloured side, which is the side FOLD's letters are read from. Turns red
  -- if the letter were the author's sense as written.
  it "letters the crease from the coloured side, a mountain with the white side up" $ do
    run <- right (onSquare (Just (at (3 / 4) (1 / 4))) WhiteUp (step_ "Fold the top-left corner onto the bottom-right." (fold valley (Onto (corner NorthWest) (corner SouthEast)))))
    record <- one (runRecords run)
    [letter | (_, _, letter) <- recordNewCreases record] `shouldBe` [Mountain]
    drop 4 (snd (recordAngles record)) `shouldBe` [-180]

  -- The second diagonal crosses the first's crease at the centre: two faces
  -- crossed, two stretches meeting there, one new crease cut in two by the
  -- old. Turns red if the stretches were kept apart, or the old crease were
  -- creased again.
  it "makes one crease of the stretches that meet across an old crease" $ do
    run <- right (bothDiagonals (const (pure ())))
    case [r | r <- runRecords run, recordStep r == 3] of
      [record] -> do
        map (unordered . ends) (recordNewCreases record) `shouldBe` [([V2 0 1, V2 1 0], [EdgeId 6, EdgeId 7], Valley)]
        sort (concatMap snd (recordHinge record)) `shouldBe` [EdgeId 6, EdgeId 7]
      other -> expectationFailure ("expected one record at step 3, got " <> show (length other))

  -- A sheet with a crease up the middle and one from the west edge to it,
  -- folded along the line through both halves: the west half runs along the
  -- crease the sheet has, the east half crosses paper with none. Only the
  -- east half is creased, and the fold turns about both. Turns red if the
  -- whole line were creased again, or the old half left out of the hinge.
  it "creases only where the line has no crease, and turns about both" $ do
    let sheet =
          squareSheet
            { keyFrame =
                (keyFrame squareSheet)
                  { verticesCoords = verticesCoords (keyFrame squareSheet) ++ [[0.5, 0], [0.5, 1], [0, 0.5], [0.5, 0.5]],
                    edgesVertices = edgesVertices (keyFrame squareSheet) ++ [(VertexId 4, VertexId 5), (VertexId 6, VertexId 7)],
                    edgesAssignment = edgesAssignment (keyFrame squareSheet) ++ [Valley, Valley],
                    edgesFoldAngle = replicate 6 0,
                    facesVertices = []
                  }
            }
    run <- right (runOn (M.singleton "half.fold" sheet) (sequenceOf (header "Half creased" (sheetFile "half.fold") (Just (at (3 / 4) (3 / 4)))) (step_ "Fold the bottom half up." (fold valley (LineOnto (edge South) (edge North) Nothing)))))
    record <- one (runRecords run)
    case recordNewCreases record of
      [made@(_, ids, Valley)] -> do
        fst3 (unordered (ends made)) `shouldBe` [V2 0.5 0.5, V2 1 0.5]
        let hinge = concatMap snd (recordHinge record)
            (_, after') = recordAngles record
        length hinge `shouldSatisfy` (> length ids)
        all (`elem` hinge) ids `shouldBe` True
        [take 1 (drop e after') | EdgeId e <- hinge] `shouldBe` replicate (length hinge) [180]
      other -> expectationFailure ("expected one new valley, got " <> show other)

  -- Once a later move has creased the paper, an earlier record's edge ids
  -- name other edges: the midline cut the diagonal's crease in two at the
  -- centre, and cut two sides before it, so edge 4 then is edges 6 and 7
  -- now. Folding along "hinge of c1" finds both pieces by where they lie,
  -- and folds corner north-west onto corner south-east again. Turns red if
  -- the record's ids were read as they stand.
  it "finds a move's crease again on paper creased since, for hinge of" $ do
    run <- right (diagonalThenMidline (\c1 -> step_ "Fold the first again." (move (Fold ValleyFold ToFlat (hingeOf c1) FlapOfFirstArgument (Just (corner NorthWest))))))
    case [r | r <- runRecords run, recordStep r == 5] of
      [record] -> do
        sort (concatMap snd (recordHinge record)) `shouldBe` [EdgeId 6, EdgeId 7]
        [a | e <- [6, 7], a <- take 1 (drop e (snd (recordAngles record)))] `shouldBe` [180, 180]
        landed <- right (frameVertices (surfaceFrame (recordAfter record)))
        case drop 3 landed of
          V3 x y z : _ -> maximum (map abs [x - 1, y, z]) `shouldSatisfy` (< 1e-12)
          [] -> expectationFailure "the square has no corner north-west"
      other -> expectationFailure ("expected one record at step 5, got " <> show (length other))

  -- And unfold c1, once that fold has turned its pieces again, turns them
  -- back on the side c1's paper moved: the moving side is read from which
  -- way the faces run along the crease, since the faces were traced afresh.
  -- Turns red if the side were looked up by c1's face ids, or the paper
  -- landed anywhere but where it began.
  it "turns a move's crease back on paper creased since, for unfold" $ do
    run <- right (diagonalThenMidline (\c1 -> step_ "Fold the first again." (move (Fold ValleyFold ToFlat (hingeOf c1) FlapOfFirstArgument (Just (corner NorthWest)))) >> step_ "Unfold the first." (unfold [c1])))
    case [r | r <- runRecords run, recordStep r == 6] of
      [record] -> do
        sort (concatMap snd (recordHinge record)) `shouldBe` [EdgeId 6, EdgeId 7]
        [a | e <- [6, 7], a <- take 1 (drop e (snd (recordAngles record)))] `shouldBe` [0, 0]
        landed <- right (frameVertices (surfaceFrame (recordAfter record)))
        take 4 landed `shouldSatisfy` all (\(V3 x y z, (u, v)) -> maximum (map abs [x - u, y - v, z]) < 1e-12) . (`zip` [(0, 0), (1, 0), (1, 1), (0, 1)])
      other -> expectationFailure ("expected one record at step 6, got " <> show (length other))

  -- Folded again only to 90, c1's crease is not where c1 left it, and
  -- unfolding c1 would undo that fold too: each piece is compared with the
  -- record's own edge it came from. Turns red if the pieces' angles were
  -- read against the record's numbering.
  it "refuses to unfold a move whose crease changed since, on paper creased since" $
    case diagonalThenMidline (\c1 -> step_ "Fold the first part way." (move (Fold ValleyFold (Degrees 90) (hingeOf c1) FlapOfFirstArgument (Just (corner NorthWest)))) >> step_ "Unfold the first." (unfold [c1])) of
      Left (StepRefused 6 _ _ (UnfoldChangedSince e)) -> e `shouldSatisfy` (`elem` [EdgeId 6, EdgeId 7])
      other -> expectationFailure ("expected the unfold refused as changed since, got " <> either (show . explain) (const "a run") other)
  where
    one = \case
      [record] -> pure record
      records -> fail ("expected one record, got " <> show (length records))
    fst3 (a, _, _) = a

-- A turn blocked part-way. Folding needs paper lying flat, so only an
-- unfold can turn paper with something standing in its way. On the
-- accordion, c1 lays the last strip on the third; the left half is then
-- turned 135 degrees in front, so it leans over them in the air; and
-- unfolding c1 lifts the last strip back up into it. The sweep, which checks
-- the whole path before the turn's ends are judged, refuses it, with a
-- witness a quarter of the way along: a point of contact, not the first.
blocked :: Spec
blocked = describe "a turn blocked part-way" $ do
  accordion <- runIO (loadFoldFile "examples/accordion.fold" >>= right)
  let runWith settings sequence' = checkSequence sequence' >>= runSequence settings (M.singleton "examples/accordion.fold" accordion) . elaborate
      along x seed amount = Fold ValleyFold amount (Segment (at x 0) (at x 1)) FlapOfFirstArgument (Just (CornerOf seed))
      unfoldInto wrap = sequenceOf (header "Into a leaning flap" (sheetFile "examples/accordion.fold") (Just (at (5 / 8) (1 / 2)))) $ do
        c1 <- step "c1" "Lay the last strip on the third, in front." (move (along (3 / 4) SouthEast ToFlat))
        step_ "Lean the left half over them." (move (along (1 / 2) SouthWest (Degrees 135)))
        step_ "Open the last strip again." (move (wrap (Unfold [refName c1])))

  it "is refused as FlapCollision part-way through, at step 3" $
    case runWith defaultRunSettings (unfoldInto id) of
      Left err@(StepRefused 3 _ _ (FlapRefused (FlapCollision t _))) -> do
        t `shouldSatisfy` (\progress -> progress > 0 && progress < 1)
        refusalKindOf err `shouldBe` Just (RefusalKind "FlapCollision")
      other -> expectationFailure ("expected a collision at step 3, got " <> either (show . explain) (show . length . runRecords) other)

  it "and runs, with the outcome kept, when the sequence expects it" $ do
    run <- right (runWith defaultRunSettings (unfoldInto (ExpectRefused (RefusalKind "FlapCollision"))))
    length (runRecords run) `shouldBe` 2
    runExpected run `shouldBe` [ExpectedRefusal 3 1 (RefusalKind "FlapCollision")]

  -- With no depth to subdivide, the sweep can neither clear the turn nor find
  -- the flap in the way: it gives up, and that is a refusal of its own.
  it "is unresolved by a sweep with no depth, and that can be expected too" $ do
    let shallow = defaultRunSettings {runSweep = SweepSettings 0 1}
    case runWith shallow (unfoldInto id) of
      Left err@(StepRefused 3 _ _ (FlapRefused FlapUnresolved {})) -> refusalKindOf err `shouldBe` Just (RefusalKind "FlapUnresolved")
      other -> expectationFailure ("expected the unfold at step 3 unresolved, got " <> either (show . explain) (show . length . runRecords) other)
    run <- right (runWith shallow (unfoldInto (ExpectRefused (RefusalKind "FlapUnresolved"))))
    runExpected run `shouldBe` [ExpectedRefusal 3 1 (RefusalKind "FlapUnresolved")]

starting :: Spec
starting = describe "the state a run starts from" $ do
  -- The fixture records its four corners folded in, at -180. Turns red if a
  -- file angle survives, or if a crease lying flat loses the M it was drawn
  -- with.
  it "lays the blintz flat and keeps its creases mountains" $ do
    state <- start "examples/blintz-base.fold"
    let frame = workingPattern state
    edgesFoldAngle frame `shouldBe` replicate (length (edgesVertices frame)) 0
    [edgesAssignment frame !! e | e <- [8 .. 11]] `shouldBe` replicate 4 Mountain
    faceOrders frame `shouldBe` []
    length (facesVertices frame) `shouldBe` 5

  -- The central square is largest, and its vertex mean is the centre, which
  -- is where `anchor centre` puts it too. Turns red if the anchor's face were
  -- not put first: folding holds its first face still.
  it "anchors the blintz at the centre of its central square, put first" $ do
    state <- start "examples/blintz-base.fold"
    stateAnchor state `shouldBe` MaterialPoint (V2 0.5 0.5)
    firstMean <- faceMean (workingPattern state) 0
    firstMean `shouldBe` V2 0.5 0.5

  -- All four faces tie on area; faces 0 and 3 tie on height, and face 3 is
  -- further left. Turns red if ties went by face id or by the highest mean.
  it "breaks a tie on area by the lowest and then the leftmost vertex mean" $ do
    state <- start "examples/quarter-fold-steps.fold"
    stateAnchor state `shouldBe` MaterialPoint (V2 0.25 0.25)
    firstMean <- faceMean (workingPattern state) 0
    firstMean `shouldBe` V2 0.25 0.25

  -- A sheet halved at x = 1/2 - 1e-13: the right half is larger by 2e-13, a
  -- difference rounding could make, so the halves tie on area and on height,
  -- and the left half wins as the leftmost. Turns red if areas were compared
  -- exactly, when the right half would win.
  it "treats areas that differ only by rounding as tied" $ do
    let x = 0.5 - 1e-13
        halves =
          emptyFrame
            { verticesCoords = [[0, 0], [x, 0], [1, 0], [1, 1], [x, 1], [0, 1]],
              edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 0), (1, 4)]],
              edgesAssignment = replicate 6 Border ++ [Mountain]
            }
    state <- right (sheetState (withKey (const halves) squareSheet))
    case stateAnchor state of
      MaterialPoint (V2 ax _) -> ax `shouldSatisfy` (< 0.5)

  -- crane.fold writes no angles: 58 M, 41 V, 20 F and 10 B. Turns red if any
  -- letter is rewritten, F at 0 included.
  it "keeps every crease's letter as drawn when nothing contradicts it" $ do
    file <- load "examples/crane.fold"
    state <- right (sheetState file)
    edgesAssignment (workingPattern state) `shouldBe` edgesAssignment (keyFrame file)

  -- F means unfolded, so an F at an angle contradicts itself and the angle
  -- is believed. U says only that the direction is undecided, so it stays U
  -- at any angle. Turns red if the angle were trusted over U, or F kept at an
  -- angle.
  it "believes an F crease's angle, and keeps U at any angle" $
    forM_ [(Flat, -90, Mountain), (Flat, 90, Valley), (Flat, 0, Flat), (Flat, 1e-11, Flat), (Unassigned, 45, Unassigned)] $ \(letter, angle, expected) -> do
      state <- right (sheetState (diagonal letter angle))
      let frame = workingPattern state
      [a | ((VertexId 0, VertexId 2), a) <- zip (edgesVertices frame) (edgesAssignment frame)] `shouldBe` [expected]
      edgesFoldAngle frame `shouldBe` replicate 5 0

  -- A face's normal points the way its ring turns, so a clockwise ring would
  -- face the other way from the file's +z.
  it "winds every face anticlockwise on the sheet" $ do
    state <- right (sheetState (squareWith [3, 2, 1, 0]))
    area <- faceArea (workingPattern state) 0
    area `shouldSatisfy` (> 0)
    forM_ ["examples/blintz-base.fold", "examples/crane.fold", "examples/bird-base.fold"] $ \path -> do
      frame <- workingPattern <$> start path
      areas <- mapM (faceArea frame) [0 .. length (facesVertices frame) - 1]
      areas `shouldSatisfy` all (> 0)

  it "starts sheet square as the unit square, anchored at its centre" $ do
    state <- right (sheetState squareSheet)
    length (facesVertices (workingPattern state)) `shouldBe` 1
    edgesAssignment (workingPattern state) `shouldBe` replicate 4 Border
    stateAnchor state `shouldBe` MaterialPoint (V2 0.5 0.5)

  describe "refuses a sheet that is not paper before folding" $ do
    -- The file keeps its paper in sixteen folded states, not a key frame.
    it "with an empty key frame, naming the file's frames" $ do
      file <- load "examples/bird-base-sequence.fold"
      sheetState file `shouldBe` Left (SheetHasNoVertices 16)
      explain (SheetRefused NoSpan "examples/bird-base-sequence.fold" (SheetHasNoVertices 16))
        `shouldSatisfy` T.isPrefixOf "sheet \"examples/bird-base-sequence.fold\": its key frame has no vertices; the file keeps its paper in 16 file_frames"

    it "already folded, by its relief or by its class" $ do
      file <- load "examples/simple.fold"
      case sheetState file of
        Left (SheetAlreadyFolded (ByRelief z)) -> z `shouldSatisfy` (> 0)
        other -> expectationFailure ("expected a relief refusal, got " <> show other)
      sheetState (withKey (\f -> f {frameClasses = ["foldedForm"]}) squareSheet) `shouldBe` Left (SheetAlreadyFolded ByClass)

    -- An L whose arms are a tenth wide: its corners average to (11/30,
    -- 11/30), in the empty quarter. Its ears are the corners at the ends of
    -- its arms; those at (1, 0) and (0, 1) are the largest and tie, and the
    -- first's mean, (2/3, 1/30), is the lower (owner decision 51). Turns red
    -- if the anchor were taken without asking whether it lies on paper, or
    -- were refused, as it was before.
    it "anchors a face whose vertex mean is off it at its largest ear's mean" $ do
      state <- right (sheetState (withKey (const thinL) squareSheet))
      case stateAnchor state of
        MaterialPoint (V2 x y) -> (x, y) `shouldSatisfy` (\(a, b) -> abs (a - 2 / 3) < 1e-12 && abs (b - 1 / 30) < 1e-12)

    -- The same L with an anchor in its header, in the arm up the west side,
    -- turned over. Turns red if the start refused the default before reading
    -- the header's anchor, as it did when a default off its face was refused.
    it "runs from a header's anchor on a face whose vertex mean is off it" $ do
      let onThinL = sequenceOf (header "A thin L" (sheetFile "thin-l.fold") (Just (at (1 / 20) (1 / 2)))) (step_ "Turn it over." (turnOver LeftRight))
      run <- right (checkSequence onThinL >>= runSequence defaultRunSettings (M.singleton "thin-l.fold" (withKey (const thinL) squareSheet)) . elaborate)
      map recordAnchor (runRecords run) `shouldBe` [(MaterialPoint (V2 (1 / 20) (1 / 2)), MaterialPoint (V2 (1 / 20) (1 / 2)))]

    -- A sheet 1.5e-9 high, its tolerance a billionth of its diagonal, about
    -- 1e-9: its vertex mean is 0.75e-9 from its long sides, and its ears'
    -- means 0.5e-9. Turns red if a point too near the outline were taken.
    it "with no point in any face clear of its outline" $ do
      let thin = emptyFrame {verticesCoords = [[0, 0], [1, 0], [1, 1.5e-9], [0, 1.5e-9]], edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 4)) | i <- [0 .. 3]], edgesAssignment = replicate 4 Border}
      sheetState (withKey (const thin) squareSheet) `shouldBe` Left NoRoomForAnchor

    -- The same question on a face that is not convex but whose mean is on
    -- paper: a thick arm three long and a short one, the mean (7/6, 2/5) in
    -- the long arm. Turns red if a convex-only test were used, which calls the
    -- mean outside because it lies beyond the line of the short arm's inner
    -- side.
    it "but not a mean that lies on paper in a face that is not convex" $ do
      let l = [[0, 0], [3, 0], [3, 0.5], [0.5, 0.5], [0.5, 0.7], [0, 0.7]]
          frame = emptyFrame {verticesCoords = l, edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 6)) | i <- [0 .. 5]], edgesAssignment = replicate 6 Border, facesVertices = [map VertexId [0 .. 5]]}
      state <- right (sheetState (withKey (const frame) squareSheet))
      case stateAnchor state of
        MaterialPoint (V2 x y) -> (x, y) `shouldSatisfy` (\(a, b) -> abs (a - 7 / 6) < 1e-12 && abs (b - 0.4) < 1e-12)
  where
    load path = loadFoldFile path >>= right
    start path = load path >>= right . sheetState
    -- The unit square cut by one crease from corner 0 to corner 2.
    diagonal letter angle =
      withKey
        ( \f ->
            f
              { edgesVertices = edgesVertices f ++ [(VertexId 0, VertexId 2)],
                edgesAssignment = edgesAssignment f ++ [letter],
                edgesFoldAngle = replicate 4 0 ++ [angle],
                facesVertices = []
              }
        )
        squareSheet
    squareWith ring = withKey (\f -> f {facesVertices = [map VertexId ring]}) squareSheet
    withKey change file = file {keyFrame = change (keyFrame file)}
    thinL = emptyFrame {verticesCoords = [[0, 0], [1, 0], [1, 0.1], [0.1, 0.1], [0.1, 1], [0, 1]], edgesVertices = [(VertexId i, VertexId ((i + 1) `mod` 6)) | i <- [0 .. 5]], edgesAssignment = replicate 6 Border, facesVertices = [map VertexId [0 .. 5]]}

-- | A face's ring on the sheet, from the frame's own vertices.
ringOf :: Frame -> Int -> IO [V2]
ringOf frame face = do
  points <- right (frameVertices frame)
  pure [V2 x y | VertexId i <- facesVertices frame !! face, let V3 x y _ = points !! i]

faceArea :: Frame -> Int -> IO Double
faceArea frame face = signedArea <$> ringOf frame face

faceMean :: Frame -> Int -> IO V2
faceMean frame face = do
  ring <- ringOf frame face
  let n = fromIntegral (length ring)
  pure (V2 (sum [x | V2 x _ <- ring] / n) (sum [y | V2 _ y <- ring] / n))

-- | A surface's creases as the paper they are: each edge that is not the
-- sheet's border, by where its ends lie on the sheet (rounded, and in
-- order, so that two runs' can be compared), with its letter and angle.
creasesOn :: Surface V2 -> [([(Double, Double)], Assignment, Double)]
creasesOn surface =
  sort
    [ (sort [sheetAt u, sheetAt v], letter, angle)
      | ((VertexId u, VertexId v), letter, angle) <- zip3 (edgesVertices frame) (edgesAssignment frame) (edgesFoldAngle frame ++ repeat 0),
        letter /= Border
    ]
  where
    frame = surfaceFrame surface
    sheetAt i = case drop i (surfaceSamples surface) of
      sample : _ -> rounded (sampleMaterial sample)
      [] -> (0 / 0, 0 / 0)

-- | A surface's faces as the paper they are: each by where its corners lie
-- on the sheet.
facesOn :: Surface V2 -> [[(Double, Double)]]
facesOn surface = sort [sort [rounded (sampleMaterial sample) | VertexId i <- ring, sample <- take 1 (drop i (surfaceSamples surface))] | ring <- facesVertices (surfaceFrame surface)]

-- | Stretches of the sheet, each with its ends in order, to compare.
stretches :: [MaterialSegment] -> [[(Double, Double)]]
stretches segments = sort [sort [rounded a, rounded b] | MaterialSegment (MaterialPoint a) (MaterialPoint b) <- segments]

rounded :: V2 -> (Double, Double)
rounded (V2 x y) = (fromIntegral (round (x * 1e9) :: Integer) / 1e9, fromIntegral (round (y * 1e9) :: Integer) / 1e9)

right :: (Show e) => Either e a -> IO a
right = either (fail . show) pure
