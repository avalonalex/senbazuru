-- |
-- Module      : Senbazuru.Diagram.Style
-- Description : How origami books draw creases, encoded as strokes.
--
-- == The Yoshizawa-Randlett system
--
-- Origami diagrams use a notation that has been essentially stable since the
-- 1950s, developed by Akira Yoshizawa and popularised in English by Samuel
-- Randlett and Robert Harbin. Nearly every instruction book you have seen uses
-- it. The part that concerns a crease-pattern renderer is the line vocabulary:
--
-- +------------------------+-------------------------------------------------+
-- | Edge of the paper      | solid line, slightly heavier                    |
-- +------------------------+-------------------------------------------------+
-- | Valley fold            | dashed line                                     |
-- +------------------------+-------------------------------------------------+
-- | Mountain fold          | dash-dot-dot line (a \"chain\" line, borrowed     |
-- |                        | from technical drawing)                         |
-- +------------------------+-------------------------------------------------+
-- | Existing crease, flat  | thin light line                                 |
-- +------------------------+-------------------------------------------------+
-- | Hidden / X-ray edge    | dotted line (not used yet)                      |
-- +------------------------+-------------------------------------------------+
--
-- There is a second, different convention you will meet in crease-pattern
-- /editors/ (and in much origami software): colour-coded lines, typically red
-- for mountain and blue for valley, all of the same weight. That convention is
-- built for screens and for editing. This module deliberately implements the
-- printed-book one instead, because it survives black-and-white printing and
-- photocopying, which is what the whole notation was designed for. A colour
-- theme is a plausible future addition, not a replacement.
--
-- == One vocabulary, two kinds of picture
--
-- The dashes in that table mean /a fold still to be made/. That is what a
-- crease pattern is: a flat sheet with the instructions drawn on it. A folded
-- form is a different kind of picture — the paper as it is now — and a book
-- draws it with solid lines only, because there is nothing left to instruct. A
-- crease that has been folded is an edge of the shape, and is drawn like one.
--
-- The dotted line for a hidden edge belongs to that second kind of picture and
-- is still unused, for a reason that has changed. Which edges are hidden is now
-- worked out — "Senbazuru.Origami.Visible" does it for a model folded flat —
-- and a hidden edge is simply not drawn. Dotting one instead is the /x-ray/
-- convention, which a book uses sparingly and deliberately, to show the reader
-- a flap they are about to pull out. Drawing every hidden edge that way would
-- be the wireframe again, with dots.
--
-- 'Notation' names the two kinds, and 'strokeFor' takes one, so that whoever
-- draws a frame has to say which picture it is. The first version of the camera
-- drew folded forms with crease-pattern dashes precisely because nothing forced
-- that choice.
--
-- One thing that trips up newcomers: mountain and valley are not intrinsic
-- properties of a crease, they are relative to which side of the sheet you are
-- looking at. Turn the paper over and every mountain becomes a valley. FOLD
-- records the assignment with respect to the sheet's stated orientation, and
-- for a crease pattern that is enough, because a crease pattern is always
-- viewed from that side. Under a camera it is not enough: a face turned away
-- from the viewer has its mountains and valleys swapped from where the viewer
-- stands. Drawing folded forms with solid edges sidesteps this for the edges.
-- A step diagram's marks for the /next/ fold, its fold-here line and its
-- arrow, cannot sidestep it, and do not ask the crease at all. An earlier fold
-- may have turned the crease's paper upside down, so its letter can say
-- mountain for paper folding towards the reader. A mark takes its kind from
-- the move ('ArrowKind'), stated from the reader's side, and the page swaps
-- valley and mountain before handing it here when it shows the other side
-- ("Senbazuru.Render.Steps"). So 'foldLineStroke' takes a kind, never an
-- 'Assignment'.
--
-- == Why this module knows about 'Assignment'
--
-- It sits between the origami domain and the drawing layer, so it necessarily
-- touches both. Concentrating that knowledge here is the point: when the
-- diagrams look wrong, this is the only file to open.
module Senbazuru.Diagram.Style
  ( -- * Themes
    Theme (..),
    Paper (..),
    Layering (..),
    defaultTheme,

    -- * Mapping fold semantics to ink
    Notation (..),
    strokeFor,
    arrowFor,
    ArrowKind (..),
    withKind,
    foldLineStroke,
    buriedEdge,
    layerStep,
    towardDeeperPaper,
    fanned,
    fanMove,

    -- * Palette
    ink,
    ghost,
    paper,
    paperUnderside,
  )
