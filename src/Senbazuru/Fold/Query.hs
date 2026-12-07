-- |
-- Module      : Senbazuru.Fold.Query
-- Description : Turning a loosely-typed 'Frame' into geometry a renderer can trust.
--
-- "Senbazuru.Fold.Types" mirrors the file format, which is permissive: arrays
-- are optional, coordinates may be 2D or 3D, and nothing guarantees that
-- @edges_vertices@ only mentions vertices that exist. This module is the gate
-- between that world and the rest of the program.
--
-- The pattern is sometimes called \"parse, don't validate\": rather than
-- scattering @if index < length vs@ checks through the renderer, we do the
-- checks once, here, and hand back a type that no longer /can/ be wrong. A
-- 'Crease' holds two actual points, not two integers that we hope are valid
-- indices, so no code downstream needs an error path for a dangling reference.
module Senbazuru.Fold.Query
  ( -- * Errors
    FoldError (..),
    CreaseEnd (..),
    coord,
    renderFoldError,

    -- * Refined views of a frame
    Crease (..),
    Face (..),
    FrameKind (..),
    frameKind,
    atRest,
    assignmentAtRest,
    frameVertices,
    frameCreases,
    frameFaces,
    frameFaceOrders,

    -- * The sheet as a graph
    EdgeKey,
    edgeKey,
    ringEdges,
    facesAlongEdges,
  )
where

import Data.IntMap.Strict qualified as IM
import Data.Map.Strict qualified as M
import Data.Text (Text)
import Data.Text qualified as T
import Numeric (showFFloat)
import Senbazuru.Explain (Explain (..), tshow)
import Senbazuru.Fold.Types
  ( Assignment (..),
    EdgeId (..),
    FaceId (..),
    FaceOrder (..),
    Frame (..),
    VertexId (..),
  )
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.V3 (V3 (..), hasRelief)

-- | Which end of a crease a refusal is about.
--
-- Named rather than a 'Bool' because a caller has to be able to tell which
-- of the two ends it gave is the one to move. Lives here beside 'FoldError'
-- rather than in either caller, so that "Senbazuru.Fold.Creasing" and
-- "Senbazuru.Origami.ThroughLayers" do not grow two names for it.
--
-- It is never put into words. This used to come with a function giving the
-- command-line flag the end was typed as, @--from@ or @--to@, and one message
-- started with it. A library's sentence is read by whoever called the
-- library, and a fold sequence's author typed no flags, so every message
-- names an end by its point instead, through 'coord'. A caller that wants
-- its own word for an end has this to map from.
data CreaseEnd = FromEnd | ToEnd
  deriving stock (Eq, Show)

