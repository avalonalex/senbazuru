-- |
-- Module      : Senbazuru.Origami.ThroughLayers
-- Description : Creasing a model that is already folded, through its layers.
--
-- "Senbazuru.Fold.Creasing" draws a line on a flat sheet. This draws one on a
-- model that has already been folded, which is how a book actually gives its
-- instructions: step 4 says \"fold the top corner down\" about paper that was
-- folded in half in step 2, and the reader's fingers are creasing every layer
-- under the line at once.
--
-- == One segment per face, not one crease per layer
--
-- A line drawn across a folded model is not one crease and it is not one crease
-- per layer either. The paper under the line is a set of /faces/, each of which
-- arrived there by a different fold, so each becomes a different line on the
-- flat sheet. The count is therefore the number of faces the line crosses,
-- which is bounded by the number of faces and by nothing smaller: a line across
-- the folded crane crosses 56 of its 72, where the deepest stack of paper found
-- over any one point is 24 and the largest layer number is 32. Those are three
-- different questions and only the first one is this one.
--
-- Most of the 56 are short pieces of a handful of creases, cut up by the
-- creases the pattern already has, so \"56 creases\" would overstate what a
-- person would say they had drawn.
--
-- == Why the flat pattern stays in charge
--
-- The move is expressed on the sheet and uses the folded model only to say
-- /where/. Fold the pattern, work out what the line becomes on the sheet, and
-- crease the sheet — so there is one authoritative representation and it is the
-- one @docs\/notes\/fold-angles-are-the-state.md@ argues the state actually is.
--
-- The alternative, creasing the folded form directly and folding backwards,
-- leaves the model in two representations at once with no answer to which wins.
--
-- == The line that is not a mistake: half the creases come out the other kind
--
-- Ask for a valley and about half of what gets written is a __mountain__, and
-- that is correct. Every layer of a packet creases the same physical way, but
-- alternate layers are upside down — a flap folded over shows the underside of
-- the paper — so a fold that opens towards the reader is a valley on the faces
-- lying top-up and a mountain on the ones lying top-down. Fold a square in half
-- and crease the packet, and unfolding gives you one of each. Passing the
-- caller's assignment through unchanged would produce a file that looks right
-- and folds into a different model.
--
-- Which way up a face lies is read from the motion that placed it, as where it
-- sends the up direction. A flat fold sends it to exactly plus or minus itself
-- and nothing in between, so the sign is the whole answer. Deliberately /not/
-- from "Senbazuru.Origami.Flat"'s @panelFaceUp@, which reads the winding the
-- file wrote — a guess with nothing to cancel against, per AGENTS.md. The
-- motion is a measurement.
--
-- == What it will not do
--
-- __It never works out which layers are meant.__ 'creaseThroughLayers'
-- creases every layer under the line. A book distinguishes folding through
-- all the layers from folding only the near ones, and 'creaseLayersThrough'
-- creases only the faces it is handed; but it is handed them, and does not
-- ask which face is over which at a point. That is a depth question the
-- creasing deliberately never asks. See \"Creasing only the chosen layers\"
-- below.
--
-- __Flat-folded models only.__ On a model with paper still in the air, a line
-- drawn on the page is a ray rather than a point and has no single place it
-- came from. That is the same restriction "Senbazuru.Origami.Visible" and the
-- layer solver carry, and it arrives here for free from
-- 'Senbazuru.Origami.Flat.flatSheet'.
--
-- __Neither end may be in the middle of a face.__ That layer would be creased
-- only part of the way across, and a crease that stops in the middle of the
-- paper divides nothing. Refused by name, as 'LineStopsOnTheModel', whose
-- sentence says where: it names the end by the point that was given for it.
--
-- Note what that does /not/ say. The test is per face and not about the model:
-- an end on the boundary of every face it touches is fine wherever it is,
-- including well inside the model's silhouette, because every one of those
-- layers is then creased edge to edge. Whether a given crease of a folded model
-- is such a place depends on whether the layers' edges coincide there, and that
-- varies more than it sounds. Of the folded crane's 248 face-edge midpoints,
-- 120 are on the boundary of every face they touch and 128 are inside some
-- other face and refused; the bird base splits 24 to 20; the quarter fold, whose
-- four layers land exactly on top of one another, is 16 to nothing.
--
-- == Choosing which paper a fold moves
--
-- Everything above creases /every/ layer under the line. A book usually means
-- fewer: \"fold the wing down\" on a finished crane is a line that passes over
-- forty faces of the model and is meant for eight of them. 'selectLayers'
-- answers which, and it is here, beside the creasing it will choose for,
-- because the two have to agree about one thing exactly: which faces the line
-- /crosses/. Both ask 'crossing', so they cannot disagree.
--
-- The rule is the one a person follows with scissors. Cut the folded model
-- along the line, through every face the line crosses and along every crease
-- that already lies on it. The paper falls into pieces. The author has named a
-- __seed__, a point of the sheet on the paper they mean to move; the piece
-- holding the seed is the paper that moves, and 'selectLayers' returns its
-- faces. That piece is \"the flap containing the seed\". Flap and seed are
-- both in @docs\/glossary.md@.
--
-- Three things about it that are easy to get wrong:
--
-- __A cut face is two pieces of paper and one face.__ The walk that finds the
-- seed's piece therefore does not walk over faces. It walks over /halves/: a
-- face the line crosses is two places to stand, one on each side, and a face
-- it does not cross is one. Two faces sharing an edge are joined on a side
-- only if that edge has an end on that side. Walking over whole faces would
-- step from the half of a cut face on the seed's side to the half beyond the
-- line, and from there to the rest of the model.
--
-- __The answer is faces, though, not halves.__ A face is in the answer if any
-- half of it was reached. For a face the line crosses that means part of it
-- moves, and the creasing that follows is what makes the part a face of its
-- own.
--
-- __The line is the whole line through the two points given__, not the
-- stretch between them. A fold line has no ends: paper folds along all of it.
-- So nothing here asks where the two points are, where 'creaseThroughLayers'
-- has to refuse an end that stops inside a face.
--
-- == Counting layers from the reader's side
--
-- The second way to choose is by count: \"the top two layers\". Under any one
-- point of the line the model is a stack of faces, and the __layer order__
-- (@docs\/glossary.md@) says which is nearer the reader. 'NearestLayers'
-- takes the nearest so many, read from 'orderedCover', which lists the faces
-- under each stretch of a line, nearest first.
--
-- Three things about it that are easy to get wrong:
--
-- __It answers a different question from the seed.__ The seed's answer is
-- the paper that moves: a piece, with faces on the moving side that the line
-- never touches. The count's answer is only the faces to crease, all of them
-- under the line, and it is taken along the whole line, on every stack the
-- line passes over. On the folded crane a level line under one wing also
-- passes under the other wing and the tail, and \"the top four layers\" is
-- four from each. Nothing is said about which side moves, so the caller
-- still has to ask 'uncoupled' whether the choice can turn.
--
-- __A face has to be counted the same all the way along.__ A face can lie
-- nearest the reader under one stretch of the line and fifth under the
-- next, where other paper lies over part of it. \"The top two\" then takes it
-- at one place and leaves it at another, and a face is creased from edge to
-- edge or not at all. That is refused as 'DepthChangesAlong', naming the
-- face and a point of each kind. At the root of the crane's wing, where
-- eight layers lie under the line, four and eight are the only counts up to
-- eight that take whole faces.
--
-- __A line along a crease already there is refused__, as 'LineAlongACrease'.
-- A face is under the line only where the line passes through its inside,
-- and the faces either side of a crease have an edge on the line and no
-- inside under it. So along a crease the count would see none of the paper
-- that hinges there, and would take whatever else the line happens to pass
-- through, or nothing. An author folding about a crease names the paper by a
-- seed instead (@PRDs\/decisions.md@, owner decision 93). The edge of the
-- paper lying along the line is not refused: paper on one side only does
-- not hinge.
--
-- One more thing, for whoever goes on to crease what was counted. Whether a
-- face is under the line is 'orderedCover''s reading here, the middle of a
-- stretch strictly inside the face, and not 'crossing', which the seed's
-- rule and the creasing share. The two agree on every model tried. They
-- could differ for a face the line sees a few hairs' width of, and then the
-- creasing skips a face that was counted or the count misses one that would
-- be crossed.
--
-- == The fewest layers that turn by themselves
--
-- The third way to choose is an author's \"top flap\": no count, only the
-- side of the line that moves. 'FewestLayers' tries one layer, then two, and
-- takes the first count that 'NearestLayers' accepts and 'uncoupled' lets
-- turn, the check the next section describes. On the square base, folded
-- about the line a kite fold makes, one sheet of the top flap is joined to
-- the other and two is the answer.
--
-- Two things about it that are easy to get wrong:
--
-- __The side that moves changes the answer.__ Fold a square in half and
-- draw a line across one corner, clear of the fold. If the corner is to
-- move, one layer turns by itself. If the other side is to move, the side
-- the fold is on, the top layer is joined through the fold to the layer
-- under it, and the answer is both.
--
-- __It is every stack again.__ The counts it tries are 'NearestLayers'
-- counts, taken on every stack the line passes over. On the folded crane a
-- line under one wing gives every layer under the line, sixteen faces, and
-- not the wing's four: four layers is the wing with half the tail, and that
-- half of the tail is joined to its other half. A flap among several the
-- line passes under is named by a seed.
--
-- Where even every layer under the line cannot turn, the refusal is
-- 'NoUncoupledFlap'. That takes paper the line passes over without cutting,
-- which the next section comes to.
--
-- == A choice that cannot fold by itself
--
-- A caller may come with faces already chosen, by counting layers or by
-- hand, and not every set of faces can turn about a line. Take one wing of
-- the folded crane. It is four faces, two on each side of the wing, creased
-- to one another along the wing's two long edges. Choose the two faces of one
-- side and crease only those: the paper on that side is now free to turn at
-- the line, but past the line's reach it is still creased to the other side
-- of the wing, which was not chosen, gets no crease, and stays. The choice is
-- __coupled__: the paper meant to turn is still joined to paper meant to
-- stay. Folding it would tear the paper or drag the rest along.
--
-- 'uncoupled' refuses such a choice before anything is creased. It is the
-- scissors rule again with one change: the scissors cut the chosen faces
-- only. Walk from the moving side of every chosen face, and if the walk
-- arrives on the far side of one of them, the two halves the fold was to
-- part are one piece of paper. On the crane's wing, of the sixteen ways to
-- choose among its four faces at folded y = 1\/4, two pass: all four, and
-- none.
--
-- The walk is also refused where it steps onto a face that was left whole
-- and lies across the line, with a corner on each side of it. It need not
-- lead round to a chosen face: fold a square in half, choose the top layer
-- alone, and move the side the fold is on. The top layer's two halves are
-- parted cleanly, and its moving half is still joined through the fold to
-- the layer underneath, which has no crease. This refusal is a rule about
-- what a fold is, where the first is about what paper can do. The layer
-- underneath could turn whole with the half it hangs from, but that would
-- move paper beyond the line, and a fold along a line moves the paper on
-- one side of it only.
--
-- 'selectLayers' asks the same of the flap it finds. A flap found by cutting
-- every layer can hold both halves of a face only round a face the line
-- passes over without crossing by 'crossing''s measure, which wants more
-- than a hair of line inside the face: for example one with a sharp corner
-- poking so little past the line that the line sees less than a hair's width
-- of it. That is rare, and it used to hand back the whole model as the flap.
--
-- == A choice lying under paper that stays
--
-- A choice can be free to turn and still have nowhere to go. Fold a square
-- in half twice and try to fold up one corner of the third layer down: the
-- two layers above it were not chosen, get no crease, and stay where they
-- are, lying on it. The choice is __covered__.
--
-- 'uncovered' refuses that. It is told which way the paper turns, towards
-- +z or towards −z, reads the layers under the line from that side as a
-- count does, and refuses where a face that was not chosen comes before a
-- chosen one. The same corner of the top layer may turn up and not down;
-- the two wings of the folded crane may each turn away from the other and
-- not towards it.
--
-- Two things about it that are easy to get wrong:
--
-- __It is a separate question from 'selectLayers'.__ Choosing takes no
-- direction and this check needs one, so the caller asks it afterwards,
-- for a choice made any of the three ways. It follows that the nearest
-- layers counted from one side and turned towards the other are covered
-- unless the count took every layer, which is meant: turn the paper over
-- first.
--
-- __It reads under the line and nowhere else.__ Paper that stays and lies
-- over the flap further out, without reaching the line, is not seen here.
-- A fold that sweeps the flap round is what meets it. And paper with an
-- edge along the line is not under it at all, so a flap that hinges on a
-- crease already there is never refused as covered, whatever lies on it.
-- That is left as it is (@PRDs\/decisions.md@, owner decision 97).
--
-- == Creasing only the chosen layers
--
-- 'creaseLayersThrough' is 'creaseThroughLayers' for a caller that has
-- already chosen: it takes the faces to crease, and a face that was not
-- chosen gets no crease however squarely the line crosses it. It is the same
-- code. 'creaseThroughLayers' is this with every face chosen, so the two
-- cannot come to differ about what a line does to a face.
--
-- A __share__ is the piece of the line that crosses one face, carried back
-- through that face's fold onto the unfolded sheet, with the kind of crease
-- it is there. One face crossed is one share. 'Creased' hands back every
-- share beside the pattern: which face, where on the sheet, which kind, and
-- which edges of the new pattern it became. A caller that goes on to fold
-- along the line needs all four, and none can be read off the pattern
-- afterwards without redoing this module's work.
--
-- Four things about it that are easy to get wrong:
--
-- __It takes a fold, and checks it.__ 'creaseThroughLayers' takes a pattern
-- and folds it itself, so it knows the fold is that pattern's. This takes a
-- 'Folded', because the faces chosen are numbers, and they are numbers in
-- one particular fold: the one the caller chose them from, with
-- 'selectLayers' or otherwise. But 'Folded' is a record anyone can build, so
-- it asks 'untouchedFold' first and __goes on with the refold that hands
-- back__, not the value given. The check costs one fold of the pattern each
-- call; 'creaseThroughLayers' skips it, having just folded. The creases are
-- therefore written onto the
-- refold's pattern, which carries the fold's angles and no layer orders or
-- unknown keys. A move drops those anyway (AGENTS.md).
--
-- That is the one place the two functions write different files. A pattern
-- that records no @edges_foldAngle@, as @examples\/crane.fold@ does not,
-- comes back from 'creaseThroughLayers' still without one, and from this
-- with the whole array: -180 on each mountain, 180 on each valley and 0
-- elsewhere, which is what folding reads from the letters when the array is
-- absent. The creases, faces and letters are the same.
--
-- __The line that looks like a typo: a mountain at angle 0.__ Under
-- 'AtRest' the new creases are written lying flat, at 0, because the fold
-- that will turn them has not happened yet. Ask for a valley that way and a
-- face-down layer gets @M@ at 0. That reads as a mistake twice over, since
-- nothing is folded and nobody asked for a mountain, and it is right. The
-- letter is not describing the angle. It records which way this crease is
-- /going/ to fold, seen from the side the pattern is drawn on, and on a
-- layer lying face down the fold that opens towards the reader is a
-- mountain, exactly as in the section above. Writing @U@ instead would
-- lose it: 'theOtherWay' has nothing to turn over on a @U@, so every layer
-- would read the same and the alternation, which is the whole of what the
-- fold has to know, would be gone.
--
-- __A chosen face the line misses is skipped, not refused.__ Every face is
-- chosen when 'creaseThroughLayers' calls this, and most of them are nowhere
-- near the line. What is refused is a choice with no face under the line at
-- all ('NoPaperUnderTheLine'), an empty choice ('NoLayersChosen'), and a
-- face number the fold does not have ('LayerNotInThisFold').
--
-- __The ends are judged against the chosen faces only.__ An end may lie in
-- the middle of a face that was not chosen: that face is not being creased,
-- so there is no crease to stop half way across it.
--
-- == Several lines drawn together
--
-- 'creaseLinesThrough' is 'creaseLayersThrough' for several lines at once,
-- each with its own choice of faces and its own kind of crease. One line with
-- its faces and its kind is a __request__. Two diagonals creased in one
-- picture are two requests.
--
-- It is not a loop over 'creaseLayersThrough', and could not be one. The
-- first call would cut faces in two and number every face again, so the
-- faces chosen for the second line, which are numbers in the fold handed
-- in, would name other paper. Here every request is read against that one
-- fold, every share of every request is worked out before anything is
-- drawn, and all of them are drawn in a single call to
-- "Senbazuru.Fold.Creasing". That is also that module's batch rule: handing
-- a pattern back to be cut and traced is most of the cost, and it is paid
-- once.
--
-- Two things about it that are easy to get wrong:
--
-- __A share can come back as more than one edge.__ Where two requests' lines
-- cross inside a face both of them chose, each cuts the other's share, and
-- 'shareEdges' lists every piece: two for one crossing, three where a third
-- line crosses as well. With one request it is always one edge.
--
-- __Only a refusal that belongs to one request says which.__ With two or
-- more requests, a line with no length, a face the fold does not have, an
-- end stopping inside a chosen face and the like come back inside
-- 'RequestRefused', with the request counted from 1. A single request's
-- refusal comes back bare, exactly as 'creaseLayersThrough' gives it,
-- because 'creaseLayersThrough' /is/ this with one request. A refusal of
-- the whole call is always bare: the fold not being untouched, the model
-- not lying flat, and 'CannotCrease'. That last one is found when every
-- share is drawn at once, and the cutting that refuses does not say whose
-- share it was, so it is bare even when one request's share is at fault,
-- as a share too short for the sheet's tolerance is. A caller that reads a
-- bare refusal as an answer has to look inside 'RequestRefused' for it too:
-- a line that misses every face chosen for it is 'NoPaperUnderTheLine' from
-- one request and @RequestRefused i NoPaperUnderTheLine@ from several.
--
-- == Carrying the layer order across the new creases
--
-- A flat-folded model's __layer order__ says, for each two faces lying on
-- top of one another, which is above (@docs\/glossary.md@). FOLD writes it as
-- @faceOrders@, a list of pairs of face numbers. A new crease cuts faces in
-- two and every face is numbered again, so the list written for the old
-- faces says nothing about the new ones, and creasing drops it.
--
-- Solving for it afresh is the wrong repair. A model can have several valid
-- layer orders, each called a __stacking__, and the crane has five. A solver
-- asked again after the crease may hand back a different one, and a wing
-- that was tucked inside the body is then drawn outside it with nothing said.
--
-- 'carryOrders' copies the order instead. It takes the fold before the
-- crease, the __parent__, and the fold after it, the __child__. Every face of
-- the child is a piece of one face of the parent, which is /its/ parent, and
-- two pieces lying over one another are in the order their parents were.
--
-- That is only true when no paper moved, which is why the creasing has to
-- have been done under 'AtRest'. A new crease at angle 0 is a line drawn on
-- the paper and nothing else: every piece lies exactly where its parent lay.
-- Under 'FlatForAssignment' the new crease is folded right over, the pieces
-- beyond it land somewhere else, and the old order describes a model that is
-- no longer there. So the first thing checked is that every edge of the
-- child is either a piece of an edge the parent had, at that edge's angle,
-- or lies in no edge of the parent and is at 0; anything else is
-- 'CreasedNotAtRest'.
--
-- Three things about it that are easy to get wrong:
--
-- __The line that looks like a typo: the sign is copied unchanged, onto a
-- different face.__ An entry @[f, g, s]@ says which side of @g@ the face @f@
-- is on, and \"side\" is read against the direction @g@'s corners run in. A
-- piece of @g@ is a different face with a different number, and it still
-- lies where @g@ lay, the same way up. So the sign needs nothing done to it,
-- so long as the piece's corners run the way @g@'s did. In a fold they do:
-- 'foldedFrame' lists every face's corners anticlockwise as measured on the
-- sheet, for parent and child alike.
--
-- __Then one sign in some lists is turned over after all__, by 'reorient',
-- and that is not a second thought. The orders handed back are for writing
-- onto the child's 'foldedPattern', to be folded again, and folding turns
-- over the sign of each entry whose second face the pattern lists clockwise.
-- 'carryOrders' turns those over first, so that the two cancel. A pattern
-- that has just been creased has every face traced anticlockwise and none is
-- turned; the step is there for a child pattern that came from somewhere
-- else.
--
-- __The parent's orders are read from the fold handed in, and from its
-- 'foldedFrame'.__ Both folds are checked with 'untouchedFold' and the
-- refolds are what is measured, as 'creaseLayersThrough' does. But a refold
-- is made without layer orders, so the parent's have to come from the value
-- given. They are read from its 'foldedFrame' and never its pattern, because
-- the two frames can carry opposite signs for one relation
-- ("Senbazuru.Origami.Folding", on 'foldedPattern'). 'untouchedFold' has by
-- then held that frame's faces to list their corners exactly as the refold
-- does, which is all a sign depends on.
--
-- Which piece came from which face is asked on the unfolded sheet, where
-- faces do not overlap: a piece's parent is the one face of the parent
-- pattern that holds the middle of the piece. Which pieces lie over one
-- another is asked on the folded model.
module Senbazuru.Origami.ThroughLayers
  ( creaseThroughLayers,
    ThroughError (..),
    renderThroughError,

    -- * Creasing only the chosen layers
    creaseLayersThrough,
    Creased (..),
    Share (..),
    creasedEdges,
    creaseLinesThrough,
    Request (..),
    CreasedLines (..),

    -- * Carrying the layer order across new creases
    carryOrders,

    -- * Choosing which paper moves
    selectLayers,
    uncoupled,
    uncovered,
    foldLineAcross,
    Selector (..),
    SelectLayersError (..),
  )