where

import Senbazuru.Diagram (ArrowHead (..), ArrowPath (..), Colour (..), Dash (..), Stroke (..), solid)
import Senbazuru.Fold.Types (Assignment (..))
import Senbazuru.Geometry (V2 (..), norm, normalize, perpendicular, (*^), (^+^), (^-^))

-- | Near-black, as used for the drawing itself. Not pure black: printed
-- diagrams and screen rendering both read slightly softer ink as cleaner.
ink :: Colour
ink = Colour "#1a1a1a"

-- | Light grey, for reference lines that must be visible but must not compete
-- with the folds being taught.
ghost :: Colour
ghost = Colour "#bdbdbd"

-- | A faint warm off-white, for the side of the sheet a crease pattern is
-- drawn on.
--
-- A printed book fills faces with nothing at all: the paper in the diagram is
-- the paper of the page, and the sheet reads as an object because the reader is
-- holding one. On a screen there is no such luck — a white sheet on a white
-- background is invisible, and the drawing is lines floating in a void. This is
-- the smallest tint that gives the sheet a silhouette without turning it into
-- a coloured shape competing with the creases.
paper :: Colour
paper = Colour "#faf8f3"

-- | A warm grey, for the other side of the same sheet.
--
-- Origami paper is usually coloured on one side and white on the other, and a
-- book relies on that: a flap folded over shows its back, and the reader can
-- see at a glance which way the paper went. A diagram whose two sides look the
-- same throws that away, and a folded model drawn in one colour is a silhouette
-- with lines on it.
--
-- Which side is which is not a decision made here. A face lying top-up in a
-- flat-folded model shows the top side to a viewer above it and the back to one
-- below; "Senbazuru.Origami.Visible" works that out, and this is only what the
-- two are painted with.
--
-- Dark enough to read as a different side at a glance, light enough that a
-- crease drawn on it in 'ink' still reads as a line.
paperUnderside :: Colour
paperUnderside = Colour "#e5ded1"

-- | The two sides of the sheet.
--
-- Kept together because a diagram that fills one has to fill the other: the
-- decision is \"draw the paper or leave a wireframe\", not \"draw the front\".
data Paper = Paper
  { paperFront :: !Colour,
    paperBack :: !Colour
  }
  deriving stock (Eq, Show)

-- | The knobs that control how a diagram looks.
--
-- All widths and dash lengths are in __page units__ (see the two-unit rule in
-- "Senbazuru.Diagram"), tuned for a drawing a few hundred units across.
--
-- The two dash patterns only apply under 'CreasePatternNotation'. A theme does
-- not decide which notation is in use; that is a property of the frame being
-- drawn, not of how it should look.
data Theme = Theme
  { themeInk :: !Colour,
    themeGhost :: !Colour,
    -- | Heavier, so the silhouette of the sheet reads first.
    themeBorderWidth :: !Double,
    themeCreaseWidth :: !Double,
    themeGhostWidth :: !Double,
    themeValleyDash :: !Dash,
    themeMountainDash :: !Dash,
    -- | Draw @F@ creases (a crease line that is not folded)?
    themeShowFlat :: !Bool,
    -- | Draw @U@ creases (direction not yet decided)?
    themeShowUnassigned :: !Bool,
    -- | Page units. Heavier than a crease: the arrow is the instruction and
    -- should be the first thing the eye finds.
    themeArrowWidth :: !Double,
    -- | Page units, tip to base.
    themeArrowHead :: !Double,
    -- | Page units: the type size of a step number and of a caption.
    themeLabelSize :: !Double,
    -- | Page units: how large a mark at one point is drawn, its 'Symbol'
    -- size; for the turn-over loop, the length of its stem, and for the
    -- rotate mark, the square its circle and head fit in, the circle 0.8 of
    -- it across; the repeat range's box holds its words at seven twelfths of
    -- it. Larger than the type, so the
    -- loop reads as a mark beside the fold arrows. The edge-on eye is not
    -- sized by it: it sits over a step number, and is the number's size.
    themeGlyphSize :: !Double,
    -- | How far the arc's midpoint stands off the straight line between the
    -- arrow's ends, as a fraction of the distance it spans. Zero would be a
    -- straight arrow, which reads as \"slide\" rather than \"fold\".
    themeArrowBow :: !Double,
    -- | Page units: the weight to draw the edge of a sheet buried in an offset
    -- view with.
    --
    -- Lighter than a crease, on purpose and by a lot. An offset view of a model
    -- a dozen sheets deep shows a dozen edges within a few points of one
    -- another, and at the weight the model itself is drawn with they add up to
    -- a black band. Drawn fine they read as what they are — the thickness of
    -- the paper — and leave the model the heaviest thing on the page.
    themeBuriedWidth :: !Double,
    -- | How the layers of a folded model are drawn: where the paper is, or
    -- each layer stepped a distance from the next. See 'Layering'.
    themeLayers :: !Layering,
    -- | Fill the paper with these two colours, or 'Nothing' to leave the sheet
    -- as a wireframe.
    --
    -- Offering colours is as far as a theme goes. Whether the paper /can/ be
    -- filled is not a question about how a drawing should look: a folded model
    -- overlaps itself, so filling one means knowing which face is in front, and
    -- that is in the file, worked out from the geometry, or nowhere. See
    -- "Senbazuru.Render.CreasePattern".
    themePaper :: !(Maybe Paper)
  }
  deriving stock (Eq, Show)