-- | Everything that can be structurally wrong with an otherwise well-formed
-- FOLD frame, or with a pair of frames that are meant to be two states of one
-- model.
--
-- Each constructor carries enough context to point at the offending element,
-- because \"invalid FOLD file\" is a useless thing to tell someone holding a
-- 4000-line crease pattern.
data FoldError
  = -- | The frame has no vertices at all, so there is nothing to draw and no
    -- region for the page to show.
    NoVertices
  | -- | A vertex has fewer than two coordinates. Carries the vertex and the
    -- number of components actually present.
    VertexCoordTooShort VertexId Int
  | -- | An edge refers to a vertex id that has no entry in @vertices_coords@.
    -- Carries the edge, the bad vertex id, and how many vertices exist.
    VertexIndexOutOfRange EdgeId VertexId Int
  | -- | A face refers to a vertex id that has no entry in @vertices_coords@.
    -- Carries the face, the bad vertex id, and how many vertices exist.
    FaceVertexOutOfRange FaceId VertexId Int
  | -- | A face with fewer than three corners, which bounds no area and so is
    -- not a face. Carries the face and how many corners it has.
    FaceTooFewCorners FaceId Int
  | -- | A face whose corner list repeats its first vertex at the end. The ring
    -- is closed implicitly, so this is one corner listed twice, and it makes a
    -- face look as though it has an edge from a vertex to itself.
    FaceRingClosed FaceId
  | -- | A @faceOrders@ entry names a face that does not exist. Carries the bad
    -- face id and how many faces there are.
    FaceOrderOutOfRange FaceId Int
  | -- | A @faceOrders@ entry stacks a face against itself, which says nothing
    -- and is more likely a typo than a claim.
    FaceOrderSelf FaceId
  | -- | A @faceOrders@ entry is measured against a face with no area, which
    -- therefore has no normal for the sign to mean anything against.
    FaceWithoutNormal FaceId
  | -- | The @faceOrders@ contradict each other: following them round returns to
    -- where it started, so the file describes a stack of paper in front of
    -- itself. Raised by "Senbazuru.Origami.Layers" and carried here so that
    -- everything a frame can be wrong about reaches a caller as one type.
    ImpossibleStacking FaceId
  | -- | The @faceOrders@ put two faces each above the other. A milder version
    -- of 'ImpossibleStacking', and a separate one because it is a different
    -- kind of wrong: a circle needs three faces and a walk to find, whereas
    -- this is one pair of entries that cannot both be true, and the pair can
    -- be named. Raised by "Senbazuru.Origami.Visible".
    ContradictoryStacking FaceId FaceId
  | -- | More than two faces meet along one edge, so the sheet is not a
    -- surface and \"the face on the other side\" has no answer. Carries the
    -- two vertices and how many faces there are.
    NonManifoldEdge VertexId VertexId Int
  | -- | Two faces share an edge of a folded form, but their windings cannot
    -- both be right. A face's winding says which side of the paper is its top,
    -- and the paper is one sheet: folded flat across a crease the two faces
    -- must wind opposite ways, and continuing flat across it they must wind
    -- the same way. Raised by "Senbazuru.Origami.Stacking".
    WindingClash FaceId FaceId
  | -- | No order of the layers satisfies every constraint: whichever way
    -- these faces are stacked, some paper has to pass through some other
    -- paper. Carries the faces of the constraint that could not be met.
    -- Raised by "Senbazuru.Origami.Stacking".
    Unstackable [FaceId]
  | -- | The layer solver spent its budget on one part of the model without
    -- finding a single order for it, so whether the model has one is not known
    -- either way. Carries the budget it spent. Raised by
    -- "Senbazuru.Origami.Stacking".
    GaveUpStacking Int
  | -- | Faces were asked for from a folded form. Tracing the regions creases
    -- cut a sheet into is a question about a drawing on flat paper, and a
    -- folded form is not one: its edges cross wherever the paper overlaps
    -- itself.
    --
    -- Carries nothing, deliberately. The span in @z@ is the obvious payload
    -- and is not worth having: a model folded flat has one of about @1e-16@,
    -- which is rounding noise rather than relief, and a message quoting it
    -- would be quoting a number that means nothing. What the reader needs is
    -- the classification, which is the whole of it. Raised by
    -- "Senbazuru.Fold.Faces".
    SheetIsFolded
  | -- | An edge whose two endpoints are the same point. It names no direction,
    -- so there is no angle to sort it by around either end.
    EdgeWithoutLength !EdgeId
  | -- | A crease was /asked for/ with an end that meets nothing the pattern
    -- already has: no edge to be cut at that point, no corner to join. The
    -- crease would stop there and divide nothing. Carries which end, and the
    -- point that was given.
    --
    -- The end is carried for a caller that wants it, and is deliberately /not/
    -- in the message. "Senbazuru.Origami.ThroughLayers" raises this about a
    -- per-layer segment it worked out rather than about anything the caller
    -- typed, so naming @--from@ there would name a flag that had nothing to do
    -- with it. The point identifies the end well enough for the caller who did
    -- type it.
    --
    -- Said about the /drawing/ and not about the sheet, deliberately. An end
    -- off the paper, an end in the middle of a face, and an end nowhere near
    -- the model all produce it, and telling them apart would mean deciding what
    -- a sheet is — the question "Senbazuru.Fold.Creasing" is built to avoid.
    -- What the three have in common is exactly this, and it is also what points
    -- at the fix: put the end on something.
    CreaseEndMeetsNothing !CreaseEnd !V2
  | -- | Two of the creases asked for run between the same pair of points, so
    -- one of them is a line already being drawn. Carries the two ends.
    --
    -- Said about the request rather than about the file. The refusal for two
    -- edges joining one pair of vertices names their indices, and in a batch
    -- those are indices of creases that exist only inside this call — which is
    -- the failure this module's whole shape is arranged to avoid.
    CreaseRepeated !V2 !V2
  | -- | A crease was /asked for/ between two points that are the same point.
    -- Carries nothing, because there is nothing in the file to point at: the
    -- offending element is the request. Raised by "Senbazuru.Fold.Creasing",
    -- which used to borrow 'EdgeWithoutLength' and name an edge the file did
    -- not have.
    CreaseWithoutLength !V2 !V2
  | -- | Two entries of @edges_vertices@ join the same pair of vertices. Around
    -- a vertex they lie at the same angle, so which of them a face traversal
    -- should turn onto is a coin toss.
    EdgeRepeated !EdgeId !EdgeId
  | -- | A vertex with fewer than two creases at it. A crease that stops in the
    -- middle of the paper does not divide it, so the region around it is not a
    -- polygon — the boundary walks up the crease and back down it, and lists
    -- the vertex twice. Carries the vertex and its degree.
    VertexTooFewCreases !VertexId !Int
  | -- | A vertex lying on an edge that does not end there. The edge should have
    -- been split in two at it; as the file stands, a traversal walks straight
    -- past and puts the vertex on the wrong side of the crease.
    VertexInsideEdge !VertexId !EdgeId
  | -- | Two edges that cross with no vertex where they meet, so the drawing is
    -- not a planar graph and its regions are not the faces of anything.
    EdgesCross !EdgeId !EdgeId
  | -- | Two edges lying along one line with a stretch in common. They do not
    -- cross — there is no single point to cut them at — and along the stretch
    -- they share there are two answers to how the paper folds. Raised by
    -- "Senbazuru.Fold.Crossings", which would otherwise cut them into pieces
    -- lying exactly on top of each other.
    EdgesOverlap !EdgeId !EdgeId
  | -- | The creases fall into pieces that share no vertex, so the sheet is more
    -- than one sheet. Carries one vertex from each of two of them.
    SheetInPieces !VertexId !VertexId
  | -- | A crease with the same paper on both sides of it — a bridge, in graph
    -- terms. The region around it is not a polygon: its boundary walks up the
    -- crease and back down, listing both ends twice, and a face like that
    -- would be its own neighbour across that edge. Carries the two ends.
    CreaseBridge !VertexId !VertexId
  | -- | Two frames that should describe the same paper disagree about how much
    -- of it there is. Carries the key and the two lengths.
    FramesDiffer Text Int Int
  | -- | They have the same amount of paper and have joined it up differently,
    -- so matching element @i@ of one to element @i@ of the other would compare
    -- unrelated pieces. Carries the key and the first index that differs.
    FramesDisagree Text Int
  | -- | Two parallel arrays that must agree in length do not. Carries the name
    -- and length of each.
    ArrayLengthMismatch Text Int Text Int
  | -- | Where a frame's paper lay on the unfolded sheet is not known: it has
    -- no @senbazuru:material_coords@, and it is not a crease pattern lying
    -- exactly at @z = 0@, whose own x, y would be that. A pattern flat at
    -- some other height is flat (see 'frameKind') but is not read this way.
    MaterialCoordinatesMissing
  | -- | Its @senbazuru:material_coords@ is not a list of points.
    MaterialCoordinatesUnreadable
  | -- | Its @senbazuru:material_coords@ does not have one point for each
    -- vertex. Carries the number of vertices, then of points.
    MaterialCoordinatesCount Int Int
  | -- | A point of its @senbazuru:material_coords@ is not two finite numbers.
    -- Carries the vertex.
    MaterialPointInvalid VertexId
  | -- | A vertex lies at a position that is not a finite number. Carries the
    -- vertex.
    VertexNotFinite VertexId
  | -- | The later of two frames does not begin with the earlier one's
    -- vertices, each at the same material point: the /prefix rule/ a crease
    -- pattern that only grows keeps (PRDs\/decisions.md, D6). Carries the
    -- first of the earlier frame's vertices it does not repeat.
    VerticesNotAPrefix VertexId
  | -- | A vertex the later of two frames adds lies on no edge and in no face
    -- of the earlier one, so there is no paper there to place it on. Carries
    -- the vertex.
    AddedVertexOffPaper VertexId
  | -- | The same complaint, about the later of two frames compared: a
    -- refusal names the earlier frame, and this says which it is about.
    InNextFrame FoldError
  deriving stock (Eq, Show)