where

import Control.Monad (guard, when)
import Data.Bifunctor (first)
import Data.IntMap.Strict qualified as IM
import Data.IntSet qualified as IS
import Data.List (tails)
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NE
import Data.Map.Strict qualified as M
import Data.Maybe (isJust, mapMaybe)
import Data.Set qualified as S
import Data.Text (Text)
import Senbazuru.Explain (Explain (..), num, tshow)
import Senbazuru.Fold.Creasing (NewCreaseAngle (..), creaseAllAlongWith)
import Senbazuru.Fold.Faces (toleranceOf)
import Senbazuru.Fold.Query
  ( Crease (..),
    CreaseEnd (..),
    Face (..),
    FoldError (..),
    coord,
    frameCreases,
    frameFaces,
  )
import Senbazuru.Fold.Types
  ( Assignment (..),
    EdgeId (..),
    FaceId (..),
    FaceOrder (..),
    Frame (..),
    Stacking (..),
    VertexId,
  )
import Senbazuru.Geometry (V2 (..), dot, norm, (^+^), (^-^))
import Senbazuru.Geometry.Polygon
  ( centroid,
    clipConvex,
    clipSegment,
    cross2,
    distanceOutside,
    distanceToSegment,
    edges,
    signedArea,
    strictlyInside,
  )