-- | How a theme draws the layers of a folded model.
--
-- One field with a constructor per picture, rather than a field per picture,
-- because the pictures exclude one another. The offset view moves each layer
-- whole, one step further than the layer over it; a fanned figure moves each
-- corner of the paper on its own, by how many sheets lie over that corner.
-- Two fields would let a theme ask for both, and some function would have to
-- pick one without saying so.
data Layering
  = -- | Every layer where the paper is, which is on top of one another.
    LaidFlat
  | -- | Page units: how far apart to draw one layer and the next, in the
    -- offset view of "Senbazuru.Render.CreasePattern". See 'layerStep' for
    -- the direction.
    --
    -- A page-unit length rather than a model-unit one, and for the reason the
    -- arrowhead is: how far apart two layers have to be drawn before a reader
    -- can tell them apart is a fact about print, not about the sheet.
    --
    -- @OffsetBy 0@ draws the paper where it is, as 'LaidFlat' does, and so
    -- does any distance 'layerStep' refuses.
    OffsetBy !Double
  | -- | A step in page units and a cap: a flat-folded figure is /fanned/
    -- (docs\/glossary.md), each corner of the paper drawn the step toward the
    -- page's lower left ('towardDeeperPaper') for each sheet lying over it
    -- there, counting no more sheets than the cap. A fold's two faces share
    -- its corners, so a fold stays one line, where the offset view draws it
    -- twice. See 'fanMove', and 'fanned' for the step and the cap senbazuru
    -- uses.
    --
    -- A cap because a count is not bounded by anything a reader can use: the
    -- crane has corners under fifteen sheets, and a corner moved fifteen
    -- steps is off its own figure. Past the cap the sheets are drawn where
    -- the cap's are, which says "many".
    FannedBy !Double !Int
  deriving stock (Eq, Show)

-- | The fan senbazuru draws: 1.5 page units for each sheet, counting at most
-- 6, so no corner moves more than 9. The one place the two numbers are
-- written, so that a run's page and a flag asking for a fan cannot draw two
-- different ones. Both were chosen by the decision record rather than by the
-- owner (PRDs\/decisions.md, C121), on a prototype of the helmet and crane.
fanned :: Layering
fanned = FannedBy 1.5 6

-- | How far, in page units and __page axes__, a fanning theme draws a corner
-- with this many sheets over it from where it lies: the step for each sheet
-- up to the cap, along 'towardDeeperPaper'. 'Nothing' for a theme that does
-- not fan, and for a step that is not a length or a cap below one, each of
-- which would fan nothing or throw the paper nowhere, for the reasons
-- 'layerStep' refuses the like.
fanMove :: Theme -> Maybe (Int -> V2)
fanMove theme = case themeLayers theme of
  FannedBy step cap
    | isNaN step || isInfinite step || step <= 0 || cap < 1 -> Nothing
    | otherwise -> Just (\count -> (step * fromIntegral (max 0 (min cap count))) *^ towardDeeperPaper)
  _ -> Nothing