instance Explain FoldError where
  explain = \case
    NoVertices ->
      "frame has no vertices_coords, so there is nothing to draw"
    VertexCoordTooShort (VertexId v) n ->
      "vertex "
        <> tshow v
        <> " has "
        <> tshow n
        <> " coordinate(s); at least 2 (x, y) are required"
    VertexIndexOutOfRange (EdgeId e) (VertexId v) n ->
      "edge " <> tshow e <> " refers to vertex " <> tshow v <> ", but " <> validIds n
    FaceVertexOutOfRange (FaceId f) (VertexId v) n ->
      "face " <> tshow f <> " refers to vertex " <> tshow v <> ", but " <> validIds n
    FaceTooFewCorners (FaceId f) n ->
      "face "
        <> tshow f
        <> " has "
        <> tshow n
        <> " corner(s); a face needs at least 3 to enclose any paper"
    FaceRingClosed (FaceId f) ->
      "face "
        <> tshow f
        <> " ends on the corner it starts with; faces_vertices lists each corner"
        <> " once and the ring closes on its own"
    FaceOrderOutOfRange (FaceId f) n ->
      "faceOrders refers to face "
        <> tshow f
        <> ", but there "
        <> (if n == 1 then "is 1 face" else "are " <> tshow n <> " faces")
    FaceOrderSelf (FaceId f) ->
      "faceOrders stacks face " <> tshow f <> " against itself"
    FaceWithoutNormal (FaceId f) ->
      "faceOrders stacks against face "
        <> tshow f
        <> ", which has no area and so no normal for above and below to mean"
        <> " anything against"
    ImpossibleStacking (FaceId f) ->
      "the faceOrders run in a circle through face "
        <> tshow f
        <> ", and painting faces one after another needs an order with no circle"
        <> " in it"
    ContradictoryStacking (FaceId f) (FaceId g) ->
      "the faceOrders say face "
        <> tshow f
        <> " is above face "
        <> tshow g
        <> " and also that face "
        <> tshow g
        <> " is above face "
        <> tshow f
    NonManifoldEdge (VertexId a) (VertexId b) n ->
      "the crease from vertex "
        <> tshow a
        <> " to "
        <> tshow b
        <> " has "
        <> tshow n
        <> " faces along it; a sheet of paper has at most two"
    WindingClash (FaceId f) (FaceId g) ->
      "faces "
        <> tshow f
        <> " and "
        <> tshow g
        <> " share an edge, but their faces_vertices wind so that the same side"
        <> " of the paper faces both ways at once"
    Unstackable fs ->
      "the layers cannot be stacked without the paper passing through itself;"
        <> " the constraint between faces "
        <> T.intercalate ", " (map (\(FaceId f) -> tshow f) fs)
        <> " is the one that could not be met"
    GaveUpStacking guesses ->
      "gave up looking for a layer order after "
        <> tshow guesses
        <> (if guesses == 1 then " guess" else " guesses")
        <> " in one part of the model, so whether it has one is not known"
    SheetIsFolded ->
      "this frame is a folded form, so its paper overlaps itself and the regions"
        <> " between its creases are not its faces; faces can only be traced from"
        <> " a crease pattern"
    EdgeWithoutLength (EdgeId e) ->
      "edge " <> tshow e <> " starts and ends at the same point"
    CreaseEndMeetsNothing _ (V2 x y) ->
      "the end at ("
        <> coord x
        <> ", "
        <> coord y
        <> ") does not meet any crease or edge the pattern already has, so the"
        <> " crease would stop there and divide nothing"
    CreaseRepeated (V2 x0 y0) (V2 x1 y1) ->
      "two of the creases asked for run between ("
        <> coord x0
        <> ", "
        <> coord y0
        <> ") and ("
        <> coord x1
        <> ", "
        <> coord y1
        <> "), so one of them is a line already being drawn"
    CreaseWithoutLength (V2 x0 y0) (V2 x1 y1) ->
      "the crease from ("
        <> coord x0
        <> ", "
        <> coord y0
        <> ") to ("
        <> coord x1
        <> ", "
        <> coord y1
        <> ") has its two ends at the same point, so it names no line to fold"
        <> " about"
    EdgeRepeated (EdgeId a) (EdgeId b) ->
      "edges " <> tshow a <> " and " <> tshow b <> " join the same two vertices"
    VertexTooFewCreases (VertexId v) n
      | n == 0 ->
          "vertex "
            <> tshow v
            <> " is not an end of any crease, so it is not a corner of anything"
      | otherwise ->
          "vertex "
            <> tshow v
            <> " has "
            <> (if n == 1 then "1 crease" else tshow n <> " creases")
            <> " at it; a crease that stops in the middle of the paper does not"
            <> " divide it, so there is no face to trace round"
    VertexInsideEdge (VertexId v) (EdgeId e) ->
      "vertex "
        <> tshow v
        <> " lies on edge "
        <> tshow e
        <> ", which does not end there; the edge needs splitting in two at it"
    EdgesCross (EdgeId a) (EdgeId b) ->
      "edges "
        <> tshow a
        <> " and "
        <> tshow b
        <> " cross with no vertex where they meet, so these creases are not a"
        <> " planar graph and the regions between them are not faces"
    EdgesOverlap (EdgeId a) (EdgeId b) ->
      "edges "
        <> tshow a
        <> " and "
        <> tshow b
        <> " lie along the same line and share a stretch of it, so along that"
        <> " stretch the paper has two ways to fold"
    SheetInPieces (VertexId a) (VertexId b) ->
      "no chain of creases joins vertex "
        <> tshow a
        <> " to vertex "
        <> tshow b
        <> ", so this is more than one sheet of paper"
    CreaseBridge (VertexId a) (VertexId b) ->
      "the crease from vertex "
        <> tshow a
        <> " to "
        <> tshow b
        <> " has the same paper on both sides of it, so the region around it is"
        <> " not a polygon"
    FramesDisagree what i ->
      "these two frames are not two states of one model: their "
        <> what
        <> " first differ at index "
        <> tshow i
    FramesDiffer what a b ->
      "these two frames are not two states of one model: one has "
        <> tshow a
        <> " "
        <> what
        <> " and the other has "
        <> tshow b
    ArrayLengthMismatch a na b nb ->
      a
        <> " has "
        <> tshow na
        <> " entries but "
        <> b
        <> " has "
        <> tshow nb
        <> "; FOLD requires parallel arrays to line up"
    MaterialCoordinatesMissing ->
      "where its paper lay on the unfolded sheet is not known: it has no"
        <> " senbazuru:material_coords, and it is not a crease pattern lying at z = 0"
    MaterialCoordinatesUnreadable ->
      "its senbazuru:material_coords is not a list of points"
    MaterialCoordinatesCount vertices points ->
      "its senbazuru:material_coords has "
        <> tshow points
        <> " point(s), but it has "
        <> tshow vertices
        <> " vertices, one point for each"
    MaterialPointInvalid (VertexId v) ->
      "vertex " <> tshow v <> "'s point in senbazuru:material_coords is not two finite numbers"
    VertexNotFinite (VertexId v) ->
      "vertex " <> tshow v <> " lies at a position that is not a finite number"
    VerticesNotAPrefix (VertexId v) ->
      "the frame after it does not keep its vertices: it has no vertex "
        <> tshow v
        <> " where the earlier frame has one on the sheet, so the second"
        <> " frame did not only add creases to the first"
    AddedVertexOffPaper (VertexId v) ->
      "the frame after it adds vertex "
        <> tshow v
        <> " where the earlier frame has no paper: it is on no edge and in no face of it"
    InNextFrame err ->
      "the frame after it: " <> explain err
    where
      -- Spelled out for the empty case, which would otherwise read "valid ids are
      -- 0..-1" -- a backwards interval, which is not a range and not a hint.
      validIds 0 = "vertices_coords is empty"
      validIds n =
        "vertices_coords only has "
          <> tshow n
          <> " entries (valid ids are 0.."
          <> tshow (n - 1)
          <> ")"