import Senbazuru.Geometry.Rigid (Rigid, applyRigid, inverse)
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Geometry.VectorSpace ((*^))
import Senbazuru.Origami.Flat (FlatError (..), Panel (..), Sheet (..), flatSheet, vertexAt)
import Senbazuru.Origami.Folding
  ( Folded (..),
    FoldingError,
    StartError,
    facesUp,
    foldFrameWith,
    reorient,
    untouchedFold,
  )
import Senbazuru.Origami.Visible (CoverError, CoverStretch (..), orderedCover)

-- | Everything that stops a line drawn on a folded model becoming creases.
data ThroughError
  = -- | The pattern could not be folded, so there is no model to draw on. The
    -- commonest one by far is a frame that is /already/ a folded form: such a
    -- file records no angles to fold and no sheet to map back to, and
    -- recovering one would be unfolding, which is a different problem.
    CannotFold !FoldingError
  | -- | The model does not come back into one plane, so a line drawn on the
    -- page passes through several thicknesses of paper at different heights
    -- and does not name one point on any of them. Carries the span in @z@.
    PaperStillInTheAir !Double
  | -- | A face is not convex, and clipping a line to it is only right for ones
    -- that are.
    FaceNotConvex !FaceId
  | -- | The folded model is unsound in a way that has nothing to do with this
    -- move.
    ThroughRefused !FoldError
  | -- | The two ends given are the same point, so there is no line.
    LineWithoutLength
  | -- | Nothing was creased: either the line misses the model, or it runs along
    -- the model's edges rather than across its paper. Both leave no face with a
    -- stretch of line properly inside it.
    NoPaperUnderTheLine
  | -- | An end of the line is inside one of the model's faces rather than on
    -- that face's edge, so the crease that layer gets would stop in the middle
    -- of its own paper. Carries which end, the point given for that end, and
    -- a face it landed in.
    --
    -- The point is the one the caller passed, untouched: in the folded
    -- model's coordinates, since that is where the line was drawn, and not
    -- moved onto anything or clipped to anything. Its only job is to be
    -- recognised by whoever gave it, which is also why the sentence names the
    -- end by this point and not as \"the first end\" or by a command-line
    -- flag. A fold sequence's author typed no flags.
    --
    -- Asked of each face and not of the model as a whole, which is the tempting
    -- generalisation and is the wrong question. What has to be true is that
    -- /every layer the line reaches is creased right across/, and that is a fact
    -- about each face separately. An end well inside the model's silhouette is
    -- perfectly good so long as it is on the boundary of every face it touches
    -- — which is what happens where a fold has brought several layers' edges
    -- into line, and is why the quarter fold accepts an end on any of its
    -- creases.
    --
    -- It is not the common case, though, and saying so would be wrong: on the
    -- folded crane 128 of 248 face-edge midpoints are inside some other face,
    -- because one layer's crease crosses the middle of another layer's paper.
    -- Those are refused, and correctly.
    --
    -- Unlike "Senbazuru.Fold.Creasing", which has no way to say where a sheet
    -- /is/ and says so, this can ask: the folded model is a list of convex
    -- panels and the question is one predicate on each.
    LineStopsOnTheModel !CreaseEnd !V2 !FaceId
  | -- | A face of the folded model has no motion recorded for it, so there is
    -- no way to take its share of the line back to the sheet.
    --
    -- 'Senbazuru.Origami.Folding.Folded' promises this cannot happen — a face
    -- the walk could not reach is a @DisconnectedFace@ and the fold fails
    -- instead. It is refused here anyway because the alternative is not an
    -- error but a /wrong answer/: skipping the face would crease some layers
    -- and not others, hand back a pattern that folds into a different model,
    -- and report success. An invariant held in another module is a fine reason
    -- to expect something and a poor reason to assume it.
    LayerNotPlaced !FaceId
  | -- | The lines this move worked out were refused when they were drawn on
    -- the sheet.
    --
    -- No face. They are drawn in one go, and the cutting that refuses them sees
    -- all of them at once, so a refusal is about the set and not about one
    -- layer — and saying otherwise would mean naming whichever share the cutter
    -- happened to reach first. What "Senbazuru.Fold.Creasing" says names the
    -- point at fault where it can, which locates the share better than a face
    -- number would.
    CannotCrease !FoldError
  | -- | The 'Folded' handed to 'creaseLayersThrough' is not what folding its
    -- own pattern by its own angles gives, so its three fields cannot be
    -- trusted together. Carries what 'untouchedFold' found.
    NotTheWorkingFold !StartError
  | -- | A face chosen to be creased is not a face of this fold. Refused, not
    -- skipped: a caller naming a face that is not there has chosen against
    -- some other pattern, and its other numbers mean other paper too.
    LayerNotInThisFold !FaceId
  | -- | No faces were chosen, so there is nothing to crease. Told apart from
    -- 'NoPaperUnderTheLine', which is about where the line is: this one is
    -- true wherever it is.
    NoLayersChosen
  | -- | One of several requests handed to 'creaseLinesThrough' was refused.
    -- Carries which, counted from 1 in the order they were given, and the
    -- refusal itself. Only made when there are two or more requests: a single
    -- request's refusal is not wrapped. The first refused request is the one
    -- reported, and nothing is drawn.
    RequestRefused !Int !ThroughError
  | -- | An edge of the creased pattern shows that paper moved when it was
    -- creased, so the layer order from before does not describe it. The edge
    -- is neither a piece of an edge the pattern had before, at that edge's
    -- fold angle, nor a new one lying flat at 0. Carries the edge, numbered
    -- as the creased pattern numbers it. Creasing under 'FlatForAssignment'
    -- is the usual cause.
    CreasedNotAtRest !EdgeId
  | -- | A face of the creased pattern is not a piece of exactly one face of
    -- the pattern before it: the middle of it lies inside none of them, or
    -- inside several. Carries the face, numbered as the creased pattern
    -- numbers it. The two patterns are then not one sheet before and after
    -- a crease, or the face is a sliver narrower than the sheet's tolerance.
    ChildOutsideParents !FaceId
  | -- | Two pieces lie over one another and the layer order from before
    -- does not say which of the faces they came from is above. Carries
    -- those two faces, numbered as the pattern /before/ the crease numbers
    -- them, since that is where the missing entry belongs.
    ParentsUnordered !FaceId !FaceId
  deriving stock (Eq, Show)

instance Explain ThroughError where
  explain = \case
    CannotFold err -> explain err
    PaperStillInTheAir dz ->
      "the folded model spans "
        <> num dz
        <> " in z, so it is not folded flat and a line drawn on it does not name"
        <> " one point of the paper"
    FaceNotConvex (FaceId f) ->
      "face " <> tshow f <> " is not convex, so the line cannot be clipped to it"
    ThroughRefused err -> explain err
    LineWithoutLength ->
      "the two ends are the same point, so they name no line to crease along"
    NoPaperUnderTheLine ->
      "no face of the folded model has this line across it, so there is nothing"
        <> " to crease: either it misses the model or it runs along its edges"
    LineStopsOnTheModel _ (V2 x y) (FaceId f) ->
      "the end at ("
        <> coord x
        <> ", "
        <> coord y
        <> ") is inside face "
        <> tshow f
        <> " of the folded model rather than on that face's edge, so that layer"
        <> " would be creased only part of the way across. Each layer the line"
        <> " reaches has to be creased right across, so move this end onto an edge"
        <> " or clear of the paper"
    LayerNotPlaced (FaceId f) ->
      "face "
        <> tshow f
        <> " of the folded model has no motion recorded for it, so there is no way"
        <> " to say where its share of this line came from on the sheet"
    CannotCrease err ->
      "the creases this line makes on the layers it reaches were refused: "
        <> explain err
    NotTheWorkingFold err ->
      "the folded model handed over cannot be relied on: "
        <> explain err
    LayerNotInThisFold (FaceId f) ->
      "face "
        <> tshow f
        <> " was chosen to be creased and is not a face of this fold"
    NoLayersChosen ->
      "no layers were chosen to be creased, so there is nothing to crease"
    RequestRefused i err ->
      "of the lines creased together, line " <> tshow i <> " was refused: " <> explain err
    CreasedNotAtRest (EdgeId e) ->
      "(internal edge "
        <> tshow e
        <> ") of the creased pattern is neither a piece of a crease the pattern"
        <> " had before, at that crease's fold angle, nor a new crease lying flat"
        <> " at 0. So paper moved when it was creased, and the layer order from"
        <> " before does not describe it"
    ChildOutsideParents (FaceId c) ->
      "(internal face "
        <> tshow c
        <> ") of the creased pattern does not lie inside exactly one face of the"
        <> " pattern before it, so there is no face to take its place in the"
        <> " layer order from"
    ParentsUnordered (FaceId p) (FaceId q) ->
      "pieces of (internal faces "
        <> tshow p
        <> " and "
        <> tshow q
        <> ") lie over one another after the crease, and the layer order from"
        <> " before does not say which of those two faces is above"

