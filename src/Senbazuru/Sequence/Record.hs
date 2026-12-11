-- |
-- Module      : Senbazuru.Sequence.Record
-- Description : What a run hands back for each move: the paper before and after, and the evidence that the move could be made.
--
-- A run folds a sheet one move at a time, and each move leaves one /move
-- record/ (see docs/glossary.md, "Fold sequences"); only @let@, @not
-- modelled@ and @expect refused@ leave none. So far a record holds a turn
-- about a hinge, a pre-crease, which is such a turn checked and laid flat
-- again, a change of presentation, which moves no paper, an @anchor P@,
-- which moves none either and holds other paper still, or a @mark@, which
-- moves none and names a point of paper ('MoveKind'); the section \"What is
-- not here yet\" says what the other moves will bring. Three
-- readers take records rather than the folded frames a run also writes: the
-- page of steps, which draws each move's arrows by the kind it was written
-- as ("Senbazuru.Render.Sequence"); the material study,
-- which settles a move's paper as a sheet that bends; and the animated export.
-- A record is the one value all three read, so its shape is an agreement
-- between them, and this header is where that agreement is kept.
--
-- == What a record holds
--
-- Where the move sits: its step's number, name and caption, its place in the
-- step, and the move as the author wrote it ('recordOrigin'). Then the paper
-- itself: the folded surface just before the move and just after it, the
-- creases it turned about (its /hinge/), the paper that moved, named by the
-- point the author picked it out with (its /seed/) and by the faces that
-- point picked, and the one face beside the hinge that was held still. Then
-- the evidence that the move was possible: for a turn about a hinge, the
-- library's check that the moving paper passes through no other paper on its
-- way. Last, what the move cost ('recordCost'), as counted work, never time:
-- the sweep intervals its check examined, and its /refolds/, each a fold of
-- the whole pattern afresh from its angles (see docs/glossary.md, "Fold
-- sequences" and "Geometry"). A change that makes a run do more
-- work, or less, changes a count a test pins (PRDs\/09-testing-and-acceptance.md,
-- E2), so caching a fold is a reviewed change rather than a silent one.
--
-- Points and segments a record names on the paper are in /material
-- coordinates/, where the paper lay on the flat sheet before any folding (see
-- docs/glossary.md, "Geometry"). An author names paper by
-- where it was on the sheet, never by an id, and a material point stays the
-- same point of paper however the model is folded.
--
-- == Three rules a reader relies on
--
-- * __Unpresented.__ The surfaces are as folding computed them, with the
--   anchor's face lying where it lay on the sheet. Nothing about how the
--   model stands or is shown on a page, re-anchored, turned over or spun, is
--   applied to them; 'recordPlacement' and 'recordPresentation' say that,
--   'displayBefore' and 'displayAfter' put the two together, and
--   'displayedFrame' shows a surface under one of them as a frame, the one
--   function the written states are shown by.
--   This matters most to the material study. It reads which of two touching
--   faces lies on top by whether each face's normal points up, along +z, and
--   it solves for contact along +z; a model turned over for the page flips
--   every normal, so every above-and-below would be read the wrong way round.
-- * __One numbering.__ Both surfaces number faces and edges alike, and so
--   does a pre-crease's folded pose ('recordFoldedPose'), so the ids in
--   'recordHinge', 'recordMoving' and 'recordStationary' mean the same paper
--   in each. A turn about a hinge never cuts the paper, so it never
--   renumbers it.
-- * __Nothing stored twice.__ What the surfaces already hold is read from them:
--   the layer orders, and the crease angles ('recordAngles').
--
-- == Made only from a checked turn
--
-- The constructor and its fields are not exported. 'hingeTurn' makes a
-- record from a 'CheckedFlap', the library's proof that one turn about a
-- hinge passes through no paper, and takes both surfaces, the moving faces
-- and the face held still from that one turn. So no record can pair the paper
-- before one fold with the paper after another, and every record's evidence
-- describes the record's own move. The same reasoning made
-- 'Senbazuru.Sequence.Check.Checked' opaque. The three other makers,
-- 'presented', 'anchoring' and 'marking', take a single surface for both, so
-- they pair nothing, and their evidence says that no paper moved.
-- 'asPrecrease' makes a pre-crease's record from its fold's, and moves no
-- surface in from outside: the fold's after becomes the folded pose, and its
-- before the after too.
--
-- Two parts are the runner's word, not the turn's: the hinge as stretches on
-- the sheet, and the seed. A turn does not say how its hinge edges group into
-- the author's fold line, layer by layer, nor which point the author named
-- the paper by; the runner, which resolved both, does. The cost is shared: a
-- record counts what the turn and its own two surfaces took, and the runner
-- adds the refolds it made around them ('addRefolds'), such as the fold that
-- checks where the paper landed, which needs the record made first.
--
-- == What is not here yet
--
-- The design sketches more fields than a turn about a hinge fills
-- (@PRDs\/decisions.md@, §5). Each arrives with the first move that fills it,
-- because a field nothing fills is a promise no test can check:
--
-- * the stacking chosen, with layer-selective folds; and the macro bindings,
--   with macro moves;
-- * a pose part-way along the move (@recordPoseAt@ in the design), with its
--   first reader, the material study's grips or the animated export. A
--   pre-crease's end, the one pose a page needs that neither surface holds,
--   does not wait for it: the record keeps that surface ('recordFoldedPose');
-- * the evidence for a state with no route, or a sampled macro move.
--
-- Four of the sketch's fields change. Its @recordLabel@, the step's caption
-- (@PRDs\/01-architecture.md@, §5.8), is 'recordCaption', the language's own
-- word for it. Its @recordPath@, the names a move sits under, is
-- 'recordStepName', a single name, since a step's own name is so far the only
-- one a move can sit under. Its @recordSpan@ is 'recordOrigin',
-- which keeps the move as the author wrote it beside the span, so that a
-- reader can quote the move and not only point at it. Its @recordStationary@,
-- a @Maybe@ pairing a face with a material point, is the face alone: every
-- turn about a hinge holds one face still, and the face's material
-- coordinates are in 'recordBefore'. It becomes a @Maybe@ again with the
-- first move that holds nothing still.
--
-- == What a page reads as the move's kind
--
-- A page is to draw a valley arrow, a mountain arrow or an unfold arrow, and
-- 'MoveKind' cannot say which: its 'Turn' is a fold and an unfold alike, and a
-- 'Precrease' carries no sense, since the crease it leaves is drawn flat. So a
-- record also gives the move's /sense/ ('recordSense'), valley or mountain as
-- the author wrote it, which is to say as the reader sees it, and whether it
-- turned an earlier step back ('recordUnfolds'). The sense is the written one
-- on purpose, not the /raw sense/ creasing is handed, which is negated when
-- the model is shown turned over (docs\/glossary.md, \"Sense\"): an arrow is
-- drawn on the model as the reader sees it, so a valley fold made after a
-- turn-over is a valley arrow, though the crease it leaves is lettered @M@ on
-- the paper. A renderer may take no 'Sequence.*' module but this one and the
-- errors', so the types of the sense and of the two presentation moves,
-- 'Sense', 'PageAxis' and 'Turning', are re-exported here.
--
-- == The line a turn-over or a rotate turned about
--
-- A page draws a turn-over's loop across the line the model was turned
-- about (PRDs\/06-prd-step-diagrams.md, R-06-11), and a record gives that
-- line ('presentationAxis'). It stores none: the line runs through the
-- middle of the model as the reader saw it before the turn, 'recordBefore'
-- under 'displayBefore', in the direction the move names. The rule that
-- finds the middle ('middleOf'), and the turns the runner makes about it
-- ('turnOverAbout', 'eighthTurnsAbout'), are defined here rather than in
-- "Senbazuru.Sequence.Run", the runner, because a renderer may import this
-- module and not that one, and a second copy of the rule in a renderer
-- could drift from the one the run turned by.
--
-- The middle is the model's as shown, not as folded, and the two are not
-- the same point. Once a run has re-anchored onto paper lying face down, the
-- model as folded is placed by a half turn before it is shown, and its
-- middle as folded can lie half a sheet from the middle the reader sees.
--
-- == The mistake to avoid
--
-- 'recordAfter' is the paper at the end of the move, but it is not where a
-- settle starts. The material study starts from 'recordBefore', a flat state
-- whose layer orders hold, and reaches the move's pose by holding and
-- gripping paper; a wing at 90° shares no plane with the body, so the
-- surface after the move has no layer orders between them to start from.
module Senbazuru.Sequence.Record
  ( -- * Paper named on the sheet
    MaterialPoint (..),
    MaterialSegment (..),

    -- * The record
    MoveRecord,
    MoveKind (..),
    Presenting (..),
    recordKind,
    recordStep,
    recordMoveIndex,
    recordStepName,
    recordCaption,
    recordOrigin,
    recordBefore,
    recordAfter,
    recordFoldedPose,
    recordEvidence,
    recordHinge,
    recordNewCreases,
    recordAnchor,
    recordPresentation,
    recordPlacement,
    displayBefore,
    displayAfter,
    displayedFrame,
    recordMoving,
    recordStationary,
    recordResolved,
    recordSense,
    recordUnfolds,
    recordsOfOneMove,
    recordMark,
    presentationAxis,
    recordCost,
    recordAngles,
    ResolvedReference (..),
    RouteEvidence (..),
    StepCost (..),

    -- * The move's words a page reads, from "Senbazuru.Sequence.Syntax"
    Sense (..),
    PageAxis (..),
    Turning (..),

    -- * The turn a presentation makes
    turnOverAbout,
    eighthTurnsAbout,

    -- * Making one
    hingeTurn,
    asPrecrease,
    presented,
    anchoring,
    marking,
    checkpointed,
    addRefolds,

    -- * A run
    Run (..),
    StepOutcome (..),
    ExpectedRefusal (..),
    RunStop (..),
    runRefusal,

    -- * Its states, as written
    WrittenState (..),
    writtenStates,

    -- * Its report
    renderRunReport,
  )
where

import Control.Monad (join, unless)
import Data.Aeson (Value, object, toJSON, (.=))
import Data.Aeson.KeyMap qualified as KM
import Data.IntMap.Strict qualified as IM
import Data.List (sort, sortOn)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Explain (Explain (..), decimal, tshow)
import Senbazuru.Fold.Query (assignmentAtRest)
import Senbazuru.Fold.Types (Assignment (..), EdgeId (..), FaceId (..), FaceOrder (..), Frame (..), VertexId (..))
import Senbazuru.Geometry (V2 (..), boxFromPoints)
import Senbazuru.Geometry.Polygon (distanceToSegment, signedArea)
import Senbazuru.Geometry.Rigid (Rigid, applyRigid, identity, rotationAboutDegrees)
import Senbazuru.Geometry.Rigid qualified as Rigid
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Flap (CheckedFlap, FlapError, flapAt, flapCheck, flapMovingFaces, flapRefolds, flapStationaryFace)
import Senbazuru.Origami.HingeSweep (sweepIntervals)
import Senbazuru.Origami.Surface (Surface, materialFrame, materialU, materialV, surfaceFrame, surfaceSamples)
import Senbazuru.Sequence.Elaborate (Origin (..))
import Senbazuru.Sequence.Error (MoveFailure (..), SequenceError (..), WriteProblem (..))
import Senbazuru.Sequence.Pretty (prettyMove)
import Senbazuru.Sequence.SheetLengths (inSheetLengths)
import Senbazuru.Sequence.Syntax (Move (..), Name (..), PageAxis (..), RefusalKind (..), Sense (..), Span, Turning (..))

-- | A point of paper, where it lay on the flat sheet before any folding.
newtype MaterialPoint = MaterialPoint V2
  deriving stock (Eq, Show)

-- | A straight stretch of paper between two material points, such as one
-- layer's part of a fold line.
data MaterialSegment = MaterialSegment !MaterialPoint !MaterialPoint
  deriving stock (Eq, Show)

-- | How a move is known to be possible. A value rather than a flag, because a
-- reader can do things with it: the page draws a turn part-way through from
-- the checked turn. The evidence for the moves still to come joins these as
-- constructors (see the header).
data RouteEvidence
  = -- | A turn about a hinge, checked over its whole path: the moving paper
    -- passes through no other paper from start to end.
    SweptHinge CheckedFlap
  | -- | A change of how the model is shown, a turn-over or a rotate: no
    -- paper moved, so there was no path to check.
    Presented
  | -- | No paper moved and nothing was shown differently: @anchor P@, which
    -- changes only which paper is held still, or @mark A = P@, which changes
    -- nothing and names a point of paper ('Marking'). There was no path to
    -- check. Which of the two a record is, its kind says.
    NoMotion
  | -- | A @checkpoint@ (PRDs\/02-language-semantics.md, §9): the paper was
    -- replaced by a file's. Only the state is known; how the paper got
    -- there from where it was is not claimed, and nothing checked it.
    StateOnly
  deriving stock (Eq, Show)

-- | One move of a run, as its readers take it. Made by 'hingeTurn'; the
-- header says what each part is for and what is still to come.
--
-- Its parts are read through the functions below, not through exported field
-- names: an exported field can be set by record update outside this module,
-- which would let anyone pair one turn's paper with another's.
data MoveRecord = MoveRecord
  { theStep :: !Int,
    theMoveIndex :: !Int,
    theStepName :: !(Maybe Name),
    theCaption :: !(Maybe Text),
    theOrigin :: !Origin,
    theBefore :: !(Surface V2),
    theAfter :: !(Surface V2),
    theFoldedPose :: !(Maybe (Surface V2)),
    theEvidence :: !RouteEvidence,
    theHinge :: ![(MaterialSegment, [EdgeId])],
    theNewCreases :: ![(MaterialSegment, [EdgeId], Assignment)],
    theAnchor :: !(MaterialPoint, MaterialPoint),
    thePresentation :: !(Rigid, Rigid),
    thePlacement :: !(Rigid, Rigid),
    theKind :: !MoveKind,
    theMoving :: ![(MaterialPoint, [FaceId])],
    theStationary :: !FaceId,
    theResolved :: ![ResolvedReference],
    theCost :: !StepCost
  }
  deriving stock (Eq, Show)

-- | What a move cost, as counted work (PRDs\/09-testing-and-acceptance.md,
-- §6.1): the same on every machine given the same bits, as a time is not.
data StepCost = StepCost
  { -- | The intervals of the turn the sweep examined, each one a stretch of
    -- the turn it showed clear or split in two to look closer; none for a
    -- move that turns no paper.
    costSweepIntervals :: !Int,
    -- | How many times the move folded the whole pattern afresh from its
    -- angles, each one 'Senbazuru.Origami.Folding.foldFrameWith' call.
    costRefolds :: !Int
  }
  deriving stock (Eq, Show)

-- | What kind of move a record is of: what a reader may take from its two
-- surfaces.
data MoveKind
  = -- | A turn about a hinge, a fold or the unfold of one: the paper ends
    -- where the turn left it.
    Turn
  | -- | A pre-crease (owner decision 14): the paper is folded along a line
    -- and laid flat again, so it ends where it began, creased along the
    -- line. Its record keeps the fold's evidence, which was checked over its
    -- whole path, and the surface the fold reached ('recordFoldedPose'). The
    -- kind carries no sense, since a crease it draws has none; the sense the
    -- author wrote is the record's 'recordSense'.
    Precrease
  | -- | A change of presentation (decisions D5): the whole model is shown
    -- turned, and no paper moves. Its two surfaces are one; its presentation
    -- changes, and 'Presenting' says which turn the author wrote.
    Presentation Presenting
  | -- | @anchor P@ (PRDs\/02-language-semantics.md, §2.3): from now on the
    -- paper at P is held still, and no paper moves. Its two surfaces are
    -- one, held from the new anchor's face as a re-anchoring move's are
    -- ('recordPlacement').
    Anchoring
  | -- | @mark A = P@ (PRDs\/02-language-semantics.md, §4.5): the name, and
    -- the point of paper it pins, which a page labels wherever that paper
    -- shows. No paper moves, and nothing is held differently. The point is
    -- kept here, beside its name, rather than in the record's evidence,
    -- which is 'NoMotion' as an @anchor P@'s is: evidence says how a move is
    -- known to be possible, and a kind says what the move was, as
    -- 'Presentation' carries the turn written.
    Marking Name MaterialPoint
  | -- | @checkpoint "path" { … }@ (PRDs\/02-language-semantics.md, §9): the
    -- paper was replaced by the file at the path, as the source wrote it.
    -- With it, the creases the file has that the paper before had not, and
    -- those the paper before had that the file has not, each a stretch on
    -- the sheet, compared by where they run and not by their letter. __This is the one record whose two surfaces are not
    -- numbered alike__: the file numbers its own vertices, edges and faces,
    -- so nothing may pair one surface's ids with the other's, and a page
    -- draws no motion between them.
    Loaded FilePath [MaterialSegment] [MaterialSegment]
  deriving stock (Eq, Show)

-- | Which turn a change of presentation was, as written. Kept because the
-- two presentations a record holds cannot always say it: @k/8 turn
-- clockwise@ is the same motion as @(8 - k)/8 turn anticlockwise@, and a
-- half turn has no direction at all, yet a page draws the turn the author
-- wrote (PRDs\/06-prd-step-diagrams.md, \"Which turn a turn over or rotate
-- record was\").
data Presenting
  = -- | @turn over left-right@ or @top-bottom@: shown from the other side.
    TurnedOver PageAxis
  | -- | @rotate k/8 turn@: turned on the page by k eighths, the same side
    -- up.
    Rotated Int Turning
  deriving stock (Eq, Show)

-- | A reference as the run resolved it, for the report: the words the author
-- wrote, and what they named, in sheet lengths. A fold resolves two: its
-- line, and the point that names the paper it moves.
data ResolvedReference
  = -- | The fold line as written, where the paper lay when the move was
    -- made: through its point nearest the middle of the paper, pointing east,
    -- or north for a line running north-south, as a refusal shows a line.
    ResolvedLine Text V2 V2
  | -- | The words naming the moving paper, and the point of paper they named:
    -- a @moving@ point, an alignment fold's first argument, or for
    -- @L1 to L2@, the first line, which names its paper by a face beside it.
    ResolvedSeed Text V2
  | -- | For an @unfold@, the step whose move it turns back, and the step's
    -- name: an unfold of several steps makes a record for each.
    ResolvedTurnedBack Int (Maybe Name)
  deriving stock (Eq, Show)

-- | The step's number, counted from 1, as a refusal names it.
recordStep :: MoveRecord -> Int
recordStep = theStep

-- | The move's place in its step, counted from 1. A step such as \"fold and
-- unfold both diagonals\" holds more than one move.
recordMoveIndex :: MoveRecord -> Int
recordMoveIndex = theMoveIndex

-- | The step's name, if the author gave it one: what @unfold c1@ refers to.
recordStepName :: MoveRecord -> Maybe Name
recordStepName = theStepName

-- | The step's caption, if the author gave it one: what a page prints under
-- the step's picture.
recordCaption :: MoveRecord -> Maybe Text
recordCaption = theCaption

-- | What kind of move this is: a turn, or a pre-crease that ends where it
-- began.
recordKind :: MoveRecord -> MoveKind
recordKind = theKind

-- | The move as the author wrote it, and where.
recordOrigin :: MoveRecord -> Origin
recordOrigin = theOrigin

-- | The folded surface just before the move. Unpresented; the material study
-- starts here.
recordBefore :: MoveRecord -> Surface V2
recordBefore = theBefore

-- | The folded surface just after the move, numbered as 'recordBefore'. The
-- next record's 'recordBefore' is this surface again, unless the next move
-- creased the paper before it turned it: then its 'recordBefore' is this
-- paper with the new creases, lying at rest, and numbered afresh.
recordAfter :: MoveRecord -> Surface V2
recordAfter = theAfter

-- | A pre-crease's folded pose: the surface its fold reached before the
-- paper was laid flat again, numbered as 'recordBefore' and unpresented as
-- both are. 'Nothing' for every other move: a turn's end is its
-- 'recordAfter', and a change of presentation or an @anchor@ folds nothing.
--
-- A pre-crease's 'recordAfter' is its 'recordBefore', so this is the one
-- place its fold's end can be read, which a run's page needs for the
-- pre-crease's arc there and back, drawn under 'displayBefore'
-- (PRDs\/06-prd-step-diagrams.md, R-06-16, R-06-17; "Senbazuru.Render.Sequence"). It is the surface the fold's
-- own record was made with, kept, so a reader takes it without folding the
-- pattern again and without a 'FlapError' to handle, as rebuilding it from
-- the record's 'SweptHinge' evidence with 'flapAt' would bring.
recordFoldedPose :: MoveRecord -> Maybe (Surface V2)
recordFoldedPose = theFoldedPose

-- | How the move is known to be possible.
recordEvidence :: MoveRecord -> RouteEvidence
recordEvidence = theEvidence

-- | The hinge: each stretch of fold line on the sheet, with the edges of
-- 'recordBefore' that lie along it. Creases joined end to end along one line
-- on the sheet are one stretch, whatever layers they lie on, as the quarter
-- fold's second hinge is; a fold through several layers whose creases lie
-- apart on the sheet, or meet there at an angle, as the helmet base's do,
-- has one for each. The runner's word: see 'hingeTurn'.
recordHinge :: MoveRecord -> [(MaterialSegment, [EdgeId])]
recordHinge = theHinge

-- | The creases the move drew before it turned, where its line crossed paper
-- with no crease: each as a stretch on the sheet, the edges of 'recordBefore'
-- it became, and its letter, the move's sense from the coloured side. They
-- are already in 'recordBefore', at rest; the hinge lists them again with
-- any creases the line found already there.
recordNewCreases :: MoveRecord -> [(MaterialSegment, [EdgeId], Assignment)]
recordNewCreases = theNewCreases

-- | What the move cost: the turn's sweep intervals, and every refold made for
-- it, by the turn, by its record's two surfaces and by the runner around
-- them.
recordCost :: MoveRecord -> StepCost
recordCost = theCost

-- | The record with the refolds the runner made for the move added to its
-- cost: those only the runner can count, such as re-anchoring and the fold
-- that checks where the paper landed.
addRefolds :: Int -> MoveRecord -> MoveRecord
addRefolds n record = record {theCost = (theCost record) {costRefolds = costRefolds (theCost record) + n}}

-- | The anchor, the point of paper held still, before the move and after
-- it. The two differ when the move's new crease ran through the anchor,
-- which moved it off the crease to a face the move held still (decisions
-- C19), or when the move turned the anchor's paper, which moved it to the
-- paper the move holds still (owner decision 3). Neither moves any paper on
-- the page.
recordAnchor :: MoveRecord -> (MaterialPoint, MaterialPoint)
recordAnchor = theAnchor

-- | How the model was shown before the move and after it: the rigid motion
-- taking where the paper is folded to where the reader sees it (decisions
-- D5). The surfaces are never presented; a turn-over or a rotate changes
-- this and nothing else.
recordPresentation :: MoveRecord -> (Rigid, Rigid)
recordPresentation = thePresentation

-- | Where the anchor's face is placed for each surface, before and after:
-- the rigid motion from the surface, which folding computed with the
-- anchor's face lying where it lay on the sheet, to the model as it stands
-- before it is presented (decisions D14). It is the identity until a move
-- turns the anchor's paper. That move re-anchors before it turns, so both
-- its surfaces are computed from the new anchor's face and both halves are
-- the new placement; the change shows between the record before it and this
-- one. 'recordAnchor' is paired the other way: its first half is the anchor
-- before the move.
recordPlacement :: MoveRecord -> (Rigid, Rigid)
recordPlacement = thePlacement

-- | How 'recordBefore' is shown: its placement, then its presentation. In
-- that order, because the presentation turns the model as it stands, and
-- the placement is what makes it stand there.
displayBefore :: MoveRecord -> Rigid
displayBefore r = fst (thePresentation r) `Rigid.after` fst (thePlacement r)

-- | How 'recordAfter' is shown, as 'displayBefore' is for 'recordBefore'.
displayAfter :: MoveRecord -> Rigid
displayAfter r = snd (thePresentation r) `Rigid.after` snd (thePlacement r)

-- | A surface as the reader sees it under a display, such as 'displayBefore'
-- gives: each vertex placed, then presented (decisions D5, D14), so a state
-- after a turn-over shows its faces' backs, and one after a re-anchoring
-- stands where the model stood before it.
--
-- Its positions only. The frame is the surface's own ('materialFrame'),
-- material coordinates and all, with its letters and angles as the run holds
-- them. It is not a written state: 'writtenStates' adds the state rule, the
-- class and the caption, and a page must not draw creases from this frame.
--
-- 'writtenStates' shows its states by this function, so a page drawing a
-- record's surfaces and the file a run writes do the same arithmetic and
-- agree to the last bit, which a second copy of it would not promise: placing
-- and then presenting a point one step at a time can round differently from
-- applying the two composed. A display that is the identity leaves the
-- coordinates exactly as folded, so a run with no turn-over, rotate or
-- re-anchoring onto moved paper writes what it always wrote.
displayedFrame :: Surface V2 -> Rigid -> Frame
displayedFrame surface shown
  | shown == identity = folded
  | otherwise = folded {verticesCoords = [let V3 x y z = applyRigid shown (V3 a b c) in [x, y, z] | a : b : rest <- verticesCoords folded, let c = case rest of z : _ -> z; [] -> 0]}
  where
    folded = materialFrame surface

-- | The paper that moved: each seed the author named it by, with the faces
-- that seed picked out. The faces are the turn's; the seed is the runner's.
recordMoving :: MoveRecord -> [(MaterialPoint, [FaceId])]
recordMoving = theMoving

-- | The face beside the hinge that was held still, which lies where it lay in
-- both surfaces.
recordStationary :: MoveRecord -> FaceId
recordStationary = theStationary

-- | The references the move resolved, in the order it resolved them: a
-- fold's line and moving paper, or the step an @unfold@ turns back.
recordResolved :: MoveRecord -> [ResolvedReference]
recordResolved = theResolved

-- | The move's sense as the author wrote it, valley ('ValleyFold') for @in
-- front@ and mountain ('MountainFold') for @behind@, which is how the reader
-- sees it: a fold's, or a pre-crease's. 'Nothing' for a move written with
-- none, an @unfold@, a change of presentation or an @anchor@. Not the raw
-- sense the crease is lettered by; the header says why.
recordSense :: MoveRecord -> Maybe Sense
recordSense record = case originWritten (theOrigin record) of
  Fold sense _ _ _ _ -> Just sense
  FoldAndUnfold sense _ _ _ -> Just sense
  _ -> Nothing

-- | The point a @mark@'s record names: its name as written and the point of
-- paper it pins, where that paper lay on the sheet. 'Nothing' for every
-- other move. For a reader that labels the point, such as a run's page,
-- which wants the two as plain values and not the language's names.
recordMark :: MoveRecord -> Maybe (Text, V2)
recordMark record = case theKind record of
  Marking (Name mark) (MaterialPoint point) -> Just (mark, point)
  _ -> Nothing

-- | Whether two records are of one move as written: the same place in the
-- same step, and the same words.
--
-- The place alone does not say so. A @repeat@ makes every move of the steps
-- it copies under its own place, so the records of two copied moves share a
-- step and a place in it; each keeps the move it is a copy of as the move it
-- was written as, which tells them apart.
recordsOfOneMove :: MoveRecord -> MoveRecord -> Bool
recordsOfOneMove a b = recordStep a == recordStep b && recordMoveIndex a == recordMoveIndex b && originWritten (theOrigin a) == originWritten (theOrigin b)

-- | Whether the move turned an earlier step back: an @unfold@, whose record
-- names the step it turns back ('ResolvedTurnedBack').
recordUnfolds :: MoveRecord -> Bool
recordUnfolds record = not (null [() | ResolvedTurnedBack {} <- theResolved record])

-- | The line a turn-over or a rotate turned the model about, as a point and
-- a direction, where the reader saw the model before the turn: the middle
-- ('middleOf') of 'recordBefore' under 'displayBefore', and the direction
-- the turn as written names, along y for @left-right@, along x for
-- @top-bottom@ and along +z, towards the reader, for a rotate. 'Nothing' for
-- every other move.
--
-- It is the line the runner turned about, found the same way, so turning
-- the model shown before by the written amount about it, 180° for a
-- turn-over and 45° for each eighth anticlockwise, negative clockwise, gives
-- the presentation after. The point is the middle as shown, not as folded:
-- once a run has re-anchored onto paper lying face down, the two lie apart,
-- and a page draws its turn-over loop on the model it shows.
presentationAxis :: MoveRecord -> Maybe (V3, V3)
presentationAxis record = case theKind record of
  Presentation turn -> Just (middleOf shown, directionOf turn)
  _ -> Nothing
  where
    shown = [V3 x y z | [x, y, z] <- verticesCoords (displayedFrame (theBefore record) (displayBefore record))]

-- | Which way the line a presentation turns about runs: along the page axis
-- a turn-over names, or out of the page, towards the reader, for a rotate.
directionOf :: Presenting -> V3
directionOf = \case
  TurnedOver LeftRight -> V3 0 1 0
  TurnedOver TopBottom -> V3 1 0 0
  Rotated {} -> V3 0 0 1

-- | A turn-over about the model's own middle (decisions D5): a half turn
-- about the line through the middle ('middleOf') along y for left-right,
-- which maps (x, y, z) to (2cx - x, y, 2cz - z), and along x for top-bottom,
-- which maps it to (x, 2cy - y, 2cz - z). About the middle, so the model
-- stays where it is on the page; about the origin it would be carried off
-- it. At 180° 'rotationAboutDegrees' takes the cosine and sine as -1 and 0,
-- so the turn's entries are 0, 1 and -1, which a 'Double' holds exactly:
-- applying it multiplies nothing inexactly, and only the additions round.
turnOverAbout :: PageAxis -> [V3] -> Rigid
turnOverAbout axis points = rotationAboutDegrees (middleOf points) (directionOf (TurnedOver axis)) 180

-- | A turn on the page about the model's own middle (decisions D5), by
-- eighths of a turn, anticlockwise as the reader sees it when positive:
-- about the line parallel to +z through (cx, cy), so the side shown stays
-- the side shown. A quarter turn anticlockwise, two eighths, maps (x, y) to
-- (cx + cy - y, cy - cx + x).
--
-- It is 'rotationAboutDegrees' about that line, by 45° for each eighth, so
-- its cosine and sine take nothing from the platform's trigonometry: for a
-- whole number of quarter turns 0, 1 and -1, which a 'Double' holds exactly,
-- and for an odd number of eighths ±√½ as @sqrt 0.5@, which IEEE 754
-- requires to be correctly rounded (owner decision 10). 'cos' and 'sin' are
-- not used even there, since they disagree with each other at π/4: with GHC
-- 9.6.7 on macOS, @cos (pi / 4)@ is 0.7071067811865476 and @sin (pi / 4)@
-- is 0.7071067811865475, so a turn built from them would not even be
-- symmetric. An odd eighth's √½ is rounded, so its products are too, and a
-- turn there and back lands within rounding of where it began, which need not
-- be exactly.
eighthTurnsAbout :: Int -> [V3] -> Rigid
eighthTurnsAbout eighths points = rotationAboutDegrees (middleOf points) (directionOf (Rotated eighths Anticlockwise)) (45 * fromIntegral eighths)

-- | The middle of the points: (cx, cy) the centre of their xy box and cz the
-- middle of their z range. Not their mean, which follows the vertices to
-- wherever they crowd: the quarter fold's four sheet corners lie on one
-- corner of the folded square, which puts the mean of its vertices at
-- (0.8333, 0.1667) and the middle at (3/4, 1/4) (decisions C129).
middleOf :: [V3] -> V3
middleOf points = V3 (mid v3x) (mid v3y) (mid v3z)
  where
    mid along = case map along points of
      [] -> 0
      values -> (minimum values + maximum values) / 2

-- | Every crease's angle before the move and after it, in degrees as FOLD
-- writes them, one for each edge of 'recordBefore'. Read from the two
-- surfaces, which hold them already.
recordAngles :: MoveRecord -> ([Double], [Double])
recordAngles record = (angles (recordBefore record), angles (recordAfter record))
  where
    angles = edgesFoldAngle . surfaceFrame

-- | The record of a turn about a hinge, made from the checked turn itself.
--
-- The arguments are what only the runner knows: which move this is, its
-- step's name and caption, the move as written, the hinge the author's line
-- resolved to, and the seed the moving paper was picked out by. The paper
-- comes from the turn: the surfaces at its start and end, the faces it moves,
-- and the face it holds still.
--
-- A runner takes its next state from 'recordAfter' rather than asking the
-- turn for its end again: each surface costs one refold of the whole
-- pattern.
--
-- Fails only as 'flapAt' does, building one of the two surfaces.
hingeTurn ::
  -- | The step's number, from 1.
  Int ->
  -- | The move's place in its step, from 1.
  Int ->
  -- | The step's name, if it has one.
  Maybe Name ->
  -- | The step's caption, if it has one.
  Maybe Text ->
  -- | The move as written.
  Origin ->
  -- | The hinge, as stretches on the sheet with the edges along each.
  [(MaterialSegment, [EdgeId])] ->
  -- | The creases the move drew before it turned, with their edges and
  -- letters; none for a fold along creases the paper had.
  [(MaterialSegment, [EdgeId], Assignment)] ->
  -- | The anchor before the move and after it, the same unless the move's
  -- new crease ran through it.
  (MaterialPoint, MaterialPoint) ->
  -- | How the model is shown, which a turn about a hinge does not change.
  Rigid ->
  -- | Where the anchor's face is placed, which the turn does not change
  -- either: a move that turns the anchor's paper re-anchors before it turns.
  Rigid ->
  -- | The seed the moving paper was picked out by.
  MaterialPoint ->
  -- | The references the move resolved, for the report.
  [ResolvedReference] ->
  CheckedFlap ->
  Either FlapError MoveRecord
hingeTurn step move name caption origin hinge newCreases anchor shown placed seed resolved turn = do
  before <- flapAt turn 0
  after <- flapAt turn 1
  pure
    MoveRecord
      { theStep = step,
        theMoveIndex = move,
        theStepName = name,
        theCaption = caption,
        theOrigin = origin,
        theBefore = before,
        theAfter = after,
        theFoldedPose = Nothing,
        theEvidence = SweptHinge turn,
        theHinge = hinge,
        theNewCreases = newCreases,
        theAnchor = anchor,
        thePresentation = (shown, shown),
        thePlacement = (placed, placed),
        theKind = Turn,
        theMoving = [(seed, flapMovingFaces turn)],
        theStationary = flapStationaryFace turn,
        theResolved = resolved,
        -- The turn's own refolds, and one for each surface above.
        theCost = StepCost (sweepIntervals (flapCheck turn)) (flapRefolds turn + 2)
      }

-- | A pre-crease's record from its fold's (owner decision 14): the fold was
-- checked over its whole path, and the paper is laid flat again, so the
-- record ends where it began and keeps the fold's evidence. The surface the
-- fold reached, the fold's record's after, is kept as the record's folded
-- pose ('recordFoldedPose') rather than thrown away. Its new creases were
-- drawn without a direction, as the runner draws a pre-crease's.
--
-- A record made into a pre-crease twice keeps the first fold's pose: by
-- then its after is its before, and taking that as the pose would lose the
-- fold.
asPrecrease :: MoveRecord -> MoveRecord
asPrecrease record =
  record
    { theKind = Precrease,
      theAfter = theBefore record,
      theFoldedPose = Just (fromMaybe (theAfter record) (theFoldedPose record))
    }

-- | The record of a change of presentation, a turn-over or a rotate: the
-- paper as it lies, held still in both surfaces, shown one way before and
-- another after. No paper moved, so its evidence is that it was
-- 'Presented', it has no hinge and no moving paper, and the face it holds
-- still is the anchor's.
presented ::
  -- | The step's number, from 1.
  Int ->
  -- | The move's place in its step, from 1.
  Int ->
  -- | The step's name, if it has one.
  Maybe Name ->
  -- | The step's caption, if it has one.
  Maybe Text ->
  -- | The move as written.
  Origin ->
  -- | Which turn it was.
  Presenting ->
  -- | The anchor, which a change of presentation does not move.
  MaterialPoint ->
  -- | The paper as it lies.
  Surface V2 ->
  -- | How it was shown before, and after.
  (Rigid, Rigid) ->
  -- | Where the anchor's face is placed, which a change of presentation does
  -- not change.
  Rigid ->
  MoveRecord
presented step move name caption origin turn anchor =
  unturned step move name caption origin Presented (Presentation turn) (anchor, anchor)

-- | The record of @anchor P@: the paper as it lies, held from the new
-- anchor's face in both surfaces, as a re-anchoring move's are, so its
-- placement is the new one on both sides and the change shows against the
-- record before it, while 'recordAnchor' gives the anchor before the move
-- and P. No paper moved, so its evidence is 'NoMotion', it has no hinge and
-- no moving paper, and the face it holds still is the anchor's.
anchoring ::
  -- | The step's number, from 1.
  Int ->
  -- | The move's place in its step, from 1.
  Int ->
  -- | The step's name, if it has one.
  Maybe Name ->
  -- | The step's caption, if it has one.
  Maybe Text ->
  -- | The move as written.
  Origin ->
  -- | The anchor before the move, and the point it names.
  (MaterialPoint, MaterialPoint) ->
  -- | The paper as it lies, held from the new anchor's face.
  Surface V2 ->
  -- | How it is shown.
  Rigid ->
  -- | Where the new anchor's face is placed.
  Rigid ->
  MoveRecord
anchoring step move name caption origin anchor surface shown =
  unturned step move name caption origin NoMotion Anchoring anchor surface (shown, shown)

-- | The record of @mark A = P@: the paper as it lies, held still in both
-- surfaces, shown as it was, with the name and the point of paper it pins in
-- its kind ('Marking'). No paper moved and no other paper is held still, so
-- its evidence is 'NoMotion', as an @anchor P@'s is, it has no hinge and no
-- moving paper, the anchor is the one before it, and the face it holds still
-- is the anchor's.
marking ::
  -- | The step's number, from 1.
  Int ->
  -- | The move's place in its step, from 1.
  Int ->
  -- | The step's name, if it has one.
  Maybe Name ->
  -- | The step's caption, if it has one.
  Maybe Text ->
  -- | The move as written.
  Origin ->
  -- | The mark's name.
  Name ->
  -- | The point of paper it pins.
  MaterialPoint ->
  -- | The anchor, which a mark does not move.
  MaterialPoint ->
  -- | The paper as it lies.
  Surface V2 ->
  -- | How it is shown.
  Rigid ->
  -- | Where the anchor's face is placed.
  Rigid ->
  MoveRecord
marking step move name caption origin mark pinned anchor surface shown =
  unturned step move name caption origin NoMotion (Marking mark pinned) (anchor, anchor) surface (shown, shown)

-- | The record of @checkpoint "path" { … }@: the paper before, and the
-- file's paper after, held at the same anchor and shown the same way. Its
-- evidence is 'StateOnly'; it has no hinge and no moving paper, and its new
-- creases are in its kind ('Loaded') rather than 'recordNewCreases', whose
-- edges are numbered on the paper before, which has none of them.
checkpointed ::
  -- | The step's number, from 1.
  Int ->
  -- | The move's place in its step, from 1.
  Int ->
  -- | The step's name, if it has one.
  Maybe Name ->
  -- | The step's caption, if it has one.
  Maybe Text ->
  -- | The move as written.
  Origin ->
  -- | The file's path, as written.
  FilePath ->
  -- | The creases the file adds, and those it takes away.
  ([MaterialSegment], [MaterialSegment]) ->
  -- | The anchor, which a checkpoint does not move.
  MaterialPoint ->
  -- | The paper before, and the file's paper.
  (Surface V2, Surface V2) ->
  -- | How it is shown.
  Rigid ->
  -- | Where the anchor's face is placed.
  Rigid ->
  MoveRecord
checkpointed step move name caption origin path (added, removed) anchor (before, after) shown placed =
  (unturned step move name caption origin StateOnly (Loaded path added removed) (anchor, anchor) before (shown, shown) placed) {theAfter = after}

-- | A record of a move that turns no paper: one surface before and after, no
-- hinge, no moving paper, and the anchor's face held still. 'presented',
-- 'anchoring' and 'marking' are this, each with its own evidence and kind,
-- and each changing only its own pair, if any.
unturned :: Int -> Int -> Maybe Name -> Maybe Text -> Origin -> RouteEvidence -> MoveKind -> (MaterialPoint, MaterialPoint) -> Surface V2 -> (Rigid, Rigid) -> Rigid -> MoveRecord
unturned step move name caption origin evidence kind anchor surface shown placed =
  MoveRecord
    { theStep = step,
      theMoveIndex = move,
      theStepName = name,
      theCaption = caption,
      theOrigin = origin,
      theBefore = surface,
      theAfter = surface,
      theFoldedPose = Nothing,
      theEvidence = evidence,
      theHinge = [],
      theNewCreases = [],
      theAnchor = anchor,
      thePresentation = shown,
      thePlacement = (placed, placed),
      theKind = kind,
      theMoving = [],
      theStationary = FaceId 0,
      theResolved = [],
      theCost = StepCost 0 0
    }

-- | What a run hands back: the state it started from, what each step did,
-- one record for each move it made, in order, each refusal a sequence
-- expected and got, and where a @not modelled@ move stopped it. With the
-- sequence's title and closing caption, this is all a written file needs.
data Run = Run
  { runTitle :: Maybe Text,
    -- | The sheet laid flat, before any move: state 0.
    runStart :: Surface V2,
    -- | How state 0 is shown: as it lies, or turned over for a sequence
    -- that starts white side up.
    runStartPresentation :: Rigid,
    -- | Each step the run finished, in order.
    runSteps :: [StepOutcome],
    runRecords :: [MoveRecord],
    -- | Each @expect refused@ whose move was refused as expected. It leaves
    -- no record, because it moved no paper, and this is where a reader such
    -- as @run --report@ finds it.
    runExpected :: [ExpectedRefusal],
    -- | The caption after the last step, for the state it ends at.
    runClosing :: Maybe Text,
    -- | Where the run stopped at @not modelled@, if it did. The records
    -- above are every move made before it.
    runStop :: Maybe RunStop
  }
  deriving stock (Eq, Show)

-- | What one step did: its number, counted from 1, its name and caption, and
-- the state it ends at, which it writes. A step whose moves were all
-- @expect refused@ moved no paper and writes no state, so it has none
-- (PRDs\/decisions.md, D24). Every other step writes one, even a step that
-- made no record, such as an @unfold@ of paper already flat: its state is
-- the one before it.
data StepOutcome = StepOutcome
  { outcomeStep :: !Int,
    outcomeName :: !(Maybe Name),
    outcomeCaption :: !(Maybe Text),
    outcomeEnd :: !(Maybe (Surface V2)),
    -- | How the state it ends at is shown.
    outcomePresentation :: !Rigid,
    -- | Where the anchor's face of the state it ends at is placed.
    outcomePlacement :: !Rigid
  }
  deriving stock (Eq, Show)

-- | A @not modelled@ move: its step, counted from 1, and the step's name, the
-- move's span, and its text. A run stops there and still succeeds, since a
-- failure could carry none of the states the author folded up to the gap
-- (PRDs\/decisions.md, D21).
data RunStop = RunStop
  { stopStep :: !Int,
    stopName :: !(Maybe Name),
    -- | The step's caption, which the last state written carries: it names
    -- the step that would have left that state.
    stopCaption :: !(Maybe Text),
    stopSpan :: !Span,
    stopText :: !Text
  }
  deriving stock (Eq, Show)

-- | What a run that stopped says on stopping, as a refusal: the message and
-- the place a caller prints, and the reason it exits nonzero, after writing
-- the states the run did make. 'Nothing' for a run that went to the end.
runRefusal :: Run -> Maybe SequenceError
runRefusal = fmap (\(RunStop n name _ at what) -> StepRefused n name at (NotModelledStop what)) . runStop

-- | An @expect refused@ that was refused as expected: its step and move,
-- counted from 1, and the kind.
data ExpectedRefusal = ExpectedRefusal
  { expectedStep :: !Int,
    expectedMove :: !Int,
    expectedKind :: !RefusalKind
  }
  deriving stock (Eq, Show)

-- | One state as a fold sequence's file writes it, and the step that
-- produced it: 'Nothing' for state 0, the sheet laid flat.
data WrittenState = WrittenState
  { stateStep :: !(Maybe Int),
    stateFrame :: !Frame
  }
  deriving stock (Eq, Show)

-- | Every state a run reached, as written frames, in order: state 0, the
-- start, then the end of each step that writes one. The writer writes these
-- and the page of steps draws them ("Senbazuru.Render.Sequence"), so the page
-- shows exactly what the file holds (PRDs\/02-language-semantics.md, §11).
--
-- Each frame follows the /state rule/ ('assignmentAtRest'): its creases are
-- lettered by the angle they are at, and an @F@ crease's angle is written as
-- exactly 0, so a reader testing for folded by @angle /= 0@ agrees with the
-- letter. It is @creasePattern@ only when every angle is 0 and every face
-- shows its top: its ring, in the sheet's winding, turning anticlockwise
-- where the face now lies. Any face turned over, or any fold, makes it a
-- @foldedForm@.
--
-- A state's @frame_title@ is the caption of the step that /leaves/ it, which
-- is where a book prints an instruction: next to the picture it starts from.
-- The last state's is the closing caption, or, for a run that stopped at
-- @not modelled@, the caption of the step it stopped at. Its
-- @senbazuru:assurance@ looks the other way, at the step that /produced/
-- it: each of that step's moves, and what checked it. State 0 has none,
-- which is not the same as having an empty one.
--
-- Positions are displayed, each state's by the placement and presentation
-- it ended with ('displayedFrame'). A state with the same faces as the state
-- before it numbers them as that state did ('numberedAsBefore').
writtenStates :: Run -> Either SequenceError [WrittenState]
writtenStates run = alike <$> sequence (zipWith3 write [0 ..] produced titles)
  where
    alike = \case
      [] -> []
      start : rest -> scanl (\previous st -> st {stateFrame = numberedAsBefore (stateFrame previous) (stateFrame st)}) start rest
    writing = [(outcome, end) | outcome <- runSteps run, Just end <- [outcomeEnd outcome]]
    -- State 0's anchor's face lies where it lay on the sheet: placed by the
    -- identity.
    produced = (Nothing, runStart run, runStartPresentation run) : [(Just outcome, end, outcomePresentation outcome `Rigid.after` outcomePlacement outcome) | (outcome, end) <- writing]
    titles = map (outcomeCaption . fst) writing ++ [maybe (runClosing run) stopCaption (runStop run)]
    write k (producer, surface, shown) title = case writtenFrame surface shown title (fmap (assurance . outcomeStep) producer) of
      Left problem -> Left (WriteRefused k problem)
      Right frame -> Right (WrittenState (fmap outcomeStep producer) frame)
    assurance n = toJSON [object ["move" .= recordMoveIndex record, "evidence" .= evidenceName (recordEvidence record)] | record <- runRecords run, recordStep record == n]
    evidenceName = \case
      SweptHinge _ -> "SweptHinge" :: Text
      Presented -> "Presented"
      NoMotion -> "NoMotion"
      StateOnly -> "StateOnly"

-- | A frame's faces numbered as the frame before it numbered them, when the
-- two have the same faces, each the same ring; otherwise the frame as it is.
-- Its layer orders are renumbered with them.
--
-- Re-anchoring puts the new anchor's face first, because folding holds the
-- first face still (owner decision 3), and so renumbers faces the paper did
-- not change. A reader pairing two states, as the page of steps does to find
-- what moved, needs one face to keep one number, as a vertex does
-- (PRDs\/decisions.md, D6). Creasing changes the faces themselves, and
-- leaves the frame as it is. A frame numbered as before already is left
-- exactly as it is, so a run that never re-anchors writes what it wrote.
numberedAsBefore :: Frame -> Frame -> Frame
numberedAsBefore previous frame
  | sort now == sort before, M.size there == length before = frame {facesVertices = before, faceOrders = map renumbered (faceOrders frame)}
  | otherwise = frame
  where
    now = facesVertices frame
    before = facesVertices previous
    there = M.fromList (zip before [0 :: Int ..])
    moved = IM.fromList [(i, j) | (i, ring) <- zip [0 ..] now, Just j <- [M.lookup ring there]]
    renumbered o = o {orderFace = to (orderFace o), orderRelativeTo = to (orderRelativeTo o)}
    to (FaceId f) = FaceId (IM.findWithDefault f f moved)

-- | One surface as a written frame, shown as the reader sees it
-- ('displayedFrame'), with the state rule, the class, the caption and the two
-- vendor keys. Nothing of the sheet's own frame is kept but its unit: its
-- extras, attributes, author and description described the sheet, and would
-- be stale on a state folded from it.
writtenFrame :: Surface V2 -> Rigid -> Maybe Text -> Maybe Value -> Either WriteProblem Frame
writtenFrame surface shown title assurance = do
  let base = displayedFrame surface shown
      angles = edgesFoldAngle base
      edgeCount = length (edgesVertices base)
      letters = case edgesAssignment base of
        [] -> replicate edgeCount Unassigned
        given -> given
      written = zipWith assignmentAtRest letters angles
      writtenAngles = zipWith (\letter angle -> if letter == Flat then 0 else angle) written angles
      placed = IM.fromList (zip [0 ..] [V2 x y | x : y : _ <- verticesCoords base])
      showsTop ring = signedArea [p | VertexId v <- ring, Just p <- [IM.lookup v placed]] > 0
      flat = all (== 0) writtenAngles && all showsTop (facesVertices base)
  unless (length angles == edgeCount) (Left (WriteMissingAngles edgeCount (length angles)))
  -- The material coordinates go into a vendor key through toJSON, where a
  -- NaN would become null before the encoder could refuse it.
  case [(v, x) | (v, sample) <- zip [0 :: Int ..] (surfaceSamples surface), x <- [materialU sample, materialV sample], isNaN x || isInfinite x] of
    (v, x) : _ -> Left (WriteNonFinite ("senbazuru:material_coords[" <> tshow v <> "]") x)
    [] -> Right ()
  pure
    base
      { frameTitle = title,
        frameAuthor = Nothing,
        frameDescription = Nothing,
        frameAttributes = [],
        frameParent = Nothing,
        frameInherit = False,
        frameClasses = [if flat then "creasePattern" else "foldedForm"],
        edgesAssignment = written,
        edgesFoldAngle = writtenAngles,
        frameExtras = KM.fromList ([(key, value) | key <- ["senbazuru:material_coords"], Just value <- [KM.lookup key (frameExtras base)]] ++ [("senbazuru:assurance", value) | Just value <- [assurance]])
      }

-- | What a run did, one fact to a line, for a person to read: each move
-- under a heading of where it is and the move as the printer spells it,
-- canonical words and all, then what checked it, what its references named,
-- the paper it moved, its hinge and the face it held still; each refusal a
-- sequence expected, which has no record and is found only here; and where
-- the run stopped, if it did. In step order, a step's moves in theirs.
--
-- Ids are the run's own, written @(internal edge 8)@, so an author knows they
-- did not write them (PRDs\/decisions.md, D20). They number the paper as the
-- run held it for that move; after a re-anchoring that is not how the
-- written states number their faces ('numberedAsBefore'). Numbers are
-- rounded to six places, which rounds away the last bits in which platforms
-- differ; only a value lying on a rounding boundary could still print
-- differently.
renderRunReport :: Run -> [Text]
renderRunReport run = concatMap entry (sortOn place entries) ++ stopped
  where
    entries = [(recordStep r, recordMoveIndex r, Left r) | r <- runRecords run] ++ [(expectedStep e, expectedMove e, Right e) | e <- runExpected run]
    place (n, i, _) = (n, i)
    names = [(outcomeStep o, outcomeName o) | o <- runSteps run] ++ [(stopStep s, stopName s) | Just s <- [runStop run]]
    heading n name i written = "step " <> tshow n <> maybe "" (\(Name x) -> " (" <> x <> ")") name <> ", move " <> tshow i <> ": " <> written
    entry (_, _, Left r) = heading (recordStep r) (recordStepName r) (recordMoveIndex r) (prettyMove (originWritten (recordOrigin r))) : map ("  " <>) (facts r)
    entry (n, i, Right e) =
      let RefusalKind kind = expectedKind e
       in [heading n (join (lookup n names)) i ("expect refused " <> kind), "  refused as " <> kind <> ", as expected; nothing moved"]
    facts r =
      [checked r]
        ++ map resolvedFact (recordResolved r)
        ++ map newCrease (recordNewCreases r)
        ++ ["laid flat again: the paper ends where it began" | recordKind r == Precrease]
        ++ ["loaded " <> T.pack (show path) <> ": " <> counted (length added) "crease" <> " added, " <> tshow (length removed) <> " removed" | Loaded path added removed <- [recordKind r]]
        ++ ["mark " <> mark <> ": the paper at " <> point (sheetLengths p) | Marking (Name mark) (MaterialPoint p) <- [recordKind r]]
        ++ [ "anchor moved: " <> point (sheetLengths a) <> " to " <> point (sheetLengths b) <> why
             | let (MaterialPoint a, MaterialPoint b) = recordAnchor r,
               a /= b,
               let why
                     | recordKind r == Anchoring = ", where the move names it"
                     | any (\(MaterialSegment (MaterialPoint p) (MaterialPoint q), _, _) -> distanceToSegment (sheetLengths p, sheetLengths q) (sheetLengths a) <= 1e-9) (recordNewCreases r) = ", off the new crease"
                     | otherwise = ", off the paper the move turns"
           ]
        ++ [ line
             | turned (recordEvidence r),
               line <- ["moving: " <> internal "face" [f | (_, faces) <- recordMoving r, FaceId f <- faces], "hinge: " <> internal "edge" [e | (_, edges) <- recordHinge r, EdgeId e <- edges], "held still: " <> internal "face" [let FaceId f = recordStationary r in f]]
           ]
        ++ [work (recordCost r)]
    checked r = case (recordEvidence r, recordKind r) of
      (SweptHinge _, _) -> "checked: the whole turn, swept, with no paper in its way"
      (Presented, Presentation (Rotated _ _)) -> "presented: the whole model turned on the page, the same side up; no paper moved"
      (Presented, _) -> "presented: the whole model shown from its other side; no paper moved"
      (NoMotion, _) -> "nothing turned: no paper moved"
      (StateOnly, _) -> "not checked: the paper was replaced by a file's, and how it got there is not claimed"
    turned = \case
      SweptHinge _ -> True
      _ -> False
    -- PRD 04's "work counts": what the move cost, counted, never timed.
    work cost = "work: " <> counted (costSweepIntervals cost) "sweep interval" <> ", " <> counted (costRefolds cost) "refold"
    counted n thing = tshow n <> " " <> thing <> (if n == 1 then "" else "s")
    resolvedFact = \case
      ResolvedLine written p d -> "line " <> written <> ": through " <> point p <> ", along " <> point d
      ResolvedSeed written p -> "named by " <> written <> ": the paper at " <> point p
      ResolvedTurnedBack n name -> "turns back: step " <> tshow n <> maybe "" (\(Name x) -> " (" <> x <> ")") name
    -- A new crease is kept on the sheet in the file's own coordinates, as
    -- the hinge is; the report gives every point in sheet lengths, the
    -- author's units, as the line and the seed already are.
    newCrease (MaterialSegment (MaterialPoint a) (MaterialPoint b), edges, letter) =
      "new crease: " <> point (sheetLengths a) <> " to " <> point (sheetLengths b) <> ", " <> letterWord letter <> " " <> internal "edge" [e | EdgeId e <- edges]
    -- Measured on the sheet the run started from, laid flat, as every
    -- sheet length is ("Senbazuru.Sequence.SheetLengths").
    sheetLengths p = maybe p (`inSheetLengths` p) startBox
    startBox = boxFromPoints [V2 (materialU s) (materialV s) | s <- surfaceSamples (runStart run)]
    letterWord = \case
      Mountain -> "mountain"
      Valley -> "valley"
      Unassigned -> "unassigned"
      other -> tshow other
    internal noun ids = "(internal " <> noun <> (if length ids == 1 then "" else "s") <> " " <> T.intercalate ", " (map tshow ids) <> ")"
    point (V2 x y) = "(" <> decimal x <> ", " <> decimal y <> ")"
    stopped = ["stopped: " <> explain refusal | Just refusal <- [runRefusal run]]