-- | 'explain' for a 'FoldError', under the name the test suite already uses.
renderFoldError :: FoldError -> Text
renderFoldError = explain

-- | A coordinate, as the caller would have written it.
--
-- @show@ will not do: it gives @1.0e-2@ for a coordinate typed as @0.01@, and
-- this number's whole job is to be recognised as one of the two the caller
-- passed in. 'showFFloat' with no digit count is fixed-point and shortest
-- round-tripping, so it gives back @0.01@ and @3.0@.
--
-- Exported for "Senbazuru.Origami.ThroughLayers", whose refusal of an end
-- names it the same way, so that one end reads the same in both modules'
-- sentences.
coord :: Double -> Text
coord x = T.pack (showFFloat Nothing x "")

-- | What a frame's coordinates are a picture of.
data FrameKind
  = -- | A flat sheet with the folds still to be made marked on it.
    CreasePattern
  | -- | The paper as it is after folding, flat or not.
    FoldedForm
  deriving stock (Eq, Show)

-- | How far from 0, in degrees, a crease's fold angle may be and still count
-- as lying flat. One number, so that every reader asking \"is this crease
-- folded?\" gets the same answer: 'Senbazuru.Origami.Surface' when it decides
-- which creases a bent surface keeps, and a fold sequence when it reads the
-- letter a sheet's crease was drawn with.
atRest :: Double
atRest = 1e-10

