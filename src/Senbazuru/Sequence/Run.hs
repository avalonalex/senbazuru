-- |
-- Module      : Senbazuru.Sequence.Run
-- Description : Running a fold sequence: the state it threads from move to move, and where that state starts.
--
-- A run performs a checked sequence one move at a time. Between moves it
-- holds a /fold state/ (see docs/glossary.md, "Fold sequences"): the paper as
-- the next move will find it. A finished run hands back move records
-- ("Senbazuru.Sequence.Record") and never the state itself, so no reader of a
-- run can come to depend on how the runner keeps its paper. 'FoldState' is
-- opaque for the same reason.
--
-- 'sheetState' turns a sheet, a file's key frame, into the state a run begins
-- from, and 'runSequence' runs a checked, elaborated sequence from there. So
-- far it makes @fold@, along creases the paper already has or along a line
-- where none runs yet, through the layers of folded paper if the paper is
-- folded, its line given by points, by an
-- edge, through a point at right angles to a line, by laying one line onto
-- another or as @hinge of NAME@; @pre-crease@, the same fold checked and laid
-- flat again, which leaves its crease and one record; @unfold@; @turn over@,
-- which moves no paper and shows the model from its other side; @rotate@ by
-- eighths of a turn, which turns the model on the page, the same side up;
-- @anchor P@, which holds other paper still from then on and moves none;
-- @mark A = P@, which pins the point of paper P names on the sheet and moves
-- none; @repeat@, the named steps over again, mirrored or turned if it says
-- so; @checkpoint@, which replaces the paper with a file's ('loadCheckpoint');
-- and @expect refused@. Every other move is refused as not run yet,
-- naming itself, rather than skipped.
--
-- An @expect refused K { move }@ runs its move against the current state and
-- requires a refusal of kind K ('Senbazuru.Sequence.Error.refusalKindOf'). It
-- leaves the state as it was and no record, since it moved no paper; the run
-- keeps the outcome. A move that is made instead, or refused as another kind,
-- refuses the run. A refusal with no kind is passed on as itself: a move not
-- run yet, which says nothing about the paper, and a refusal that is not one
-- of the paper (owner decision 49), such as a turn of 400 degrees.
--
-- == A fold, move by move
--
-- 1. Fold the working pattern from its angles, and name paper on the result
--    ("Senbazuru.Sequence.Resolve"): the fold line where the paper now lies,
--    the creases along it, and the seed, which is @moving P@ or, for an
--    alignment fold such as @P to Q@, its first point. Where the line crosses
--    paper with no crease, crease it there first, at rest, and name paper
--    again ('creaseAcross'): all of it on the flat sheet, and on folded
--    paper only the layers that move, which are the flap containing the
--    seed. The layers under them are crossed and left as they are.
--    A step's moves that each need a new crease on paper lying flat have
--    them drawn together, in one call, before the first of them turns
--    ('creaseTogether'): a run of pre-creases, and the fold after them.
--    Each then finds its creases drawn. That is a saving and nothing else:
--    if it cannot be done the moves are made one at a time.
-- 2. Take the flap containing the seed, and the creases along the line that
--    border it, as the hinge. If the flap holds the anchor's face, which
--    folding holds still, re-anchor first ('reanchor'), carry the fold line
--    onto the fold held from the new face ('carryLine'), and take the flap
--    afresh there. The line is named once, on the paper as it was before
--    the move. Named again after the move's own crease, a typed point would
--    be measured for a near miss against the vertices that crease added,
--    which the author never saw, and whether a fold ran would depend on the
--    anchor.
-- 3. Turn @valley@ or @mountain@ into a direction from the reader's side:
--    @valley@ is in front, towards the reader, which is +z on the paper as
--    folded while the model is shown as it lies, and -z once the display
--    turns it over: with the white side up, or held from a face lying face
--    down.
-- 4. Check the turn over its whole path ("Senbazuru.Origami.Flap"), and make
--    the move's record from the checked turn.
-- 5. Hand on: write the accepted angles and layer orders onto the working
--    pattern, never the folded coordinates, fold it afresh, and check that
--    the paper landed where the checked turn left it. A rigid jump between
--    two individually checked moves would otherwise pass unseen.
--
-- An @unfold@ reuses each named move's recorded hinge and seed, last move
-- first, and turns its hinge back by that move's change of angle. A record
-- numbers its edges and faces as the paper was then, and a later move may
-- have creased the paper since, which renumbers them; so the hinge is found
-- again by its vertices, which creasing never renumbers, and the moving side
-- by which way the faces run along it ('piecesNow', 'movingSideNow'), as is
-- the crease @hinge of NAME@ names. A turn back that carries the anchor's
-- face re-anchors as a fold does, which happens when a later move
-- re-anchored onto the paper this one moved. It is
-- refused if a later move changed one of those creases, and skips a move
-- whose creases all lie flat already. One that turns back several moves makes
-- a record for each, all at the unfold's own step and move, in the order it
-- turned them.
--
-- == Not yet
--
-- Refused as not run yet: @L1 to L2@ between lines other than an edge
-- and @[P, Q]@; a layer word, @all layers@, @top N layers@ or @top flap@,
-- where the layers it takes move as several separate pieces of paper,
-- since "Senbazuru.Origami.Flap" turns one piece (owner decision 98); a
-- @mark@'s @in face containing@, which only a point measured where the
-- paper is now needs; a @repeat@ of a step that
-- holds a @mark@, and a mirrored or turned one of a step that holds a
-- @repeat@ ('repeatSteps'); and every move but @fold@, @pre-crease@,
-- @unfold@, @turn over@, @rotate@, @anchor@, @mark@ and @repeat@.
--
-- A re-anchoring onto a face that does not lie flat is refused as
-- @ReanchorNotFlat@ (PRDs\/02-language-semantics.md, §2.3), since then no
-- side of the model faces the reader. A fold never meets it, because paper
-- is named only on a flat state; an unfold can, once a later fold has stood
-- up the paper beside the hinge it turns back.
--
-- == A repeat is its steps, told again
--
-- @repeat c1 turned 1\/4 about centre@ is not a move of its own kind. The
-- run takes the moves of step @c1@, carries each under the quarter turn
-- ("Senbazuru.Sequence.Repeat" says how a name is carried), and makes them
-- with the code that makes any move, so a copy is refused by what would
-- refuse it written out. Two things are asked beyond that, and each is
-- refused as @RepeatNotSymmetric@: the mirror or turn has to carry the
-- sheet's outline onto itself, and each step's copy has to have folded the
-- image of the creases the step folded. The second looks redundant once the
-- names are carried, and is not: @unfold c1@ and @hinge of c1@ name a step,
-- which no turn of the sheet moves.
--
-- The copies are moves of the repeat's own step: their records sit there, a
-- later @unfold@ of that step turns back all of them, and they are held to
-- its one figure, below.
--
-- == One figure a step
--
-- A step's moves are all drawn on one /figure/, the state the step starts
-- from (decisions D22), so a page can draw each move's arrow there only if
-- the move's paper is where that figure shows it. A move after the step's
-- first is refused as @MoveLeavesFigure@ if an earlier move of the step left
-- any of the paper it turns somewhere else. A pre-crease puts its paper
-- back, so the crane's two diagonal pre-creases share a figure; the
-- blintz's four corners turn four triangles no other corner moves, so they
-- do too; the helmet's diagonal and then a corner of the doubled triangle do
-- not. The paper is found by where it lay on the sheet, never by face id,
-- since creasing and re-anchoring renumber faces ('leavesFigure').
--
-- A step may end with one turn-over or rotate, and go on after none (owner
-- decision 78): its figure shows the model as it was seen before the turn,
-- and an arrow drawn on it for a move made after would be on the side the
-- reader no longer sees. Any move after one is refused as
-- @MoveAfterPresentation@, decided by the moves' kinds, since a turn-over
-- moves no paper for the first rule to see.
--
-- == What a fold state holds
--
-- The /working pattern/: the sheet's crease pattern, cut at every crossing,
-- with its vertices in material coordinates, where the paper lay on the flat
-- sheet. Folding never changes those coordinates; a move changes only the
-- crease angles and the layer orders written on the pattern, and the pattern
-- is folded afresh from them. Folded coordinates fed back as material would
-- fold the paper a second time.
--
-- And the /anchor/: the point of paper that stays still while the rest of the
-- paper moves, so that a model does not wander across the page from one
-- picture to the next. It is a material point, not a face id, because ids do
-- not survive the cutting a new crease makes. Its face is the working
-- pattern's first, which folding holds where it lay on the sheet. A new
-- crease through the anchor moves it off the crease to a face the move holds
-- still (decisions C19), and a move that turns the anchor's paper moves it
-- to the paper beside the hinge that the move holds still (owner decision
-- 3): both are 'reanchor'. @anchor P@ moves it on demand, to P and the face
-- P lies strictly inside ('reanchorAt').
--
-- And the /placement/: where the model stands, a rigid motion from the paper
-- as folded. Re-anchoring changes which face folding holds still, which
-- moves the whole fold, and the placement takes that up, so the model stays
-- where it stood on the page. It is the identity until a run re-anchors onto
-- paper that had moved.
--
-- And the /presentation/: how the model is shown to the reader, a rigid
-- motion from where the model stands to where the reader sees it. A
-- turn-over or a rotate changes it and nothing else; no paper moves, and
-- every record's surfaces stay as folded. Each turns the model as shown,
-- about its middle as shown, so it is composed after the presentation it
-- changes: after a turn-over, @anticlockwise@ is anticlockwise as the reader
-- now sees the model, which seen from the coloured side is clockwise. The
-- placement and presentation together, the /display/, decide the /reader's
-- side/, which @valley@ and @mountain@ are read from, and the states a run
-- writes are displayed. The turns themselves, 'turnOverAbout' and
-- 'eighthTurnsAbout', are "Senbazuru.Sequence.Record"'s, so that a page
-- drawing a turn finds the line the run turned about by the same rule
-- ('presentationAxis'); this module exports 'turnOverAbout' on as well.
--
-- == How a sheet becomes a starting state
--
-- * __The key frame only.__ A sheet is the paper before any folding. A key
--   frame with no vertices belongs to a file of folded states, and one that
--   leaves the plane, or calls itself a folded form, is folded already; both
--   are refused.
-- * __Flat.__ Every crease starts at angle 0, whatever angle the file wrote:
--   @examples\/blintz-base.fold@ records its four corners folded in, and a
--   blintz sequence must not start already folded. A header that says
--   @start folded@ keeps the angles instead, as 'foldAnglesOf' reads them:
--   the file's own, or with none written -180 for a mountain and +180 for a
--   valley. Folded paper needs a layer order, and the header says which
--   ('chooseStacking').
-- * __Intent kept.__ A crease keeps the letter it was drawn with, M or V,
--   though it now lies flat. That departs from "a valley at angle 0 is not a
--   valley", on purpose: the library turns only an M, V or U crease, and a
--   later move needs to know which way a crease was made. It is safe because
--   folding reads angles before letters, and a crease at 0 orders no layers.
--   An F crease the file drew at a nonzero angle contradicts itself, since F
--   means unfolded, so its angle is believed: M below 0, V above. A U crease
--   stays U whatever its angle, since U says only that the direction is
--   undecided, and the runner must not invent a direction nobody gave.
-- * __Clean.__ Layer orders and unknown keys are dropped, since nothing has
--   been stacked yet. Faces are cut at crossings and traced where the file
--   has none, and every face's ring runs anticlockwise on the sheet, so that a
--   face's normal points the way the file's +z does.
-- * __The anchor, by default.__ The vertex mean, the average of the corners,
--   of the largest face, ties to the lowest and then the leftmost point, a
--   tie being close enough that rounding could have made the difference.
--   That face is put first, because folding holds its first face still. A
--   face that is not convex can have its vertex mean outside it or on its
--   outline, and then the anchor is the mean of its largest /ear/ instead: a
--   corner whose two neighbours are joined by a segment through the inside of
--   the face ('pointInside', owner decision 51). Re-anchoring chooses by the
--   same rule.
--
-- == The number that looks arbitrary
--
-- "Flat" for a crease's letter means within 'atRest', 1e-10 degrees, of 0:
-- the same threshold 'Senbazuru.Origami.Surface' uses to decide which creases
-- a bent surface keeps, so the two cannot disagree about a crease.
module Senbazuru.Sequence.Run
  ( -- * The state a run threads
    FoldState,
    workingPattern,
    stateAnchor,

    -- * Starting
    sheetState,
    squareSheet,

    -- * Running
    RunSettings (..),
    defaultRunSettings,
    runSequence,

    -- * Comparing two patterns of one sheet
    coveredBy,

    -- * The turn a turn-over makes, from "Senbazuru.Sequence.Record"
    turnOverAbout,
  )
where

