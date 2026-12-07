-- | A fold whose line crosses folded paper where no crease runs: the runner
-- creases the layers that move, through the fold, and turns them
-- ("Senbazuru.Sequence.Run", 'creaseAcross').
--
-- Every sequence here starts from the unit square, so each number can be
-- worked out by hand. Two starts are used throughout.
--
-- __The triangle.__ @corner north-west to corner south-east@ folds the
-- square along its diagonal from (0, 0) to (1, 1). The half below the
-- diagonal stays, top side up; the half above it lands on top, top side
-- down, mirrored in the line y = x.
--
-- __The quarter.__ @edge west to edge east@ lays the left half on the right,
-- and @edge north to edge south@ then lays the top half on the bottom: four
-- layers over the square from (0.5, 0) to (1, 0.5). From the bottom they are
-- the sheet's south-east, south-west, north-west and north-east quarters.
--
-- A crease is named by its two ends on the unfolded sheet, in sheet lengths,
-- and by its letter there. On a layer lying top side down the letter is the
-- other one from the fold the reader sees, which is the point of half of
-- these tests.
module Senbazuru.Sequence.FoldThroughSpec (spec) where

import Control.Monad (forM_)
import Data.List (sort, sortOn)
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Explain (Explain, explain)
import Senbazuru.Fold.Query (frameVertices)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.Rigid (applyRigid)
import Senbazuru.Geometry.Rigid qualified as Rigid
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flap (FlapError (..))
import Senbazuru.Origami.Flat (Panel (..), Sheet (..), flatSheet)
import Senbazuru.Origami.Stacking (ruleHolds, rulePairs, stackingRules)
import Senbazuru.Origami.Surface (surfaceFrame)
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (MoveFailure (..), SelectionError (..), SequenceError (..))
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (MaterialPoint (..), MaterialSegment (..), MoveRecord, Run (..), StepCost (..), recordAfter, recordAnchor, recordAngles, recordCost, recordHinge, recordNewCreases, recordPlacement, recordPresentation, recordStep)
import Senbazuru.Sequence.Run
import Test.Hspec