-- | 'explain' for a 'ThroughError', under the name the test suite already uses.
renderThroughError :: ThroughError -> Text
renderThroughError = explain

-- | Draw a line on a folded model and crease every layer under it.
--
-- @creaseThroughLayers from to assignment pattern@ takes a crease pattern with
-- fold angles, folds it, reads the two points __in the folded model's
-- coordinates__, and hands back the pattern with the creases that line makes on
-- the sheet. What comes back is a crease pattern, never a folded form: the
-- caller folds it again to see the result.
--
-- The assignment asked for is the one a reader would name looking at the model
-- from @+z@, which is where a crease pattern is drawn from and how mountain and
-- valley are defined. Layers lying face down get the other one — see the module
-- header, because that is the part that looks wrong and is not.
creaseThroughLayers :: V2 -> V2 -> Assignment -> Frame -> Either ThroughError Frame
creaseThroughLayers from to assignment fr = do
  folded <- first CannotFold (foldFrameWith fr)
  -- Straight to the worker, past 'untouchedFold': this fold was made on the
  -- line above and nothing has touched it, and asking would fold the model a
  -- second time to learn that.
  creasedPattern <$> creaseOne FlatForAssignment EveryLayer (from, to) assignment folded

-- | A pattern with new creases drawn through chosen layers, and what was
-- drawn.
data Creased = Creased
  { -- | The crease pattern with the new creases on it. Never a folded form:
    -- the caller folds it again to see the result.
    creasedPattern :: !Frame,
    -- | One 'Share' for each chosen face the line crossed, in the order the
    -- fold numbers its faces.
    creasedShares :: ![Share]
  }
  deriving stock (Eq, Show)

-- | One face's share of a line drawn on the folded model: the piece of the
-- line crossing that face, carried back onto the unfolded sheet.
data Share = Share
  { -- | The face of the fold the line crossed, numbered as 'foldedPattern'
    -- numbers it. __Not a face of 'creasedPattern'__: the crease cut this
    -- face in two and tracing numbered every face again.
    shareFace :: !FaceId,
    -- | Where the share starts on the sheet: the end nearer the line's first
    -- point, as the fold carried it. This is the point that was asked for.
    -- The vertex the pattern has there can differ from it by the sheet's
    -- tolerance, where the end landed on a corner the paper already had.
    shareFrom :: !V2,
    -- | Where it ends on the sheet.
    shareTo :: !V2,
    -- | The kind of crease written for it: the kind asked for on a face
    -- lying top side up, and the other of mountain and valley on a face
    -- lying top side down.
    shareAs :: !Assignment,
    -- | The edges of the creased pattern the share became, in order from
    -- 'shareFrom'. From 'creaseLayersThrough' it is one edge: a share lies
    -- inside one face of the sheet, where no crease runs, and the other
    -- shares of its line lie in other faces. From 'creaseLinesThrough' it
    -- can be more, where another request's line crosses this share and
    -- cuts it.
    shareEdges :: ![EdgeId]
  }
  deriving stock (Eq, Show)

-- | Every edge of 'creasedPattern' the call drew, share by share.
creasedEdges :: Creased -> [EdgeId]
creasedEdges = concatMap shareEdges . creasedShares

-- | Draw a line on a folded model and crease only the chosen faces under it.
--
-- @creaseLayersThrough how chosen (from, to) assignment folded@ reads the two
-- points __in the folded model's coordinates__ and as the two ends of a
-- stretch of line, exactly as 'creaseThroughLayers' does. @how@ says what
-- angle the new creases are written at; the module header says why 'AtRest'
-- writes a mountain at 0.
--
-- @folded@ is checked with 'untouchedFold' before anything is read from it,
-- and the creases are written onto the pattern of the refold that check
-- returns.
--
-- One line. Several lines drawn in one figure have to be cut and traced
-- together, which is the batch rule of "Senbazuru.Fold.Creasing", and that
-- is 'creaseLinesThrough'. This is that function with one request.
creaseLayersThrough :: NewCreaseAngle -> S.Set FaceId -> (V2, V2) -> Assignment -> Folded -> Either ThroughError Creased
creaseLayersThrough how chosen line assignment given = do
  folded <- first NotTheWorkingFold (untouchedFold given)
  creaseOne how (Layers chosen) line assignment folded

-- | One line to crease along, the faces it may crease, and the kind of
-- crease asked for. The line is two points in the folded model's
-- coordinates, read as the two ends of a stretch, and the kind is the one a
-- reader looking from @+z@ would name, both exactly as 'creaseLayersThrough'
-- takes them.
data Request = Request
  { requestFaces :: !(S.Set FaceId),
    requestLine :: !(V2, V2),
    requestAs :: !Assignment
  }
  deriving stock (Eq, Show)

-- | A pattern with several requests' creases drawn on it, and what each
-- request drew.
data CreasedLines = CreasedLines
  { -- | The crease pattern with every request's creases on it.
    linesPattern :: !Frame,
    -- | One list for each request, in the order the requests were given,
    -- holding that request's shares in the order the fold numbers its faces.
    -- A 'shareFace' is a face of the fold handed in, for every request alike.
    linesShares :: ![[Share]]
  }
  deriving stock (Eq, Show)

-- | Draw several lines on a folded model at once, each creasing only the
-- faces chosen for it.
--
-- @creaseLinesThrough how requests folded@ checks @folded@ with
-- 'untouchedFold', reads every request against that one fold, and draws all
-- their shares on the refold's pattern together. Nothing is drawn unless
-- every request can be. The list cannot be empty, which the type says, so
-- there is no meaning to give to drawing nothing.
--
-- The module header, "Several lines drawn together", says why this is not
-- a loop and which refusals come back inside 'RequestRefused'.
creaseLinesThrough :: NewCreaseAngle -> NonEmpty Request -> Folded -> Either ThroughError CreasedLines
creaseLinesThrough how requests given = do
  folded <- first NotTheWorkingFold (untouchedFold given)
  creaseChosen how (NE.map asked requests) folded
  where
    asked request = (Layers (requestFaces request), requestLine request, requestAs request)

-- | The layer order of a fold, carried onto the same fold with new creases
-- drawn on it at rest.
--
-- @carryOrders parent child@ takes the fold before the crease and the fold
-- after it: @parent@ with its accepted layer order as the @faceOrders@ of its
-- 'foldedFrame', and @child@ the fold of the pattern 'creaseLayersThrough'
-- handed back under 'AtRest'. It answers with a @faceOrders@ for the child,
-- signed for writing onto the child's 'foldedPattern'.
--
-- There is one entry, or more, for each two faces of the child that came
-- from different faces of the parent and overlap by more than the folded
-- model's area tolerance: every entry the parent has for the two faces they
-- came from, with the child's numbers in place of the parent's. Two pieces
-- of one parent face never overlap, so they get none. An entry of the
-- parent's that says its two faces are not ordered is not an order, and is
-- read as no entry.
--
-- The module header says why the sign is copied as it is and then, for some
-- entries, turned over.
carryOrders :: Folded -> Folded -> Either ThroughError [FaceOrder]
carryOrders givenParent givenChild = do
  parent <- first NotTheWorkingFold (untouchedFold givenParent)
  child <- first NotTheWorkingFold (untouchedFold givenChild)
  edgesBefore <- angledEdges parent
  edgesAfter <- angledEdges child
  facesBefore <- first ThroughRefused (frameFaces (foldedPattern parent))
  facesAfter <- first ThroughRefused (frameFaces (foldedPattern child))
  -- One tolerance for everything asked on the unfolded sheet, and the one
  -- the sheet's own faces are traced by.
  let room = toleranceOf (concat [[a, b] | (_, (a, b), _) <- edgesBefore])
      -- An edge of the child lies in an edge of the parent when both its ends
      -- are on that edge. Equal angles are asked for exactly: a piece of a
      -- cut edge is written with its parent's own number, not one worked out.
      atRest (_, (a, b), angle) =
        case [was | (_, segment, was) <- edgesBefore, distanceToSegment segment a <= room, distanceToSegment segment b <= room] of
          [] -> angle == 0
          held -> all (== angle) held
  case [e | edge@(e, _, _) <- edgesAfter, not (atRest edge)] of
    e : _ -> Left (CreasedNotAtRest e)
    [] -> Right ()
  -- Both folds have to lie flat with every face convex. For the parent that
  -- is what makes its layer order mean anything, and for both it is what the
  -- test below leans on: the mean of a convex face's corners is inside that
  -- face, and 'strictlyInside' is only right about a convex ring. Folding
  -- moves a face without changing its shape, so asking the folded faces
  -- answers for the faces on the sheet.
  _ <- first fromFlat (flatSheet (foldedFrame parent))
  sheet <- first fromFlat (flatSheet (foldedFrame child))
  let ringsBefore = [(faceId f, anticlockwise (onSheet f)) | f <- facesBefore]
      parentOf f = case [p | (p, ring) <- ringsBefore, strictlyInside room ring (centroid (onSheet f))] of
        [p] -> Right (unFaceId (faceId f), p)
        _ -> Left (ChildOutsideParents (faceId f))
  parents <- IM.fromList <$> traverse parentOf facesAfter
  -- Which pieces lie over one another is a question about the folded model,
  -- so it is asked of the child's folded faces and judged by its tolerance.
  pieces <-
    traverse
      (\panel -> maybe (Left (ChildOutsideParents (panelId panel))) (\p -> Right (panel, p)) (IM.lookup (unFaceId (panelId panel)) parents))
      (sheetPanels sheet)
  let known =
        M.fromListWith
          (flip (++))
          [ ((orderFace o, orderRelativeTo o), [orderStacking o])
            | o <- faceOrders (foldedFrame givenParent),
              orderStacking o /= Unordered
          ]
      entries f g = M.findWithDefault [] (f, g) known
      carried (c, p) (d, q) =
        case [FaceOrder (panelId c) (panelId d) s | s <- entries p q] ++ [FaceOrder (panelId d) (panelId c) s | s <- entries q p] of
          [] -> Left (ParentsUnordered p q)
          orders -> Right orders
  orders <-
    sequence
      [ carried (c, p) (d, q)
        | (c, p) : rest <- tails pieces,
          (d, q) <- rest,
          p /= q,
          abs (signedArea (clipConvex (panelRing c) (panelRing d))) > sheetSpeck sheet
      ]
  -- 'reorient' is what folding does to an order whose second face it turned
  -- round. Doing it here first undoes that in advance: see the header.
  let rewound =
        IS.fromList
          [ f
            | (f, asWritten, asFolded) <- zip3 [0 ..] (facesVertices (foldedPattern child)) (facesVertices (foldedFrame child)),
              asWritten /= asFolded
          ]
  pure (map (reorient rewound) (concat orders))
  where
    onSheet face = [V2 x y | V3 x y _ <- faceCorners face]
    anticlockwise ring = if signedArea ring < 0 then reverse ring else ring