import Control.Monad (foldM, forM, unless, when)
import Data.Bifunctor (first)
import Data.Either (isRight)
import Data.IntMap.Strict qualified as IM
import Data.List (maximumBy, nub, nubBy, sort, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isJust, listToMaybe)
import Data.Ord (comparing)
import Data.Set qualified as S
import Data.Text (Text)
import Senbazuru.Explain (explain, tshow)
import Senbazuru.Fold.Creasing (NewCreaseAngle (..), creaseAllAlongWith)
import Senbazuru.Fold.Crossings (withPlanarFaces)
import Senbazuru.Fold.Faces (sheetOf, tolerance, toleranceOf)
import Senbazuru.Fold.Query (FoldError (GaveUpStacking), FrameKind (..), atRest, edgeKey, frameKind, frameVertices, ringEdges)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..), boxFromPoints)
import Senbazuru.Geometry.Polygon (cross2, distanceToSegment, edges, insideRing, largestLowestLeftmost, pointInside, pointsInside, signedArea)
import Senbazuru.Geometry.Rigid (Rigid, applyRigid, identity, matApply, rigidLinear)
import Senbazuru.Geometry.Rigid qualified as Rigid
import Senbazuru.Geometry.V3 (V3 (..), hasRelief, modelSpan, zSpan)
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Flap (CheckedFlap, FlapError, Toward (..), checkFlap, prepareFlapAlong, prepareFlapToward)
import Senbazuru.Origami.Folding (Folded (..), FoldingError, foldAnglesOf, foldFrameWith)
import Senbazuru.Origami.HingeSweep (SweepSettings, defaultSweepSettings)
import Senbazuru.Origami.Stacking (Budget (..), Choice (..), StackingError (..), Stackings (..), defaultBudget, stackingOrders, stackingWhere, stateCount)
import Senbazuru.Origami.Surface (Sample (..), Surface, surfaceFrame, surfaceFromFolded, surfaceSamples)
import Senbazuru.Origami.ThroughLayers (Creased (..), Selector (..), Share (..), ThroughError (NoPaperUnderTheLine), carryOrders, creaseLayersThrough, foldLineAcross, selectLayers, uncoupled, uncovered)
import Senbazuru.Sequence.Elaborate (Core (..), CoreMove (..), Elaborated (..), ElaboratedStep (..), Origin (..))
import Senbazuru.Sequence.Error (FoldedBy (..), GivenRelation (..), HowMany (..), MoveFailure (..), OpenPair (..), Place (..), RepeatAsymmetry (..), ResolveProblem (..), SelectionError (..), SequenceError (..), SheetProblem (..), StackingChoiceError (..), refusalKindOf)
import Senbazuru.Sequence.Pretty (prettyLine, prettyMove, prettyPoint)
import Senbazuru.Sequence.Record hiding (PageAxis (..), Sense (..), Turning (..))
import Senbazuru.Sequence.Repeat (carriedMove, carryOf, joinedAlong, notRepeated, sheetLeaves, writtenAs)
import Senbazuru.Sequence.Resolve
import Senbazuru.Sequence.SheetLengths (inSheetLengths)
import Senbazuru.Sequence.Syntax (Amount (..), Header (..), Isometry, Layers (..), Line (..), Located (..), Name, PageAxis (..), Point, Relation (..), Sense (..), SheetSource (..), Side (..), StackingSpec (..), Start (..), Turning (..))

-- | The paper between two moves of a run: the working pattern and the anchor.
-- Opaque; the header says what each is and why.
data FoldState = FoldState
  { theWorking :: !Frame,
    theAnchor :: !MaterialPoint,
    -- | How the model is shown to the reader: the rigid motion from where the
    -- paper is folded to where the reader sees it, changed by a turn-over or
    -- a rotate and by nothing that folds (decisions D5). The reader's side
    -- follows from it ('frontOf').
    thePresentation :: !Rigid,
    -- | Where the anchor's face is placed: the rigid motion from the paper as
    -- folded, which folding computes with the anchor's face where it lay on
    -- the sheet, to where the model stands before it is presented (decisions
    -- D14). The identity until a move turns the anchor's paper and the run
    -- re-anchors onto paper that had moved ('reanchor').
    thePlacement :: !Rigid,
    -- | The working pattern folded. Between moves it is always there: the
    -- start folds it, and every move leaves the fold of the pattern it hands
    -- on, so the next move starts from that fold rather than folding the
    -- same pattern again. Inside a move, a change to the working pattern
    -- clears it until 'foldNow' folds it afresh.
    theFold :: !(Maybe Folded),
    -- | How many times the run has folded its working pattern afresh so
    -- far. 'foldNow' makes every such fold and counts it here, so a move's
    -- own refolds are the difference across it, and go in its record's cost.
    theRefolds :: !Int,
    -- | The sheet's faces in its own order, wound anticlockwise: the order
    -- an anchor named in the header reorders from, once, so that every face
    -- but the anchor's keeps the sheet's numbering.
    theSheetFaces :: ![[VertexId]],
    -- | The step and move of the last @checkpoint@, if there has been one.
    -- A checkpoint replaces the paper, so a record made before it numbers
    -- paper the run no longer holds, and an @unfold@ or a @hinge of@ must
    -- not read it.
    theLoadedAt :: !(Maybe (Int, Int))
  }
  deriving stock (Eq, Show)

-- | The reader's side: model +z of the model as shown (decisions D5),
-- measured on the paper as folded. It is the coloured side until the display
-- sends +z to -z, as a turn-over does, or a re-anchoring onto paper lying
-- face down; a valley fold sends its paper towards it.
frontOf :: FoldState -> Toward
frontOf state = case matApply (rigidLinear (displayOf state)) (V3 0 0 1) of
  V3 _ _ z | z < 0 -> TowardMinusZ
  _ -> TowardPlusZ

-- | How the paper as folded is shown: placed, then presented.
displayOf :: FoldState -> Rigid
displayOf state = thePresentation state `Rigid.after` thePlacement state

-- | Where a surface's vertices are, as folded.
surfacePositions :: Surface V2 -> [V3]
surfacePositions surface = [V3 x y (case rest of z : _ -> z; [] -> 0) | x : y : rest <- verticesCoords (surfaceFrame surface)]

-- | The working pattern: the sheet's creases cut at every crossing, its
-- vertices in material coordinates, the anchor's face first.
workingPattern :: FoldState -> Frame
workingPattern = theWorking

-- | The anchor: the point of paper that stays still.
stateAnchor :: FoldState -> MaterialPoint
stateAnchor = theAnchor

-- | The state a run starts from, given the file the header's @sheet@ names:
-- its key frame laid flat, with its creases' letters kept, its faces traced
-- and wound anticlockwise, and the anchor in the largest face ('anchorIn').
-- The header says why each.
sheetState :: FoldFile -> Either SheetProblem FoldState
sheetState = sheetStateWith (\letters _ -> Right (map (const 0) letters))

-- | 'sheetState' for a header that says @start folded@: the same paper,
-- anchor and letters, with every crease at the angle the file gives it
-- ('foldAnglesOf'), so the run starts from the model the file folds to. It
-- has no layer order yet; 'chooseStacking' gives it one.
foldedSheetState :: FoldFile -> Either SheetProblem FoldState
foldedSheetState = sheetStateWith (\_ planar -> first StartAnglesUnreadable (foldAnglesOf planar))

sheetStateWith :: ([Assignment] -> Frame -> Either SheetProblem [Double]) -> FoldFile -> Either SheetProblem FoldState
sheetStateWith startAngles file = do
  let key = keyFrame file
  points <- first SheetNotAPattern (frameVertices key)
  when (null points) (Left (SheetHasNoVertices (length (otherFrames file))))
  case frameKind (frameClasses key) points of
    FoldedForm -> Left (SheetAlreadyFolded (if hasRelief points then ByRelief (zSpan points) else ByClass))
    CreasePattern -> pure ()
  planar <- first SheetNotAPattern (withPlanarFaces key {faceOrders = [], frameExtras = mempty})
  material <- first SheetNotAPattern (IM.fromList . zip [0 ..] . map flat <$> frameVertices planar)
  room <- first SheetNotAPattern (tolerance <$> sheetOf planar)
  let ring = ringOn material
      faces = [if signedArea (ring face) < 0 then reverse face else face | face <- facesVertices planar]
  (index, anchor) <- case anchorIn room ring (zip [0 ..] faces) of
    Just found -> Right found
    Nothing
      | null faces -> Left SheetHasNoFaces
      | otherwise -> Left NoRoomForAnchor
  let angles = edgesFoldAngle planar
      letters = zipWith intent (edgesAssignment planar) (angles ++ repeat 0)
  startAt <- startAngles letters planar
  pure
    FoldState
      { theWorking =
          planar
            { edgesAssignment = letters,
              edgesFoldAngle = startAt,
              facesVertices = firstOf index faces
            },
        theAnchor = MaterialPoint anchor,
        thePresentation = identity,
        thePlacement = identity,
        theFold = Nothing,
        theRefolds = 0,
        theSheetFaces = faces,
        theLoadedAt = Nothing
      }
  where
    flat (V3 x y _) = V2 x y
    -- An F crease at an angle has its angle believed; every other letter is
    -- kept as drawn, U included.
    intent letter angle = case letter of
      Flat
        | angle < negate atRest -> Mountain
        | angle > atRest -> Valley
      _ -> letter

-- | Where the anchor goes among the faces given, numbered: in the largest,
-- at the point 'pointInside' gives it, which is the face's vertex mean when
-- that is inside it, and among faces of one area in the one whose point is
-- lowest and then leftmost ('largestLowestLeftmost'). A tie is a billionth of
-- the largest area, or the sheet's own tolerance in a height or a distance
-- across, so that a rounding error cannot decide one. A face 'pointInside'
-- finds no point in is passed over. 'Nothing' if every face is passed over,
-- or there are none.
anchorIn :: Double -> ([VertexId] -> [V2]) -> [(Int, [VertexId])] -> Maybe (Int, V2)
anchorIn room ring faces =
  (\(i, _, at) -> (i, at)) <$> largestLowestLeftmost room (pointsInside room [(i, ring face) | (i, face) <- faces])

-- | The list with its @i@th item moved to the front: the anchor's face put
-- first, since folding holds its first face still.
firstOf :: Int -> [a] -> [a]
firstOf i xs = [x | (j, x) <- zip [0 ..] xs, j == i] ++ [x | (j, x) <- zip [0 ..] xs, j /= i]

-- | The sheet @sheet square@ names: the unit square, its four corners
-- anticlockwise from the origin, four border edges and one face.
squareSheet :: FoldFile
squareSheet =
  FoldFile
    { fileSpec = Just 1.2,
      fileCreator = Nothing,
      fileAuthor = Nothing,
      fileTitle = Nothing,
      fileDescription = Nothing,
      fileClasses = [],
      keyFrame =
        emptyFrame
          { frameClasses = ["creasePattern"],
            verticesCoords = [[0, 0], [1, 0], [1, 1], [0, 1]],
            edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 3), (3, 0)]],
            edgesAssignment = replicate 4 Border,
            facesVertices = [map VertexId [0, 1, 2, 3]]
          },
      otherFrames = []
    }

-- | How a run checks its moves.
data RunSettings = RunSettings
  { -- | How finely a turn's path is checked ("Senbazuru.Origami.HingeSweep").
    runSweep :: !SweepSettings,
    -- | How near a vertex, in sheet lengths, a typed point is refused as a
    -- near miss: 1e-3 by owner decision 2.
    runNearMissBand :: !Double,
    -- | How hard the layer solver may look before giving up, @--layer-budget@.
    -- Every entry point that can reach the solver takes it (AGENTS.md); no
    -- move solves a stacking yet, so it waits here for the first that does,
    -- choosing among layer orders at milestone M4.
    runBudget :: !Budget
  }

-- | The settings a run uses unless told otherwise.
defaultRunSettings :: RunSettings
defaultRunSettings = RunSettings defaultSweepSettings 1e-3 defaultBudget

-- | Run a checked, elaborated sequence against its sheet, handed over keyed by
-- the path the header writes, and give back a record for each move. Pure:
-- the caller reads the files. The first move refused ends the run, and no
-- part of a refused run comes back.
runSequence :: RunSettings -> Map FilePath FoldFile -> Elaborated -> Either SequenceError Run
runSequence settings sheets elaborated = do
  let header = elaboratedHeader elaborated
  (start, startSurface) <- startOf settings sheets header
  let numbered = zip [1 ..] (elaboratedSteps elaborated)
      told = Told (IM.fromList numbered) (M.fromList [(name, n) | (n, step) <- numbered, Just name <- [elaboratedName step]]) [] sheets
      go progress = \case
        [] -> Right (progress, Nothing)
        step : rest ->
          runStep settings told progress step >>= \case
            Going next -> go next rest
            Stopped at stop -> Right (at, Just stop)
  (Progress _ made _ expected _ outcomes, stop) <- go (Progress start [] M.empty [] startSurface []) numbered
  pure
    Run
      { runTitle = hTitle header,
        runStart = startSurface,
        runStartPresentation = thePresentation start,
        runSteps = reverse outcomes,
        runRecords = reverse made,
        runExpected = reverse expected,
        runClosing = hClosing header,
        runStop = stop
      }

-- | A run so far: the state, the records made (latest first), each named
-- step's records for a later @unfold@ or @hinge of@, the refusals expected
-- and got (latest first), the surface the paper is at, and each finished
-- step's outcome (latest first).
data Progress = Progress !FoldState ![MoveRecord] !(Map Name [MoveRecord]) ![ExpectedRefusal] !(Surface V2) ![StepOutcome]

-- | What a @repeat@ reaches back to: every step of the sequence by its
-- number, as the run performs it; each named step's number; and the records
-- of the steps finished so far, earliest first. The first two are the
-- sequence's and never change. A step's moves are kept beside its records
-- because a record says what a move did and not what it was told, and a
-- repeat has to tell the moves again.
data Told = Told
  { toldSteps :: !(IM.IntMap ElaboratedStep),
    toldNumbers :: !(Map Name Int),
    toldRecords :: [MoveRecord],
    -- | Every file the run was handed, by the path the source wrote: a
    -- @checkpoint@ finds its paper here. The sequence's too, and it never
    -- changes.
    toldFiles :: !(Map FilePath FoldFile)
  }

