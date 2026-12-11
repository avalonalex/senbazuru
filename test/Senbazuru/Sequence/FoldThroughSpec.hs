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
import Senbazuru.Origami.ThroughLayers (SelectLayersError (..))
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (MoveFailure (..), SelectionError (..), SequenceError (..), refusalKindOf)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (MaterialPoint (..), MaterialSegment (..), MoveRecord, Run (..), StepCost (..), recordAfter, recordAnchor, recordAngles, recordCost, recordHinge, recordMoving, recordNewCreases, recordPlacement, recordPresentation, recordStep)
import Senbazuru.Sequence.Run
import Senbazuru.Sequence.Syntax (RefusalKind (..))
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
    -- way is open, and each is refused as covered, naming a face in the
    -- way (02 §6.3, step 4; owner decision 101). Before that decision the
    -- flap containing a seed was not asked what covers it, and the same two
    -- turns were stopped later, by the layer order where the turn starts.
    -- Red if a flap chosen by its seed were not asked, or if the layer
    -- order were not carried across the new crease, since with nothing said
    -- about the layers around it the corner is covered by nothing.
    it "stops a middle layer turning through the layers around it, as covered" $
      forM_ ["in front", "behind"] $ \sense ->
        case onSquare (quarter ++ ["fold " <> sense <> " corner south-west to (3/4, 1/4)"]) of
          Left err@(StepRefused 3 _ _ (SelectLayersRefused _)) -> (sense, refusalKindOf err) `shouldBe` (sense, Just (RefusalKind "FlapCovered"))
          other -> expectationFailure (T.unpack sense <> ": expected the turn refused as covered, got " <> outcome other)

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

  -- The words that choose layers by counting them: @top layer@, @top N
  -- layers@ and @top flap@. Every one starts from __the half__: @edge west
  -- to edge east@ lays the left half on the right, top side down, so the
  -- paper lies over x from 1/2 to 1 in two layers. The lower layer is the
  -- sheet's east half, where it always was. The upper layer is the west
  -- half mirrored, so the sheet's x = 0.1 lies at x = 0.9. The two are
  -- joined by the fold at x = 1/2 and lie loose at x = 1.
  --
  -- With a layer word, @moving P@ says only which side of the line moves
  -- (owner decision 99). Every P here is on the lower layer.
  describe "the words that count layers" $ do
    -- Near the loose edges, at x = 0.9, the upper layer's strip turns by
    -- itself. P, at (0.95, 0.3), is on the lower layer, which stays whole:
    -- the one crease is the upper layer's, at the sheet's x = 0.1, and a
    -- mountain there since that layer lies top side down. Red if the word
    -- were dropped and the flap holding P folded, a valley at x = 0.9; if
    -- layers were counted from behind; if the covered check asked about
    -- the side turned away from, which refuses this.
    forM_ ["top layer", "top 1 layers", "top flap"] $ \word ->
      it ("creases and turns the upper layer alone, whichever layer the seed is on: " <> T.unpack word) $ do
        run <- right (onHalf ["fold in front " <> loose <> " " <> word <> " moving (0.95, 0.3)"])
        record <- moveOf 2 run
        creases record `shouldBe` [((V2 0.1 0, V2 0.1 1), Mountain)]
        length (facesVertices (surfaceFrame (recordAfter record))) `shouldBe` 3
        -- The strip lands on the upper layer: the sheet's west edge, which
        -- lay at x = 1, is now at x = 0.8, and the sheet's east edge has
        -- not moved. Corner south-west is vertex 0 and south-east vertex 1.
        landed <- right (frameVertices (surfaceFrame (recordAfter record)))
        [(grid x, grid y) | V3 x y _ <- take 2 landed] `shouldBe` [(0.8, 0), (1, 0)]

    -- A record keeps a point for the paper that moved, and @unfold@ finds
    -- that paper again by it. P is on paper that stayed, so the point kept
    -- is one inside the strip, left of the sheet's x = 0.1. Red if the
    -- record kept P.
    it "keeps a point inside the paper that moved, not the seed" $ do
      run <- right (onHalf ["fold in front " <> loose <> " top layer moving (0.95, 0.3)"])
      record <- moveOf 2 run
      [x < 0.1 | (MaterialPoint (V2 x _), _) <- recordMoving record] `shouldBe` [True]

    -- Red if the record of a counted fold could not be turned back: the
    -- sheet's west edge returns to x = 1.
    it "unfolds a fold of the top layer" $ do
      run <- right (runText (preamble "(3/4, 1/8)" ++ ["step { fold in front edge west to edge east }", "step c { fold in front " <> loose <> " top layer moving (0.95, 0.3) }", "step { unfold c }"]))
      record <- lastOf run
      landed <- right (frameVertices (surfaceFrame (recordAfter record)))
      [(grid x, grid y) | V3 x y _ <- take 1 landed] `shouldBe` [(1, 0)]

    -- Anchored on the strip that turns, at the sheet's (0.05, 0.5), the
    -- fold re-anchors and takes the moving paper afresh. Red if the
    -- creases just drawn were lost to that second asking: the model must
    -- stand where it stood.
    it "turns the same paper when the anchor is on the strip that moves" $ do
      let folds = ["step { fold in front edge west to edge east }", "step { fold in front " <> loose <> " top layer moving (0.95, 0.3) }"]
      clear <- right (runText (preamble "(3/4, 1/8)" ++ folds)) >>= moveOf 2
      record <- right (runText (preamble "(1/20, 1/2)" ++ folds)) >>= moveOf 2
      creases record `shouldBe` creases clear
      expected <- shown clear
      actual <- shown record
      maximum [abs d | (V3 a b c, V3 x y z) <- zip expected actual, d <- [a - x, b - y, c - z]] `shouldSatisfy` (< 1e-9)

    -- An alignment fold's first argument names the side as @moving P@
    -- does. Edge east is the lower layer's, which stays; laid on the line
    -- x = 0.8 the fold line is x = 0.9, and the upper layer's strip turns
    -- as above. Red if the side were read from the point a record keeps
    -- for an edge, inside the face beside it: that face is left whole
    -- here, and its middle is on the far side of the line.
    it "reads the side from an edge named first, though the edge's own layer stays" $ do
      record <- right (onHalf ["fold in front edge east to [(0.8, 0), (0.8, 1)] top layer"]) >>= moveOf 2
      creases record `shouldBe` [((V2 0.1 0, V2 0.1 1), Mountain)]

    -- Near the fold, at x = 0.6, the upper layer's strip is joined to the
    -- lower layer's through the fold, so one layer cannot turn alone and
    -- the fewest that can is both: one piece of paper, creased at the
    -- sheet's x = 0.4 and x = 0.6. Red if a count were not asked whether
    -- it is still joined to paper that stays, or if top flap took one
    -- layer whatever it is joined to.
    it "refuses one layer joined to the next through a fold" $
      case onHalf ["fold in front " <> joined <> " top layer moving (0.55, 0.3)"] of
        Left (StepRefused 2 _ _ (SelectLayersRefused SelectionCoupled {})) -> pure ()
        other -> expectationFailure ("expected a coupled selection, got " <> outcome other)
    it "takes for top flap the fewest layers that turn by themselves" $ do
      run <- right (onHalf ["fold in front " <> joined <> " top flap moving (0.55, 0.3)"])
      record <- moveOf 2 run
      creases record `shouldBe` [((V2 0.4 0, V2 0.4 1), Mountain), ((V2 0.6 0, V2 0.6 1), Valley)]
      plain <- right (onHalf ["fold in front " <> joined <> " moving (0.55, 0.3)"]) >>= moveOf 2
      creases record `shouldBe` creases plain

    -- Layers are counted from the reader and @behind@ turns away from the
    -- reader, through the lower layer (owner decision 94). Red if what
    -- covers the chosen layers were not asked, or asked about the side in
    -- front.
    it "refuses the top layer folded behind, through the layer under it" $
      case onHalf ["fold behind " <> loose <> " top layer moving (0.95, 0.3)"] of
        Left (StepRefused 2 _ _ (SelectLayersRefused FlapCovered {})) -> pure ()
        other -> expectationFailure ("expected the flap covered, got " <> outcome other)

    -- Both layers at the loose edges are two strips joined to each other
    -- nowhere on the moving side, and one turn carries one piece (owner
    -- decision 98). Red if the first piece found were turned and the other
    -- left creased and lying flat.
    it "refuses layers that move as two separate pieces, saying how many" $
      case onHalf ["fold in front " <> loose <> " top 2 layers moving (0.95, 0.3)"] of
        Left (StepRefused 2 _ _ (MoveNotRunYet what)) -> what `shouldBe` "layers that move as 2 separate pieces of paper, which one turn does not carry together yet,"
        other -> expectationFailure ("expected two pieces refused as not run yet, got " <> outcome other)

    -- The word needs a side, as a fold with no word does. Red if a layer
    -- word were let through with no seed.
    it "asks which side moves when a counted fold does not say" $
      case onHalf ["fold in front " <> loose <> " top flap"] of
        -- Corners south-west and south-east both lie on the loose side,
        -- and beside a word they are one fold, so one is offered; the
        -- other seed is on the fold's side, where top flap is both layers.
        -- Red if a seed were offered for each flap of the paper cut
        -- through every layer, which offers both corners.
        Left (StepRefused 2 _ _ (Selecting (SeedMissing offered))) -> offered `shouldBe` ["corner south-west", "(3/10, 1/2)"]
        other -> expectationFailure ("expected a missing seed, got " <> outcome other)

    -- A count reads layers where the line passes through the inside of a
    -- face. Pre-creased at the sheet's x = 1/4 and x = 3/4 and then folded
    -- in half, the paper has a crease in both layers along x = 3/4, and
    -- the line there crosses no face. Red if such a line were passed as
    -- needing no crease and the word never asked.
    it "refuses to count layers along a crease both layers have" $
      case onSquare ["pre-crease in front [(1/4, 0), (1/4, 1)] moving (1/8, 1/2)", "pre-crease in front [(3/4, 0), (3/4, 1)] moving (7/8, 1/2)", "fold in front edge west to edge east", "fold in front [(3/4, 0), (3/4, 1)] top layer moving (7/8, 1/4)"] of
        Left (StepRefused 4 _ _ (SelectLayersRefused LineAlongACrease {})) -> pure ()
        other -> expectationFailure ("expected a line along a crease, got " <> outcome other)

    -- The flat sheet is one layer whatever the word, so a counted fold
    -- there runs as the same fold with no word: here about a crease the
    -- sheet has, which on folded paper is the refusal above. Red if the
    -- word were asked on paper with nothing folded.
    it "runs a counted fold on the flat sheet as the fold with no word" $ do
      let along word = onSquare ["pre-crease in front [(1/2, 0), (1/2, 1)] moving (1/4, 1/2)", "fold in front [(1/2, 0), (1/2, 1)] " <> word <> "moving (1/4, 1/4)"]
      plain <- right (along "") >>= moveOf 2 >>= shown
      forM_ ["top layer ", "top flap ", "top 3 layers ", "all layers "] $ \word -> do
        counted <- right (along word) >>= moveOf 2 >>= shown
        counted `shouldBe` plain
  -- @all layers@ counts nothing: it creases every layer the line crosses,
  -- and the paper beside every crease along the line, on the side named,
  -- turns. The half is the one above: the left half laid on the right, two
  -- layers over x from 1/2 to 1, joined by the fold at x = 1/2.
  describe "all layers" $ do
    -- Near the fold both layers' strips are one piece, joined through the
    -- fold: creased at the sheet's x = 0.6 and x = 0.4, as top flap finds
    -- there by trying counts. Red if all layers were refused.
    it "creases both layers and turns them where they are one piece" $ do
      record <- right (onHalf ["fold in front " <> joined <> " all layers moving (0.55, 0.3)"]) >>= moveOf 2
      creases record `shouldBe` [((V2 0.4 0, V2 0.4 1), Mountain), ((V2 0.6 0, V2 0.6 1), Valley)]
      flap <- right (onHalf ["fold in front " <> joined <> " top flap moving (0.55, 0.3)"]) >>= moveOf 2
      shownAll <- shown record
      shownFlap <- shown flap
      shownAll `shouldBe` shownFlap

    -- Nothing that stays lies over paper that is all of the paper, so every
    -- layer may turn behind where a count may not. The letters are the
    -- other ones. The covered check has nothing to refuse while every
    -- face under the line is chosen, so this is red only if fewer were.
    it "turns every layer behind" $ do
      record <- right (onHalf ["fold behind " <> joined <> " all layers moving (0.55, 0.3)"]) >>= moveOf 2
      creases record `shouldBe` [((V2 0.4 0, V2 0.4 1), Valley), ((V2 0.6 0, V2 0.6 1), Mountain)]

    -- Corner north-west of the upper layer lies at (1, 1). With no word
    -- the fold moves the flap holding it, the upper layer's corner alone,
    -- and creases that layer. With all layers the lower layer's corner is
    -- creased too, and the two corners are joined nowhere: two pieces,
    -- which one turn does not carry (owner decision 98). Red if the word
    -- were read as the flap containing the seed.
    it "takes the layers the seed's flap leaves alone, and refuses the two pieces they make" $ do
      plain <- right (onHalf ["fold in front corner north-west to (3/4, 3/4)"]) >>= moveOf 2
      length (creases plain) `shouldBe` 1
      case onHalf ["fold in front corner north-west to (3/4, 3/4) all layers"] of
        Left (StepRefused 2 _ _ (MoveNotRunYet what)) -> what `shouldBe` "layers that move as 2 separate pieces of paper, which one turn does not carry together yet,"
        other -> expectationFailure ("expected two pieces refused as not run yet, got " <> outcome other)

    -- Pre-creased at the sheet's x = 1/4 and then folded in half, the upper
    -- layer has a crease along x = 3/4 and the lower layer has none. Only
    -- the lower layer is creased, and the hinge is both: the new crease
    -- and the pre-crease. A count is refused on this line (owner decision
    -- 93); all layers counts nothing. Red if a layer with its crease
    -- already were chosen again, which is refused as paper that stays.
    it "creases the layer that has no crease along the line and hinges on both" $ do
      record <- right (onSquare ["pre-crease in front [(1/4, 0), (1/4, 1)] moving (1/8, 1/2)", "fold in front edge west to edge east", "fold in front [(3/4, 0), (3/4, 1)] all layers moving (0.6, 1/4)"]) >>= moveOf 3
      creases record `shouldBe` [((V2 0.75 0, V2 0.75 1), Valley)]
      sort [(grid x, grid u) | (MaterialSegment (MaterialPoint (V2 x _)) (MaterialPoint (V2 u _)), _) <- recordHinge record] `shouldBe` [(0.25, 0.25), (0.75, 0.75)]

    -- With both layers pre-creased the line crosses no face and nothing is
    -- drawn. The paper that turns is the paper beside the creases already
    -- there. Red if it were looked for beside new creases only: there are
    -- none, and nothing would be chosen.
    it "folds about creases every layer already has, drawing nothing" $ do
      record <- right (onSquare ["pre-crease in front [(1/4, 0), (1/4, 1)] moving (1/8, 1/2)", "pre-crease in front [(3/4, 0), (3/4, 1)] moving (7/8, 1/2)", "fold in front edge west to edge east", "fold in front [(3/4, 0), (3/4, 1)] all layers moving (0.6, 1/4)"]) >>= moveOf 4
      creases record `shouldBe` []
      sort [(grid x, grid u) | (MaterialSegment (MaterialPoint (V2 x _)) (MaterialPoint (V2 u _)), _) <- recordHinge record] `shouldBe` [(0.25, 0.25), (0.75, 0.75)]

    -- Fold the upper layer's loose strip over along x = 3/4: it lies left
    -- of that line on the upper layer, joined to it by a crease on the
    -- line. Every layer left of the line is then one piece, the strip
    -- included, and turns about the one crease the lower layer gets. Red
    -- if the strip's crease were taken for a hinge and cut, which makes two
    -- pieces of the one.
    it "turns as one piece paper joined by a crease that lies on the line" $ do
      record <- right (runText (preamble "(7/8, 1/8)" ++ steps ["fold in front edge west to edge east", "fold in front [(3/4, 0), (3/4, 1)] top layer moving (1/8, 1/2)", "fold in front [(3/4, 0), (3/4, 1)] all layers moving (0.6, 0.3)"])) >>= moveOf 3
      creases record `shouldBe` [((V2 0.75 0, V2 0.75 1), Valley)]
      [(grid x, grid u) | (MaterialSegment (MaterialPoint (V2 x _)) (MaterialPoint (V2 u _)), _) <- recordHinge record] `shouldBe` [(0.75, 0.75)]

    -- Red if all layers were let through with no side named.
    it "asks which side moves" $
      case onHalf ["fold in front " <> joined <> " all layers"] of
        Left (StepRefused 2 _ _ (Selecting SeedMissing {})) -> pure ()
        other -> expectationFailure ("expected a missing seed, got " <> outcome other)
  where
    triangle = ["fold in front corner north-west to corner south-east"]
    quarter = ["fold in front edge west to edge east", "fold in front edge north to edge south"]
    -- Anchored in the sheet's south-east, on paper none of these folds
    -- moves, so the model is held from the same face throughout.
    preamble anchor = ["foldseq 1", "title \"A fold through layers\"", "sheet square", "anchor " <> anchor]
    steps moves = ["step { " <> move <> " }" | move <- moves]
    onSquare moves = runText (preamble "(3/4, 1/8)" ++ steps moves)
    onTriangle moves = onSquare (triangle ++ moves)
    onHalf moves = onSquare ("fold in front edge west to edge east" : moves)
    -- Two lines across the half: near its loose edges and near its fold.
    loose = "[(0.9, 0), (0.9, 1)]"
    joined = "[(0.6, 0), (0.6, 1)]"
    grid v = fromIntegral (round (v * 1e9 :: Double) :: Integer) / 1e9 :: Double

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