-- | A conservative default modelled on printed instruction books.
defaultTheme :: Theme
defaultTheme =
  Theme
    { themeInk = ink,
      themeGhost = ghost,
      themeBorderWidth = 1.6,
      themeCreaseWidth = 1.0,
      themeGhostWidth = 0.6,
      -- Even dashes with a slightly shorter gap: unmistakably "dashed" without
      -- looking sparse at small sizes.
      themeValleyDash = Dash [6, 3.5],
      -- Long dash, dot, dot. The long segment distinguishes it from a valley at
      -- a glance; the two dots are what makes it a mountain rather than a
      -- generic centreline.
      themeMountainDash = Dash [9, 3, 1.2, 3, 1.2, 3],
      themeShowFlat = True,
      themeShowUnassigned = True,
      themeArrowWidth = 1.8,
      themeArrowHead = 11,
      themeLabelSize = 14,
      -- The owner's choice of 2026-11-07, from the quarter fold drawn with
      -- loops of 14, 24 and 36: a mark that reads, beside fold arrows that
      -- span about 60, without competing with them.
      themeGlyphSize = 24,
      -- An eighth of the span. Enough to read as a turn through the air rather
      -- than a slide along the page, without the arc wandering off the paper.
      themeArrowBow = 0.125,
      -- A third of a crease. Fine enough that a dozen of them a few points
      -- apart stay separate, heavy enough to survive being printed.
      themeBuriedWidth = 0.35,
      -- Where the paper is. An offset view is a deliberate cutaway of a model,
      -- drawn where it would otherwise be a silhouette; it is not how a model
      -- is normally shown, and a diagram that stepped its layers apart unasked
      -- would be lying about where the paper is.
      themeLayers = LaidFlat,
      themePaper = Just (Paper paper paperUnderside)
    }

-- | Which kind of picture the lines belong to.
--
-- The same edge is drawn differently depending on what the drawing is /of/. In
-- a crease pattern a mountain crease is an instruction, and gets the
-- dash-dot-dot that says \"fold this away from you\". In a folded form that
-- crease has already been folded: it is now an edge of the shape, and is drawn
-- solid like any other edge.
data Notation
  = -- | A flat sheet with the folds still to be made marked on it.
    CreasePatternNotation
  | -- | The paper as it is after folding. Every crease is an edge.
    FoldedFormNotation
  deriving stock (Eq, Show)

-- | The stroke to draw an edge with, or 'Nothing' if it should not be drawn.
--
-- \"Not drawn\" is a real answer, not an error case. A @J@ (join) edge exists
-- only to tell software that two faces are logically one piece of paper; there
-- is no crease there, so drawing a line would be actively misleading.
--
-- Only mountains and valleys depend on the 'Notation'. The border of the sheet
-- is an edge in both pictures, and a flat or unassigned crease is a line on the
-- paper in both, drawn faint so that it does not compete with the folds. The
-- widths are the same under both notations too, so the only difference between
-- a crease pattern and a folded form of the same frame is the dashes.
strokeFor :: Theme -> Notation -> Assignment -> Maybe Stroke
strokeFor theme notation = \case
  -- The boundary of the sheet, and cuts, are both real edges of paper.
  Border -> Just border
  Cut -> Just border
  Valley -> Just (crease (themeValleyDash theme))
  Mountain -> Just (crease (themeMountainDash theme))
  Flat
    | themeShowFlat theme -> Just faint
    | otherwise -> Nothing
  Unassigned
    | themeShowUnassigned theme -> Just faint
    | otherwise -> Nothing
  -- Not a fold at all: the two incident faces are the same piece of paper.
  Join -> Nothing
  where
    border = solid (themeInk theme) (themeBorderWidth theme)
    faint = solid (themeGhost theme) (themeGhostWidth theme)

    -- A fold: an instruction in a crease pattern, an edge in a folded form.
    crease dash = case notation of
      CreasePatternNotation -> Stroke (themeInk theme) (themeCreaseWidth theme) dash
      FoldedFormNotation -> solid (themeInk theme) (themeCreaseWidth theme)