-- | The state the header describes: its sheet, laid flat, anchored at its
-- @anchor@ point or by default, with its side up; and that state as a
-- surface, state 0 of what the run writes.
startOf :: RunSettings -> Map FilePath FoldFile -> Header -> Either SequenceError (FoldState, Surface V2)
startOf settings sheets header = do
  let Located at source = hSheet header
      path = case source of
        UnitSquare -> "square"
        SheetFile written -> written
      refuse = Left . SheetRefused at path
  file <- case source of
    UnitSquare -> Right squareSheet
    SheetFile written -> maybe (refuse SheetNotLoaded) Right (M.lookup written sheets)
  let Located startAt begin = hStart header
  laid <- first (SheetRefused at path) $ case begin of
    StartFlat -> sheetState file
    StartFolded _ -> foldedSheetState file
  anchored <- case hAnchor header of
    Nothing -> Right laid
    Just (Located anchorAt point) -> do
      (folding, folded) <- first (SheetRefused at path . SheetDoesNotFold) (foldNow laid)
      let refuseAnchor = ResolveRefused InHeader anchorAt (prettyPoint point)
      flat <- first refuseAnchor (flatState folded)
      m <- first refuseAnchor (materialPoint flat point)
      FaceId face <- first refuseAnchor (regionFace flat m)
      -- The face is found in the default anchor's order; it goes first, and
      -- the rest follow in the sheet's own order, so that the default's
      -- reordering does not linger in them.
      let chosen = take 1 (drop face (facesVertices (theWorking laid)))
      Right folding {theWorking = (theWorking laid) {facesVertices = chosen ++ filter (`notElem` chosen) (theSheetFaces laid)}, theAnchor = MaterialPoint m, theFold = Nothing}
  -- Folded paper has layers, and the header says which order they lie in.
  stacked <- case begin of
    StartFlat -> Right anchored
    StartFolded spec -> chooseStacking settings (SheetRefused at path . SheetDoesNotFold) (SheetRefused at path . StartStackingRefused) (ResolveRefused InHeader startAt) (hSide header) spec anchored
  (started, folded) <- first (SheetRefused at path . SheetDoesNotFold) (foldNow stacked)
  surface <- first (SheetRefused at path . SheetNoSurface) (surfaceFromFolded folded)
  -- White side up starts with a turn-over left-right (G3), about the sheet's
  -- own middle as every turn-over is.
  let shown = case hSide header of
        WhiteUp -> turnOverAbout LeftRight (surfacePositions surface)
        ColouredUp -> identity
  Right (started {thePresentation = shown}, surface)