-- | Every edge of a fold's pattern: its number, its two ends on the unfolded
-- sheet, and the angle the fold turned it by.
--
-- The angles are 'foldedFrame'\'s, which are the ones folding used, since a
-- pattern may record none and leave them to be read from its letters.
angledEdges :: Folded -> Either ThroughError [(EdgeId, (V2, V2), Double)]
angledEdges folded = do
  creases <- first ThroughRefused (frameCreases (foldedPattern folded))
  pure
    [ (creaseId c, (flat (creaseStart c), flat (creaseEnd c)), angle)
      | (c, angle) <- zip creases (edgesFoldAngle (foldedFrame folded))
    ]
  where
    flat (V3 x y _) = V2 x y

-- | Which faces a line is allowed to crease.
--
-- 'EveryLayer' is not @Layers@ of every face. 'creaseThroughLayers' has no
-- list of faces to hand over until the fold has been read as a flat sheet,
-- which the worker does; and a fold with no faces at all would then be an
-- empty choice, refused as 'NoLayersChosen' where it has always been
-- 'NoPaperUnderTheLine'.
data Chosen = EveryLayer | Layers !(S.Set FaceId)

-- | The worker with one request, as the two one-line exports use it.
creaseOne :: NewCreaseAngle -> Chosen -> (V2, V2) -> Assignment -> Folded -> Either ThroughError Creased
creaseOne how chosen line assignment folded = do
  drawn <- creaseChosen how ((chosen, line, assignment) :| []) folded
  pure (Creased (linesPattern drawn) (concat (linesShares drawn)))

-- | The worker under every export: 'creaseLinesThrough' without the check
-- that the fold is untouched.
creaseChosen :: NewCreaseAngle -> NonEmpty (Chosen, (V2, V2), Assignment) -> Folded -> Either ThroughError CreasedLines
creaseChosen how requests folded = do
  -- Of the folded form, not of the pattern: the rings the line is clipped
  -- against are where the paper is now. This is also the one refusal that has
  -- to happen before anything else is measured, since a model with paper in the
  -- air has no plane for the line to be drawn on.
  sheet <- first fromFlat (flatSheet (foldedFrame folded))
  -- A refusal says which request it is about only when there is more than
  -- one to tell apart.
  let about = case requests of
        _ :| [] -> const id
        _ -> first . RequestRefused
  shares <-
    traverse
      (\(i, (chosen, line, assignment)) -> about i (sharesOf sheet (foldedPlacements folded) chosen line assignment))
      (zip [1 ..] (NE.toList requests))
  drawShares how shares folded

-- | The shares one line makes on the faces chosen for it, or why it makes
-- none. Nothing is drawn.
sharesOf :: Sheet -> IM.IntMap Rigid -> Chosen -> (V2, V2) -> Assignment -> Either ThroughError [LayerCrease]
sharesOf sheet placements chosen (from, to) assignment = do
  -- Judged by the folded model's own tolerance, so that "the same point" means
  -- here what it means everywhere else on this paper.
  when (norm (to ^-^ from) <= sheetHair sheet) (Left LineWithoutLength)
  panels <- case chosen of
    EveryLayer -> Right (sheetPanels sheet)
    Layers faces -> do
      let present = S.fromList (map panelId (sheetPanels sheet))
      case S.toList (faces S.\\ present) of
        f : _ -> Left (LayerNotInThisFold f)
        [] -> Right ()
      when (S.null faces) (Left NoLayersChosen)
      Right [p | p <- sheetPanels sheet, S.member (panelId p) faces]
  -- Asked of the ends before anything is clipped, because a clip cannot tell
  -- the difference: a line stopping halfway over the model comes back from
  -- 'clipSegment' looking exactly like one that crossed a narrow face.
  case [ LineStopsOnTheModel which end (panelId p)
         | (which, end) <- [(FromEnd, from), (ToEnd, to)],
           p <- panels,
           stopsOn sheet p end
       ] of
    (refusal : _) -> Left refusal
    [] -> Right ()
  -- Asked once, up front, rather than folded into the per-face Maybe below,
  -- where "no motion for this face" would be indistinguishable from "the line
  -- misses this face" and would silently drop a layer.
  case [panelId p | p <- panels, not (hasPlacement placements p)] of
    (f : _) -> Left (LayerNotPlaced f)
    [] -> Right ()
  let shares = mapMaybe (shareFor sheet placements assignment (from, to)) panels
  when (null shares) (Left NoPaperUnderTheLine)
  pure shares

-- | Draw every request's shares on the fold's pattern, and say which edges
-- each became. One list of shares for each request, and one list back.
drawShares :: NewCreaseAngle -> [[LayerCrease]] -> Folded -> Either ThroughError CreasedLines
drawShares how shares folded = do
  -- One call, not one per layer. Drawing them in turn meant cutting and
  -- re-tracing the whole pattern once per share, which is most of the work and
  -- all of the cost: a 320-fold accordion took a minute where the fold itself
  -- takes a third of a second. It is also unnecessary -- the shares are points
  -- on a sheet that does not move while they are drawn. See #77.
  (out, pieces) <-
    first CannotCrease $
      creaseAllAlongWith
        how
        [(layerFrom share, layerTo share, layerAs share) | share <- concat shares]
        (foldedPattern folded)
  pure CreasedLines {linesPattern = out, linesShares = perRequest shares pieces}
  where
    -- The cutting answers one list of edges for each share, in the order the
    -- shares went in, which was request by request. So each request takes as
    -- many of them off the front as it has shares.
    perRequest [] _ = []
    perRequest (mine : others) pieces =
      let (drawn, rest) = splitAt (length mine) pieces
       in [ Share (layerFace share) (layerFrom share) (layerTo share) (layerAs share) became
            | (share, became) <- zip mine drawn
          ]
            : perRequest others rest

-- | One layer's share of the line: where it lands on the sheet, and what kind
-- of crease it is there.
data LayerCrease = LayerCrease
  { layerFace :: !FaceId,
    layerFrom :: !V2,
    layerTo :: !V2,
    layerAs :: !Assignment
  }
  deriving stock (Eq, Show)

-- | What the drawn line becomes on one face's worth of paper, if it crosses it.
shareFor :: Sheet -> IM.IntMap Rigid -> Assignment -> (V2, V2) -> Panel -> Maybe LayerCrease
shareFor sheet placements assignment line panel = do
  placed <- IM.lookup (unFaceId (panelId panel)) placements
  (u, v) <- crossing sheet line panel
  let back = inverse placed
  pure
    LayerCrease
      { layerFace = panelId panel,
        layerFrom = ontoSheet back u,
        layerTo = ontoSheet back v,
        layerAs = if facesUp placed then assignment else theOtherWay assignment
      }
  where
    -- Out of the plane the model lies in, back through the fold, and into the
    -- plane the pattern lies in. The z that comes back is nought to within
    -- rounding, since undoing a flat fold lands in the plane the sheet was cut
    -- from, and dropping it is what makes this a crease pattern coordinate
    -- again.
    ontoSheet back (V2 x y) = case applyRigid back (V3 x y (sheetPlane sheet)) of
      V3 x' y' _ -> V2 x' y'

-- | The stretch of a drawn line that crosses a face, in the folded model's
-- coordinates, or 'Nothing' if the line does not cross it.
--
-- __The one definition of \"crossed\"__: creasing asks it to decide which
-- faces get a crease, and 'selectLayers' asks it to decide which faces are
-- cut, and a fold that selected by one reading and creased by another would
-- crease paper it had not chosen.
--
-- The two tests are one question asked twice, and both are needed.
-- 'clipSegment' hands back a segment lying exactly /along/ an edge of the ring
-- whole, because such a segment is inside the polygon by the boundary-included
-- reading it uses. That is a line drawn down the fold rather than across the
-- paper, and creasing along a crease that is already there is refused later
-- anyway, less clearly. So the midpoint is asked whether it is properly inside.
-- The length test catches the other degenerate clip, where the line only grazes
-- a corner. "Senbazuru.Origami.Stacking"'s @runsAcross@ is the same pair.
crossing :: Sheet -> (V2, V2) -> Panel -> Maybe (V2, V2)
crossing sheet line panel = do
  (u, v) <- clipSegment (panelRing panel) line
  guard (norm (v ^-^ u) > sheetHair sheet)
  guard (strictlyInside (sheetHair sheet) (panelRing panel) (0.5 *^ (u ^+^ v)))
  pure (u, v)

-- | Whether the fold recorded a motion for this face.
hasPlacement :: IM.IntMap Rigid -> Panel -> Bool
hasPlacement placements panel = IM.member (unFaceId (panelId panel)) placements

-- | Whether an end of the drawn line came down on this face's paper.
--
-- Strictly inside, so an end that lands on the silhouette or on a crease is
-- fine: the crease it makes there runs to the edge of that layer's paper, which
-- is what a fold does. It is an end in the /middle/ of a face that has no
-- meaning, and the clearance is the same hair everything else on this model is
-- judged by.
stopsOn :: Sheet -> Panel -> V2 -> Bool
stopsOn sheet panel = strictlyInside (sheetHair sheet) (panelRing panel)