-- | Which way, on the page, a deeper sheet of paper is drawn from the sheets
-- over it: a unit vector in __page axes__.
--
-- Down and to the left, at forty-five degrees, which is @(−1, +1)\/√2@. The
-- @+1@ reads as a sign error and is not: this is a page direction, and page
-- @y@ grows downwards, so down the page is the positive direction. Everywhere
-- else in senbazuru a positive @y@ is up, which is exactly why it is worth
-- saying so here.
--
-- It is the one direction for both pictures that open a stack out, so that
-- the two agree. The offset view moves each layer /against/ it, the nearer
-- layers up and to the right ('layerStep'). A fanned figure, once there is
-- code that draws one, is to move each corner of the paper /along/ it, by how
-- many sheets lie over that corner. Either way the deeper paper ends up toward
-- the lower left. The fan-faults study, which measured fanning before anything
-- drew it, keeps its own copy of the direction, built from @1 \/ sqrt 2@.
--
-- Diagonal rather than along an axis because a fold line in a model folded
-- flat is very often horizontal or vertical, and a stack stepped along one of
-- those slides its layers along their own edges, where a layer's outline lands
-- exactly on top of the one below it and nothing is revealed. The same
-- convention an exploded engineering drawing uses, and for the same reason: a
-- stack of paper looked at from directly above reads as a stack seen from
-- slightly off to one side.
--
-- A fixed direction rather than one taken from the model, because there is
-- nothing in the model to take. The layers of a flat-folded form lie in one
-- plane, and the direction the stack actually grows in — the plane's normal —
-- projects to /nothing at all/ when the model is viewed face on, which is
-- precisely the view that needs the stack opened out. So the direction is a
-- convention of the drawing, like the side an arrow bows to.
--
-- Its parts are @sqrt 0.5@, not @1 \/ sqrt 2@: the two differ in the last bit,
-- and @sqrt 0.5@ is the one the offset view has always been drawn with.
towardDeeperPaper :: V2
towardDeeperPaper = V2 (negate diagonal) diagonal
  where
    diagonal = sqrt 0.5

-- | How far and which way one layer of an offset view is drawn from the layer
-- below it, in page units and __page axes__.
--
-- Against 'towardDeeperPaper', so up and to the right: each nearer layer moves
-- away from the paper under it. The length of the step is the distance in
-- 'OffsetBy' — the two components are each @√½@ of it, not all of it,
-- so that "four points apart" means four points measured on the page rather
-- than four points in each direction.
--
-- 'Nothing' when the theme lays the paper flat, which is the usual case, and
-- equally for a step that is not a length. A negative one is refused here
-- rather than only at the command line, so that the invariant holds wherever
-- the theme came from: 'OffsetBy' says how far apart to draw two layers, which
-- is a distance, and reading a minus sign as a direction would be a guess
-- about what someone meant. So are the two that are not numbers: @read@ for a
-- 'Double' accepts @NaN@ and @Infinity@, and either would move every layer to
-- the same nowhere — 'Senbazuru.Render.Svg.formatNumber' writes both as @0@,
-- so the whole model would arrive stacked on one point with nothing reporting
-- a fault. Refusing here means a caller can ask \"is this an offset view?\"
-- and \"how far apart?\" with one question.
layerStep :: Theme -> Maybe V2
layerStep theme = case themeLayers theme of
  LaidFlat -> Nothing
  -- A fan moves corners, not layers: it has no step between two layers.
  FannedBy _ _ -> Nothing
  OffsetBy step
    | isNaN step || isInfinite step || step <= 0 -> Nothing
    | otherwise -> Just (step *^ away)
  where
    V2 x y = towardDeeperPaper
    away = V2 (negate x) (negate y)

-- | The stroke for the edge of a sheet that is buried in an offset view.
--
-- The same decision as 'strokeFor' about /whether/ a line is drawn at all — a
-- join is still not a crease — and a different one about how heavily. Built
-- from 'strokeFor' rather than beside it, so the two cannot come to disagree
-- about which assignments are drawn.
--
-- Solid whatever the notation says, because what shows of a buried sheet is the
-- edge of it, and an edge is not an instruction. A dashed hairline would also
-- be a texture rather than a line at this weight.
buriedEdge :: Theme -> Notation -> Assignment -> Maybe Stroke
buriedEdge theme notation a = thin <$> strokeFor theme notation a
  where
    thin s = s {strokeWidth = themeBuriedWidth theme, strokeDash = Dash []}