-- | The letter a crease's angle says it has: the /state rule/ (see
-- docs/glossary.md), which the frames a fold sequence writes are to follow
-- (PRDs\/02-language-semantics.md, §11). A
-- border, a cut and a join keep their letters, which no angle changes; any
-- other crease is a mountain below @-'atRest'@, a valley above it, and flat
-- between.
--
-- So a crease made as a valley and laid flat again reads @F@, though it was
-- drawn @V@: the letter says what the paper is now, not what the author meant,
-- which a run keeps elsewhere. And @U@ never comes out, because an angle
-- always says one of the three. Total: a @NaN@ angle compares false both
-- ways and reads @F@, so a writer must refuse non-finite angles before this.
assignmentAtRest :: Assignment -> Double -> Assignment
assignmentAtRest letter angle = case letter of
  Border -> Border
  Cut -> Cut
  Join -> Join
  _
    | angle < negate atRest -> Mountain
    | angle > atRest -> Valley
    | otherwise -> Flat

-- | Decide which kind of picture a frame is, from its geometry and then, only
-- if it has to, from its classes.
--
-- Relief settles it: a frame that leaves the plane has been folded, whatever it
-- calls itself, and 'hasRelief' is the one place that judgement is made.
--
-- A flat frame is the hard case, and the reason this function exists rather
-- than each caller writing two lines. A flat-folded model — the traditional
-- crane — has coordinates a crease pattern's cannot be told from, so the only
-- thing left to ask is @frame_classes@, and a frame that declares nothing is
-- taken as a pattern, which is what senbazuru has always done. Three callers
-- need this answer: what line convention to draw with, whether the
-- flat-folding theorems apply, and whether there is anything left to fold.
-- They must not be able to disagree, and they did: the folding module tested
-- the geometry alone and would fold an already-folded crane a second time.
--
-- Takes @frame_classes@ and the vertices rather than the whole frame: the
-- caller has already validated the vertices, so a frame with a bad coordinate
-- fails once and in one place, and nobody has to build a frame to ask.
frameKind :: [Text] -> [V3] -> FrameKind
frameKind classes verts
  | hasRelief verts = FoldedForm
  | "foldedForm" `elem` classes = FoldedForm
  | otherwise = CreasePattern