-- | The same fold seen from the other side of the paper.
--
-- Only mountain and valley have another side. A border is a border whichever
-- way the paper is turned; and flat and unassigned say the paper does not fold
-- there, or that nobody has decided, and neither of those has a direction to
-- reverse.
theOtherWay :: Assignment -> Assignment
theOtherWay = \case
  Mountain -> Valley
  Valley -> Mountain
  other -> other

-- | A 'FlatError' as this module's own refusal.
--
-- Flattened rather than wrapped, the way "Senbazuru.Origami.Stacking" does it:
-- what stops this move is a fact about the model, and it reads better said in
-- this module's words than as another error type quoted inside one.
fromFlat :: FlatError -> ThroughError
fromFlat = \case
  PaperInTheAir dz -> PaperStillInTheAir dz
  ConcaveFace f -> FaceNotConvex f
  FlatRefused err -> ThroughRefused err

-- | How an author says which paper a fold moves.
--
-- Three ways so far; the module header says what is to come.
data Selector
  = -- | The flap containing a __seed__: a point on the paper that is to move,
    -- given where it is on the unfolded sheet, with the faces of
    -- 'foldedPattern' it picks.
    --
    -- Both, because a seed is often a corner of the sheet, and a corner lies
    -- inside no face: it is on the boundary of every face that meets there.
    -- Which faces a point picks is the caller's rule and is decided before
    -- this is called. What is checked here is only that the two agree: each
    -- face must hold the point, edge included, to within the tolerance the
    -- sheet's own faces are traced by ('toleranceOf').
    FlapContaining !V2 ![FaceId]
  | -- | The nearest so many layers under the line, counted from the reader's
    -- side: @NearestLayers fromAbove n@, where @fromAbove@ is 'True' for a reader
    -- looking down the z axis at the model as folded, as 'orderedCover' takes
    -- it, and @n@ is how many layers.
    --
    -- No seed, because the count is taken along the whole line and names no
    -- side of it. Which side then moves is the caller's to say, to
    -- 'uncoupled'.
    NearestLayers !Bool !Int
  | -- | The fewest of the nearest layers that can turn about the line by
    -- themselves: @FewestLayers fromAbove seed picked@, the reader's side as
    -- 'NearestLayers' takes it, and the side of the line that moves as a
    -- point of the sheet with the faces it picks, as 'FlapContaining'
    -- carries its seed. The point only names a side.
    FewestLayers !Bool !V2 ![FaceId]
  deriving stock (Eq, Show)

-- | Everything that stops 'selectLayers' choosing the paper a fold moves.
--
-- Named apart from the runner's @SelectionError@
-- ("Senbazuru.Sequence.Error"), which is about what an author wrote. This is
-- about the model and the line.
data SelectLayersError
  = -- | The folded model cannot be read as flat polygons in one plane, so there
    -- is no plane for the line to be drawn in.
    SelectionNotFlat !FlatError
  | -- | The two points given for the line are the same point, so they name no
    -- line.
    FoldLineWithoutLength
  | -- | The seed came with no faces, so it names no paper.
    SeedPicksNoFace
  | -- | A face the seed is said to pick is not a face of this fold.
    SeedFaceNotInFold !FaceId
  | -- | A face the seed is said to pick does not hold it. Carries the face and
    -- how far outside it the seed is.
    --
    -- Checked because the alternative is a wrong answer: the seed's place in
    -- the folded model is read through its faces, and a face that does not
    -- hold it would put it somewhere it is not, possibly across the line.
    SeedOutsideFace !FaceId !Double
  | -- | The seed lies on the fold line, so it is on both sides and says nothing
    -- about which one moves. Carries where the seed is in the folded model.
    SeedOnFoldLine !V2
  | -- | A face chosen to fold is not a face of this fold.
    ChosenFaceNotInFold !FaceId
  | -- | A face chosen to fold lies wholly beyond the fold line from the side
    -- that moves, so no part of it would turn.
    ChosenFaceStays !FaceId
  | -- | The faces chosen are __coupled__: cut along the fold line, the paper
    -- that would turn is still joined to paper that stays. Carries a chosen
    -- face, and a face its moving part is joined to that the line passes
    -- over and does not cut.
    SelectionCoupled !FaceId !FaceId
  | -- | Fewer than one layer was asked for. Carries the number.
    LayerCountBelowOne !Int
  | -- | The line runs along a crease already in the paper, so the layers
    -- under it cannot be counted: the paper that would turn about that crease
    -- has an edge on the line and no inside under it. Carries the two faces
    -- that meet along the line, the lower number first; where several
    -- creases lie along it, those of the first one found.
    LineAlongACrease !FaceId !FaceId
  | -- | The layers under the line could not be put in order, nearest first.
    LayersNotCounted !CoverError
  | -- | A face is among the nearest layers asked for under one stretch of the
    -- line and not under another, so the count does not say whether it folds.
    -- Carries the face, a point of the line where it is among them, and a
    -- point where it is not, both in the folded model's coordinates.
    DepthChangesAlong !FaceId !V2 !V2
  | -- | No count of the nearest layers can turn about the line by itself,
    -- not even every layer under it. Carries how many layers that is, and
    -- the two faces 'SelectionCoupled' names for that last count.
    NoUncoupledFlap !Int !FaceId !FaceId
  | -- | The faces chosen are __covered__: paper that stays lies over them
    -- on the side they would turn towards. Carries a chosen face, a face
    -- that was not chosen and lies nearer on that side, and a point of the
    -- fold line, in folded coordinates, under which both lie.
    FlapCovered !FaceId !FaceId !V2
  deriving stock (Eq, Show)

instance Explain SelectLayersError where
  explain = \case
    SelectionNotFlat err ->
      "the paper a fold moves can only be chosen on a model folded flat, and "
        <> explain err
    FoldLineWithoutLength ->
      "the two points given for the fold line are the same point, so they name"
        <> " no line to fold along"
    SeedPicksNoFace ->
      "the point naming the paper that moves came with no faces, so it names"
        <> " no paper"
    SeedFaceNotInFold (FaceId f) ->
      "the point naming the paper that moves is said to lie in face "
        <> tshow f
        <> ", which is not a face of this fold"
    SeedOutsideFace (FaceId f) apart ->
      "the point naming the paper that moves is said to lie in face "
        <> tshow f
        <> ", and lies "
        <> num apart
        <> " outside it"
    SeedOnFoldLine (V2 x y) ->
      "the point naming the paper that moves folds to ("
        <> num x
        <> ", "
        <> num y
        <> "), which is on the fold line and so on both sides of it"
    ChosenFaceNotInFold (FaceId f) ->
      "face " <> tshow f <> " was chosen to fold, and is not a face of this fold"
    ChosenFaceStays (FaceId f) ->
      "face "
        <> tshow f
        <> " was chosen to fold, and lies wholly beyond the fold line from the"
        <> " side that moves, so no part of it would turn"
    SelectionCoupled (FaceId f) (FaceId g) ->
      "the paper chosen cannot fold along this line by itself: the part of"
        <> " face "
        <> tshow f
        <> " that would turn is still joined to paper that stays, through"
        <> " face "
        <> tshow g
        <> ", which lies across the line and is not cut along it"
    LayerCountBelowOne n ->
      "the top " <> tshow n <> " layers were asked for, and a fold moves at least one"
    LineAlongACrease (FaceId f) (FaceId g) ->
      "layers cannot be counted along this line: it runs along the crease"
        <> " between faces "
        <> tshow f
        <> " and "
        <> tshow g
        <> ", and a layer is counted only where the line passes through the"
        <> " inside of a face. Name the paper that moves by a point on it"
        <> " instead"
    LayersNotCounted err ->
      "the layers under the fold line could not be counted, because " <> explain err
    DepthChangesAlong (FaceId f) (V2 x y) (V2 x' y') ->
      "face "
        <> tshow f
        <> " is among the layers asked for where the line passes ("
        <> num x
        <> ", "
        <> num y
        <> ") and is not at ("
        <> num x'
        <> ", "
        <> num y'
        <> "), so counting layers does not say whether it folds"
    NoUncoupledFlap n (FaceId f) (FaceId g) ->
      "no number of layers folds along this line by itself: even all "
        <> tshow n
        <> " under it leave the part of face "
        <> tshow f
        <> " that would turn joined to paper that stays, through face "
        <> tshow g
        <> ", which lies across the line and is not cut along it"
    FlapCovered (FaceId f) (FaceId g) (V2 x y) ->
      "the paper chosen cannot turn that way: where the fold line passes ("
        <> num x
        <> ", "
        <> num y
        <> "), face "
        <> tshow g
        <> " was not chosen and lies over face "
        <> tshow f
        <> ", on the side it would turn towards"

-- | The faces a fold along a line moves.
--
-- @selectLayers selector line folded@ reads the line's two points __in the
-- folded model's coordinates__, as 'creaseThroughLayers' reads its own, and
-- takes the line to run through them without end. The faces handed back are
-- faces of 'foldedPattern', which are the faces 'foldedFrame' numbers too.
--
-- A face the line crosses is in the answer when the half on the seed's side
-- is; the header says why that is a face and not a half. Nothing here is
-- creased. One poor fold is refused: a flap that holds both halves of a face
-- the line crosses is 'SelectionCoupled', as 'uncoupled' would say of it.
--
-- For 'NearestLayers' the answer is the faces to crease and no more: the
-- faces under the line that are among the nearest so many wherever the line
-- passes through them. The layer order is read from 'foldedFrame''s
-- @faceOrders@, as 'carryOrders' reads it, so a fold that wears none is
-- refused as 'LayersNotCounted' wherever two faces overlap under the line.
-- 'FewestLayers' answers the same kind of thing, the faces to crease, for
-- the smallest count that 'uncoupled' lets turn with the side given moving.
--
-- A count greater than the layers there are takes them all. Where the line
-- passes through the inside of no face, off the paper or along its edge, the
-- answer is no faces and not a refusal.
selectLayers :: Selector -> (V2, V2) -> Folded -> Either SelectLayersError (S.Set FaceId)
selectLayers (FlapContaining seed picked) ends folded = do
  under <- underTheLine (seed, picked) ends folded
  -- Every face the line crosses is cut: the scissors go through all the
  -- layers, and the seed says which piece is meant.
  let reached = reachFrom under (lineCrossed under) [standingOn (lineCrossed under) f (lineMoving under) | FaceId f <- picked]
  maybe (Right ()) Left (coupling under (lineCrossed under) reached)
  pure (S.fromList [FaceId f | (f, _) <- M.keys reached])