spec :: Spec
spec = describe "a fold through folded paper" $ do
  -- The fold PRD 12's spike saw refused. The corner is the triangle's tip,
  -- where both layers end, so both move. The line is x + y = 3/2: on the
  -- lower layer from (0.75, 0.75) on the diagonal to (1, 0.5), and on the
  -- upper layer its mirror image in y = x, from (0.75, 0.75) to (0.5, 1).
  --
  -- The two creases lie on one line of the sheet and meet end to end, and
  -- they are still two: the upper layer lies top side down, so its crease
  -- is the other letter. Red if the fold were refused; if both were written
  -- as valleys; if creases were joined by where they lie without asking
  -- their letters.
  it "runs the second fold the spike saw refused, a valley on one layer and a mountain on the other" $ do
    run <- right (onTriangle ["fold in front corner north-east to centre"])
    record <- moveOf 2 run
    creases record `shouldBe` [((V2 0.5 1, V2 0.75 0.75), Mountain), ((V2 0.75 0.75, V2 1 0.5), Valley)]
    -- Each new crease is turned flat over: 180 on the valley, -180 on the
    -- mountain. Red if a crease were left at rest.
    sort [angle | (_, ids, _) <- recordNewCreases record, EdgeId e <- ids, angle <- take 1 (drop e (snd (recordAngles record)))] `shouldBe` [-180, 180]
    -- Corner north-east is vertex 2 of the square, and creasing never
    -- renumbers a vertex. It lands on the centre.
    landed <- right (frameVertices (surfaceFrame (recordAfter record)))
    case drop 2 landed of
      V3 x y _ : _ -> maximum (map abs [x - 0.5, y - 0.5]) `shouldSatisfy` (< 1e-12)
      [] -> expectationFailure "the square has no corner north-east"
    length (facesVertices (surfaceFrame (recordAfter record))) `shouldBe` 4

  -- Folded in half, left over right, the upper layer's corner north-west
  -- lies at (1, 1). Folding it down creases that layer only: the lower
  -- layer's corner is joined to it by the fold at x = 1/2 alone, which is on
  -- the far side of the line. Red if every layer under the line were
  -- creased: two creases and four faces.
  it "creases only the layer that moves" $ do
    run <- right (onSquare ["fold in front edge west to edge east", "fold in front corner north-west to (3/4, 3/4)"])
    record <- moveOf 2 run
    creases record `shouldBe` [((V2 0 0.75, V2 0.25 1), Mountain)]
    length (facesVertices (surfaceFrame (recordAfter record))) `shouldBe` 3

  -- @edge north to edge south@ names its moving side by a line. The point a
  -- record keeps for it is the vertex mean of the face beside the edge, and
  -- on the half sheet that is (0.25, 0.5) and (0.75, 0.5): on the fold line.
  -- Red if the layers were chosen by that point, which is refused as lying
  -- on the line.
  it "chooses the layers of an L1 to L2 fold by a point on L1" $ do
    run <- right (onSquare ["fold in front edge west to edge east", "fold in front edge north to edge south"])
    record <- moveOf 2 run
    creases record `shouldBe` [((V2 0 0.5, V2 0.5 0.5), Mountain), ((V2 0.5 0.5, V2 1 0.5), Valley)]

  describe "the layer order" $ do
    -- The order after each run is held to the rules of the folded model it
    -- is written on, worked out without it. Red if the order were dropped
    -- at the crease, since the turn only orders the paper it moves against
    -- the paper it lands on; or if an entry kept a face's old number.
    forM_
      [ ("the triangle's tip, both layers", triangle ++ ["fold in front corner north-east to centre"]),
        ("one layer of two", ["fold in front edge west to edge east", "fold in front corner north-west to (3/4, 3/4)"]),
        ("the top layer of the quarter", quarter ++ ["fold in front corner north-east to (3/4, 1/4)"]),
        ("all four layers of the quarter", quarter ++ ["fold in front centre to (7/8, 1/8)"])
      ]
      $ \(name, moves) -> it ("obeys every rule of the folded model: " <> name) $ do
        run <- right (onSquare moves)
        final <- surfaceFrame . recordAfter <$> lastOf run
        above <- aboveIn final
        rules <- either (fail . T.unpack . explain) pure (stackingRules final)
        length rules `shouldSatisfy` (> 0)
        [r | r <- rules, any (`M.notMember` above) (rulePairs r)] `shouldBe` []
        [r | r <- rules, not (ruleHolds (\f g -> M.findWithDefault False (f, g) above) r)] `shouldBe` []

    -- Corner south-west is on the quarter's second layer from the bottom.
    -- Behind it is the bottom layer and in front of it two more, so neither
    -- way is open. Red if the layer order were not carried across the new
    -- crease: with nothing said about the layers around it, the corner
    -- turns.
    it "stops a middle layer turning through the layers around it" $
      forM_ ["in front", "behind"] $ \sense ->
        case onSquare (quarter ++ ["fold " <> sense <> " corner south-west to (3/4, 1/4)"]) of
          Left (StepRefused 3 _ _ (FlapRefused (FlapEndpointOrder 0 _))) -> pure ()
          other -> expectationFailure ("expected the turn refused by the layer order, got " <> outcome other)

  -- A pre-crease cuts the corner off the lower half; the diagonal fold then
  -- lays the upper half over it. The fold line runs along that crease on the
  -- lower layer and across the upper layer, which stays. Behind, the corner
  -- turns about the crease it has and nothing is creased. Red if a line
  -- crossing paper that does not move were refused, as it was; or if the
  -- upper layer were creased.
  it "lets the line cross paper that does not move" $ do
    let covered = "pre-crease in front [(1/2, 0), (1, 1/2)] moving corner south-east" : triangle
    run <- right (onSquare (covered ++ ["fold behind [(1/2, 0), (1, 1/2)] moving corner south-east"]))
    record <- moveOf 3 run
    recordNewCreases record `shouldBe` []
    length (concatMap snd (recordHinge record)) `shouldBe` 1
    -- Nothing was creased, and the library still folded once to check the
    -- fold it was handed. Red if that refold went uncounted.
    recordCost record `shouldBe` StepCost 1 9
    -- In front, the layer lying on the corner is in its way.
    case onSquare (covered ++ ["fold in front [(1/2, 0), (1, 1/2)] moving corner south-east"]) of
      Left (StepRefused 3 _ _ (FlapRefused (FlapEndpointOrder 0 _))) -> pure ()
      other -> expectationFailure ("expected the turn refused by the layer order, got " <> outcome other)

  -- With no moving point, the refusal offers a seed for each flap, and on
  -- folded paper no crease borders a flap until the fold has made one. Red
  -- if only the flaps holding a whole face's middle were offered: the tip,
  -- cut from both faces, would be missed.
  it "offers a seed for each flap of a line that says no side, each of which folds" $
    case onTriangle ["fold in front [(3/4, 3/4), (1, 1/2)]"] of
      Left (StepRefused 2 _ _ (Selecting (SeedMissing seeds))) -> do
        seeds `shouldBe` ["corner south-west", "corner north-east"]
        forM_ seeds $ \seed -> right (onTriangle ["fold in front [(3/4, 3/4), (1, 1/2)] moving " <> seed]) >>= moveOf 2
      other -> expectationFailure ("expected a refusal offering seeds, got " <> outcome other)

  -- A pre-crease has no direction, so both layers get U, and then the two
  -- stretches are one crease: one line on the sheet, one letter, end to
  -- end. The paper is laid flat again. Red if a pre-crease through layers
  -- were lettered, or its paper left folded.
  it "pre-creases both layers as one unassigned crease, and lays the paper back" $ do
    run <- right (onTriangle ["pre-crease in front corner north-east to centre"])
    record <- moveOf 2 run
    creases record `shouldBe` [((V2 0.5 1, V2 1 0.5), Unassigned)]
    [length ids | (_, ids, _) <- recordNewCreases record] `shouldBe` [2]
    [angle | (_, ids, _) <- recordNewCreases record, EdgeId e <- ids, angle <- take 1 (drop e (snd (recordAngles record)))] `shouldBe` [0, 0]

  -- Through the quarter's closed corner, where all four layers meet, the
  -- line becomes a diamond on the sheet: four stretches, each meeting the
  -- next at a right angle on a crease. A pre-crease letters them all U, so
  -- only their directions keep them apart. Red if stretches of one letter
  -- that meet end to end were joined without asking whether they lie along
  -- one line.
  it "keeps apart creases that meet at an angle, though they have one letter" $ do
    run <- right (onSquare (quarter ++ ["pre-crease in front centre to (7/8, 1/8)"]))
    record <- moveOf 3 run
    creases record
      `shouldBe` [ ((V2 0.125 0.5, V2 0.5 0.125), Unassigned),
                   ((V2 0.125 0.5, V2 0.5 0.875), Unassigned),
                   ((V2 0.5 0.125, V2 0.875 0.5), Unassigned),
                   ((V2 0.5 0.875, V2 0.875 0.5), Unassigned)
                 ]

  -- Turned over, the reader's valley goes towards the white side, so each
  -- layer's letter is the other one from the first test's. Red if the
  -- letter ignored the reader's side on folded paper.
  it "letters the creases from the reader's side once the model is turned over" $ do
    run <- right (onTriangle ["turn over left-right", "fold in front corner north-east to centre"])
    record <- moveOf 3 run
    creases record `shouldBe` [((V2 0.5 1, V2 0.75 0.75), Valley), ((V2 0.75 0.75, V2 1 0.5), Mountain)]

  -- An unfold finds the creases again by their ends, and a later fold names
  -- them as the hinge of the step that made them. Red if the fold through
  -- layers lost its layer order, since the unfold checks the flap it lays
  -- back against that order.
  it "unfolds the fold and folds it again along its hinge" $ do
    run <- right (runText (preamble "(3/4, 1/8)" ++ ["step a { fold in front corner north-west to corner south-east }", "step b { fold in front corner north-east to centre }", "step { unfold b }", "step { fold behind hinge of b moving corner north-east }"]))
    map recordStep (runRecords run) `shouldBe` [1, 2, 3, 4]
    first' <- moveOf 1 run
    undone <- moveOf 3 run
    folded <- right (frameVertices (surfaceFrame (recordAfter first')))
    laidBack <- right (frameVertices (surfaceFrame (recordAfter undone)))
    -- The crease added four vertices; the first four are the square's.
    maximum [abs d | (V3 a b c, V3 x y z) <- zip folded laidBack, d <- [a - x, b - y, c - z]] `shouldSatisfy` (< 1e-12)

  describe "the anchor" $ do
    -- The same fold from three anchors: clear of the line, on it, and on
    -- the paper that turns. The model must stand where it stood whichever
    -- face is held still. The first is red if the faces around an anchor on
    -- the crease were not handed on for one of them to be held; the second
    -- if the creased paper were folded from a face other than the anchor's,
    -- which puts the whole model somewhere else and the fold line with it.
    forM_
      [ ("on the new crease", "(7/8, 5/8)", V2 0.6875 0.3125),
        ("on the paper that turns", "(15/16, 3/4)", V2 0.6875 0.3125)
      ]
      $ \(name, anchor, movedTo) -> it ("moves it off the paper it cannot stay on, and the model stays put: " <> name) $ do
        clear <- right (onTriangle ["fold in front corner north-east to centre"]) >>= moveOf 2
        run <- right (runText (preamble anchor ++ steps (triangle ++ ["fold in front corner north-east to centre"])))
        record <- moveOf 2 run
        let MaterialPoint (V2 ax ay) = snd (recordAnchor record)
            V2 mx my = movedTo
        -- A reflection's arithmetic leaves the last bit of a coordinate
        -- free, so the point is compared within a hair.
        max (abs (ax - mx)) (abs (ay - my)) `shouldSatisfy` (< 1e-12)
        creases record `shouldBe` creases clear
        expected <- shown clear
        actual <- shown record
        length actual `shouldBe` length expected
        maximum [abs d | (V3 a b c, V3 x y z) <- zip expected actual, d <- [a - x, b - y, c - z]] `shouldSatisfy` (< 1e-9)

    -- On the triangle above, the creasing happens to trace a piece of the
    -- anchor's face first, so the two cases would pass with the faces left
    -- as traced. Here it does not: the anchor is on the new crease and the
    -- face traced first is elsewhere. Red if the creased paper were folded
    -- from whichever face came first, which moves the model off the fold
    -- line, and the fold is then refused as crossing no paper.
    it "holds a piece of the anchor's face still when the creasing traces another face first" $ do
      let folds = ["step { fold in front corner south-west to corner north-east }", "step { fold in front corner north-west to (3/4, 3/4) }"]
      clear <- right (runText (preamble "(3/4, 1/8)" ++ folds)) >>= moveOf 2
      record <- right (runText (preamble "(3/8, 7/8)" ++ folds)) >>= moveOf 2
      creases record `shouldBe` creases clear
      expected <- shown clear
      actual <- shown record
      length actual `shouldBe` length expected
      maximum [abs d | (V3 a b c, V3 x y z) <- zip expected actual, d <- [a - x, b - y, c - z]] `shouldSatisfy` (< 1e-9)

  -- Thirteen refolds where a fold on the flat sheet takes nine: two by the
  -- runner, before and after the layer order is carried, and three inside
  -- the library, which checks each fold it is handed, less the one the flat
  -- sheet's creasing takes. Red if the library's were left out of the cost.
  it "counts the refolds the creasing and the carrying make" $ do
    run <- right (onTriangle ["fold in front corner north-east to centre"])
    flat <- moveOf 1 run
    through <- moveOf 2 run
    recordCost flat `shouldBe` StepCost 1 9
    recordCost through `shouldBe` StepCost 1 13

  -- The words that choose layers are later slices of M4. Red if one were
  -- read as the flap containing the seed.
  it "still refuses the words that choose layers" $
    forM_ ["all layers", "top flap", "top 2 layers"] $ \words' ->
      case onTriangle ["fold in front corner north-east to centre " <> words'] of
        Left (StepRefused 2 _ _ (MoveNotRunYet what)) -> what `shouldBe` "choosing which layers to fold"
        other -> expectationFailure ("expected " <> T.unpack words' <> " refused as not run yet, got " <> outcome other)
  where
    triangle = ["fold in front corner north-west to corner south-east"]
    quarter = ["fold in front edge west to edge east", "fold in front edge north to edge south"]
    -- Anchored in the sheet's south-east, on paper none of these folds
    -- moves, so the model is held from the same face throughout.
    preamble anchor = ["foldseq 1", "title \"A fold through layers\"", "sheet square", "anchor " <> anchor]
    steps moves = ["step { " <> move <> " }" | move <- moves]
    onSquare moves = runText (preamble "(3/4, 1/8)" ++ steps moves)
    onTriangle moves = onSquare (triangle ++ moves)

runText :: [Text] -> Either SequenceError Run
runText source = parseSequence "through.foldseq" (T.unlines source) >>= checkSequence >>= runSequence defaultRunSettings M.empty . elaborate

-- | The one record a step made.
moveOf :: Int -> Run -> IO MoveRecord
moveOf step run = case [r | r <- runRecords run, recordStep r == step] of
  [record] -> pure record
  records -> fail ("expected one record at step " <> show step <> ", got " <> show (length records))

lastOf :: Run -> IO MoveRecord
lastOf run = case reverse (runRecords run) of
  record : _ -> pure record
  [] -> fail "the run made no record"

-- | A record's new creases, each as its two ends on the sheet and its
-- letter, the ends and then the creases in order, and every number rounded
-- to a billionth: the same crease worked out through two layers differs in
-- its sixteenth digit.
creases :: MoveRecord -> [((V2, V2), Assignment)]
creases record = sortOn (\((a, b), _) -> (key a, key b)) [(if key a <= key b then (a, b) else (b, a), letter) | (MaterialSegment (MaterialPoint p) (MaterialPoint q), _, letter) <- recordNewCreases record, let a = rounded p, let b = rounded q]
  where
    key (V2 x y) = (x, y)
    rounded (V2 x y) = V2 (grid x) (grid y)
    grid v = fromIntegral (round (v * 1e9) :: Integer) / 1e9

-- | Where the paper is after a record's move, as the reader is shown it,
-- vertex by vertex.
shown :: MoveRecord -> IO [V3]
shown record = map (applyRigid (snd (recordPresentation record) `Rigid.after` snd (recordPlacement record))) <$> right (frameVertices (surfaceFrame (recordAfter record)))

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