-- | The arrow that says \"this paper moves there\".
--
-- Bowed rather than straight, because that is what the mark means: the paper
-- leaves the page, turns over and comes back down, and a straight arrow would
-- say it slid. The bow is perpendicular to the motion and always to the same
-- side, which is a convention rather than a fact — the paper really goes out of
-- the page, and a flat drawing has to choose a side to suggest that on.
--
-- The head's size comes from the theme in __page units__ and travels with the
-- arrow to the backend, which is the only place that can size it after
-- projection. See 'Senbazuru.Diagram.ArrowPath'.
arrowFor :: Theme -> V2 -> V2 -> ArrowPath
arrowFor theme from to =
  ArrowPath
    { arrowStroke = solid (themeInk theme) (themeArrowWidth theme),
      arrowFrom = from,
      arrowVia = midpoint ^+^ (offset *^ sideways),
      arrowTo = to,
      arrowHead = SolidHead,
      arrowTail = Nothing,
      arrowHeadLength = themeArrowHead theme
    }
  where
    midpoint = 0.5 *^ (from ^+^ to)
    span' = to ^-^ from

    -- Doubled, because the control point of a quadratic Bezier is twice as far
    -- from the chord as the curve ever gets: the arc passes through the
    -- midpoint of the control point and the chord's midpoint. The field means
    -- how far the drawn arc bows, which is what anyone tuning it wants, so the
    -- factor belongs here rather than in the reader's head.
    offset = 2 * themeArrowBow theme * norm span'

    sideways = maybe (V2 0 0) perpendicular (normalize span')

-- | What a fold arrow says the paper does: folded towards the reader (a valley
-- fold), folded away (a mountain fold), opened out again, or folded either
-- way and opened out again at once, a /pre-crease/ (docs\/glossary.md).
--
-- A kind is stated as the move was written, from the reader's side, and drawn
-- as seen. A valley fold seen from behind the paper is a mountain fold, so a
-- page drawn from the opposite side swaps valley and mountain, with or without
-- the unfold, before it hands a kind to 'withKind', which draws the kind it is
-- given; an unfold is an unfold from either side.
data ArrowKind
  = ValleyArrow
  | MountainArrow
  | UnfoldArrow
  | -- | A valley fold and its unfold in one arc: there and back.
    ValleyAndUnfoldArrow
  | -- | A mountain fold and its unfold in one arc.
    MountainAndUnfoldArrow
  deriving stock (Eq, Show, Enum, Bounded)

-- | The arrow with the heads a book gives its kind: solid for a valley fold,
-- hollow with one barb for a mountain fold, hollow with two for an unfold;
-- and for a fold and its unfold, the fold's head at the far end and the
-- unfold's at the near one, as books draw \"fold and unfold\". Only the heads
-- change; the curve, its ink and the heads' length are the arrow's own.
--
-- One arc and not two arrows, out and back, though a pre-crease's folded pose
-- would give both: two arrows between the same two points make a lens, which
-- two pre-creases on one figure, as a square's two diagonals, cross into a
-- knot of four curves (the owner's choice of 2026-11-13).
withKind :: ArrowKind -> ArrowPath -> ArrowPath
withKind kind a = a {arrowHead = headFor kind, arrowTail = tailFor kind}
  where
    headFor ValleyArrow = SolidHead
    headFor MountainArrow = HollowHalfHead
    headFor UnfoldArrow = HollowDoubleHead
    headFor ValleyAndUnfoldArrow = SolidHead
    headFor MountainAndUnfoldArrow = HollowHalfHead
    tailFor ValleyAndUnfoldArrow = Just HollowDoubleHead
    tailFor MountainAndUnfoldArrow = Just HollowDoubleHead
    tailFor ValleyArrow = Nothing
    tailFor MountainArrow = Nothing
    tailFor UnfoldArrow = Nothing

-- | The stroke for a /fold-here line/: the dashed line a book draws on the
-- figure before a fold, where the paper is about to fold (docs\/glossary.md).
-- A valley gets the valley dash and a mountain the mountain dash, in ink at a
-- crease's weight, exactly as 'strokeFor' draws a valley or mountain crease in
-- a crease pattern: it is the same instruction, \"fold here, this way\".
--
-- The kind is the one the page sees, already swapped for a page drawn from
-- the opposite side, as 'ArrowKind' says. It is never read off the crease
-- the line lies along, whose letter may say the opposite, as the module
-- header explains.
--
-- 'Nothing' for an unfold, which draws no line. An unfold turns paper back
-- along a crease it already has, and its arrow says so; a dash there would
-- say \"fold here\", the opposite instruction, and the crease is drawn
-- already. This is also the decision record's reading of owner decision 74,
-- which gives a run's page a line for every fold and pre-crease and none for
-- an unfold.
--
-- A fold and its unfold, a pre-crease, gets its fold's line: the paper is
-- folded there first.
foldLineStroke :: Theme -> ArrowKind -> Maybe Stroke
foldLineStroke theme = \case
  ValleyArrow -> Just (line (themeValleyDash theme))
  MountainArrow -> Just (line (themeMountainDash theme))
  UnfoldArrow -> Nothing
  ValleyAndUnfoldArrow -> Just (line (themeValleyDash theme))
  MountainAndUnfoldArrow -> Just (line (themeMountainDash theme))
  where
    line = Stroke (themeInk theme) (themeCreaseWidth theme)