selectLayers (NearestLayers fromAbove n) ends folded = do
  when (n < 1) (Left (LayerCountBelowOne n))
  layersUnder fromAbove ends folded >>= nearestOf n
selectLayers (FewestLayers fromAbove seed picked) ends folded = do
  counted <- layersUnder fromAbove ends folded
  let deepest = maximum (0 : map (length . stretchFaces) (snd counted))
      -- The fewest first. A count that takes a face at one place and not at
      -- another is no choice at all, and one that is coupled is a choice
      -- that cannot turn; either way the next count is tried. The last
      -- count takes every layer under the line, so it has no next. Where
      -- the line passes under no paper the first count is the last, and
      -- takes nothing.
      try n = case nearestOf n counted of
        Left DepthChangesAlong {} | n < deepest -> try (n + 1)
        Left err -> Left err
        Right chosen -> case uncoupled (seed, picked) ends chosen folded of
          Right () -> Right chosen
          Left SelectionCoupled {} | n < deepest -> try (n + 1)
          Left (SelectionCoupled f g) -> Left (NoUncoupledFlap n f g)
          Left err -> Left err
  try 1

-- | The layers under a fold line, for counting: the stretch of the line that
-- was read, clear of the model at both ends, and the faces under each part
-- of it, nearest the reader first ('orderedCover'). Refused where a crease
-- lies along the line.
layersUnder :: Bool -> (V2, V2) -> Folded -> Either SelectLayersError ((V2, V2), [CoverStretch])
layersUnder fromAbove (from, to) folded = do
  sheet <- first SelectionNotFlat (flatSheet (foldedFrame folded))
  let hair = sheetHair sheet
  when (norm (to ^-^ from) <= hair) (Left FoldLineWithoutLength)
  let side = sideOf hair (from, to)
      alongTheLine =
        [ (FaceId (min f g), FaceId (max f g))
          | ((a, b), [f, g]) <- M.toList (edgeOwners sheet),
            side (vertexAt sheet a) == 0,
            side (vertexAt sheet b) == 0
        ]
  case alongTheLine of
    (f, g) : _ -> Left (LineAlongACrease f g)
    [] -> Right ()
  coverUnder fromAbove (from, to) folded

-- | 'layersUnder' without its refusal of a line along a crease: every face
-- the line runs through the inside of, stretch by stretch.
coverUnder :: Bool -> (V2, V2) -> Folded -> Either SelectLayersError ((V2, V2), [CoverStretch])
coverUnder fromAbove (from, to) folded = do
  let model = foldedFrame folded
  sheet <- first SelectionNotFlat (flatSheet model)
  when (norm (to ^-^ from) <= sheetHair sheet) (Left FoldLineWithoutLength)
  let (start, end) = acrossTheModel sheet (from, to)
  cover <- first LayersNotCounted (orderedCover fromAbove model (faceOrders model) (start, end))
  pure ((start, end), cover)

-- | Refuse a choice of faces that paper lying over them stops from turning:
-- one that is __covered__.
--
-- @uncovered towardsAbove line chosen folded@ takes the line and the faces
-- as 'uncoupled' does, and which way the paper turns: 'True' for up off the
-- model towards +z, 'False' for towards −z. It reads the layers under the
-- line from that side, as 'NearestLayers' counts them, and refuses where a
-- face that was not chosen comes before a chosen one. A face that was not
-- chosen gets no crease and stays, so the chosen face would have to pass
-- through it.
--
-- The refusal names the first such place along the line: the chosen face
-- nearest that side with something over it, the face not chosen that is
-- nearest that side, which need not be the one touching it, and the middle
-- of the stretch.
--
-- It needs the fold's layer order, and refuses as 'LayersNotCounted' where
-- two faces under the line have none, whatever was chosen. A chosen face
-- the fold does not have is 'ChosenFaceNotInFold', as for 'uncoupled'. An
-- empty choice passes.
--
-- Three things it does not do:
--
-- __It reads only under the line.__ Paper that stays and lies over the flap
-- further out, without reaching the line, is not seen; a fold sweeping the
-- flap round is what meets that.
--
-- __It does not ask which side of the line moves.__ Under the line every
-- face is either cut, and chosen, or left whole, and staying. That is true
-- of a choice 'uncoupled' has passed, so ask that first.
--
-- __It sees nothing of a fold about a crease already there.__ Paper with an
-- edge along the line has no inside under it and is in no stretch, so a
-- flap hinging on an existing crease is never refused here, even with
-- paper lying on it right at the hinge. A count refuses such a line
-- ('LineAlongACrease') because it could not see what it counts; this does
-- not, because a seed's flap there is a fold to allow, and it still reads
-- whatever else the line runs through the inside of.
uncovered :: Bool -> (V2, V2) -> S.Set FaceId -> Folded -> Either SelectLayersError ()
uncovered towardsAbove ends chosen folded = do
  sheet <- first SelectionNotFlat (flatSheet (foldedFrame folded))
  let present = S.fromList (map panelId (sheetPanels sheet))
  case S.toList (chosen S.\\ present) of
    f : _ -> Left (ChosenFaceNotInFold f)
    [] -> Right ()
  ((start, end), cover) <- coverUnder towardsAbove ends folded
  let middle s = start ^+^ (((stretchFrom s + stretchTo s) / 2) *^ (end ^-^ start))
      covered =
        [ FlapCovered f g (middle s)
          | s <- cover,
            -- Past the chosen faces on top, which are free, to the first
            -- face that was not chosen and the first chosen one under it.
            g : under <- [dropWhile (`S.member` chosen) (stretchFaces s)],
            f : _ <- [filter (`S.member` chosen) under]
        ]
  case covered of
    err : _ -> Left err
    [] -> Right ()

-- | The faces among the nearest so many layers wherever the line passes
-- through them, or the first face that is among them at one place and not
-- at another.
nearestOf :: Int -> ((V2, V2), [CoverStretch]) -> Either SelectLayersError (S.Set FaceId)
nearestOf n ((start, end), cover) = do
  -- Each face with every stretch it lies under: whether it is among the
  -- nearest n there, and the middle of the stretch.
  let seen =
        M.fromListWith
          (flip (++))
          [ (f, [(place < n, start ^+^ (((stretchFrom s + stretchTo s) / 2) *^ (end ^-^ start)))])
            | s <- cover,
              (place, f) <- zip [0 :: Int ..] (stretchFaces s)
          ]
  case [(f, p, q) | (f, places) <- M.toList seen, (True, p) : _ <- [filter fst places], (False, q) : _ <- [filter (not . fst) places]] of
    (f, p, q) : _ -> Left (DepthChangesAlong f p q)
    [] -> Right (S.fromList [f | (f, places) <- M.toList seen, all fst places])

-- | Refuse a choice of faces that a fold along the line cannot turn by
-- themselves: one that is __coupled__, still joined to paper that stays.
--
-- @uncoupled side line chosen folded@ takes the line as 'selectLayers' does,
-- and the side that moves as a point of the unfolded sheet on it with the
-- faces that point picks, which is what 'FlapContaining' carries and is
-- checked the same way. The point only names a side. It need not lie on a
-- chosen face.
--
-- The rule is 'selectLayers'' rule with fewer cuts. There the scissors go
-- through every layer under the line. Here they go through the chosen faces
-- only, since a face that was not chosen gets no crease
-- ('creaseLayersThrough') and so stays whole. Then walk, from the moving
-- side's half of every chosen face, over paper that is still joined. If the
-- walk comes round to the /other/ half of a chosen face, the paper meant to
-- turn and the paper meant to stay are one piece, and no fold along this
-- line turns the one without the other.
--
-- The refusal names two faces: a chosen face reached on both sides, and the
-- face the walk first crossed the line by. That second one is always a face
-- left whole with corners on both sides, and it is usually the answer to
-- \"what did I leave out\": on the crane's wing, choosing the two faces of
-- one side names the face of the other side creased to them.
--
-- A chosen face that the line does not cross and that has no corner on the
-- moving side is refused first, as 'ChosenFaceStays': it lies wholly beyond
-- the line, where nothing turns, so it was chosen by mistake, and walking
-- from it would start the walk on the wrong side.
--
-- Also refused, as coupled: a walk that steps onto a face left whole with a
-- corner on each side of the line, whether or not it leads on to a chosen
-- face. The header has the example, and says why it is a rule and not a
-- fact about paper.
--
-- What it does not refuse: a choice the line crosses no face of, all on the
-- moving side and joined to nothing that lies across the line. Such a fold
-- turns about creases already there and cuts nothing, so there are no two
-- halves to find joined. An empty choice passes for the same reason;
-- 'creaseLayersThrough' refuses that one, as 'NoLayersChosen'.
uncoupled :: (V2, [FaceId]) -> (V2, V2) -> S.Set FaceId -> Folded -> Either SelectLayersError ()
uncoupled side ends chosen folded = do
  under <- underTheLine side ends folded
  let present = IS.fromList [f | p <- sheetPanels (lineSheet under), let FaceId f = panelId p]
  case [f | f <- S.toList chosen, not (IS.member (unFaceId f) present)] of
    f : _ -> Left (ChosenFaceNotInFold f)
    [] -> Right ()
  let cut = IS.intersection (lineCrossed under) (IS.fromList (map unFaceId (S.toList chosen)))
      sheet = lineSheet under
      -- A face left whole turns only if it has paper on the side that moves.
      turns =
        IS.fromList
          [ f
            | face <- sheetFaces sheet,
              let FaceId f = faceId face,
              any (\v -> lineSide under (vertexAt sheet v) == lineMoving under) (faceVertexIds face)
          ]
  case [f | f <- S.toList chosen, not (IS.member (unFaceId f) cut), not (IS.member (unFaceId f) turns)] of
    f : _ -> Left (ChosenFaceStays f)
    [] -> Right ()
  let reached = reachFrom under cut [standingOn cut f (lineMoving under) | FaceId f <- S.toList chosen]
  maybe (Right ()) Left (coupling under cut reached)