-- | Give folded paper its layer order: the one /stacking/, one complete and
-- valid layer order, that the relations written leave, put on the working
-- pattern as @faceOrders@ (PRDs\/02-language-semantics.md, §7).
--
-- @layers A above B@ says the paper at A lies over the paper at B as the
-- reader sees it. The solver's pairs are "first face on the +z side", so a
-- relation goes in as written while the coloured side is up, and __turned
-- round under @white side up@__, where the reader looks from -z.
--
-- How many stackings may be left is the runner's rule, not the solver's:
-- exactly one. Relations that leave several are refused as
-- 'StillAmbiguous', and no relations with several to choose from as
-- 'SeveralStackings', each with the pairs of faces that lie both ways among
-- what is left. @stacking first@ takes the solver's first and says so in
-- the source. A search the budget cut short has found at least what it
-- counted, and is never called one.
--
-- The header's @start folded@ and a step's @checkpoint@ both come here, so
-- the three refusals are handed in: each says its own place.
chooseStacking :: RunSettings -> (FoldingError -> SequenceError) -> (StackingChoiceError -> SequenceError) -> (Text -> ResolveProblem -> SequenceError) -> Side -> StackingSpec -> FoldState -> Either SequenceError FoldState
chooseStacking settings refuseFold refuseChoice refuseNaming side spec state = do
  (folding, folded) <- first refuseFold (foldNow state)
  let relations = case spec of
        Relations written -> written
        StackingFirst -> []
      words' (LayerAbove a b) = "layers " <> prettyPoint a <> " above " <> prettyPoint b
  given <- forM relations $ \relation@(LayerAbove a b) -> do
    let naming = first (refuseNaming (words' relation))
    flat <- naming (flatState folded)
    fa <- naming (materialPoint flat a >>= regionFace flat)
    fb <- naming (materialPoint flat b >>= regionFace flat)
    pure (GivenRelation (words' relation) (case side of ColouredUp -> (fa, fb); WhiteUp -> (fb, fa)))
  let budget = runBudget settings
  space <- first (refuseChoice . StackingNotSolved given) (stackingWhere budget (map relationGiven given) (foldedFrame folded))
  let (count, capped) = stateCount space
      howMany = if capped then AtLeast count else Exactly count
      -- A pair is open if it lies one way in some of a choice's states and
      -- the other way in the rest. Written with the face that is above in
      -- the first state first, as the reader sees it.
      open =
        [ OpenPair (upper, lower) (pointIn upper, pointIn lower)
          | choice <- stackingsChoices space,
            pair@(f, g) <- choicePairs choice,
            ways@(firstWay : _) <- [[way | found <- choiceStates choice, Just way <- [M.lookup pair found]]],
            any (/= firstWay) ways,
            let (upper, lower) = if firstWay == (side == ColouredUp) then (f, g) else (g, f)
        ]
      pointIn f = case flatState folded of
        Right flat -> fromMaybe "?" (writtenPointIn flat f)
        Left _ -> "?"
      firstOfEach = traverse (listToMaybe . choiceStates) (stackingsChoices space)
  states <- case (spec, firstOfEach) of
    (_, Nothing) -> Left (refuseChoice (StackingNotSolved given (StackingRefused (GaveUpStacking (budgetGuesses budget)))))
    (StackingFirst, Just firsts) -> Right firsts
    (Relations _, Just firsts)
      | count == 1 && not capped -> Right firsts
      -- Cut short with one stacking found, the search does not know of a
      -- second: that is giving up, not ambiguity. With two found it is
      -- ambiguous whatever else there is, and the count says "at least".
      | capped && count < 2 -> Left (refuseChoice (StackingNotSolved given (StackingRefused (GaveUpStacking (budgetGuesses budget)))))
      | null relations -> Left (refuseChoice (SeveralStackings howMany open))
      | otherwise -> Left (refuseChoice (StillAmbiguous howMany open))
  orders <- first (refuseChoice . StackingNotSolved given) (stackingOrders (foldedFrame folded) (M.unions (stackingsForced space : states)))
  pure folding {theWorking = (theWorking folding) {faceOrders = orders}, theFold = Nothing}

-- | @checkpoint "path" { … }@: the paper is replaced by the file's key
-- frame, folded by its own angles as a @start folded@ sheet is
-- ('foldedSheetState'), with its layer order chosen the same way
-- ('chooseStacking'). PRDs\/02-language-semantics.md, §9.
--
-- A checkpoint is for a stretch of folding the language cannot yet say: the
-- author folds it by hand, or in another tool, and hands the run the paper
-- as it then is. So nothing is claimed about how the paper got there, the
-- record's evidence is 'StateOnly', and a page draws a new figure with no
-- arrow.
--
-- What has to hold across it:
--
-- * __The same sheet.__ The file's outline, on the sheet, is the outline the
--   run holds ('outlineDiffers'). Its creases may be anything: a checkpoint
--   may add creases and take them away.
-- * __The same anchor.__ The point of paper held still stays held still, so
--   the model stays where it stood. It has to lie inside one face of the
--   new paper, as any anchor does; on one of the file's creases it is
--   refused, and an @anchor P@ before the checkpoint moves it.
-- * __The same view.__ The presentation is kept, and a relation is read
--   from the side the reader is on now.
--
-- Nothing else crosses: the file's vertices, edges and faces are numbered
-- its own way, so the state says where the paper was replaced
-- ('theLoadedAt') and no later move reads a record made before it.
loadCheckpoint :: RunSettings -> Here -> Map FilePath FoldFile -> FoldState -> Surface V2 -> FilePath -> StackingSpec -> Either SequenceError Made
loadCheckpoint settings place files state surface path spec = do
  let refuse = refusedAt place . CheckpointRefused path
      naming = resolvingAt place
  file <- maybe (Left (refuse SheetNotLoaded)) Right (M.lookup path files)
  laid <- first refuse (foldedSheetState file)
  let old = theWorking state
      new = theWorking laid
      room = toleranceOf (IM.elems (materialPoints old))
  case outlineDiffers room old new of
    Just p -> Left (refusedAt place (CheckpointOutlineDiffers path (maybe p (`inSheetLengths` p) (boxFromPoints (IM.elems (materialPoints old))))))
    Nothing -> Right ()
  -- The anchor's face goes first, as a header's anchor's does.
  (folding, folded) <- first (refusedAt place . FoldingRefused) (foldNow laid)
  let MaterialPoint m = theAnchor state
  flat <- first (naming "the anchor") (flatState folded)
  FaceId face <- first (naming "the anchor") (regionFace flat m)
  let chosen = take 1 (drop face (facesVertices new))
      held =
        folding
          { theWorking = new {facesVertices = chosen ++ filter (`notElem` chosen) (theSheetFaces laid)},
            theAnchor = theAnchor state,
            thePresentation = thePresentation state,
            thePlacement = thePlacement state,
            theFold = Nothing,
            theRefolds = theRefolds state + theRefolds folding,
            theLoadedAt = Just (placeStep place, placeMove place)
          }
      side = case frontOf held of
        TowardPlusZ -> ColouredUp
        TowardMinusZ -> WhiteUp
  stacked <- chooseStacking settings (refusedAt place . FoldingRefused) (refusedAt place . ChoosingStacking) naming side spec held
  (loaded, refolded) <- first (refusedAt place . FoldingRefused) (foldNow stacked)
  after <- first (refusedAt place . JoinBroken . ("the checkpoint's paper makes no surface: " <>) . explain) (surfaceFromFolded refolded)
  let creases frame = [(a, b) | ((a, b), 2) <- sidesOf frame]
      missingFrom others = [MaterialSegment (MaterialPoint a) (MaterialPoint b) | (a, b) <- others]
      added = missingFrom [s | s <- creases new, not (coveredBy room (creases old) s)]
      removed = missingFrom [s | s <- creases old, not (coveredBy room (creases new) s)]
  Right (Made loaded [refoldsSince state loaded (checkpointed (placeStep place) (placeMove place) (placeName place) (placeCaption place) (placeOrigin place) path (added, removed) (theAnchor state) (surface, after) (thePresentation state) (thePlacement state))] [])

-- | Whether a stretch lies wholly along the stretches given: every part of
-- it on one of them. The two patterns cut their creases at different
-- places, so one stretch may be covered by several end to end, and one
-- only partly covered is not covered. A stretch that merely crosses it
-- covers a point of it and no length, which is why the middle alone cannot
-- be asked.
coveredBy :: Double -> [(V2, V2)] -> (V2, V2) -> Bool
coveredBy room others (a, b) = reaches 0 (sort spans)
  where
    len = norm (b ^-^ a)
    along p = dot (p ^-^ a) (b ^-^ a) / len
    -- Each other stretch lying on this one's line, as the part of this one
    -- it runs along, in lengths from the first end.
    spans = [(min (along c) (along d), max (along c) (along d)) | (c, d) <- others, onLine c, onLine d]
    onLine p = norm ((p ^-^ a) ^-^ (along p / len) *^ (b ^-^ a)) <= room
    reaches t = \case
      _ | t >= len - room -> True
      (from, to) : rest
        | from <= t + room -> reaches (max t to) rest
      _ -> False

-- | A record made before the last checkpoint: it numbers paper the run no
-- longer holds.
replacedSince :: FoldState -> MoveRecord -> Bool
replacedSince state record = maybe False ((recordStep record, recordMoveIndex record) <) (theLoadedAt state)

-- | Every edge of a pattern's faces as a stretch on the sheet, with how many
-- faces run along it: one for the sheet's own edge, two for a crease.
sidesOf :: Frame -> [((V2, V2), Int)]
sidesOf frame =
  [ ((a, b), n)
    | ((u, v), n) <- M.toList (M.fromListWith (+) [((min u v, max u v), 1 :: Int) | ring <- facesVertices frame, (u, v) <- zip ring (drop 1 ring ++ take 1 ring)]),
      Just a <- [at u],
      Just b <- [at v]
  ]
  where
    material = materialPoints frame
    at (VertexId i) = IM.lookup i material

-- | Whether two patterns are of one sheet: a point of one's outline that is
-- not on the other's, or 'Nothing' when the outlines are the same.
--
-- An outline is the edges one face runs along and no second. The two
-- patterns cut theirs at different places, wherever their own creases reach
-- the edge, so corners are not compared with corners: every end and every
-- middle of one's edges has to lie on an edge of the other's, both ways
-- round. Take a square against the same square with one corner cut
-- straight across: both ends of the cut lie on the square's sides, so read
-- from the cut sheet by ends alone the two agree. Either the cut's middle
-- or, read the other way, the square's missing corner shows the
-- difference; both are asked, so that neither reading is leaned on alone.
outlineDiffers :: Double -> Frame -> Frame -> Maybe V2
outlineDiffers room one other = listToMaybe (strays one other ++ strays other one)
  where
    outline frame = [s | (s, 1) <- sidesOf frame]
    strays from onto = [p | (a, b) <- outline from, p <- [a, 0.5 *^ (a ^+^ b), b], not (any (\s -> distanceToSegment s p <= room) (outline onto))]

-- | Where a step leaves a run: going on, or stopped at a @not modelled@
-- move with everything made before it, the step's own earlier moves included.
data Outcome = Going Progress | Stopped Progress RunStop

-- | One step: its moves in order, each from the state the last one left. The
-- records it made are kept under its name, for a later @unfold@.
--
-- A @not modelled@ move comes back from 'runMove' as the refusal it will be
-- printed as, and is the one refusal that ends a run without failing it: an
-- @expect refused@ around it passes it on, since it names no paper.
runStep :: RunSettings -> Told -> Progress -> (Int, ElaboratedStep) -> Either SequenceError Outcome
runStep settings script (Progress state done named expected surface outcomes) (n, step) = go (0 :: Int) state [] [] (zip [1 ..] (elaboratedMoves step))
  where
    -- Read only by a repeat, so the list is turned round only for one.
    told = script {toldRecords = reverse done}
    here = Here n (elaboratedName step) (elaboratedCaption step)
    -- The count is of moves still to be made one at a time, after a try at
    -- creasing them together failed.
    go alone st made got = \case
      [] -> Right (Going (progress st made got (outcome st made : outcomes)))
      -- Moves that can be creased together are, and then made in order. If
      -- that fails anywhere, for any reason, all of them are made one at a
      -- time, as below, so a refusal is always the one the moves give made
      -- that way ('creaseTogether'). All of them, and not only the first:
      -- trying the rest together again after each would sweep the same
      -- moves over and over.
      moves
        | alone == 0,
          Just (group, rest) <- creasedTogether st moves ->
            case together st made got group of
              Just (st', made', got') -> go 0 st' made' got' rest
              Nothing -> go (length group) st made got moves
      (i, CoreMove origin core) : rest -> case runMove settings (here i origin) named told (Figure state surface (presentedIn made) (i > 1) Nothing) st (after made) core of
        Left (StepRefused _ _ at (NotModelledStop what)) -> Right (Stopped (progress st made got outcomes) (RunStop n (elaboratedName step) (elaboratedCaption step) at what))
        Left err -> Left err
        Right (Made st' records refused) -> go (max 0 (alone - 1)) st' (made ++ records) (got ++ refused) rest
    together st made got group = case creaseTogether settings here named st group of
      Right (Just (creased, drawn)) ->
        let one (s, m, g) (i, CoreMove origin core) = do
              Made s' records refused <- runMove settings (here i origin) named told (Figure state surface (presentedIn m) (i > 1) (IM.lookup i drawn)) s (after m) core
              Right (s', m ++ records, g ++ refused)
         in either (const Nothing) Just (foldM one (creased, made, got) group)
      _ -> Nothing
    progress st made got = Progress st (reverse made ++ done) (maybe named (\name -> M.insert name made named) (elaboratedName step)) (reverse got ++ expected) (after made)
    -- Where the paper is once the step is done: its last record's end, or
    -- where it was, for a step that made none.
    after made = case reverse made of
      record : _ -> recordAfter record
      [] -> surface
    -- The turn-over or rotate the step has made so far, as written: a step
    -- may end with one, and go on after none (owner decision 78). One
    -- inside an expect refused made no record, and turned nothing.
    presentedIn made = listToMaybe [prettyMove (originWritten (recordOrigin r)) | r <- made, Presentation _ <- [recordKind r]]
    -- A step of nothing but expect refused moved no paper, and writes no
    -- state (PRDs/decisions.md, D24).
    outcome st made = StepOutcome n (elaboratedName step) (elaboratedCaption step) (if all expectation (elaboratedMoves step) then Nothing else Just (after made)) (thePresentation st) (thePlacement st)
    expectation (CoreMove _ core) = case core of
      CoreExpectRefused {} -> True
      _ -> False

-- | What one move made: the state after it, its records, and the refusal it
-- expected and got, for an @expect refused@.
data Made = Made !FoldState ![MoveRecord] ![ExpectedRefusal]

-- | Where a move is, for its records and its refusals.
data Here = Here
  { placeStep :: !Int,
    placeName :: !(Maybe Name),
    placeCaption :: !(Maybe Text),
    placeMove :: !Int,
    placeOrigin :: !Origin
  }

-- | One move, from the state the last one left and the paper as it lies
-- there, held to the step's figure (decisions D22, owner decision 78): after
-- a turn-over or a rotate no move is made at all, and a move after the
-- step's first that turns paper an earlier move of the step left somewhere
-- else is refused once it has been made ('leavesFigure'). Both are held
-- here rather than in 'runStep', because an @expect refused@ runs the move
-- it holds through this function and keeps none of its records, so a check
-- in 'runStep' would never see that move.
--
-- The first move of a step starts from the figure itself, so it is not
-- checked against it.
runMove :: RunSettings -> Here -> Map Name [MoveRecord] -> Told -> Figure -> FoldState -> Surface V2 -> Core -> Either SequenceError Made
runMove settings place named told figure state surface core = do
  maybe (Right ()) (Left . refusedAt place . MoveAfterPresentation) (figurePresented figure)
  -- A checkpoint is a step by itself: after another move of its step, or
  -- with a move after it, the step's one figure would have to show two
  -- papers. The copies of a repeat are moves of one step, so they are held
  -- to this too.
  let isCheckpoint = case core of
        CoreCheckpoint {} -> True
        _ -> False
      loadedHere = fmap fst (theLoadedAt state) == Just (placeStep place)
  when (loadedHere || (isCheckpoint && figureMovedOn figure)) (Left (refusedAt place CheckpointNotAlone))
  made@(Made _ records _) <- makeMove settings place named told figure state surface core
  when (figureMovedOn figure) $
    case [p | r <- records, Just p <- [leavesFigure figure state surface r]] of
      Right p : _ -> Left (refusedAt place (MoveLeavesFigure p))
      Left what : _ -> Left (refusedAt place (JoinBroken what))
      [] -> Right ()
  pure made

-- | The paper a step's moves are drawn on: the state the step starts from
-- and its surface, and the turn-over or rotate the step has made so far, as
-- written, if it has made one; and whether the step has made a move before
-- this one, which is every move after its first and every move of a
-- @repeat@ after the repeat's first.
data Figure = Figure
  { figureState :: !FoldState,
    figureSurface :: !(Surface V2),
    figurePresented :: !(Maybe Text),
    figureMovedOn :: !Bool,
    -- | The creases already drawn for this move, with the rest of its
    -- step's ('creaseTogether'), if they were.
    figureDrawn :: !(Maybe Drawn)
  }

-- | The new creases of one move, drawn together with those of the moves
-- beside it in its step, before any of them turned paper: the fold line as
-- it was named on the paper the step started from, the stretches of it
-- that were creased, on the sheet, and the letter they were given; and the
-- refolds the drawing cost, on the first of the moves and 0 on the rest, so
-- that a record's cost still counts every refold. A move of the run with
-- nothing to draw, its line along creases the paper has or that an earlier
-- move of the run draws, has one too, with no stretches: it meets the same
-- paper, and may be the one that has to take the anchor off a crease.
data Drawn = Drawn
  { drawnLine :: !FoldLine,
    drawnChords :: ![(V2, V2)],
    drawnLetter :: !Assignment,
    drawnRefolds :: !Int
  }

-- | The moves at the head of a list that can be creased together, if there
-- are two or more, and the rest.
--
-- They are a run of pre-creases, and the fold after them if there is one,
-- on paper that lies flat. A pre-crease lays its paper flat again, so each
-- of these moves finds the paper where the step's figure shows it, and a
-- line named there is the line the move would name when its turn came. A
-- fold leaves paper folded, and the move after it creases only the layers
-- that move ('creaseAcross'), which cannot be known before the fold is
-- made; so the fold ends the run. Anything else between two of them, an
-- @expect refused@ included, ends it too.
creasedTogether :: FoldState -> [(Int, CoreMove)] -> Maybe ([(Int, CoreMove)], [(Int, CoreMove)])
creasedTogether state moves
  | any ((> atRest) . abs) (edgesFoldAngle (theWorking state)) = Nothing
  | length group < 2 = Nothing
  | otherwise = Just (group, drop (length group) moves)
  where
    (precreases, others) = span (isPrecrease . snd) moves
    group = precreases ++ filter (isFold . snd) (take 1 others)
    isPrecrease (CoreMove _ core) = case core of
      CorePrecrease {} -> True
      _ -> False
    isFold (CoreMove _ core) = case core of
      CoreFold {} -> True
      _ -> False

-- | Draw the new creases of several moves of one step in one call, before
-- any of them turns paper (PRDs\/02-language-semantics.md, §6.5; decisions
-- D22, owner decision 77): the state creased, and for each move what was
-- drawn for it. 'Nothing' if fewer than two of the moves have a crease to
-- draw, when there is nothing to save.
--
-- __Why.__ Each new crease hands the whole pattern back to be cut and
-- traced ("Senbazuru.Fold.Creasing"), and then the runner folds it afresh.
-- Two pre-creases made one at a time do both twice. Drawn together they do
-- both once.
--
-- __What it must not change.__ The moves are then made in order, each
-- finding its creases drawn ('creaseAcross'), and the paper they leave is
-- the paper they leave made one at a time, crease for crease and face for
-- face on the sheet. These do differ, and are meant to
-- (PRDs\/02-language-semantics.md, §6.5, lists them for an author):
--
-- * A move's 'recordBefore' already shows the creases of the moves after
--   it, lying flat.
-- * The refolds are fewer, and the one the drawing cost is counted on the
--   first move.
-- * The anchor can go elsewhere. Made one at a time, the first diagonal of
--   a square leaves two triangles for the anchor to move to; drawn with the
--   second, it leaves four, and the anchor moves to one of those.
-- * A point the runner chooses in a face, such as the seed of an
--   edge-to-edge fold or where an arrow starts, is chosen among faces cut
--   finer.
--
-- A move whose creases an earlier move of the run draws is given none: it
-- finds them there when its turn comes, as it does made one at a time.
--
-- __A refusal here is never shown.__ The caller makes the moves one at a
-- time if this or anything after it fails, so a line that cannot be named
-- on the step's first paper, or two lines that cannot be drawn in one call,
-- costs only the saving.
creaseTogether :: RunSettings -> (Int -> Origin -> Here) -> Map Name [MoveRecord] -> FoldState -> [(Int, CoreMove)] -> Either SequenceError (Maybe (FoldState, IM.IntMap Drawn))
creaseTogether settings here named state group = do
  aims <- traverse aim group
  let room = toleranceOf (IM.elems (materialPoints (theWorking state)))
      same (a, b) (c, d) = (norm (a ^-^ c) <= room && norm (b ^-^ d) <= room) || (norm (a ^-^ d) <= room && norm (b ^-^ c) <= room)
      -- Each move's chords, less those a move before it draws.
      mine before chords = [c | c <- chords, not (any (any (same c)) before)]
      wanted = [(place, i, at, mine [earlier | (_, _, _, earlier, _) <- take k aims] chords, letter) | (k, (place, i, at, chords, letter)) <- zip [0 ..] aims]
  case (wanted, [w | w@(_, _, _, chords, _) <- wanted, not (null chords)]) of
    ((place, leading, _, _, _) : _, drawing@(_ : _ : _)) -> do
      (creased, _) <- first (refusedAt place . CreasingRefused) (creaseAllAlongWith AtRest [(a, b, letter) | (_, _, _, chords, letter) <- drawing, (a, b) <- chords] (theWorking state))
      (faces, holds, inside) <- anchorFaces place (theAnchor state) creased
      -- The anchor's face goes first, as for one crease. On a crease the
      -- anchor is in no one face, and the first move moves it off, once it
      -- is known which paper that move turns.
      ordered <- case inside of
        [i] -> Right (firstOf i faces)
        _
          | any holds faces -> Right faces
          | otherwise -> Left (anchorOnNoFace place)
      (next, _) <- first (refusedAt place . FoldingRefused) (foldNow state {theWorking = creased {facesVertices = ordered}, theFold = Nothing})
      let spent = theRefolds next - theRefolds state
      Right (Just (next, IM.fromList [(i, Drawn at chords letter (if i == leading then spent else 0)) | (_, i, at, chords, letter) <- wanted]))
    _ -> Right Nothing
  where
    aim (i, CoreMove origin core) = do
      let place = here i origin
      (kind, sense, line) <- case core of
        CoreFold sense _ line _ _ -> Right (Turn, sense, line)
        CorePrecrease sense line _ _ -> Right (Precrease, sense, line)
        other -> Left (refusedAt place (MoveNotRunYet (moveWords other)))
      (_, _, seen, at, letter) <- aimOf settings place named state kind sense line Nothing
      Right (place, i, at, chordsAcross seen at (crossedFaces seen at), letter)

makeMove :: RunSettings -> Here -> Map Name [MoveRecord] -> Told -> Figure -> FoldState -> Surface V2 -> Core -> Either SequenceError Made
makeMove settings place named told figure state surface = \case
  CoreFold sense amount line layers seed -> moved <$> foldMove settings place named (figureDrawn figure) state Turn sense amount line layers seed
  -- A pre-crease is the fold, checked over its whole path, laid flat again:
  -- one move and one record, its crease left without a direction.
  CorePrecrease sense line layers seed -> moved <$> foldMove settings place named (figureDrawn figure) state Precrease sense ToFlat line layers seed
  CoreUnfold names -> do
    let earlier = concat [M.findWithDefault [] name named | name <- names]
    when (any (replacedSince state) earlier) (Left (refusedAt place UnfoldAcrossCheckpoint))
    moved <$> foldM (undoOne settings place) (state, []) (reverse earlier)
  -- The inner move runs against this state, and must be refused as the kind
  -- given; it leaves the state as it was and no record, since it moved no
  -- paper. A refusal with no kind, such as a move not run yet, is passed on
  -- as itself.
  CoreExpectRefused kind inner -> case inner of
    Nothing -> Left (refusedAt place (RefusalNotRaised kind))
    Just (CoreMove origin core) -> case runMove settings place {placeOrigin = origin} named told figure {figureDrawn = Nothing} state surface core of
      Right _ -> Left (refusedAt place (RefusalNotRaised kind))
      Left err -> case refusalKindOf err of
        Just raised
          | raised == kind -> Right (Made state [] [ExpectedRefusal (placeStep place) (placeMove place) kind])
          | otherwise -> Left (refusedAt place (RefusedDifferently kind raised))
        Nothing -> Left err
  CoreNotModelled what -> Left (refusedAt place (NotModelledStop what))
  -- A turn-over moves no paper: the model is shown from its other side, its
  -- axis through the middle of the model as shown (decisions D5). The state
  -- keeps its paper and changes its presentation, and with it the reader's
  -- side.
  CoreTurnOver axis -> present (TurnedOver axis) (turnOverAbout axis)
  -- @anchor P@ re-anchors on demand (PRDs\/02-language-semantics.md, §2.3):
  -- the face P lies strictly inside is held still from now on, with the
  -- anchor at P, as the header's anchor is. No paper moves, and the model
  -- stays where it stood on the page.
  CoreAnchor point -> do
    (folding, folded) <- first (refusedAt place . FoldingRefused) (foldNow state)
    let naming = resolvingAt place (prettyPoint point)
    flat <- first naming (flatState folded)
    m <- first naming (materialPoint flat point)
    FaceId face <- first naming (regionFace flat m)
    (anchored, refolded, _) <- reanchorAt place folding folded face m
    held <- first (refusedAt place . JoinBroken . ("the re-anchored paper makes no surface: " <>) . explain) (surfaceFromFolded refolded)
    Right (Made anchored [refoldsSince state anchored (anchoring (placeStep place) (placeMove place) (placeName place) (placeCaption place) (placeOrigin place) (theAnchor state, theAnchor anchored) held (thePresentation anchored) (thePlacement anchored))] [])
  -- @mark A = P@ pins the point of paper P names on the sheet
  -- (PRDs\/02-language-semantics.md, §4.5): one material point, whatever
  -- now lies on it, so nothing is collected. It must be paper, and is named
  -- on a flat state, as an anchor is; a typed @(u, v)@ near a vertex is read
  -- as a position reads it ('typedPoint'), the vertex or a near miss. @in face containing S@ picks one of
  -- several layers lying at a point measured where the paper is now, which
  -- only @meet@ names, from milestone M4, so beside a point named on the
  -- sheet it is refused as not run yet rather than checked against the
  -- point it could only agree with. No paper moves.
  CoreMark name point face -> do
    when (isJust face) (Left (refusedAt place (MoveNotRunYet "\"in face containing\", which picks one of the layers at a point measured where the paper is now,")))
    (folding, folded) <- first (refusedAt place . FoldingRefused) (foldNow state)
    let naming = resolvingAt place (prettyPoint point)
    flat <- first naming (flatState folded)
    m <- first naming (typedPoint (runNearMissBand settings) flat point)
    _ <- first naming (placedAt flat m)
    Right (Made folding [refoldsSince state folding (marking (placeStep place) (placeMove place) (placeName place) (placeCaption place) (placeOrigin place) name (MaterialPoint m) (theAnchor state) surface (thePresentation state) (thePlacement state))] [])
  -- A rotate turns the model on the page, the same side up, so the reader's
  -- side stays, by eighths of a turn (owner decision 10).
  CoreRotate eighths turning -> present (Rotated eighths turning) (eighthTurnsAbout ((case turning of Anticlockwise -> 1; Clockwise -> -1) * eighths))
  CoreRepeat from to isometry -> repeatSteps settings place named told figure state surface from to isometry
  CoreCheckpoint path spec -> loadCheckpoint settings place (toldFiles told) state surface path spec
  other -> Left (refusedAt place (MoveNotRunYet (moveWords other)))
  where
    moved (st, records) = Made st records []
    -- A change of presentation turns the model as shown, about its middle as
    -- shown, so the turn goes after the presentation it changes.
    present turn about = do
      let shown = thePresentation state
          shown' = about [applyRigid (displayOf state) p | p <- surfacePositions surface] `Rigid.after` shown
      Right (Made state {thePresentation = shown'} [presented (placeStep place) (placeMove place) (placeName place) (placeCaption place) (placeOrigin place) turn (theAnchor state) surface (shown, shown') (thePlacement state)] [])

-- | @repeat@: the named steps over again, mirrored or turned if it says so
-- ("Senbazuru.Sequence.Repeat" has the map, how a move is carried by it, and
-- the check; the header here says what a run does with them).
--
-- Every copy is a move of the repeat's own step: its records sit at the
-- repeat's step and move, as an unfold's of several moves do, and it is
-- held to the step's figure as any move is, since the copies' arrows are
-- drawn on it. A refusal of a copy is the repeat's, at the repeat's line.
repeatSteps :: RunSettings -> Here -> Map Name [MoveRecord] -> Told -> Figure -> FoldState -> Surface V2 -> Name -> Maybe Name -> Maybe Isometry -> Either SequenceError Made
repeatSteps settings place named told figure state surface from to isometry = do
  let material = materialPoints (theWorking state)
      room = toleranceOf (IM.elems material)
      notYet = Left . refusedAt place . MoveNotRunYet
      -- The checker has found each name a finished step's, so neither
      -- refusal below is reached through it.
      numbered name = maybe (notYet "a \"repeat\" of a step the sequence does not name") Right (M.lookup name (toldNumbers told))
      asymmetric s = Left . refusedAt place . RepeatNotSymmetric s (elaboratedName =<< IM.lookup s (toldSteps told))
  firstStep <- numbered from
  lastStep <- maybe (Right firstStep) numbered to
  box <- maybe (Left (refusedAt place (JoinBroken "the sheet has no extent"))) Right (boxFromPoints (IM.elems material))
  carry <- case isometry of
    Nothing -> Right Nothing
    Just written -> case carryOf box written of
      Left (Just p) -> asymmetric firstStep (MirrorLineIsAPoint (inSheetLengths box p))
      Left Nothing -> notYet "a \"repeat\" mirrored or turned about a point that is not a corner, the centre, (u, v) or the midpoint of an edge,"
      Right found -> case sheetLeaves room found (theWorking state) of
        Just ((a, b), (a', b')) -> asymmetric firstStep (SheetSideLeaves (inSheetLengths box a, inSheetLengths box b) (inSheetLengths box a', inSheetLengths box b'))
        Nothing -> Right (Just found)
  let -- One move of step s over again, then held to what the original did.
      again s (st, surf, made, got, names) (j, CoreMove origin core) = do
        copy <- case (carry, core) of
          (_, CoreMark {}) -> notYet "a \"repeat\" of a step that holds a \"mark\", whose copy would give its name a second time,"
          (Nothing, _) -> Right core
          (Just found, _) -> first (refusedAt place . MoveNotRunYet . ("a \"repeat\", mirrored or turned, of " <>)) (carriedMove found core)
        let written = fromMaybe (originWritten origin) (if isJust carry then writtenAs copy else Nothing)
            here = place {placeOrigin = (placeOrigin place) {originWritten = written}}
            -- An expect refused hands its inner move's own origin to what
            -- it runs, and that span is the original's line: the copy's
            -- is the repeat's.
            atRepeat = case copy of
              CoreExpectRefused kind (Just (CoreMove inner expected)) -> CoreExpectRefused kind (Just (CoreMove inner {originSpan = originSpan (placeOrigin place)} expected))
              other -> other
            shownTurned = listToMaybe [prettyMove (originWritten (recordOrigin r)) | r <- made, Presentation _ <- [recordKind r]]
            drawnOn = figure {figureDrawn = Nothing, figurePresented = shownTurned, figureMovedOn = figureMovedOn figure || (s, j) /= (firstStep, 1)}
        Made st' records refused <- runMove settings here names told drawnOn st surf atRepeat
        let originals = [r | r <- toldRecords told, recordStep r == s, recordMoveIndex r == j]
        maybe (Right ()) (asymmetric s) (notRepeated box room carry originals records)
        Right (st', maybe surf recordAfter (listToMaybe (reverse records)), made ++ records, got ++ refused, names)
      -- A step over again. Inside the repeat its name then means the copy:
      -- a later step of the range that says @unfold NAME@ or @hinge of
      -- NAME@ is carried to the copy, not back to the original.
      step (st, surf, made, got, names) (s, original) = do
        (st', surf', made', got', _) <- foldM (again s) (st, surf, made, got, names) (zip [1 ..] (elaboratedMoves original))
        Right (st', surf', made', got', maybe names (\name -> M.insert name (drop (length made) made') names) (elaboratedName original))
  (final, _, made, got, _) <- foldM step (state, surface, [], [], named) [(s, original) | s <- [firstStep .. lastStep], Just original <- [IM.lookup s (toldSteps told)]]
  Right (Made final made got)

-- | A fold, as the header lays out. Its new creases may have been drawn
-- already, with the rest of its step's ('creaseTogether').
foldMove :: RunSettings -> Here -> Map Name [MoveRecord] -> Maybe Drawn -> FoldState -> MoveKind -> Sense -> Amount -> Line -> Layers -> Maybe Point -> Either SequenceError (FoldState, [MoveRecord])
foldMove settings place named drawn arriving kind sense amount line layers seed = do
  (given, found, seen, foldAt, letter) <- aimOf settings place named arriving kind sense line drawn
  let towardIn = turnsToward sense
  -- The seed: a moving point, or an alignment fold's first argument. For
  -- L1 to L2 the seed is a line, and the side holding it moves, so it must
  -- not lie across the fold. The last of the answer is the point, with its
  -- faces, that paper not yet creased is chosen by: the seed itself, or for
  -- L1 to L2 the middle of a piece of L1, since the seed is a point inside
  -- the face beside that piece and, until the fold line has cut the face,
  -- may lie beyond the line ('firstLinePiece'). Named on the state given, with the seeds a
  -- refusal for want of one would offer: one for each flap the line borders
  -- that the fold can move (02 §12), written as the author would write it
  -- (owner decisions 53 and 55), if this very move runs from it. Those are
  -- worked out only if the refusal is read.
  let seedOn flat' at offers = do
        let pointSeed p = do
              m <- first (resolvingAt place (prettyPoint p)) (materialPoint flat' p)
              picked <- first (resolvingAt place (prettyPoint p)) (seedFaces flat' m)
              pure (m, picked, prettyPoint p, (m, picked))
            runs p = isRight (foldMove settings place named drawn arriving kind sense amount line layers (Just p))
            -- Under a layer word a seed says only which side moves, so two
            -- seeds on one side are one fold, and one is offered a side.
            sideOf p = either (const 0) (\(V2 x y) -> let FoldLine (V2 ox oy) (V2 dx dy) = at in signum (dx * (y - oy) - dy * (x - ox))) (materialPoint flat' p >>= placedAt flat')
            offered = case layers of
              FlapOfFirstArgument -> [written | (p, written) <- offers, runs p]
              _ -> map snd (nubBy (\(a, _) (b, _) -> a == b) [(sideOf p, written) | (p, written) <- offers, runs p])
        -- With a layer word the seed is found the same way and means less:
        -- it says which side of the line moves, and the word says which
        -- layers (owner decision 99).
        case (layers, seed, line) of
          (_, Just p, _) -> pointSeed p
          (_, Nothing, Onto p _) -> pointSeed p
          (_, Nothing, LineOnto l1 _ _) -> do
            (m, piece, (a, b)) <- first (resolvingAt place (prettyLine l1)) (firstLinePiece flat' l1)
            when (straddles flat' at (a, b)) (Left (refusedAt place (Selecting (SegmentStraddles (toSheetLengths flat' a) (toSheetLengths flat' b)))))
            picked <- first (resolvingAt place (prettyLine l1)) (seedFaces flat' m)
            pure (m, picked, prettyLine l1, piece)
          (_, Nothing, _) -> Left (refusedAt place (Selecting (SeedMissing offered)))
      -- On folded paper the seed is wanted before anything is creased, since
      -- it says which layers are. No crease borders any flap yet, so the
      -- seeds a refusal offers are found on the paper creased through every
      -- layer under the line: cut that far, each piece of paper the line
      -- parts is a face, and the flap a seed chooses there is the flap it
      -- chooses on the paper as it is. That paper is made only to be asked,
      -- and only if the refusal is read.
      everyLayer = S.fromList (zipWith (const . FaceId) [0 ..] (facesVertices (foldedPattern found)))
      seedsBefore = case creaseThrough place line given found foldAt letter everyLayer of
        Right (Just (_, _, cutThrough, _, _)) -> either (const []) (seedForEachFlap cutThrough foldAt) (hingeAlong cutThrough foldAt)
        _ -> []
      seedBefore = (\(_, _, _, choosingBy) -> choosingBy) <$> seedOn seen foldAt seedsBefore
      -- A layer word chooses layers only where there are layers: on paper
      -- that arrives with a crease folded. On the flat sheet it is one
      -- layer whatever the word, and the fold runs as it does with none.
      byWord = case layers of
        TopLayers count | arrivesFolded -> Just (Counted (NearestLayers readFromAbove count))
        TopFlap | arrivesFolded -> Just (Counted (FewestLayers readFromAbove (V2 0 0) []))
        AllLayers | arrivesFolded -> Just EveryLayer
        _ -> Nothing
      arrivesFolded = any ((> atRest) . abs) (edgesFoldAngle (theWorking given))
      -- Layers are counted from the reader's side, and the paper turns
      -- towards the side its sense says.
      readFromAbove = frontOf given == TowardPlusZ
      turnsTowardAbove = towardIn given == TowardPlusZ
  (creased, foldedCreased, flatCreased, fresh, around) <- creaseAcross place line given found seen foldAt letter (byWord, turnsTowardAbove) seedBefore drawn
  -- The paper that moves: the flap holding the seed. Chosen on a state named
  -- afresh, so asked twice when the anchor moves. The line may cross paper
  -- the flap leaves where it is; a face of the flap itself that the line
  -- still crosses has no crease to turn about, and is refused.
  --
  -- Under a layer word the seed only says which side moves, and may lie on a
  -- layer the word did not choose. The paper that moves is then the paper
  -- beside the creases just drawn, on the seed's side ('flapsBeside'), and
  -- the point a record keeps for it is one inside that paper. Layers that
  -- move as several separate pieces are not run yet (owner decision 98).
  -- The side is read from the point the layers were chosen by, which for
  -- L1 to L2 is on L1: the seed there is inside the face beside L1, and
  -- under a word that face may stay whole and reach across the line:
  -- "Senbazuru.Origami.Flap" turns one piece.
  let choose flat' at = do
        candidates <- first (resolvingAt place (prettyLine line)) (hingeAlong flat' at)
        (m, picked, seedWords, (sideBy, _)) <- seedOn flat' at (seedForEachFlap flat' at candidates)
        (within, selection) <- case byWord of
          Nothing -> (,) m <$> first (refusedAt place . Selecting) (flapOf flat' at candidates m picked)
          Just word -> do
            -- A count moves the paper beside the creases just drawn through
            -- the layers it chose. @all layers@ moves the paper beside every
            -- crease along the line, since a layer creased there already is
            -- under the line as much as one creased now.
            --
            -- A crease along the line with both its faces on one side is
            -- left out for @all layers@: the two turn as one piece
            -- ('partingCreases').
            let (hinges, beside) = case word of
                  Counted _ -> (candidates, concat [justDrawn | (_, justDrawn, _) <- fresh])
                  EveryLayer -> let parting = partingCreases flat' at candidates in (parting, parting)
            pieces <- first (refusedAt place . Selecting) (flapsBeside flat' at hinges sideBy beside)
            case pieces of
              [piece] -> Right piece
              [] -> Left (refusedAt place (Selecting NothingSelected))
              several -> Left (refusedAt place (MoveNotRunYet ("layers that move as " <> tshow (length several) <> " separate pieces of paper, which one turn does not carry together yet,")))
        first (resolvingAt place (prettyLine line)) (uncreasedAmong flat' at (selectionMoving selection))
        pure ((m, within), seedWords, selection)
  -- A new crease through the anchor leaves it on a crease, in no one face,
  -- and it moves off it (decisions C19): to a face the move holds still,
  -- which the paper the move turns says. On the flat sheet every face lies
  -- where it lies, whichever is held still, so that paper is chosen on the
  -- creased state as traced, and then again once the anchor's face is first.
  -- If the move turns every face around the anchor, the anchor's paper is
  -- carried, and the move re-anchors below.
  (anchored, foldedAnchored, flatAnchored, carried) <- case around of
    [] -> Right (creased, foldedCreased, flatCreased, False)
    _ -> do
      (_, _, turning) <- choose flatCreased foldAt
      case [FaceId i | i <- around, FaceId i `notElem` selectionMoving turning] of
        [] -> Right (creased, foldedCreased, flatCreased, True)
        still -> do
          (moved, refolded, _) <- reanchor place creased foldedCreased still
          renamed <- first (resolvingAt place (prettyLine line)) (flatState refolded)
          Right (moved, refolded, renamed, False)
  chosen@(_, _, turning) <- choose flatAnchored foldAt
  -- A move that turns the anchor's face, the working pattern's first, which
  -- folding holds still, re-anchors (owner decision 3): onto the paper beside
  -- its hinge that it holds still, which then stays where it is on the page.
  -- Rooted at another face, the fold is moved as a whole, by the inverse of
  -- h, so the fold line is carried with it and the paper it turns is taken
  -- on it afresh. The line is not named again, as step 2 of the header says.
  (state, folded, flat, ((m, within), seedWords, selection), lineNow) <-
    if carried || FaceId 0 `elem` selectionMoving turning
      then do
        (moved, refolded, h) <- reanchor place anchored foldedAnchored (stillBeside (theWorking anchored) (selectionHinge turning) (selectionMoving turning))
        renamed <- first (resolvingAt place (prettyLine line)) (flatState refolded)
        let at = carryLine (Rigid.inverse h) foldAt
        picked <- choose renamed at
        Right (moved, refolded, renamed, picked, at)
      else Right (anchored, foldedAnchored, flatAnchored, chosen, foldAt)
  when (FaceId 0 `elem` selectionMoving selection) (Left (refusedAt place (JoinBroken "taken afresh after re-anchoring, the flap still turns the anchor's paper")))
  let magnitude = case amount of
        ToFlat -> 180
        Degrees r -> fromRational r
  motion <- first (refusedAt place . FlapRefused) (prepareFlapToward (selectionHinge selection) (selectionSide selection) magnitude (towardIn state) folded)
  turn <- first (refusedAt place . FlapRefused) (checkFlap (runSweep settings) motion)
  let resolved = [uncurry (ResolvedLine (prettyLine line)) (lineAsSeen flat lineNow), ResolvedSeed seedWords (toSheetLengths flat m)]
  turned <- first (refusedAt place . FlapRefused) (recordOf place (hingeStretches flat (selectionHinge selection)) fresh (theAnchor given, theAnchor state) (thePresentation state) (thePlacement state) (MaterialPoint within) resolved turn)
  let record = case kind of
        Precrease -> asPrecrease turned
        _ -> turned
  next <- handOn place state folded record
  pure (next, [refoldsSince arriving {theRefolds = theRefolds arriving - maybe 0 drawnRefolds drawn} next record])

-- | Which way a fold of this sense turns its paper, on the paper as it is.
turnsToward :: Sense -> FoldState -> Toward
turnsToward sense st = case sense of
  ValleyFold -> frontOf st
  MountainFold -> case frontOf st of
    TowardPlusZ -> TowardMinusZ
    TowardMinusZ -> TowardPlusZ

-- | Where a fold is aimed: the paper folded and named, the fold line where
-- the paper now lies, and the letter its new creases take.
--
-- If the creases were drawn with the rest of the step's, the line is still
-- named here, on the paper as it now is, and has to be the line named then:
-- an earlier move of the step may have added a vertex that a typed point is
-- a near miss of, which made one at a time refuses, and so must this. A
-- line that cannot be named now, or is another line, refuses, and the
-- step's moves are made one at a time.
aimOf :: RunSettings -> Here -> Map Name [MoveRecord] -> FoldState -> MoveKind -> Sense -> Line -> Maybe Drawn -> Either SequenceError (FoldState, Folded, FlatState, FoldLine, Assignment)
aimOf settings place named arriving kind sense line drawn = do
  (given, found) <- first (refusedAt place . FoldingRefused) (foldNow arriving)
  seen <- first (resolvingAt place (prettyLine line)) (flatState found)
  -- @hinge of NAME@ is the line the named step's one move that turned paper
  -- turned about: the recorded crease, found on the paper as it is now,
  -- since a later move may have creased it ('piecesNow'). A turn-over, a
  -- rotate or an anchor in the same step turns no paper and has no hinge,
  -- as the checker counts. The resolver asks for it wherever it stands,
  -- alone or inside another line, and lays it where the paper now lies.
  let hingeNamed name = case filter (not . replacedSince given) (filter turnedPaper (M.findWithDefault [] name named)) of
        [earlier] -> Right (concatMap (piecesNow (theWorking given) (surfaceFrame (recordBefore earlier))) (concatMap snd (recordHinge earlier)))
        records -> Left (HingeOfNotOneMove name (length records))
      turnedPaper record = case recordKind record of
        Turn -> True
        Precrease -> True
        Presentation _ -> False
        Anchoring -> False
        Marking {} -> False
        Loaded {} -> False
  foldAt <- first (resolvingAt place (prettyLine line)) (foldLine (runNearMissBand settings) hingeNamed seen line)
  let room = toleranceOf (IM.elems (materialPoints (theWorking given)))
      sameLine (FoldLine o d) (FoldLine o' d') = abs (cross2 d d') <= room * norm d * norm d' && abs (cross2 d (o' ^-^ o)) <= room * norm d
  unless (all (sameLine foldAt . drawnLine) drawn) (Left (refusedAt place (JoinBroken "the line is not the one its creases were drawn along with the rest of the step's")))
  -- A fold's new crease is lettered by its sense, seen from +z of the paper
  -- as it arrives, which on the flat sheet is the coloured side; a
  -- pre-crease's has no direction, since a later move may fold it either way
  -- (owner decision 14). The paper is creased as it arrives, before any
  -- re-anchoring, so the side is read from the state given. On folded paper
  -- this is the letter for a layer lying face up, and the creasing writes
  -- the other on each layer lying face down ('creaseAcross').
  -- A fold is run as a Turn or a Precrease, never as a Presentation.
  let letter = case kind of
        Precrease -> Unassigned
        _ -> case turnsToward sense given of
          TowardPlusZ -> Valley
          TowardMinusZ -> Mountain
  pure (given, found, seen, foldAt, letter)

-- | Crease the paper where the fold line crosses it with no crease, before
-- the fold turns it: the state, folded and named afresh, and the creases
-- drawn, each with the edges it became and its letter. A line along creases
-- the paper has crosses no face, and changes nothing.
--
-- __On the flat sheet__ the paper is one layer and the line crosses each
-- face once, so every face it crosses is creased, whichever side moves
-- ('chordsAcross').
--
-- __On folded paper__ the line crosses layers, and only the layers that move
-- are creased ("Senbazuru.Origami.ThroughLayers" has the argument for each
-- step):
--
-- 1. The faces that move are the flap containing the seed, which is why the
--    seed is asked for here and not after the creasing ('selectLayers').
-- 2. The fold line is given two ends clear of the model ('foldLineAcross'),
--    and the chosen faces are creased along it, at rest
--    ('creaseLayersThrough'). A chosen face the line does not cross gets
--    nothing; if it crosses none of them, the flap already has its creases
--    along the line, and nothing is creased. The library says that as its
--    refusal @NoPaperUnderTheLine@, the one refusal read here as an answer.
-- 3. The layer order is carried onto the creased paper ('carryOrders').
--    Creasing renumbers every face, so the order written for the old faces
--    is dropped with them, and solving for a new one could choose another
--    stacking than the one the run has shown so far.
--
-- The new creases take the letter they are given: a fold's sense seen from
-- the coloured side, the "raw sense" of decisions D5, or U for a
-- pre-crease's. __On folded paper about half of them are written with the
-- other letter, and that is right__: a layer lying face down shows the
-- pattern's side its other way up, so the fold that is a valley to the
-- reader is a mountain on it ("Senbazuru.Origami.ThroughLayers").
--
-- Creasing moves no paper: a crease made at rest is a line drawn on the
-- paper. So the fold line found before creasing is still the line after it,
-- provided the creased paper is folded from the same face. The anchor's
-- face, cut in two where the line crosses it, is put first again, the face
-- folding holds still. A line through the anchor itself leaves it in no one
-- face, and the last of the answer is then the faces around the anchor, from
-- which the caller moves it ('reanchor') once it knows which of them the
-- move turns. On the flat sheet the faces are then left as traced, since
-- every face of a flat sheet lies where it lies whichever is first. On
-- folded paper one of the faces around the anchor is put first: each is a
-- piece of the face that was held still, so the paper stays where it was.
--
-- __Drawn already.__ The creases of a move may have been drawn with the
-- rest of its step's, before any of them turned paper ('creaseTogether').
-- Then nothing is creased here: the creases are found on the paper as it
-- is, by where they lie on the sheet, since the moves between may have
-- reordered the pattern; and the faces around the anchor are answered as
-- above if the anchor lies on a crease, so that the first of those moves
-- takes it off. If the paper is not as that drawing expected, the line
-- still crossing a face or the creases off the line, this refuses, and the
-- step is made one move at a time instead.
creaseAcross :: Here -> Line -> FoldState -> Folded -> FlatState -> FoldLine -> Assignment -> (Maybe LayerWord, Bool) -> Either SequenceError (V2, [FaceId]) -> Maybe Drawn -> Either SequenceError (FoldState, Folded, FlatState, [(MaterialSegment, [EdgeId], Assignment)], [Int])
creaseAcross place _ state folded flat foldAt letter _ _ (Just drawn)
  | not (null (crossedFaces flat foldAt)) || drawnLetter drawn /= letter || not (all onTheLine (drawnChords drawn)) = Left (refusedAt place (JoinBroken "the creases drawn with the rest of the step's are not the ones this move needs"))
  | otherwise = do
      (faces, holds, inside) <- anchorFaces place (theAnchor state) (theWorking state)
      around <- case inside of
        [_] -> Right []
        _ -> case [i | (i, face) <- zip [0 ..] faces, holds face] of
          [] -> Left (anchorOnNoFace place)
          held -> Right held
      pure (state, folded, flat, [(MaterialSegment (MaterialPoint a) (MaterialPoint b), edgesOn (a, b), letter) | (a, b) <- drawnChords drawn], around)
  where
    material = materialPoints (theWorking state)
    room = toleranceOf (IM.elems material)
    FoldLine origin direction = foldAt
    onTheLine (a, b) = all (either (const False) (\p -> abs (cross2 direction (p ^-^ origin)) <= room * norm direction) . placedAt flat) [a, b]
    edgesOn chord = [EdgeId e | (e, (VertexId u, VertexId v)) <- zip [0 ..] (edgesVertices (theWorking state)), onChord chord u, onChord chord v]
    onChord chord i = maybe False ((<= room) . distanceToSegment chord) (IM.lookup i material)
creaseAcross place line state folded flat foldAt letter (byWord, turnsTowardAbove) seedBefore Nothing = case crossedFaces flat foldAt of
  -- A line that crosses no face needs no crease. Under a word that counts
  -- layers the choosing is still asked, for its refusal: a count cannot
  -- read a line along creases the paper has (owner decision 93). @all
  -- layers@ counts nothing, and such a line has every layer creased.
  []
    | not (any counts byWord) -> Right (state, folded, flat, [], [])
  crossed
    | not (null crossed) && all ((<= atRest) . abs) (edgesFoldAngle (theWorking state)) -> do
        let chords = chordsAcross flat foldAt crossed
        (creased, pieces) <- first (refusedAt place . CreasingRefused) (creaseAllAlongWith AtRest [(a, b, letter) | (a, b) <- chords] (theWorking state))
        (faces, holds, inside) <- anchorAmong creased
        -- Strictly inside one face, the anchor stays, and that face goes
        -- first; on a crease, it is held by the faces around it, and the
        -- caller moves it. On none at all, nothing could say which face to
        -- hold still.
        (ordered, around) <- case inside of
          [i] -> Right (firstOf i faces, [])
          _ -> case [i | (i, face) <- zip [0 ..] faces, holds face] of
            [] -> Left noFaceForAnchor
            held -> Right (faces, held)
        (next, refolded) <- first (refusedAt place . FoldingRefused) (foldNow state {theWorking = creased {facesVertices = ordered}, theFold = Nothing})
        named <- first (resolvingAt place (prettyLine line)) (flatState refolded)
        pure (next, refolded, named, [(MaterialSegment (MaterialPoint a) (MaterialPoint b), ids, letter) | ((a, b), ids) <- zip chords pieces], around)
    | otherwise -> do
        (seed, picked) <- seedBefore
        first (refusedAt place . Selecting) (seedOffTheLine flat foldAt seed)
        let asked = first (refusedAt place . SelectLayersRefused)
            along = twoPointsOf foldAt
        chosen <- case byWord of
          Nothing -> asked (selectLayers (FlapContaining seed picked) along folded)
          -- The fewest layers that turn by themselves, with the seed's side
          -- moving: the library asks whether each count is coupled.
          Just (Counted (FewestLayers fromAbove _ _)) -> asked (selectLayers (FewestLayers fromAbove seed picked) along folded)
          -- A count is taken as it is, and whether it is still joined to
          -- paper that stays is asked of it afterwards.
          Just (Counted counted) -> do
            nearest <- asked (selectLayers counted along folded)
            asked (uncoupled (seed, picked) along nearest folded)
            pure nearest
          -- Every layer: every face the line crosses. Nothing is counted,
          -- so a line along a crease of some layers is no refusal here;
          -- those layers have their crease and are not chosen again.
          Just EveryLayer -> do
            let every = S.fromList crossed
            asked (uncoupled (seed, picked) along every folded)
            pure every
        -- The layers chosen may lie under paper that stays, on the side
        -- they would turn towards, and then they cannot turn that way
        -- (PRDs\/02-language-semantics.md, §6.3, step 4). Asked however the
        -- layers were chosen, by a word or as the flap containing the seed
        -- (owner decision 101): the sweep would refuse such a turn too, as
        -- a layer order broken where the turn starts, but this refusal
        -- names the face in the way.
        ends <- asked (foldLineAcross along folded)
        asked (uncovered turnsTowardAbove ends chosen folded)
        -- With nothing to crease the library has still folded once, to
        -- check the fold it was handed, before it could say so.
        fromMaybe (state {theRefolds = theRefolds state + 1}, folded, flat, [], []) <$> creaseThrough place line state folded foldAt letter chosen
  where
    anchorAmong = anchorFaces place (theAnchor state)
    noFaceForAnchor = anchorOnNoFace place

-- | A fold's layer word on folded paper: one that counts layers from the
-- reader's side, as the library's selector, or @all layers@.
data LayerWord = Counted Selector | EveryLayer

counts :: LayerWord -> Bool
counts = \case
  Counted _ -> True
  EveryLayer -> False

-- | Two points of a fold line, a length of 1 apart: how the library is
-- handed a line.
twoPointsOf :: FoldLine -> (V2, V2)
twoPointsOf (FoldLine origin direction) = (origin, origin ^+^ direction)

-- | A creased pattern's faces; whether a face holds the anchor, its outline
-- included as a closed polygon's is; and the faces the anchor lies strictly
-- inside.
anchorFaces :: Here -> MaterialPoint -> Frame -> Either SequenceError ([[VertexId]], [VertexId] -> Bool, [Int])
anchorFaces place (MaterialPoint anchor) creased = do
  room <- first (refusedAt place . CreasingRefused) (tolerance <$> sheetOf creased)
  let ring = ringOn (materialPoints creased)
      faces = facesVertices creased
      holds face = insideRing room (ring face) anchor || any ((<= room) . (`distanceToSegment` anchor)) (edges (ring face))
  pure (faces, holds, [i | (i, face) <- zip [0 ..] faces, insideRing room (ring face) anchor])

anchorOnNoFace :: Here -> SequenceError
anchorOnNoFace place = refusedAt place (MoveNotRunYet "a new crease that leaves the anchor on no face,")

-- | Crease the chosen faces of folded paper along the fold line, at rest,
-- and carry the layer order onto the creased paper: steps 2 and 3 of
-- 'creaseAcross', which says why each, and what the answer holds. 'Nothing'
-- if the line crosses none of the faces chosen, so that nothing was creased.
creaseThrough :: Here -> Line -> FoldState -> Folded -> FoldLine -> Assignment -> S.Set FaceId -> Either SequenceError (Maybe (FoldState, Folded, FlatState, [(MaterialSegment, [EdgeId], Assignment)], [Int]))
creaseThrough place line state folded foldAt letter chosen = do
  let through = refusedAt place . ThroughLayersRefused
  ends <- first (refusedAt place . SelectLayersRefused) (foldLineAcross (twoPointsOf foldAt) folded)
  case creaseLayersThrough AtRest chosen ends letter folded of
    Left NoPaperUnderTheLine -> Right Nothing
    Left refusal -> Left (through refusal)
    Right made -> do
      (faces, holds, inside) <- anchorFaces place (theAnchor state) (creasedPattern made)
      (ordered, onCrease) <- case inside of
        [i] -> Right (firstOf i faces, False)
        _ -> case [i | (i, face) <- zip [0 ..] faces, holds face] of
          [] -> Left (anchorOnNoFace place)
          i : _ -> Right (firstOf i faces, True)
      let around = if onCrease then [i | (i, face) <- zip [0 ..] ordered, holds face] else []
      -- Folded twice: once to have the creased fold the layer order is
      -- carried onto, and again with that order written on the pattern,
      -- since a fold takes its orders from the pattern it folds.
      (bare, child) <- first (refusedAt place . FoldingRefused) (foldNow state {theWorking = (creasedPattern made) {facesVertices = ordered}, theFold = Nothing})
      orders <- first through (carryOrders folded child)
      (next, refolded) <- first (refusedAt place . FoldingRefused) (foldNow bare {theWorking = (foldedPattern child) {faceOrders = orders}, theFold = Nothing})
      named <- first (resolvingAt place (prettyLine line)) (flatState refolded)
      -- The library folds too, to check each fold it is handed before it
      -- reads one ('untouchedFold'): once in the creasing, for the fold it
      -- creases, and twice in the carrying, for the folds before and after.
      -- A record's cost counts them with the runner's own.
      let counted = next {theRefolds = theRefolds next + 3}
      pure (Just (counted, refolded, named, creasesOf (toleranceOf (IM.elems (materialPoints (creasedPattern made)))) (creasedShares made), around))

-- | The creases a fold through layers drew, as a record keeps them: each
-- face's share of the line, with shares that are one crease on the sheet
-- joined into one, as 'chordsAcross' joins the stretches of a line across a
-- flat sheet.
--
-- Two shares are one crease when they have one letter, lie along one line on
-- the sheet, and meet end to end, all within the sheet's tolerance. Meeting
-- end to end is not enough. Two layers joined by a folded crease have shares
-- that meet on that crease, each the mirror image of the other in it: at an
-- angle unless the fold line meets that crease squarely, and with opposite
-- letters unless the crease is a pre-crease, whose letter is U on every
-- layer. Shares of faces that touch only at a corner can meet there with one
-- letter and two directions. So a pre-crease squarely across a folded crease
-- is one crease through both layers, as it is one line on the sheet, and
-- faces joined by a crease lying flat are one piece of paper, whose shares
-- run straight on.
creasesOf :: Double -> [Share] -> [(MaterialSegment, [EdgeId], Assignment)]
creasesOf room shares = [(MaterialSegment (MaterialPoint a) (MaterialPoint b), es, letter) | (a, b, letter, es) <- joinedAlong room [(shareFrom share, shareTo share, shareAs share, shareEdges share) | share <- shares]]

-- | Move the anchor to one of the faces given, which folding then holds
-- still, chosen as 'sheetState' chooses the default anchor ('anchorIn',
-- PRDs\/02-language-semantics.md, §2.3): in the largest face, at its vertex
-- mean, or at the mean of its largest ear where a face that is not convex
-- leaves its vertex mean outside it or on its outline (owner decision 51).
-- Two moves ask for it: a new crease through the anchor, from the faces
-- around it that the move does not turn (decisions C19), and a move that
-- turns the anchor's paper, from the faces beside its hinge that it holds
-- still (owner decision 3). 'reanchorAt' does the rest.
reanchor :: Here -> FoldState -> Folded -> [FaceId] -> Either SequenceError (FoldState, Folded, Rigid)
reanchor place state folded still = do
  let working = theWorking state
      material = materialPoints working
      faces = [(i, face) | (i, face) <- zip [0 ..] (facesVertices working), FaceId i `elem` still]
  case anchorIn (toleranceOf (IM.elems material)) (ringOn material) faces of
    Just (i, at) -> reanchorAt place state folded i at
    Nothing
      | null faces -> Left (refusedAt place (JoinBroken "no face was left to hold still"))
      | otherwise -> Left (refusedAt place (MoveNotRunYet "an anchor moved to faces with no point found clear of their outlines,"))

-- | Hold face @i@ of the working pattern still from now on, with the anchor
-- at the material point given, which lies in it. The fold handed back is the
-- new one, and with it h, whose inverse carries a line found on the old fold
-- onto the new ('carryLine').
--
-- Folding holds the working pattern's first face where it lay on the sheet.
-- Put another face first, and the whole fold moves by the inverse of h,
-- where h is how that face is placed now: it is the face held still that
-- changes, not the paper. The placement takes h on, so the model stands on
-- the page where it stood, and that is checked, refolded, within 1e-12 of
-- the model's size. On the flat sheet every face lies where it lay, h is the
-- identity, and nothing is placed differently.
--
-- Putting a face first renumbers the faces, so the layer orders are
-- renumbered with them. Their signs stand: each is read against its faces'
-- windings, which are not touched.
reanchorAt :: Here -> FoldState -> Folded -> Int -> V2 -> Either SequenceError (FoldState, Folded, Rigid)
reanchorAt place state folded i anchorAt = do
  let working = theWorking state
      material = materialPoints working
      faces = facesVertices working
      broken = Left . refusedAt place . JoinBroken
  h <- maybe (broken "the new anchor's face has no place in the fold") Right (IM.lookup i (foldedPlacements folded))
  -- The new face is held where it lay on the sheet, so its normal on the page
  -- is where the display sends +z. It must face the reader or away, or no
  -- side of the model faces the reader.
  let shown = thePresentation state `Rigid.after` (thePlacement state `Rigid.after` h)
      V3 _ _ facing = matApply (rigidLinear shown) (V3 0 0 1)
  box <- maybe (broken "the sheet has no extent") Right (boxFromPoints (IM.elems material))
  when (abs facing < 1 - 1e-9) (Left (refusedAt place (ReanchorNotFlat (inSheetLengths box anchorAt) (acos (min 1 (abs facing)) * 180 / pi))))
  let renumber (FaceId f)
        | f == i = FaceId 0
        | f < i = FaceId (f + 1)
        | otherwise = FaceId f
      orders = [o {orderFace = renumber (orderFace o), orderRelativeTo = renumber (orderRelativeTo o)} | o <- faceOrders working]
      moved =
        state
          { theWorking = working {facesVertices = firstOf i faces, faceOrders = orders},
            theAnchor = MaterialPoint anchorAt,
            thePlacement = thePlacement state `Rigid.after` h,
            theFold = Nothing
          }
  (held, refolded) <- first (refusedAt place . FoldingRefused) (foldNow moved)
  stood <- either (const (broken "the paper's vertices cannot be read")) (Right . map (applyRigid (thePlacement state))) (frameVertices (foldedFrame folded))
  stands <- either (const (broken "the refolded paper's vertices cannot be read")) (Right . map (applyRigid (thePlacement moved))) (frameVertices (foldedFrame refolded))
  let scale = modelSpan stood
  unless (length stood == length stands && and (zipWith (\p q -> norm (p ^-^ q) <= 1e-12 * scale) stood stands)) (broken "re-anchoring moved the model on the page")
  pure (held, refolded, h)

-- | A record's edge, numbered as the paper was when the move was made, found
-- on the working pattern now: the edge itself, if nothing has cut it since,
-- or the pieces a later crease cut it into, in order from its first end.
--
-- Creasing appends vertices and never renumbers one, so the edge's two ends
-- are the same vertices now; its pieces are the edges lying between them on
-- the sheet. Edges are renumbered, which is why the record's edge id alone
-- would name some other crease.
piecesNow :: Frame -> Frame -> EdgeId -> [EdgeId]
piecesNow now thenFrame (EdgeId e) = case drop e (edgesVertices thenFrame) of
  (a, b) : _
    | e >= 0 -> case drop e (edgesVertices now) of
        (u, v) : _ | (u, v) == (a, b) -> [EdgeId e]
        _ -> between a b
  _ -> []
  where
    material = materialPoints now
    at (VertexId v) = IM.lookup v material
    room = toleranceOf (IM.elems material)
    between a b = case (at a, at b) of
      (Just p, Just q) ->
        let on x = distanceToSegment (p, q) x <= room
         in map snd . sortOn fst $
              [ (dot (0.5 *^ (x ^+^ y) ^-^ p) (q ^-^ p), EdgeId i)
                | (i, (u, v)) <- zip [0 ..] (edgesVertices now),
                  Just x <- [at u],
                  on x,
                  Just y <- [at v],
                  on y
              ]
      _ -> []

-- | The faces a turn about a hinge carries with the given face: every face
-- reached from it without crossing the hinge. Read from the working pattern
-- alone, so it asks nothing of where the paper lies, which a turn back of
-- paper standing in the air needs.
carriedWith :: Frame -> [EdgeId] -> FaceId -> [FaceId]
carriedWith frame hinge (FaceId start) = go [] [start]
  where
    cut = S.fromList [edgeKey u v | (i, (u, v)) <- zip [0 ..] (edgesVertices frame), EdgeId i `elem` hinge]
    rings = IM.fromList (zip [0 ..] (facesVertices frame))
    owners = M.fromListWith (++) [(edgeKey u v, [f]) | (f, ring) <- IM.toList rings, (u, v) <- ringEdges ring]
    beyond f = [g | Just ring <- [IM.lookup f rings], (u, v) <- ringEdges ring, S.notMember (edgeKey u v) cut, g <- M.findWithDefault [] (edgeKey u v) owners, g /= f]
    go seen [] = map FaceId (reverse seen)
    go seen (f : rest)
      | f `elem` seen = go seen rest
      | otherwise = go (f : seen) (beyond f ++ rest)

-- | The faces beside a hinge that a turn of the given faces holds still,
-- each once: any of them can stay put while the rest turns.
stillBeside :: Frame -> [EdgeId] -> [FaceId] -> [FaceId]
stillBeside frame hinge moving =
  nub
    [ FaceId f
      | (f, ring) <- zip [0 ..] (facesVertices frame),
        FaceId f `notElem` moving,
        any (`elem` [edgeKey u v | (u, v) <- ringEdges ring]) hingePairs
    ]
  where
    hingePairs = [edgeKey u v | (i, (u, v)) <- zip [0 ..] (edgesVertices frame), EdgeId i `elem` hinge]

-- | A face's corners on the sheet, from a pattern's points.
ringOn :: IM.IntMap V2 -> [VertexId] -> [V2]
ringOn material face = [p | VertexId v <- face, Just p <- [IM.lookup v material]]

-- | Each vertex of a working pattern where it lies on the sheet: the pattern's
-- own coordinates, since a working pattern is never folded in place.
materialPoints :: Frame -> IM.IntMap V2
materialPoints frame = IM.fromList (zip [0 ..] [V2 x y | x : y : _ <- verticesCoords frame])

-- | Which side of a record's hinge crease its moving paper lay, found on the
-- working pattern now: the face beside a piece of that crease that lies the
-- same way round it as one of the record's moving faces did.
--
-- Face ids do not survive the re-tracing a new crease makes, so the side is
-- read from the rings. Every ring of the working pattern runs anticlockwise
-- on the sheet, as 'sheetState' winds them and as tracing does, so a face
-- lies to the left of an edge it runs along forwards and to the right of one
-- it runs along backwards. A piece runs the way its crease ran, since
-- cutting keeps every crease's direction from its first end, so "left of the
-- piece" and "left of the crease" are one side.
movingSideNow :: Frame -> Frame -> [FaceId] -> EdgeId -> EdgeId -> Maybe FaceId
movingSideNow now thenFrame moving (EdgeId thenEdge) (EdgeId piece) = do
  (a, b) <- listToMaybe (drop thenEdge (edgesVertices thenFrame))
  (u, v) <- listToMaybe (drop piece (edgesVertices now))
  wanted <- listToMaybe [s | FaceId g <- moving, ring <- take 1 (drop g (facesVertices thenFrame)), let s = sideOf ring a b, s /= 0]
  listToMaybe [FaceId f | (f, ring) <- zip [0 ..] (facesVertices now), sideOf ring u v == wanted]
  where
    -- +1 if the face lies left of a -> b, -1 if right, 0 if it does not run
    -- along that edge.
    sideOf ring a b
      | (a, b) `elem` pairs = 1 :: Int
      | (b, a) `elem` pairs = -1
      | otherwise = 0
      where
        pairs = zip ring (drop 1 ring ++ take 1 ring)

-- | Turn one recorded move back: its own hinge and seed, by the change of
-- angle it made. Skipped if its creases all lie flat already; refused if a
-- later move changed one of them.
--
-- The record numbers its edges and faces as the paper was then; a later
-- move may have creased the paper since, so each is found on the paper as it
-- is now ('piecesNow', 'movingSideNow'), and the new record numbers them as
-- now.
undoOne :: RunSettings -> Here -> (FoldState, [MoveRecord]) -> MoveRecord -> Either SequenceError (FoldState, [MoveRecord])
undoOne settings place (state, made) earlier = do
  let working = theWorking state
      thenFrame = surfaceFrame (recordBefore earlier)
      -- Each recorded hinge edge with its pieces now, and then each pair.
      found = [(e, piecesNow working thenFrame e) | e <- concatMap snd (recordHinge earlier)]
      pairs = [(e, p) | (e, ps) <- found, p <- ps]
      hinge = map snd pairs
      (before, after) = recordAngles earlier
      now = edgesFoldAngle working
      angle angles (EdgeId e) = IM.lookup e (IM.fromList (zip [0 ..] angles))
      flat e = maybe True ((<= atRest) . abs) (angle now e)
  -- Creasing only adds, so every recorded crease is on the paper still. One
  -- that is not cannot be judged flat or folded, and is refused rather than
  -- passed over as though it lay flat.
  case [e | (e, []) <- found] of
    e : _ -> Left (refusedAt place (UnfoldChangedSince e))
    [] -> Right ()
  case pairs of
    (firstThen, first') : _
      | not (all flat hinge) -> do
          case [p | (e, p) <- pairs, angle now p /= angle after e] of
            p : _ -> Left (refusedAt place (UnfoldChangedSince p))
            [] -> Right ()
          let travel = fromMaybe 0 ((-) <$> angle before firstThen <*> angle now first')
              (seed, moving) = case recordMoving earlier of
                (m, faces) : _ -> (m, faces)
                [] -> (MaterialPoint (V2 0 0), [])
          (current, foldedNow) <- first (refusedAt place . FoldingRefused) (foldNow state)
          let sideIn st = maybe (Left (refusedAt place (Selecting NothingSelected))) Right (movingSideNow (theWorking st) thenFrame moving firstThen first')
          side' <- sideIn current
          -- Turning back paper that holds the anchor's face re-anchors, as a
          -- fold does (owner decision 3): a later move may have re-anchored
          -- onto the paper this one moved.
          let carried = carriedWith working hinge side'
          (turning, folded, side) <-
            if FaceId 0 `elem` carried
              then do
                (moved, refolded, _) <- reanchor place current foldedNow (stillBeside working hinge carried)
                side <- sideIn moved
                Right (moved, refolded, side)
              else Right (current, foldedNow, side')
          motion <- first (refusedAt place . FlapRefused) (prepareFlapAlong hinge side travel folded)
          turn <- first (refusedAt place . FlapRefused) (checkFlap (runSweep settings) motion)
          let stretches = [(segment, [p | (e, ps) <- found, e `elem` recorded, p <- ps]) | (segment, recorded) <- recordHinge earlier]
          record <- first (refusedAt place . FlapRefused) (recordOf place stretches [] (theAnchor state, theAnchor turning) (thePresentation turning) (thePlacement turning) seed [ResolvedTurnedBack (recordStep earlier) (recordStepName earlier)] turn)
          next <- handOn place turning folded record
          pure (next, made ++ [refoldsSince state next record])
    _ -> Right (state, made)

-- | Whether a record's move turns paper that is not where the step's figure
-- draws it: the first point of such paper found, in sheet lengths, or
-- 'Nothing' if all of it is where the figure shows it. A record that turns
-- no paper turns none away from the figure.
--
-- The paper is the record's moving faces, named by their corners on the
-- sheet, since the move may have creased the paper and re-anchored, which
-- renumbers faces but never moves a material point. Each face is compared
-- where the paper lay as the move began, the state and surface it started
-- from, and where the figure shows it, both as displayed. In each, the face
-- is found by a point clear of its outline ('pointInside'), never by a
-- point on it, where the corners of several faces can meet; the face found
-- there holds the whole of the record's face, since within a step faces are
-- only ever cut, never joined. Its corners are then placed by that face's
-- own placement and compared, within the sheet's tolerance. A sliver too
-- thin to hold such a point is not compared.
--
-- Compared where the move began, not in the record's own before, because
-- an @unfold@ of several moves makes a record for each, and a later one
-- starts from paper an earlier one of the same move turned; that is one
-- move, drawn on the figure as one, and only paper earlier moves of the
-- step left elsewhere is what this asks about.
--
-- 'Left' says the paper could not be found in one of the two at all, which
-- is the runner's fault and not the move's.
leavesFigure :: Figure -> FoldState -> Surface V2 -> MoveRecord -> Maybe (Either Text V2)
leavesFigure figure state surface record = case recordEvidence record of
  SweptHinge _ -> listToMaybe [problem | ring <- moving, Just problem <- [check ring]]
  _ -> Nothing
  where
    before = recordBefore record
    material = [sampleMaterial s | s <- surfaceSamples before]
    room = toleranceOf material
    moving = [ring | FaceId f <- concatMap snd (recordMoving record), face <- take 1 (drop f (facesVertices (surfaceFrame before))), let ring = [m | VertexId v <- face, m <- take 1 (drop v material)]]
    check ring = do
      p <- pointInside room ring
      case (shownAt room (displayOf state) surface p ring, shownAt room (displayOf (figureState figure)) (figureSurface figure) p ring) of
        (Just now, Just drawn)
          | and (zipWith (\a b -> norm (a ^-^ b) <= room) now drawn) -> Nothing
          | otherwise -> Just (Right (maybe p (`inSheetLengths` p) (boxFromPoints material)))
        _ -> Just (Left "the paper a move turns is in no face of the paper it started from, or of its step's figure")

-- | Where material points lie in a surface, as displayed: placed by the one
-- face that holds the point @p@ clear of its outline, through the affine map
-- that takes that face's corners on the sheet to where they lie. The points
-- placed are a face's corners, which lie on outlines and so cannot find a
-- face themselves; @p@, a point inside the same face, finds it for them.
-- 'Nothing' if no face holds @p@, or the face found has no three corners
-- that are not in a line.
shownAt :: Double -> Rigid -> Surface V2 -> V2 -> [V2] -> Maybe [V3]
shownAt room display surface p points = case [corners | face <- facesVertices (surfaceFrame surface), let corners = [(m, x) | VertexId v <- face, (m, x) <- take 1 (drop v placed)], insideRing room (map fst corners) p] of
  corners : _ -> do
    ((ma, xa), (mb, xb), (mc, xc)) <- widest corners
    let whole = cross2 (mb ^-^ ma) (mc ^-^ ma)
        at m =
          let u = cross2 (m ^-^ ma) (mc ^-^ ma) / whole
              v = cross2 (mb ^-^ ma) (m ^-^ ma) / whole
           in applyRigid display (xa ^+^ (u *^ (xb ^-^ xa)) ^+^ (v *^ (xc ^-^ xa)))
    Just (map at points)
  [] -> Nothing
  where
    placed = zip [sampleMaterial s | s <- surfaceSamples surface] (surfacePositions surface)
    -- The three corners spanning the largest triangle, so that the map
    -- divides by as little rounding as the face allows.
    widest corners = case [(abs (cross2 (b ^-^ a) (c ^-^ a)), (ca, cb, cc)) | (i, ca@(a, _)) <- zip [0 :: Int ..] corners, (j, cb@(b, _)) <- zip [0 ..] corners, i < j, (k, cc@(c, _)) <- zip [0 ..] corners, j < k] of
      [] -> Nothing
      triples -> case maximumBy (comparing fst) triples of
        (area, corner3) | area > 0 -> Just corner3
        _ -> Nothing

-- | The record of a checked turn, at this place.
recordOf :: Here -> [(MaterialSegment, [EdgeId])] -> [(MaterialSegment, [EdgeId], Assignment)] -> (MaterialPoint, MaterialPoint) -> Rigid -> Rigid -> MaterialPoint -> [ResolvedReference] -> CheckedFlap -> Either FlapError MoveRecord
recordOf place = hingeTurn (placeStep place) (placeMove place) (placeName place) (placeCaption place) (placeOrigin place)

-- | Hand the state on: write the accepted angles and orders onto the working
-- pattern, fold it afresh, and check the paper landed where the turn left it,
-- positions within 1e-12 of the model's size and everything else exactly.
handOn :: Here -> FoldState -> Folded -> MoveRecord -> Either SequenceError FoldState
handOn place state folded record = do
  let accepted = surfaceFrame (recordAfter record)
      next = (foldedPattern folded) {edgesFoldAngle = edgesFoldAngle accepted, faceOrders = faceOrders accepted, frameExtras = mempty}
      broken = Left . refusedAt place . JoinBroken
  (handed, refolded) <- first (refusedAt place . FoldingRefused) (foldNow state {theWorking = next, theFold = Nothing})
  let landed = foldedFrame refolded
  expected <- either (const (broken "the accepted surface's vertices cannot be read")) Right (frameVertices accepted)
  actual <- either (const (broken "the refolded paper's vertices cannot be read")) Right (frameVertices landed)
  let scale = modelSpan expected
  unless (length expected == length actual && and (zipWith (\p q -> norm (p ^-^ q) <= 1e-12 * scale) expected actual)) (broken "its vertices are not where the checked turn left them")
  unless (edgesFoldAngle landed == edgesFoldAngle accepted) (broken "its crease angles differ")
  unless (edgesVertices landed == edgesVertices accepted) (broken "its creases differ")
  unless (map sort (facesVertices landed) == map sort (facesVertices accepted)) (broken "its faces differ")
  unless (sortOn orderKey (faceOrders landed) == sortOn orderKey (faceOrders accepted)) (broken "its layer orders differ")
  unless (verticesCoords (foldedPattern refolded) == verticesCoords (foldedPattern folded)) (broken "its material coordinates differ")
  pure handed
  where
    orderKey o = (orderFace o, orderRelativeTo o)

-- | The working pattern folded, and the state keeping that fold: the fold
-- it keeps already, if any, else the pattern folded afresh, which is one
-- refold, counted ('theRefolds'). This is the one place the runner folds,
-- so that no refold goes uncounted; the folds the library makes inside a
-- crease through layers are added where it is called ('creaseAcross' and
-- 'creaseThrough').
foldNow :: FoldState -> Either FoldingError (FoldState, Folded)
foldNow state = case theFold state of
  Just folded -> Right (state, folded)
  Nothing -> do
    folded <- foldFrameWith (theWorking state)
    Right (state {theFold = Just folded, theRefolds = theRefolds state + 1}, folded)

-- | A move's record, with the refolds the runner made for it since the
-- state it started from added to its cost.
refoldsSince :: FoldState -> FoldState -> MoveRecord -> MoveRecord
refoldsSince from to = addRefolds (theRefolds to - theRefolds from)

refusedAt :: Here -> MoveFailure -> SequenceError
refusedAt place = StepRefused (placeStep place) (placeName place) (originSpan (placeOrigin place))

resolvingAt :: Here -> Text -> ResolveProblem -> SequenceError
resolvingAt place = ResolveRefused (InStep (placeStep place) (placeName place)) (originSpan (placeOrigin place))

-- | A move this runner does not make yet, in the words an author writes it.
moveWords :: Core -> Text
moveWords = \case
  CoreFold {} -> "\"fold\""
  CorePrecrease {} -> "\"pre-crease\""
  CoreUnfold {} -> "\"unfold\""
  CoreTurnOver {} -> "\"turn over\""
  CoreRotate {} -> "\"rotate\""
  CoreAnchor {} -> "\"anchor\""
  CoreMark {} -> "\"mark\""
  CoreMacro {} -> "a macro move"
  CoreContinue {} -> "\"continue\""
  CoreTogether {} -> "\"together\""
  CorePose {} -> "\"pose\""
  CoreRepeat {} -> "\"repeat\""
  CoreCheckpoint {} -> "\"checkpoint\""
  CoreNotModelled {} -> "\"not modelled\""
  CoreExpectRefused {} -> "\"expect refused\""