-- | Look vertices up by id.
--
-- An 'IM.IntMap' gives @O(log n)@ lookup. Indexing the list with @(!!)@ instead
-- would make every caller quadratic, which starts to matter on real crease
-- patterns with thousands of vertices — so this is a shared function rather
-- than a line each caller is free to write the slow way.
vertexIndex :: [V3] -> (VertexId -> Maybe V3)
vertexIndex verts = \(VertexId i) -> IM.lookup i byId
  where
    byId = IM.fromList (zip [0 ..] verts)

-- | One edge of the crease pattern, resolved to actual endpoints.
--
-- Endpoints are 'V3' because that is what the file holds. Flattening them onto
-- a page is the camera's job, not this module's — see
-- "Senbazuru.Render.Camera".
data Crease = Crease
  { creaseId :: !EdgeId,
    -- | The endpoint ids, kept alongside the positions because a consumer that
    -- has to reason about the /graph/ — which creases meet at which vertex —
    -- cannot recover them from coordinates without comparing floating-point
    -- numbers for equality. "Senbazuru.Origami.FlatFold" is the first such
    -- consumer.
    creaseFrom :: !VertexId,
    creaseTo :: !VertexId,
    creaseStart :: !V3,
    creaseEnd :: !V3,
    creaseAssignment :: !Assignment
  }
  deriving stock (Eq, Show)