-- | A folded model with a fold line drawn across it and one side of the line
-- named as the side that moves: what 'selectLayers' and 'uncoupled' both
-- start from.
data UnderTheLine = UnderTheLine
  { lineSheet :: !Sheet,
    -- | Which side of the line a point of the folded model is on: 1, -1, or
    -- 0 for on it, within a hair.
    lineSide :: !(V2 -> Int),
    -- | The side that moves: 1 or -1.
    lineMoving :: !Int,
    -- | Every face the line crosses, by 'crossing'.
    lineCrossed :: !IS.IntSet
  }

-- | A place to stand: a face and a side of the line. A face that is cut is
-- two places, one each side. A face left whole is one, written with side 0.
type Place = (Int, Int)

-- | Read the model as flat, the line as a line, and the point naming the
-- moving side as a side of it.
underTheLine :: (V2, [FaceId]) -> (V2, V2) -> Folded -> Either SelectLayersError UnderTheLine
underTheLine (seed, picked) (from, to) folded = do
  sheet <- first SelectionNotFlat (flatSheet (foldedFrame folded))
  let hair = sheetHair sheet
  when (norm (to ^-^ from) <= hair) (Left FoldLineWithoutLength)
  -- Whether the seed is in a face is a question about the sheet, so it is
  -- judged by the sheet's tolerance and not the folded model's hair. The two
  -- differ: this one is a billionth of the sheet's diagonal, and a caller
  -- that picked the seed's faces by it must not be refused by a tighter one.
  let room = toleranceOf [V2 x y | x : y : _ <- verticesCoords (foldedPattern folded)]
  places <- traverse (seedThrough room sheet (foldedPlacements folded) seed) picked
  at <- case places of
    [] -> Left SeedPicksNoFace
    place : _ -> Right place
  let side = sideOf hair (from, to)
  when (side at == 0) (Left (SeedOnFoldLine at))
  let line = acrossTheModel sheet (from, to)
  pure
    UnderTheLine
      { lineSheet = sheet,
        lineSide = side,
        lineMoving = side at,
        lineCrossed = IS.fromList [f | p <- sheetPanels sheet, isJust (crossing sheet line p), let FaceId f = panelId p]
      }

-- | Which side of the line through two points a point is on: 1 to the left
-- of the way from the first to the second, -1 to the right, and 0 within a
-- hair of the line.
sideOf :: Double -> (V2, V2) -> V2 -> Int
sideOf hair (from, to) x
  | abs offset <= hair = 0
  | offset > 0 = 1
  | otherwise = -1
  where
    -- Divided by the line's length so that the number compared with the hair
    -- is a distance.
    offset = cross2 (to ^-^ from) (x ^-^ from) / norm (to ^-^ from)

-- | The faces each edge of the folded model belongs to, the edge named by its
-- two vertices, the lower number first.
edgeOwners :: Sheet -> M.Map (VertexId, VertexId) [Int]
edgeOwners sheet =
  M.fromListWith
    (++)
    [ (if a < b then (a, b) else (b, a), [f])
      | face <- sheetFaces sheet,
        let FaceId f = faceId face,
        (a, b) <- edges (faceVertexIds face)
    ]

-- | Where on a face to stand for a side of the line, given the faces that
-- are cut. A face left whole is one place whichever side is asked for.
standingOn :: IS.IntSet -> Int -> Int -> Place
standingOn cut f s = if IS.member f cut then (f, s) else (f, 0)

-- | Every place joined to the places given, once the faces in @cut@ are cut
-- along the line, each with the place it was first reached from. The places
-- given are reached from nowhere.
--
-- Nearest first, so that following a place back to where it was reached from
-- is a shortest way there. 'selectLayers' reads only which places were
-- reached; 'coupling' reads the way.
reachFrom :: UnderTheLine -> IS.IntSet -> [Place] -> M.Map Place (Maybe Place)
reachFrom under cut starts = go (M.fromList [(x, Nothing) | x <- starts]) starts
  where
    sheet = lineSheet under
    owners = edgeOwners sheet
    -- Two faces sharing an edge are joined on each side the edge has an end
    -- on. An edge with both ends on the line is a crease lying along the
    -- fold: it has an end on neither side, so it joins nothing, and that is
    -- the cut along a crease already there. The line that looks like a
    -- mistake is the one for an edge that /crosses/: it joins its faces
    -- twice, once on each side, and both are right.
    joins =
      [ (standingOn cut f s, standingOn cut g s)
        | ((a, b), [f, g]) <- M.toList owners,
          s <- S.toList (S.delete 0 (S.fromList [lineSide under (vertexAt sheet a), lineSide under (vertexAt sheet b)]))
      ]
    beside = M.fromListWith (++) (concat [[(x, [y]), (y, [x])] | (x, y) <- joins])
    go seen = \case
      [] -> seen
      frontier ->
        let found = M.fromList [(y, Just x) | x <- reverse frontier, y <- M.findWithDefault [] x beside, not (M.member y seen)]
         in go (M.union seen found) (M.keys found)

-- | The refusal for a walk that reached paper that stays, if it did.
--
-- First, the far half of a cut face: the lowest such face, and the face the
-- way there first crosses the line by. Failing that, a face left whole that
-- lies __across__ the line, with a corner on each side of it. Named first
-- is the face the way there started from, which is a chosen face for
-- 'uncoupled' and the seed's face for a flap, and second the first face
-- lying across the line that the way steps onto.
--
-- The second is a rule about what a fold is and not about what paper can
-- do. Such a face could turn whole with the paper it is joined to. But then
-- paper beyond the line moves, and a fold along a line moves the paper on
-- one side of it only. A face wholly beyond the line, reached over a crease
-- lying along it, is not this: that is a fold about a crease already there.
--
-- The walk starts on the moving side, and a half joins only places on its
-- own side. So the way to a far half goes through a face left whole, and the
-- first such face with a corner on the far side is the one named. The cut
-- face is named twice only if there is no such face, which the walk's own
-- rule says cannot happen.
coupling :: UnderTheLine -> IS.IntSet -> M.Map Place (Maybe Place) -> Maybe SelectLayersError
coupling under cut reached = case [f | f <- IS.toList cut, M.member (f, far) reached] of
  f : _ ->
    let bridges = [g | (g, 0) <- fromTheStart (f, far), IS.member g beyond]
     in Just (SelectionCoupled (FaceId f) (FaceId (case bridges of g : _ -> g; [] -> f)))
  -- No cut face was reached on its far side. The walk may still have stepped
  -- onto a face left whole that lies across the line, which would carry
  -- paper beyond the line round with it. The place the way started from is
  -- not counted: it is paper that was chosen.
  [] -> case [(f, g) | (end, 0) <- M.keys reached, IS.member end across, (f, _) : onward <- [fromTheStart (end, 0)], g : _ <- [[h | (h, 0) <- onward, IS.member h across]]] of
    [] -> Nothing
    (f, g) : _ -> Just (SelectionCoupled (FaceId f) (FaceId g))
  where
    way x = x : maybe [] way (M.findWithDefault Nothing x reached)
    fromTheStart = reverse . way
    far = negate (lineMoving under)
    sheet = lineSheet under
    cornersOn side =
      IS.fromList
        [ g
          | face <- sheetFaces sheet,
            let FaceId g = faceId face,
            any (\v -> lineSide under (vertexAt sheet v) == side) (faceVertexIds face)
        ]
    beyond = cornersOn far
    across = IS.intersection beyond (cornersOn (lineMoving under))

-- | A fold line as a stretch with both ends clear of the folded model: the
-- stretch 'selectLayers' cuts along, for a caller that goes on to crease
-- with 'creaseLayersThrough'.
--
-- A fold line has no ends, and 'creaseLayersThrough' reads a stretch that
-- has two, refusing one that stops inside a face. So a caller folding along
-- a whole line has to hand the creasing two ends beyond all the paper. They
-- are worked out here, and not by each caller, for the reason 'crossing' is
-- one function: choosing and creasing must agree about which faces the line
-- crosses, and they agree exactly when both clip the same stretch. Hand
-- 'selectLayers' the two points you have, and 'creaseLayersThrough' what
-- this makes of the same two points.
--
-- Each end lies further along the line than every vertex of the model, by
-- more than the model's own length along it, so neither can be inside a
-- face and 'LineStopsOnTheModel' cannot be the answer.
foldLineAcross :: (V2, V2) -> Folded -> Either SelectLayersError (V2, V2)
foldLineAcross (from, to) folded = do
  sheet <- first SelectionNotFlat (flatSheet (foldedFrame folded))
  when (norm (to ^-^ from) <= sheetHair sheet) (Left FoldLineWithoutLength)
  pure (acrossTheModel sheet (from, to))

-- | Where a seed on the sheet is in the folded model, read through one of the
-- faces it is said to lie in, or why that face cannot say.
seedThrough :: Double -> Sheet -> IM.IntMap Rigid -> V2 -> FaceId -> Either SelectLayersError V2
seedThrough room sheet placements (V2 x y) f = do
  let missing = Left (SeedFaceNotInFold f)
  placed <- maybe missing Right (IM.lookup (unFaceId f) placements)
  ring <- case [panelRing p | p <- sheetPanels sheet, panelId p == f] of
    r : _ -> Right r
    [] -> missing
  -- The sheet lies at z = 0, where a crease pattern is drawn, and the fold
  -- carries the point to the plane the model lies in.
  let at = case applyRigid placed (V3 x y 0) of
        V3 x' y' _ -> V2 x' y'
      apart = distanceOutside ring at
  -- A rigid motion keeps distances, so asking the folded face about the
  -- folded point is asking the face on the sheet about the seed.
  when (apart > room) (Left (SeedOutsideFace f apart))
  pure at

-- | Two points on the same line, far enough apart to pass right over the
-- model with room to spare at both ends.
--
-- 'crossing' clips a segment, and a fold line has no ends, so this hands it a
-- segment that might as well have none. The ends are measured from the first
-- point along the line's own direction, so a line given level stays exactly
-- level: nothing is added to the coordinate that does not change.
acrossTheModel :: Sheet -> (V2, V2) -> (V2, V2)
acrossTheModel sheet (from, to) = (from ^+^ ((lo - room) *^ along), from ^+^ ((hi + room) *^ along))
  where
    along = (1 / norm (to ^-^ from)) *^ (to ^-^ from)
    reaches = 0 : [dot (x ^-^ from) along | x <- IM.elems (sheetPositions sheet)]
    lo = minimum reaches
    hi = maximum reaches
    room = 1 + (hi - lo)
