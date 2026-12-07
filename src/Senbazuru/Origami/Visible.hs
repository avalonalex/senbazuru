-- |
-- Module      : Senbazuru.Origami.Visible
-- Description : What of a flat-folded model can actually be seen.
--
-- A folded model is opaque and overlaps itself, so a picture of one shows less
-- than it contains. This module works out how much less: which patch of which
-- face the viewer can see, which side of the paper is looking back, and which
-- stretches of which edges are not buried under a layer.
--
-- It answers a question "Senbazuru.Origami.Layers" cannot. That module sorts
-- whole faces into a back-to-front order and lets a renderer paint them one
-- after another, which is the right thing to do when such an order exists.
-- Twice it does not:
--
-- * __A twist has no such order.__ The flaps of a square twist lie A over B
--   over C over A. That is not a contradiction — no point of the paper is
--   under all three at once, so nothing has to pass through anything — but
--   there is no single order to paint four flaps in, and painting faces whole
--   is the only thing that needs one.
--
-- * __An order does not hide anything.__ Painting every face and then every
--   edge draws the creases of layers buried ten deep, and says nothing about
--   which side of the sheet each patch of paper is showing. Neither is what a
--   book prints.
--
-- Both go away if the drawing is made of what is /visible/ rather than of what
-- is /there/.
--
-- == The regions
--
-- The visible part of a face is what is left of it once everything nearer the
-- viewer has been taken away:
--
-- > visible f = f minus every face nearer the viewer that overlaps it
--
-- That is the whole definition, and it is worth seeing why it is enough. Over
-- any single point of the page, the faces covering that point are totally
-- ordered — this is exactly the situation the layer solver's @Acyclic@ rule
-- covers, three faces with a patch of paper in common — so exactly one of them
-- is on top there. The point therefore belongs to that face's visible part and
-- to no other, and the visible parts of all the faces tile the model's
-- silhouette with no gaps and no overlaps. A cycle among three faces is no
-- obstacle because no point is under the whole cycle.
--
-- The usual way to compute this is to overlay every face, cut the plane into
-- cells at every crossing, find each cell's top face, and glue neighbouring
-- cells back together when they agree — which needs a planar arrangement, a
-- half-edge structure and a rule for matching a hole to the ring around it.
-- The subtraction above lands on the same regions with none of that, and it
-- lands on them already grouped by which face is on top.
--
-- == Why the subtraction stays convex
--
-- A face minus another face is not convex, so a region is kept as a handful of
-- convex pieces rather than one ring, and 'Senbazuru.Geometry.Polygon.subtractConvex'
-- is what produces them: taking away a convex shape is one half-plane clip per
-- edge of it, and nothing else. Everything here therefore stays inside the
-- convex clipping the rest of the project already uses, and the faces have to
-- be convex — which "Senbazuru.Origami.Flat" is where senbazuru insists on.
--
-- A region can genuinely have a hole, when a flap lands in the middle of a
-- larger face, and pieces express that without anyone having to notice: the
-- ring around the hole simply arrives as four pieces rather than one.
--
-- == The edges
--
-- An edge is visible where the paper differs across it, and hidden where it
-- does not. So each edge is cut at every point where a face boundary crosses
-- it, and each of the resulting stretches is kept only if the topmost face
-- along one side of it is not the topmost face along the other. A crease with
-- another layer over the top of it has the same face on both sides and goes;
-- the outline of that layer has paper on one side and nothing on the other and
-- stays.
--
-- The cutting is done a line at a time rather than an edge at a time, and that
-- is not an optimisation. A flat-folded model is full of edges that land
-- exactly on top of one another — fold a square into quarters and all eight of
-- its boundary edges land on four lines — and cutting each edge separately
-- gives coincident stretches that agree geometrically and differ in the last
-- bits of their coordinates. Gathering the collinear edges into one 'Track'
-- first means such stretches are literally the same interval of the same line,
-- and the eight edges of the quarter fold come back as four.
--
-- == Which edge a stretch lies along
--
-- A drawing that moves the sheets apart, as a fanned figure moves each corner
-- by the layers over it, moves a stretch with the sheet it belongs to, and a
-- point partway along a stretch has to move with the face edge under it rather
-- than with whatever happens to be nearby. So each stretch of 'formSheetEdges'
-- also names that edge, by the two vertices the file gives it, and says how far
-- along it, from the first vertex to the second, the stretch starts and ends
-- ('EdgeSpan'). Naming it here, where the stretch is found, is what spares a
-- drawing from matching stretches to edges by tolerance afterwards.
--
-- The edge named is an edge of the sheet named, the face nearest the viewer
-- along the stretch. Where a top face is folded along the border of a layer
-- buried under it, the stretch is that face's fold, though it is drawn as the
-- border, the stronger line. And two neighbouring stretches are joined only
-- when they name the same edge: a face with two edges along one line, a
-- straight corner, which tracing can leave where one crease ends on another,
-- gives a stretch for each. That splits what was one line of 'formSheetEdges'
-- into two that abut, so a drawing made from it, the offset view among them,
-- draws such a line as two strokes; 'formEdges' still joins them.
--
-- No edge is named, 'Nothing', in two cases, and the sheet named tells them
-- apart. Where there is paper on neither side there is no sheet to name either.
-- And where two overlapping faces have no order between them, the face found
-- nearest along a stretch can be one whose middle the stretch crosses, which
-- has no edge there; the sheet is then named, and the edge is not. A file
-- whose faces disagree with its edges gives the same: the edge is looked for
-- among the file's edges by the face's own ring, so a side of a ring that
-- @edges_vertices@ does not list is no edge. When every overlapping pair of
-- faces is ordered and every side of every face is an edge of the file, as in
-- every frame tracing gives, a named sheet always has an edge along its
-- stretch.
--
-- == How many sheets lie over a vertex
--
-- A fanned figure (see the glossary's Fan count) draws a stack of layers moved
-- apart, each corner by how many sheets lie over it, so the reader can count
-- the layers. 'fanCounts' says how many. It is not a face's layer number, how
-- deep in the stack the face is, and a newcomer reaching for that number gets
-- the wrong picture: a sheet that covers only part of a face's corner, or that
-- covers a face somewhere far from this vertex, is not over this corner at all.
--
-- So the question is asked of directions out of the vertex, never of points
-- beside it, since a point a hair from a vertex can land on a fold line and
-- belong to both faces or neither. Every face at the vertex has a range of
-- directions it covers there: all of them if the vertex is inside it, half of
-- them if the vertex is on one of its sides, and the angle of its corner if the
-- vertex is one of its corners. The sides of those ranges cut the directions
-- into /wedges/, and over one wedge the same faces lie throughout. A face's
-- /cover/ is the fewest faces nearer the viewer than it over any wedge of its
-- own corner, and the count at the vertex is the least cover over the faces
-- with a corner there, or 0 where no face has one.
--
-- A side through the vertex counts as much as a corner. Leave it out and a
-- vertex where a long layer's edge runs past another layer's corner, as on a
-- letter fold, counts nothing.
--
-- The sides of the ranges are merged when they lie within a hair of one
-- another, for the reason the edges are gathered into tracks: folded paper
-- brings edges onto one line in all but the last bits. Compared exactly, two
-- sides that are one line cut a sliver of wedge between them, and the sliver
-- lies under some of the faces along that line and not the others. It can leave
-- out a face that is really over a corner, or hold two faces that never overlap
-- and so have no order. Without the merge the helmet base's run is refused at
-- its states 1 and 2, two faces with no order between them over a sliver at its
-- centre, and its last state, seen from above, is counted wrong without a word:
-- 1 sheet at vertex 1 rather than 3, and none at vertex 7 rather than 1.
--
-- The faces over one wedge are in one stack, so every pair of them must have an
-- order and the orders must not run in a circle, which is the layer solver's
-- @Acyclic@ rule. A pair with no order is 'UnorderedCover', since a missing
-- order read as \"neither is nearer\" would undercount, and a circle is
-- 'CyclicCover'. Every wedge at the vertex is checked, not only the wedges of a
-- corner, so two faces overlapping there with no order are refused even where
-- neither lies over a corner and no count would change: the rule is about the
-- paper at the vertex, and a reader can check it without working out which
-- wedges belong to which corner. A twist's three flaps lying in a circle are no
-- obstacle, for the reason the regions give: no wedge lies under all three.
--
-- == Which sheets lie under a line, nearest first
--
-- A fold that takes only some of the layers under its line (\"the top two\")
-- has to count them, and the count is made along the line, a stretch at a
-- time. 'orderedCover' is that list, the /ordered cover/ of the glossary: the
-- line is cut wherever the boundary of a face meets it, so that the same faces
-- lie under the whole of a stretch, and each stretch lists those faces from
-- the one nearest the viewer to the farthest.
--
-- A face is under a stretch only when the stretch runs through its inside. A
-- stretch that runs /along/ an edge is under neither of the faces that meet
-- there, though it is still under any face whose middle that edge lies in.
-- That reads like a gap and is on purpose: a line down a face's edge cuts
-- nothing off that face, so there is nothing of it to count as a layer to
-- fold. The price is real, and whoever counts layers along an existing crease
-- must know it: there the two sheets joined at the crease are not in the list
-- at all.
--
-- The order is 'fanCounts'\'s order, checked by the same function, so the two
-- cannot come to differ: every two faces under one stretch share the paper
-- around its middle, are in one stack, and are refused with the same
-- 'CoverError' when they have no order or their orders run in a circle.
--
-- == What this does not do
--
-- Only models folded flat, for the reason "Senbazuru.Origami.Flat" gives.
-- Nothing here knows about drawing: a region says which face and which side of
-- the paper is showing, which are facts about paper, and what a picture makes
-- of them is somebody else\'s business.
--
-- And 'regionTopSide' is a guess in one case, worth knowing about because it is
-- silent. It is read from the winding the file wrote, and a file that wound
-- every face backwards /and/ negated every @faceOrders@ sign describes the same
-- model: the two wrongs cancel for the layer order, since the signs were
-- written against those windings, and there is nothing for them to cancel
-- against here. Such a file comes out with its two sides of paper the wrong way
-- round, and no test on the geometry can tell. Frames from
-- "Senbazuru.Origami.Folding" are not like that — it writes its faces
-- anticlockwise on purpose.
module Senbazuru.Origami.Visible
  ( -- * What can be seen
    VisibleForm (..),
    Region (..),
    VisibleEdge (..),
    SheetEdge (..),
    EdgeSpan (..),
    visibleForm,

    -- * How many sheets lie over each vertex
    fanCounts,
    CoverError (..),

    -- * Which sheets lie under a line
    orderedCover,
    CoverStretch (..),
  )
where

import Control.Monad (foldM)
import Data.Bifunctor (first)
import Data.IntMap.Strict qualified as IM
import Data.List (foldl', minimumBy, sort, sortOn)
import Data.Map.Strict qualified as M
import Data.Maybe (mapMaybe)
import Data.Ord (comparing)
import Senbazuru.Explain (Explain (..), num, tshow)
import Senbazuru.Fold.Query (Crease (..), Face (..), FoldError (..))
import Senbazuru.Fold.Types
  ( Assignment (..),
    FaceId (..),
    FaceOrder (..),
    Frame,
    Stacking (..),
    VertexId (..),
  )
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.Polygon
  ( centroid,
    clipConvex,
    cross2,
    distanceOutside,
    distanceToSegment,
    signedArea,
    strictlyInside,
    subtractConvex,
  )
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Flat (FlatError (..), Panel (..), Sheet (..), flatSheet, vertexAt)

-- | The part of one face the viewer can see.
--
-- Empty regions are not reported: a face buried under others contributes
-- nothing to the picture and does not appear at all.
data Region = Region
  { -- | The face this is the visible part of.
    regionFace :: !FaceId,
    -- | Whether the side of the paper facing the viewer here is the sheet's
    -- __top__ side — the one a crease pattern is drawn on. Origami paper is
    -- usually one thing on the top side and another underneath, and a flap
    -- folded over shows its underside; this is which of the two the viewer is
    -- looking at.
    regionTopSide :: !Bool,
    -- | Convex pieces, anticlockwise, which together are the region and do not
    -- overlap one another. Points in space, at the plane the model lies in, so
    -- that a camera projects them exactly as it projects everything else.
    regionPieces :: ![[V3]]
  }
  deriving stock (Eq, Show)

-- | A stretch of an edge that is not hidden behind a layer.
--
-- Not an edge of the file: one edge may come back as several stretches, or as
-- none, and several edges that landed on the same line come back as one. The
-- assignment is the strongest of those that lie along it, which is why the
-- outline of a folded model reads as the edge of the paper even where a crease
-- landed exactly on it.
data VisibleEdge = VisibleEdge
  { visibleAssignment :: !Assignment,
    visibleFrom :: !V3,
    visibleTo :: !V3
  }
  deriving stock (Eq, Show)

-- | Everything a drawing of a flat-folded model is made of.
data VisibleForm = VisibleForm
  { formRegions :: ![Region],
    formEdges :: ![VisibleEdge],
    -- | The same stretches, cut wherever the sheet behind them, or the edge
    -- of it they lie along, changes, and
    -- each labelled with that sheet: the face whose paper lies nearest the
    -- viewer along it, or 'Nothing' where there is paper on neither side.
    --
    -- A second cut of one answer rather than a second answer. A stretch is not
    -- an edge /of/ one face — it is the line between whatever is on its two
    -- sides — so a drawing that keeps every sheet in its place, as an ordinary
    -- picture does, never has to ask which sheet a stretch belongs to, and
    -- 'formEdges' is deliberately joined up across the boundaries where it
    -- changes. A drawing that /moves/ the sheets apart does have to ask, and
    -- gets a stretch per sheet here.
    formSheetEdges :: ![SheetEdge]
  }
  deriving stock (Eq, Show)

-- | A stretch of 'formSheetEdges': a visible stretch of edge cut wherever the
-- sheet behind it, or the edge of that sheet it lies along, changes, with
-- that sheet and that edge.
data SheetEdge = SheetEdge
  { -- | The face whose paper lies nearest the viewer along the stretch, or
    -- 'Nothing' where there is paper on neither side.
    sheetEdgeFace :: !(Maybe FaceId),
    sheetEdgeLine :: !VisibleEdge,
    -- | The edge of that face the stretch lies along, and where along it, or
    -- 'Nothing' when there is none: no face, or a face with no edge of the
    -- file along the stretch, which two overlapping faces with no order
    -- between them give, as does a face whose ring the file's edges do not
    -- follow. The module header has the cases.
    sheetEdgeSpan :: !(Maybe EdgeSpan)
  }
  deriving stock (Eq, Show)

-- | Where a stretch lies on one edge of the file: the edge, by its two
-- vertices in the order @edges_vertices@ lists them, and how far from the
-- first vertex to the second the stretch starts and ends, 0 at the first and 1
-- at the second.
--
-- Fractions rather than points, because a fraction of an edge survives
-- anything that moves the edge's two ends: a projection onto a page, or a
-- fanned drawing moving each end by its own amount. A point partway along is
-- the same fraction of the moved edge.
data EdgeSpan = EdgeSpan
  { spanFrom :: !VertexId,
    spanTo :: !VertexId,
    spanStart :: !Double,
    spanEnd :: !Double
  }
  deriving stock (Eq, Show)

-- | What can be seen of a flat-folded frame, from one side of it.
--
-- @visibleForm fromAbove frame orders@. The first argument says which side of
-- the model's plane the viewer is on: 'True' for the @+z@ side, which is where
-- 'Senbazuru.Render.Camera.topDown' looks from. Turning it over is the whole
-- of \"look at the underside\", and it flips both which face wins over which
-- and which side of the paper each shows.
--
-- The @faceOrders@ are the caller's, exactly as "Senbazuru.Origami.Layers"
-- takes them: read from the file when it has some, or worked out by
-- "Senbazuru.Origami.Stacking" when it has none. A pair of faces with no entry
-- is left alone, because that is how FOLD says two faces do not overlap.
visibleForm :: Bool -> Frame -> [FaceOrder] -> Either FlatError VisibleForm
visibleForm fromAbove fr orders = do
  sheet <- flatSheet fr
  nearer <- nearness fromAbove sheet orders
  let shown = shownStretches sheet nearer
  pure
    VisibleForm
      { formRegions = regionsOf fromAbove sheet nearer,
        formEdges = edgesOf shown,
        formSheetEdges = sheetEdgesOf (sheetFaces sheet) shown
      }

-- | \"Is the first face nearer the viewer than the second?\", from
-- @faceOrders@.
--
-- Two sign conventions meet here and both have to be got right.
--
-- FOLD says @f@ is above @g@ meaning __on the side @g@'s normal points to__,
-- and a face's normal is defined by the order its corners are listed in. So
-- \"above\" is the @+z@ side when @g@ lies top-up and the @-z@ side when it
-- lies top-down: 'panelFaceUp' is exactly that question, read off the winding
-- the file wrote and never recomputed.
--
-- Then \"the @+z@ side\" is nearer the viewer only if the viewer is up there.
-- Miss that and a model looked at from underneath comes out inside out, which
-- is a convincing picture of a different model.
--
-- Every pair is recorded both ways round, so the caller never has to remember
-- which way it asked. An unrecorded pair answers 'False' both ways, which is
-- right: FOLD leaves out exactly the pairs that do not overlap, and neither of
-- those can hide the other.
--
-- A pair recorded twice, disagreeing with itself, is refused
-- ('ContradictoryStacking'). That is as far as checking goes here, and it is
-- worth saying what is /not/ checked: a circle running through three faces that
-- all share a patch of paper is a real contradiction and passes this. Each of
-- the three then loses the shared patch to the other two and the model comes
-- out with a hole in it. Nothing senbazuru produces can be like that —
-- "Senbazuru.Origami.Stacking" rules exactly that out before it answers — so it
-- would take a file that contradicts itself in a way one pair at a time cannot
-- show.
nearness ::
  Bool ->
  Sheet ->
  [FaceOrder] ->
  Either FlatError (FaceId -> FaceId -> Bool)
nearness fromAbove sheet orders = do
  entries <- concat <$> traverse entry orders
  known <- foldM record M.empty entries
  pure (\f g -> M.findWithDefault False (f, g) known)
  where
    record known (fg@(f, g), v) = case M.lookup fg known of
      Just settled | settled /= v -> Left (FlatRefused (ContradictoryStacking f g))
      _ -> Right (M.insert fg v known)

    faceUp = M.fromList [(panelId p, panelFaceUp p) | p <- sheetPanels sheet]

    look fid = case M.lookup fid faceUp of
      Nothing -> Left (FlatRefused (FaceOrderOutOfRange fid (length (sheetPanels sheet))))
      Just up -> Right up

    entry o = case orderStacking o of
      Unordered -> Right []
      stacking -> do
        _ <- look f
        gFaceUp <- look g
        let fOnTop = (stacking == Above) == gFaceUp
            fNearer = fOnTop == fromAbove
        pure [((f, g), fNearer), ((g, f), not fNearer)]
      where
        f = orderFace o
        g = orderRelativeTo o

-- | The visible part of every face that has one.
--
-- Faces that overlap but are not nearer are left out of the subtraction, and
-- so are faces the orders relate without the geometry agreeing that they share
-- any paper. That second guard is not redundant. Taking away a face that does
-- not actually overlap is not a no-op: the piece survives whole, but split
-- into as many parts as the absent face has edges, and every later subtraction
-- then runs on all of them.
regionsOf :: Bool -> Sheet -> (FaceId -> FaceId -> Bool) -> [Region]
regionsOf fromAbove sheet nearer = [r | p <- panels, Just r <- [regionFor p]]
  where
    panels = sheetPanels sheet
    speck = sheetSpeck sheet

    regionFor p = case foldl' cut [panelRing p] (covering p) of
      [] -> Nothing
      pieces ->
        Just
          Region
            { regionFace = panelId p,
              -- The viewer sees the sheet's top side where the face lies
              -- top-up and the viewer is above it, or where both are the other
              -- way round.
              regionTopSide = panelFaceUp p == fromAbove,
              regionPieces = map (map (raise (sheetPlane sheet)) . tidy) pieces
            }

    covering p =
      [ q
        | q <- panels,
          panelId q /= panelId p,
          nearer (panelId q) (panelId p),
          overlap (panelRing p) (panelRing q) > speck
      ]

    -- Tested piece by piece rather than once against the whole face, and for
    -- the reason the comment above gives: a subtraction that takes nothing away
    -- is not free. After a few cuts a remnant may be a corner the next face does
    -- not reach at all, and running the subtraction on it anyway splits it into
    -- as many parts as that face has edges, every one of which the remaining
    -- faces then have to be tried against in turn.
    cut pieces q = concatMap (cutOne (panelRing q)) pieces
    cutOne ring piece
      | overlap ring piece <= speck = [piece]
      | otherwise = subtractConvex speck ring piece

    overlap ring piece = abs (signedArea (clipConvex ring piece))

    -- Clipping puts a corner in twice wherever the cut passed exactly through
    -- one, which costs nothing while all anybody wants is an area and shows up
    -- the moment the ring is drawn: a folded model, whose faces meet corner to
    -- corner constantly, produces them everywhere. Only /identical/ corners go;
    -- a corner left sitting in the middle of a straight side is harmless, and
    -- deciding whether one really is straight is a judgement this does not have
    -- to make.
    tidy ring = [b | (a, b) <- zip (rotate ring) ring, norm (b ^-^ a) > sheetHair sheet]
    rotate ps = drop (length ps - 1) ps <> take (length ps - 1) ps

-- | Every stretch that is drawn, by the line it lies on, each labelled with
-- the sheet whose edge it is.
--
-- Both of a 'VisibleForm's edge lists come from this, joined up by different
-- keys, so the two can never disagree about which stretches are drawn — only
-- about how finely they are cut.
shownStretches ::
  Sheet ->
  (FaceId -> FaceId -> Bool) ->
  [(Track, [((Assignment, Maybe FaceId), Double, Double)])]
shownStretches sheet nearer =
  [ (track, showingOn track (stretches hair rims track))
    | track <- tracks hair (sheetPlane sheet) (vertexAt sheet) (sheetCreases sheet)
  ]
  where
    hair = sheetHair sheet

    -- What can change which face is on top: the boundary of a face. A crease
    -- that bounds nothing is still drawn, but it hides nothing and reveals
    -- nothing, so nothing is cut at it.
    rims = [(p, q) | panel <- sheetPanels sheet, (p, q) <- ring (panelRing panel)]
    ring ps = zip ps (drop 1 ps <> take 1 ps)

    -- Whether a stretch is drawn and whose edge it is are one question with one
    -- answer, so this asks once rather than filtering and then labelling.
    showingOn track stretchesOn =
      [ ((assignment, nearest), s0, s1)
        | (assignment, s0, s1) <- stretchesOn,
          Just nearest <-
            [ showsAnEdge
                sheet
                nearer
                (trackDirection track)
                (pointAt track s0, pointAt track s1)
            ]
      ]

-- | The stretches of edge that are not hidden.
--
-- Joined up on the assignment alone, so a stretch that runs on over a change of
-- sheet behind it stays one line. That is the picture an ordinary drawing wants
-- and it is what 'joinRuns' was written for.
edgesOf :: [(Track, [((Assignment, Maybe FaceId), Double, Double)])] -> [VisibleEdge]
edgesOf shown =
  [ lineOn track assignment s0 s1
    | (track, ss) <- shown,
      (assignment, s0, s1) <- joinRuns [(a, s0, s1) | ((a, _), s0, s1) <- ss]
  ]

-- | The same, cut at every change of sheet as well, and labelled with it and
-- with the edge of it each stretch lies along.
--
-- Joined on the edge too, so that a stretch never runs on from one edge of a
-- face to another lying along the same line. The edge is found before the
-- join, stretch by stretch, since the line was cut at every crease's ends and
-- a stretch therefore lies within one crease of each it touches; its fractions
-- are worked out after, from where the joined stretch starts and ends.
sheetEdgesOf ::
  [Face] ->
  [(Track, [((Assignment, Maybe FaceId), Double, Double)])] ->
  [SheetEdge]
sheetEdgesOf faces shown =
  [ SheetEdge
      { sheetEdgeFace = nearest,
        sheetEdgeLine = lineOn track assignment s0 s1,
        sheetEdgeSpan = spanOn s0 s1 <$> along'
      }
    | (track, ss) <- shown,
      ((assignment, nearest, along'), s0, s1) <-
        joinRuns [((assignment, nearest, edgeAlong track nearest s0 s1), s0, s1) | ((assignment, nearest), s0, s1) <- ss]
  ]
  where
    -- Each face's edges, either way round, as the pairs of vertices its ring
    -- runs between.
    edgesOfFace = M.fromList [(faceId f, ringEdges (faceVertexIds f)) | f <- faces]
    ringEdges vs = concat [[(u, v), (v, u)] | (u, v) <- zip vs (drop 1 vs <> take 1 vs)]

    -- The crease along this stretch that is an edge of the face named. The
    -- stretch's middle lies within it: the line was cut at its ends.
    edgeAlong track nearest s0 s1 = do
      f <- nearest
      edges <- M.lookup f edgesOfFace
      case [c | c <- trackCreases track, trackCreaseLo c <= mid, mid <= trackCreaseHi c, (trackCreaseFrom c, trackCreaseTo c) `elem` edges] of
        c : _ -> Just c
        [] -> Nothing
      where
        mid = 0.5 * (s0 + s1)

    -- Where along the crease the stretch's ends are, as fractions of the way
    -- from its first vertex to its second.
    spanOn s0 s1 c =
      EdgeSpan
        { spanFrom = trackCreaseFrom c,
          spanTo = trackCreaseTo c,
          spanStart = fraction s0,
          spanEnd = fraction s1
        }
      where
        fraction s = (s - trackCreaseAtFrom c) / (trackCreaseAtTo c - trackCreaseAtFrom c)

-- | Put back together the neighbouring stretches a cut turned out not to
-- separate.
--
-- A line is cut wherever a face boundary meets it, which is where the answer
-- /may/ change; often it does not, and the outline of a model would otherwise
-- come back as one line per face that happens to reach it. Purely cosmetic in
-- the picture, since the pieces abut exactly — but it is the difference between
-- an outline drawn as one stroke and the same outline drawn as nine.
--
-- Adjacency is exact equality of the two ends, which is sound because both
-- stretches took that number from the same list of cuts.
joinRuns :: (Eq a) => [(a, Double, Double)] -> [(a, Double, Double)]
joinRuns = \case
  (a, s0, s1) : (b, t0, t1) : rest
    | a == b, s1 == t0 -> joinRuns ((a, s0, t1) : rest)
  stretch : rest -> stretch : joinRuns rest
  [] -> []

-- | One straight line of the folded form, and the creases lying along it.
--
-- The creases are intervals along the line, measured from 'trackOrigin' in
-- units of 'trackDirection', which is a unit vector — so an interval's length
-- is a length.
data Track = Track
  { trackOrigin :: !V2,
    trackDirection :: !V2,
    -- | The @z@ the model lies at, carried so that a stretch worked out along
    -- this line can be put back into space without the sheet in hand.
    trackPlane :: !Double,
    trackCreases :: ![TrackCrease]
  }

-- | One crease lying along a track: its assignment, its two vertices as the
-- file lists them, and how far along the track each lies.
data TrackCrease = TrackCrease
  { trackCreaseAssignment :: !Assignment,
    trackCreaseFrom :: !VertexId,
    trackCreaseTo :: !VertexId,
    trackCreaseAtFrom :: !Double,
    trackCreaseAtTo :: !Double
  }
  deriving stock (Eq)

-- | Where a crease starts and stops along its track, whichever way it runs.
trackCreaseLo, trackCreaseHi :: TrackCrease -> Double
trackCreaseLo c = min (trackCreaseAtFrom c) (trackCreaseAtTo c)
trackCreaseHi c = max (trackCreaseAtFrom c) (trackCreaseAtTo c)

-- | One stretch of a track, as a line in space.
lineOn :: Track -> Assignment -> Double -> Double -> VisibleEdge
lineOn track assignment s0 s1 =
  VisibleEdge
    { visibleAssignment = assignment,
      visibleFrom = raise (trackPlane track) (pointAt track s0),
      visibleTo = raise (trackPlane track) (pointAt track s1)
    }

-- | A point on a track, at the given distance along it.
pointAt :: Track -> Double -> V2
pointAt t s = trackOrigin t ^+^ (s *^ trackDirection t)

-- | How far along a track a point lies, and how far off it.
along, offset :: Track -> V2 -> Double
along t x = dot (x ^-^ trackOrigin t) (trackDirection t)
offset t x = cross2 (trackDirection t) (x ^-^ trackOrigin t)

-- | Gather the creases into the lines they lie on.
--
-- Order is the order the lines first appear, and creases keep their file order
-- within a line, so the output is reproducible — which the golden tests need.
--
-- A crease whose two ends land on the same point of the folded form is
-- dropped: it has no direction to give a line, and there is nothing there to
-- draw. That is not a corrupt file. Folding brings distinct corners of the
-- sheet together all the time, and an edge between two of them has been folded
-- out of existence.
tracks :: Double -> Double -> (VertexId -> V2) -> [Crease] -> [Track]
tracks hair plane at = foldl' add [] . concatMap segment
  where
    segment c = case normalize (q ^-^ p) of
      Just direction | norm (q ^-^ p) > hair -> [(c, p, q, direction)]
      _ -> []
      where
        p = at (creaseFrom c)
        q = at (creaseTo c)

    -- The first track this segment lies on takes it; if there is none, it
    -- starts one of its own, at its own start and pointing its own way.
    add ts seg@(_, p, _, direction) = case break (lies seg) ts of
      (before, t : after) -> before <> (record t seg : after)
      (before, []) -> before <> [record (Track p direction plane []) seg]

    lies (_, p, q, _) t = abs (offset t p) <= hair && abs (offset t q) <= hair

    record t (c, p, q, _) =
      t
        { trackCreases =
            trackCreases t
              <> [ TrackCrease
                     { trackCreaseAssignment = creaseAssignment c,
                       trackCreaseFrom = creaseFrom c,
                       trackCreaseTo = creaseTo c,
                       trackCreaseAtFrom = along t p,
                       trackCreaseAtTo = along t q
                     }
                 ]
        }

-- | Cut a track into the stretches over which nothing can change.
--
-- The cuts are its own creases' ends and every point where a face boundary
-- meets the line: a face that ends here, a face that crosses here, a face with
-- an edge that starts or stops here. Between two consecutive cuts the set of
-- faces on each side is fixed, so one test settles the whole stretch.
--
-- Only stretches with a crease along them come back, since a stretch of bare
-- line is not an edge of anything.
stretches :: Double -> [(V2, V2)] -> Track -> [(Assignment, Double, Double)]
stretches hair rims track = case concat [[trackCreaseLo c, trackCreaseHi c] | c <- trackCreases track] of
  [] -> []
  ends ->
    [ (strongest [trackCreaseAssignment c | c <- under mid], s0, s1)
      | (s0, s1) <- zip cuts (drop 1 cuts),
        let mid = 0.5 * (s0 + s1),
        not (null (under mid))
    ]
    where
      -- Cuts beyond the creases would divide a stretch of line nobody draws.
      inRange s = s >= minimum ends && s <= maximum ends
      cuts = thin hair (sort (filter inRange (ends <> concatMap (meeting hair track) rims)))
  where
    under mid = [c | c <- trackCreases track, trackCreaseLo c <= mid, mid <= trackCreaseHi c]

-- | Where one edge of one face meets a line, as distances along it. An edge
-- lying along the line contributes both its ends: the face it belongs to may
-- stop halfway along a stretch, and what is beside the line changes there.
meeting :: Double -> Track -> (V2, V2) -> [Double]
meeting hair track (a, b)
  | onLine a && onLine b = [along track a, along track b]
  | onLine a = [along track a]
  | onLine b = [along track b]
  -- Strictly opposite sides, so the crossing is inside the edge. The
  -- interpolation is safe for the reason 'Senbazuru.Geometry.Polygon' gives
  -- for its own: the denominator is a sum of same-signed numbers.
  | (da > 0) /= (db > 0) = [along track (a ^+^ ((da / (da - db)) *^ (b ^-^ a)))]
  | otherwise = []
  where
    da = offset track a
    db = offset track b
    onLine x = abs (offset track x) <= hair

-- | Sorted cuts with each huddle reduced to its first. Two cuts a hair apart
-- are one cut that rounding has split in two, and a stretch between them would
-- be a line of no length. Keeping the first of each huddle also drops exact
-- duplicates, which every shared corner of the folded form produces.
thin :: Double -> [Double] -> [Double]
thin _ [] = []
thin hair (s : ss) = s : thin hair (dropWhile (\u -> u - s <= hair) ss)

-- | Which assignment to draw a stretch with, when several creases lie along
-- it.
--
-- The edge of the paper beats a fold, and a fold beats a construction line,
-- because that is the order of how much the reader needs to see: a fold that
-- landed exactly on the outline of the model does not stop the outline being
-- the outline. Ties go to whichever crease the file listed first, so the
-- answer does not depend on the order faces happened to be visited in.
--
-- @J@ is the identity, which is what makes folding the list from an empty
-- start total: a join is not a line at all, so anything at all beats it.
strongest :: [Assignment] -> Assignment
strongest = foldr stronger Join
  where
    stronger a b = if weight a >= weight b then a else b
    weight = \case
      Border -> 3 :: Int
      Cut -> 3
      Mountain -> 2
      Valley -> 2
      Flat -> 1
      Unassigned -> 1
      Join -> 0

-- | Does the paper differ across this stretch of line, and if so whose edge is
-- it?
--
-- 'Nothing' when the stretch is hidden. @Just mf@ when it is drawn, carrying
-- the nearer of the two sides' topmost faces — see 'visibleNearest' — or
-- 'Nothing' again where there is paper on neither side.
--
-- The topmost face along each side is found, and the stretch is drawn when the
-- two are not the same face. Paper on one side and nothing on the other counts
-- as different, which is what draws the silhouette of the model, and bare page
-- on both sides is drawn too — nothing is covering it, so nothing hides it.
--
-- No point is nudged to one side to ask the question, because a nudge small
-- enough to stay on the right side of the line is small enough to be rounding.
-- Instead each face is asked how far outside it the middle of the stretch is.
-- Well inside, the face is on both sides of the stretch; within a hair of the
-- boundary, the stretch runs along one of its edges and the face is on the side
-- its centre is; well outside, the face is not beside the stretch at all. One
-- number answers all three, and asking the midpoint alone is enough because the
-- line was cut wherever a face boundary meets it: the stretch is inside a face
-- for all of its length or for none of it.
--
-- Deciding the first two cases by clipping the stretch against the face instead
-- is what the first version did, and it is wrong in a way worth recording. A
-- stretch that lies along a face\'s edge clips to itself when rounding puts it a
-- hair inside and to nothing when rounding puts it a hair outside, and a clip
-- has no tolerance with which to call those the same answer. The face then
-- vanishes from the reckoning, the two sides agree because neither can see it,
-- and a visible crease stops in the middle of the paper.
showsAnEdge :: Sheet -> (FaceId -> FaceId -> Bool) -> V2 -> (V2, V2) -> Maybe (Maybe FaceId)
showsAnEdge sheet nearer direction (a, b) = case (top OnTheLeft, top OnTheRight) of
  -- Bare page on both sides. Nothing is covering the line, so nothing is
  -- hiding it: this is a crease that bounds no face, and a frame recording no
  -- faces at all is nothing but those. Drawing them is what keeps such a frame
  -- the wireframe it has always been rather than an empty page.
  (Nothing, Nothing) -> Just Nothing
  -- Paper on both sides. The same face on both is a crease with a layer over
  -- it and goes; two different faces are an edge, and the nearer of them is
  -- the sheet the reader is looking at the edge of.
  (Just l, Just r)
    | l == r -> Nothing
    | otherwise -> Just (Just (if nearer l r then l else r))
  -- Paper on one side only: the silhouette of that face, and there is no
  -- other candidate for whose edge it is.
  (Just l, Nothing) -> Just (Just l)
  (Nothing, Just r) -> Just (Just r)
  where
    top = fmap panelId . topmost . beside

    hair = sheetHair sheet
    mid = 0.5 *^ (a ^+^ b)

    beside side = [p | (p, s) <- sides, s == side || s == OnBothSides]
    sides = [(p, whichSide p) | p <- sheetPanels sheet, isBeside p]

    isBeside p = distanceOutside (panelRing p) mid <= hair

    whichSide p
      | distanceOutside (panelRing p) mid < negate hair = OnBothSides
      | cross2 direction (centroid (panelRing p) ^-^ mid) > 0 = OnTheLeft
      | otherwise = OnTheRight

    topmost = foldl' pick Nothing
    pick Nothing p = Just p
    pick (Just q) p
      | nearer (panelId p) (panelId q) = Just p
      | otherwise = Just q

-- | Where a face sits relative to a stretch of line it is beside.
data Side = OnTheLeft | OnTheRight | OnBothSides
  deriving stock (Eq)

-- | Put a point worked out in the plane back into space, at the plane the
-- model lies in.
raise :: Double -> V2 -> V3
raise z (V2 x y) = V3 x y z

-- | Why the layers over one place of a flat-folded frame cannot be counted.
-- The place is a vertex for 'fanCounts' and the middle of a stretch of the
-- line for 'orderedCover'.
data CoverError
  = -- | The frame is not a flat-folded model of convex faces, or its layer
    -- orders contradict one another a pair at a time: 'flatSheet' or the
    -- reading of @faceOrders@ refused it.
    CoverFlat !FlatError
  | -- | Two faces lie over one place, a wedge at a vertex or a stretch of a
    -- line, with no layer order between them. Carries the two faces, the
    -- lower id first, and the vertex's position or the stretch's middle.
    UnorderedCover !FaceId !FaceId !V2
  | -- | The faces over one place have orders that run in a circle: each is
    -- nearer the viewer than the next, and the last nearer than the first.
    -- Carries the faces, the lowest id first, and the vertex's position or
    -- the stretch's middle.
    CyclicCover ![FaceId] !V2
  deriving stock (Eq, Show)

instance Explain CoverError where
  explain = \case
    CoverFlat err -> explain err
    UnorderedCover f g p ->
      "(internal faces "
        <> tshow (unFaceId f)
        <> " and "
        <> tshow (unFaceId g)
        <> ") overlap at "
        <> point p
        <> " with no layer order between them"
    CyclicCover fs p ->
      "(internal faces "
        <> listed (map (tshow . unFaceId) fs)
        <> ") lie each over the next and the last over the first at "
        <> point p
        <> ", so the layers there cannot be counted"
    where
      point (V2 x y) = "(" <> num x <> ", " <> num y <> ")"
      listed = \case
        [] -> ""
        [a] -> a
        [a, b] -> a <> " and " <> b
        a : rest -> a <> ", " <> listed rest

-- | How many sheets lie over each vertex of a flat-folded frame, seen from one
-- side: the count a fanned figure moves the vertex by. Every vertex of the
-- frame, in id order, and the count is not capped. The module header has the
-- rule.
--
-- @fanCounts fromAbove frame orders@ takes its arguments as 'visibleForm'
-- does. Refused at the first vertex, by id, that cannot be counted: where two
-- faces over one wedge there have no order between them ('UnorderedCover'), or
-- orders that run in a circle ('CyclicCover'). Refused as 'CoverFlat' where
-- the frame is not flat or its orders contradict one another.
fanCounts :: Bool -> Frame -> [FaceOrder] -> Either CoverError [(VertexId, Int)]
fanCounts fromAbove fr orders = do
  sheet <- first CoverFlat (flatSheet fr)
  nearer <- first CoverFlat (nearness fromAbove sheet orders)
  traverse (countAt sheet nearer) (IM.toList (sheetPositions sheet))

-- | The count at one vertex: the least cover over the faces with a corner
-- there, or 0 where none has one, once the faces over every wedge there are
-- found to be one stack.
countAt :: Sheet -> (FaceId -> FaceId -> Bool) -> (Int, V2) -> Either CoverError (VertexId, Int)
countAt sheet nearer (i, p) = do
  mapM_ (inOneStack nearer p . facesOver) wedges
  pure
    ( VertexId i,
      case mapMaybe coverOf cornered of
        [] -> 0
        c : cs -> foldl' min c cs
    )
  where
    hair = sheetHair sheet
    -- By id, so a corner where the ring runs straight on, which no angle
    -- shows, still counts.
    cornered = [panelId panel | (face, panel) <- zip (sheetFaces sheet) (sheetPanels sheet), VertexId i `elem` faceVertexIds face]
    over = [(panelId panel, cone) | panel <- sheetPanels sheet, distanceOutside (panelRing panel) p <= hair, Just cone <- [coneAt hair (panelRing panel) p]]
    wedges = wedgeDirections hair (concatMap (coneSides . snd) over)
    facesOver d = [g | (g, cone) <- over, inCone cone d]

    -- The fewest faces nearer than this one over any wedge of its corner. A
    -- ring too small to have a corner covers nothing and has no say.
    coverOf f = do
      cone <- lookup f over
      pure $ case [nearerOver f (facesOver d) | d <- wedges, inCone cone d] of
        [] -> 0
        c : cs -> foldl' min c cs

    nearerOver f faces = length [g | g <- faces, g /= f, nearer g f]

-- | That the faces over one wedge are one stack: every pair ordered, and the
-- orders running in no circle. With every pair ordered, a circle through any
-- number of faces has three of them in a circle, so circles of three are the
-- only ones to look for.
inOneStack :: (FaceId -> FaceId -> Bool) -> V2 -> [FaceId] -> Either CoverError ()
inOneStack nearer p faces = do
  case [(a, b) | (k, a) <- zip [1 :: Int ..] sorted, b <- drop k sorted, not (nearer a b || nearer b a)] of
    (a, b) : _ -> Left (UnorderedCover a b p)
    [] -> Right ()
  case [[a, b, c] | a <- sorted, b <- sorted, a < b, nearer a b, c <- sorted, a < c, b /= c, nearer b c, nearer c a] of
    circle : _ -> Left (CyclicCover circle p)
    [] -> Right ()
  where
    sorted = sort faces

-- | One stretch of a line across a flat-folded model, and the faces under it.
data CoverStretch = CoverStretch
  { -- | Where the stretch starts and ends, as fractions of the way from the
    -- line's first point to its second: 0 at the first, 1 at the second.
    stretchFrom :: !Double,
    stretchTo :: !Double,
    -- | The faces the stretch runs through the inside of, the one nearest the
    -- viewer first. Empty where the stretch lies over no paper, or only along
    -- edges.
    stretchFaces :: ![FaceId]
  }
  deriving stock (Eq, Show)

-- | The faces under a line across a flat-folded frame, stretch by stretch,
-- each stretch's faces from the nearest the viewer to the farthest. The module
-- header says what counts as under.
--
-- @orderedCover fromAbove frame orders (from, to)@ takes its first three
-- arguments as 'visibleForm' does, and the line as the segment between two
-- points of the folded model's plane. The stretches run from 0 to 1 with no
-- gap, each starting where the one before stopped, so a stretch over bare page
-- is listed with no faces rather than left out. Neighbouring stretches with
-- the same faces are one stretch: a line that only touches a face's corner is
-- not cut there.
--
-- A line shorter than a hair has no stretches, @Right []@: there is no
-- direction to cut along, and 'CoverError' is about the paper, not the
-- question.
--
-- Refused at the first stretch along the line that cannot be listed, as
-- 'UnorderedCover' or 'CyclicCover' carrying the stretch's middle, and as
-- 'CoverFlat' where the frame is not flat or its orders contradict one
-- another.
orderedCover :: Bool -> Frame -> [FaceOrder] -> (V2, V2) -> Either CoverError [CoverStretch]
orderedCover fromAbove fr orders (from, to) = do
  sheet <- first CoverFlat (flatSheet fr)
  nearer <- first CoverFlat (nearness fromAbove sheet orders)
  let hair = sheetHair sheet
      len = norm (to ^-^ from)
  case normalize (to ^-^ from) of
    Just direction | len > hair -> do
      let track = Track from direction (sheetPlane sheet) []
          rims = [(p, q) | panel <- sheetPanels sheet, let ring = panelRing panel, (p, q) <- zip ring (drop 1 ring <> take 1 ring)]
          -- The line's own two ends are cuts whatever lies near them, so a
          -- boundary within a hair of an end is that end.
          inside = [s | s <- concatMap (meeting hair track) rims, s > hair, s < len - hair]
          cuts = 0 : thin hair (sort inside) <> [len]
      listed <- traverse (coverOver sheet nearer track) (zip cuts (drop 1 cuts))
      pure [CoverStretch (s0 / len) (s1 / len) faces | (faces, s0, s1) <- joinRuns listed]
    _ -> Right []

-- | The faces one stretch of a line runs through the inside of, nearest
-- first, once they are found to be one stack.
--
-- Asked of the stretch's middle alone, which is enough for the reason
-- 'showsAnEdge' gives: the line was cut wherever a face's boundary meets it,
-- so a stretch is inside a face for all its length or for none. All its
-- length but a hair, for the first and last stretch: a boundary within a hair
-- of an end of the line is not a cut, and the stretch runs on to the end.
--
-- Sorting by how many of the others are nearer is a sort by place in the
-- stack only because 'inOneStack' has passed: with every pair ordered and no
-- circle, the counts are 0, 1, 2 and so on, one face each.
coverOver :: Sheet -> (FaceId -> FaceId -> Bool) -> Track -> (Double, Double) -> Either CoverError ([FaceId], Double, Double)
coverOver sheet nearer track (s0, s1) = do
  inOneStack nearer mid faces
  pure (sortOn rank faces, s0, s1)
  where
    mid = pointAt track (0.5 * (s0 + s1))
    faces = [panelId panel | panel <- sheetPanels sheet, strictlyInside (sheetHair sheet) (panelRing panel) mid]
    rank f = length [g | g <- faces, nearer g f]

-- | The directions a face covers at a point of its closure.
data Cone
  = -- | The point is inside the face: every direction.
    Whole
  | -- | The point is on the side from the first point to the second: the half
    -- of the directions on that side's left, the face's inside, since rings
    -- run anticlockwise.
    Half !V2 !V2
  | -- | The point is a corner: the directions between the next corner along
    -- the ring and the one before it, each given from the point.
    Corner !V2 !V2

coneAt :: Double -> [V2] -> V2 -> Maybe Cone
coneAt hair ring p = case break isHere ring of
  (before, _ : after) -> Corner <$> firstAway (after <> before) <*> firstAway (reverse before <> reverse after)
  _
    | distanceOutside ring p < negate hair -> Just Whole
    | otherwise -> case [(a, b) | (a, b) <- zip ring (drop 1 ring <> take 1 ring), norm (b ^-^ a) > hair] of
        [] -> Nothing
        sides -> let (a, b) = minimumBy (comparing (`distanceToSegment` p)) sides in Just (Half a b)
  where
    isHere c = norm (c ^-^ p) <= hair
    firstAway cs = case [c ^-^ p | c <- cs, not (isHere c)] of
      c : _ -> Just c
      [] -> Nothing

inCone :: Cone -> V2 -> Bool
inCone Whole _ = True
inCone (Half a b) d = cross2 (b ^-^ a) d > 0
inCone (Corner next prev) d = cross2 next d > 0 && cross2 d prev > 0

-- | Where a cone stops: the lines that cut the directions at the point into
-- wedges.
coneSides :: Cone -> [V2]
coneSides Whole = []
coneSides (Half a b) = [b ^-^ a, a ^-^ b]
coneSides (Corner next prev) = [next, prev]

-- | A direction inside each wedge the cones' sides cut, halfway round it.
--
-- Sides within a hair of one another are one side, judged as the edges'
-- tracks are, by how far the far end of one lies from the line of the other,
-- so that two edges folded onto one line cut no sliver of wedge between them.
wedgeDirections :: Double -> [V2] -> [V2]
wedgeDirections hair sides = case sort (map angleOf (foldr keep [] sides)) of
  [] -> [V2 1 0]
  [a] -> [direction (a + pi)]
  angles@(a0 : _) -> [direction (0.5 * (a + b)) | (a, b) <- zip angles (drop 1 angles <> [a0 + 2 * pi])]
  where
    keep side kept = if any (sameLine side) kept then kept else side : kept
    sameLine a b = dot a b > 0 && abs (cross2 a b) / min (norm a) (norm b) <= hair
    angleOf (V2 x y) = atan2 y x
    direction t = V2 (cos t) (sin t)