-- | Vertex positions, as points in space.
--
-- FOLD coordinates may have two or three components. Two-component vertices
-- get @z = 0@, which is not a fudge: a @creasePattern@ frame really is flat,
-- and the plane it lies in is @z = 0@. Anything beyond the third component is
-- ignored, since nothing here can draw a fourth dimension.
--
-- No projection happens at this stage. This module answers \"where is the paper
-- in space?\"; deciding how to look at it belongs to
-- "Senbazuru.Render.Camera".
frameVertices :: Frame -> Either FoldError [V3]
frameVertices fr = traverse toV3 (zip (map VertexId [0 ..]) (verticesCoords fr))
  where
    toV3 (vid, coords) = case coords of
      (x : y : z : _) -> Right (V3 x y z)
      [x, y] -> Right (V3 x y 0)
      shorter -> Left (VertexCoordTooShort vid (length shorter))

-- | Every edge of the frame as a line segment with its fold assignment.
--
-- Border edges are included: the outline of the sheet is part of the drawing,
-- and deciding what to do with each assignment is the renderer's job, not this
-- module's.
frameCreases :: Frame -> Either FoldError [Crease]
frameCreases fr = do
  verts <- frameVertices fr
  assignments <- resolveAssignments
  let lookupVertex = vertexIndex verts

      resolve eid vid = case lookupVertex vid of
        Just p -> Right p
        Nothing -> Left (VertexIndexOutOfRange eid vid (length verts))

      toCrease (eid, (a, b), asg) = do
        pa <- resolve eid a
        pb <- resolve eid b
        pure (Crease eid a b pa pb asg)

  traverse toCrease (zip3 (map EdgeId [0 ..]) (edgesVertices fr) assignments)
  where
    nEdges = length (edgesVertices fr)

    -- edges_assignment is optional. Absent means "nothing is known about any
    -- crease", which is precisely what U (Unassigned) means. Present but the
    -- wrong length is a corrupt file, not a default to paper over.
    --
    -- Note that some other FOLD implementations are more lenient here and pad
    -- a short array with U per-edge. That renders more files, at the cost of
    -- silently drawing a truncated pattern as though it were complete. The
    -- strict choice is made here on the grounds that a loud failure while the
    -- project is young teaches us what real files actually look like; it is
    -- worth revisiting once we have seen more of them.
    resolveAssignments
      | null (edgesAssignment fr) = Right (replicate nEdges Unassigned)
      | length (edgesAssignment fr) == nEdges = Right (edgesAssignment fr)
      | otherwise =
          Left $
            ArrayLengthMismatch
              "edges_vertices"
              nEdges
              "edges_assignment"
              (length (edgesAssignment fr))

-- | One face of the sheet, resolved to the points that bound it.
--
-- The vertex ids are kept beside the coordinates for the same reason 'Crease'
-- keeps its endpoints: a consumer reasoning about the /graph/ — which faces
-- share an edge, which is what folding a pattern needs — cannot recover them
-- from coordinates without comparing floating-point numbers for equality.
data Face = Face
  { faceId :: !FaceId,
    -- | @faces_vertices[i]@, in the order the file gives them.
    faceVertexIds :: ![VertexId],
    -- | The same corners as points, in the same order.
    faceCorners :: ![V3]
  }
  deriving stock (Eq, Show)

-- | Every face of the frame as a closed ring of corners.
--
-- A frame with no @faces_vertices@ has no faces, which is not an error: the key
-- is optional, plenty of real crease patterns omit it, and \"there are no
-- faces\" is a perfectly good answer to give a renderer.
--
-- What /is/ an error is a face that cannot be a face. Two vertices enclose no
-- paper, and a corner pointing at a vertex that does not exist is a corrupt
-- file. Both are rejected here rather than skipped, on the same grounds
-- 'frameCreases' rejects a mismatched @edges_assignment@: while the project is
-- young a loud failure teaches us what real files look like, where a quiet skip
-- would draw a sheet with a hole in it and say nothing.
--
-- __Winding is not consulted here, and the corners come back in the order the
-- file gave them.__ FOLD specifies counterclockwise and real files disagree,
-- and for filling it makes no difference: a simple closed polygon covers the
-- same region whichever way round its corners are listed.
--
-- What a consumer should do about that depends on what it wants the winding
-- /for/, and the two answers point opposite ways.
-- "Senbazuru.Origami.Folding" needs a consistent orientation and nothing else,
-- so it measures one from the coordinates and ignores the file. But
-- "Senbazuru.Origami.Layers" reads @faceOrders@, whose signs were written
-- against the normals the file's own winding defines — so it must take that
-- winding exactly as given, and recomputing it there turns models inside out.
frameFaces :: Frame -> Either FoldError [Face]
frameFaces fr = do
  verts <- frameVertices fr
  let lookupVertex = vertexIndex verts

      resolve fid vid = case lookupVertex vid of
        Just p -> Right p
        Nothing -> Left (FaceVertexOutOfRange fid vid (length verts))

      toFace (fid, corners)
        | closedRing corners = Left (FaceRingClosed fid)
        | length corners < 3 = Left (FaceTooFewCorners fid (length corners))
        | otherwise = Face fid corners <$> traverse (resolve fid) corners

      -- The ring is implicitly closed, so a file that also closes it explicitly
      -- has said the first corner twice. Checked before the length, because
      -- @[0, 1, 0]@ would otherwise pass as a three-corner face enclosing no
      -- area at all.
      closedRing corners = case (corners, reverse corners) of
        (first : _ : _, final : _) -> first == final
        _ -> False

  traverse toFace (zip (map FaceId [0 ..]) (facesVertices fr))

-- | The frame's @faceOrders@, checked against the faces that exist.
--
-- Nothing here interprets the stacking; that needs a direction to look from and
-- lives in "Senbazuru.Origami.Layers". This only refuses entries that cannot
-- mean anything: a face id with no face, and a face stacked against itself.
frameFaceOrders :: Frame -> Either FoldError [FaceOrder]
frameFaceOrders fr = traverse check (faceOrders fr)
  where
    nFaces = length (facesVertices fr)

    check o = do
      inRange (orderFace o)
      inRange (orderRelativeTo o)
      if orderFace o == orderRelativeTo o
        then Left (FaceOrderSelf (orderFace o))
        else Right o

    inRange fid@(FaceId i)
      | i >= 0 && i < nFaces = Right ()
      | otherwise = Left (FaceOrderOutOfRange fid nFaces)

-- | An edge named by the two vertices it joins, whichever way round a face
-- happens to walk it.
--
-- A face lists its corners in order, so the edge from corner 3 to corner 8 is
-- written @(3, 8)@ by the face on one side and @(8, 3)@ by the face on the
-- other. Sorting the pair makes them the same key, which is what lets anything
-- ask \"who else is along this edge?\" with a single lookup.
type EdgeKey = (Int, Int)

-- | The key for the edge between two vertices.
edgeKey :: VertexId -> VertexId -> EdgeKey
edgeKey (VertexId a) (VertexId b) = (min a b, max a b)

-- | The consecutive pairs around a closed ring: each element with the next,
-- and the last with the first. For a face's corners, these are its edges.
ringEdges :: [a] -> [(a, a)]
ringEdges xs = zip xs (drop 1 xs <> take 1 xs)

-- | For each edge of the sheet, the faces that lie along it.
--
-- One face means the edge is on the border of the sheet; two means it is a
-- crease with paper on both sides. More than two is refused, because the sheet
-- is then not a surface: whatever is being asked about \"the face across this
-- crease\" — how it folds, which layer it lands in — has no single answer.
--
-- Shared by "Senbazuru.Origami.Folding" and "Senbazuru.Origami.Stacking",
-- which both need it and must not disagree about it.
facesAlongEdges :: [Face] -> Either FoldError (M.Map EdgeKey [FaceId])
facesAlongEdges faces = M.traverseWithKey atMostTwo byEdge
  where
    byEdge =
      M.fromListWith
        (<>)
        [ (edgeKey a b, [faceId f])
          | f <- faces,
            (a, b) <- ringEdges (faceVertexIds f)
        ]

    atMostTwo (a, b) fs
      | length fs <= 2 = Right fs
      | otherwise = Left (NonManifoldEdge (VertexId a) (VertexId b) (length fs))
