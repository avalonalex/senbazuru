-- |
-- Module      : Senbazuru.Sequence.Repeat
-- Description : What @repeat@ needs besides a runner: the mirror or turn as a map of the sheet, a move carried by it, and the check that the copy did what the original did.
--
-- @repeat NAME[..NAME] [mirrored across [P, Q] | turned k\/4 about P]@ does
-- the named steps again, somewhere else on the sheet: mirrored in a line, or
-- turned about a point (see docs/glossary.md, "Fold sequences"). A book
-- writes it as "repeat steps 3 and 4 on the other side". The runner
-- ("Senbazuru.Sequence.Run") makes the moves; this module holds the three
-- parts of a repeat that fold no paper, so each can be read and tested
-- without a run.
--
-- == The map
--
-- A mirror or a turn is a /carry/: a map of the sheet that keeps every
-- distance, worked out once in sheet lengths, the units an author names
-- paper in ("Senbazuru.Sequence.SheetLengths"). It is kept as exact
-- fractions. A turn is by quarter turns only, and a mirror line runs through
-- two points given exactly, so a point at a fraction is carried to a point
-- at a fraction, and @corner south-east@ turned a quarter about the centre
-- of a square is @corner north-east@ and not a point a rounding error away
-- from it.
--
-- @turned k\/4@ is anticlockwise as the sheet is drawn, with y up: a quarter
-- turn about the centre of the unit square takes (x, y) to (1 - y, x).
--
-- == The sheet must map to itself
--
-- A carry that takes paper off the sheet has nothing to repeat onto.
-- 'sheetLeaves' asks it of the sheet's outline alone, never of its creases:
-- every straight side of the outline must be carried onto a side. Sides, not
-- the pattern's border edges, because a crease that ends on the border cuts
-- one border edge in two, and its mirror image need not be cut.
--
-- == Carrying a move
--
-- A move is carried by moving the /names/ in it ('carriedMove'): a point at
-- (u, v) to where the map takes it, and a corner, an edge or the centre to
-- the corner, edge or centre the map takes it to, so that the copy is
-- written as an author would have written it. Where the image of a corner
-- is no corner of the sheet's box, it becomes the point (u, v) it is.
--
-- A sense is kept: a valley is still a valley. A mirror in the plane of the
-- sheet swaps left and right and leaves the two sides of the paper alone,
-- and a valley is named by which side it comes towards. A turn-over or a
-- rotate is kept as written, since it names the page and not the paper. The
-- name of a step, in @unfold NAME@ or @hinge of NAME@, is kept too, and the
-- runner decides which records it means.
--
-- == The check, and the line in it that looks wrong
--
-- Carrying names is not proof. A step can name paper by something the map
-- does not move, such as @hinge of@ a step outside the repeat, and the sheet
-- can be creased differently where the copy lands. So after each move the
-- runner compares what the copy did with what the original did, in /material
-- terms/, where the paper lay on the flat sheet ('notRepeated'): the creases
-- the copy folded must be the carry's image of the creases the original
-- folded, each with the same letter after the move and the same change of
-- angle.
--
-- A move's creases here are those it turned about __and__ those it drew.
-- The design compared the creases a move /drew/, and separately the turn of
-- its hinge (PRDs\/02-language-semantics.md, §9). That refuses every plain
-- @repeat@ of a fold that drew its crease: the second time the crease is
-- there already, so the copy draws none, and none is not the image of one.
-- Comparing the creases a move folded, drawn then or found there, says the
-- same thing about a mirrored copy and lets the plain one through.
--
-- A crease is compared as a stretch on the sheet, joined from end to end
-- ('joinedAlong'), because the original and the copy may find one line cut
-- into different pieces by creases that cross it.
--
-- A change of angle is compared in millionths of a degree. Two turns of 180°
-- can differ in their last bit, and a difference that small must not part
-- two pieces of one crease.
module Senbazuru.Sequence.Repeat
  ( -- * The map
    Carry,
    carryOf,
    carryPoint,
    sheetLeaves,

    -- * Carrying a move
    carriedMove,
    writtenAs,

    -- * The check
    notRepeated,
    foldedCreases,
    joinedAlong,
  )
where

import Data.IntMap.Strict qualified as IM
import Data.List (maximumBy, minimumBy, nub, partition, sortOn)
import Data.Map.Strict qualified as M
import Data.Maybe (listToMaybe, mapMaybe)
import Data.Ord (comparing)
import Data.Text (Text)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (Box (..), V2 (..), boxSize)
import Senbazuru.Geometry.Polygon (cross2)
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Surface (Sample (..), surfaceFrame, surfaceSamples)
import Senbazuru.Sequence.Elaborate (Core (..), CoreMove (..))
import Senbazuru.Sequence.Error (RepeatAsymmetry (..))
import Senbazuru.Sequence.Record (MoveRecord, recordAfter, recordAngles, recordBefore, recordHinge, recordNewCreases)
import Senbazuru.Sequence.SheetLengths (fromSheetLengths, inSheetLengths, sheetLengthOf)
import Senbazuru.Sequence.Syntax (Compass (..), Corner (..), Isometry (..), Line (..), Move (..), Point (..))

-- | A point in sheet lengths, exactly.
type Exact = (Rational, Rational)

-- | A mirror or a turn as a map of the sheet: x goes to A x + b, in sheet
-- lengths, with the sheet's box, which the names of corners and edges are
-- read from. Opaque, so that every carry is one 'carryOf' made and keeps
-- distances.
data Carry = Carry
  { -- | A, by rows.
    carryRows :: !(Exact, Exact),
    -- | b.
    carryShift :: !Exact,
    -- | The sheet's box, as the file measures it.
    carryBox :: !Box
  }

-- | The sheet's box in sheet lengths: its width and height, the longer of
-- them exactly 1.
sizeOf :: Box -> Exact
sizeOf box = let V2 w h = boxSize box in (toRational (w / sheetLengthOf box), toRational (h / sheetLengthOf box))

cornerAt :: Exact -> Corner -> Exact
cornerAt (w, h) = \case
  SouthWest -> (0, 0)
  SouthEast -> (w, 0)
  NorthEast -> (w, h)
  NorthWest -> (0, h)

-- | The two corners a side of the box runs between.
endsOf :: Compass -> (Corner, Corner)
endsOf = \case
  North -> (NorthWest, NorthEast)
  South -> (SouthWest, SouthEast)
  East -> (SouthEast, NorthEast)
  West -> (SouthWest, NorthWest)

centreOf :: Exact -> Exact
centreOf (w, h) = (w / 2, h / 2)

-- | The map a mirror or a turn names, on the sheet with this box. 'Left' is
-- a point that is not exact, which the checker refuses before any run
-- ('Senbazuru.Sequence.Error.IsometryByConstruction'), or the two points of
-- a mirror line being one point, given in sheet lengths.
carryOf :: Box -> Isometry -> Either (Maybe V2) Carry
carryOf box = \case
  TurnedQuarters quarters p -> do
    c <- exact p
    let rows = iterate quarter ((1, 0), (0, 1)) !! (quarters `mod` 4)
    Right (about rows c)
  MirroredAcross p q -> do
    a@(ax, ay) <- exact p
    (bx, by) <- exact q
    let (dx, dy) = (bx - ax, by - ay)
        long = dx * dx + dy * dy
    if long == 0
      then Left (Just (V2 (fromRational ax) (fromRational ay)))
      else -- The mirror in the line along d is 2 d dᵀ / (d · d) - 1.
        Right (about ((2 * dx * dx / long - 1, 2 * dx * dy / long), (2 * dx * dy / long, 2 * dy * dy / long - 1)) a)
  where
    size = sizeOf box
    -- One quarter turn more, anticlockwise: (x, y) goes to (-y, x).
    quarter ((a, b), (c, d)) = ((negate c, negate d), (a, b))
    -- The map with these rows that leaves the point c where it is.
    about rows c@(cx, cy) = let (x, y) = timesRows rows c in Carry rows (cx - x, cy - y) box
    exact = \case
      CornerOf corner -> Right (cornerAt size corner)
      Centre -> Right (centreOf size)
      AtSheet u v -> Right (u, v)
      MidpointOfEdge side -> let (a, b) = endsOf side in Right (midway (cornerAt size a) (cornerAt size b))
      _ -> Left Nothing

midway :: Exact -> Exact -> Exact
midway (ax, ay) (bx, by) = ((ax + bx) / 2, (ay + by) / 2)

timesRows :: (Exact, Exact) -> Exact -> Exact
timesRows ((a, b), (c, d)) (x, y) = (a * x + b * y, c * x + d * y)

-- | Where the carry takes a point given in sheet lengths.
carryExact :: Carry -> Exact -> Exact
carryExact carry p = let (x, y) = timesRows (carryRows carry) p; (bx, by) = carryShift carry in (x + bx, y + by)

-- | Where the carry takes a material point, a point of the sheet in the
-- sheet's own coordinates.
carryPoint :: Carry -> V2 -> V2
carryPoint carry m =
  let V2 u v = inSheetLengths (carryBox carry) m
      ((a, b), (c, d)) = carryRows carry
      (bx, by) = carryShift carry
   in fromSheetLengths (carryBox carry) (V2 (fromRational a * u + fromRational b * v + fromRational bx) (fromRational c * u + fromRational d * v + fromRational by))

-- | The first straight side of a pattern's outline that the carry does not
-- take onto a side, with where it takes it, in material coordinates: none if
-- the carry maps the sheet to itself. The @Double@ is the sheet's tolerance.
--
-- A side runs from one corner of the outline to the next, through any
-- vertices that lie on it, and a corner is a border vertex whose two border
-- neighbours are not in line with it.
--
-- A pattern with no edge lettered as border has no outline to walk, and
-- that must not read as an outline nothing leaves: the sides of the sheet's
-- box stand in for it.
sheetLeaves :: Double -> Carry -> Frame -> Maybe ((V2, V2), (V2, V2))
sheetLeaves room carry frame = listToMaybe [((a, b), (a', b')) | (a, b) <- outline, let a' = carryPoint carry a, let b' = carryPoint carry b, not (any (\(c, d) -> near a' c && near b' d) outline)]
  where
    outline = if null sides then boxSides else sides
    boxSides =
      let Box (V2 x0 y0) (V2 x1 y1) = carryBox carry
          corners = [V2 x0 y0, V2 x1 y0, V2 x1 y1, V2 x0 y1]
       in concat [[(a, b), (b, a)] | (a, b) <- zip corners (drop 1 corners ++ take 1 corners)]
    points = IM.fromList (zip [0 ..] [V2 x y | x : y : _ <- verticesCoords frame])
    border = [(a, b) | ((VertexId a, VertexId b), Border) <- zip (edgesVertices frame) (edgesAssignment frame)]
    neighbours = M.fromListWith (++) (concat [[(a, [b]), (b, [a])] | (a, b) <- border])
    near p q = norm (p ^-^ q) <= room
    isCorner v = case (IM.lookup v points, mapMaybe (`IM.lookup` points) (M.findWithDefault [] v neighbours)) of
      (Just p, [a, b]) -> norm (b ^-^ a) <= room || abs (cross2 (b ^-^ a) (p ^-^ a)) / norm (b ^-^ a) > room
      _ -> True
    -- Each side comes out once from each end, so a side is found whichever
    -- way round the carry takes it.
    sides =
      [ (p, q)
        | (v, next) <- M.toList neighbours,
          isCorner v,
          n <- next,
          Just end <- [walk (M.size neighbours) v n],
          Just p <- [IM.lookup v points],
          Just q <- [IM.lookup end points]
      ]
    -- Along the border from a corner to the next one. The count of border
    -- vertices bounds the walk, so a border that never reaches a corner
    -- ends it.
    walk :: Int -> Int -> Int -> Maybe Int
    walk fuel from at
      | fuel <= 0 = Nothing
      | isCorner at = Just at
      | otherwise = case filter (/= from) (M.findWithDefault [] at neighbours) of
          [onward] -> walk (fuel - 1) at onward
          _ -> Nothing

-- | A core move with every name on the sheet carried: the move an author
-- would have written for the other part of the sheet. 'Left' names, in the
-- words an author writes it, a move this cannot carry yet.
carriedMove :: Carry -> Core -> Either Text Core
carriedMove carry = \case
  CoreFold sense amount l layers seed -> CoreFold sense amount <$> line l <*> pure layers <*> traverse point seed
  CorePrecrease sense l layers seed -> CorePrecrease sense <$> line l <*> pure layers <*> traverse point seed
  -- The steps an unfold names are kept: the runner reads a name inside a
  -- repeat as the copy the repeat has made.
  CoreUnfold names -> Right (CoreUnfold names)
  -- A turn-over and a rotate name the page, not the paper, and are kept as
  -- written.
  CoreTurnOver axis -> Right (CoreTurnOver axis)
  CoreRotate eighths turning -> Right (CoreRotate eighths turning)
  CoreAnchor p -> CoreAnchor <$> point p
  CoreNotModelled what -> Right (CoreNotModelled what)
  CoreExpectRefused kind inner -> CoreExpectRefused kind <$> traverse (\(CoreMove origin core) -> CoreMove origin <$> carriedMove carry core) inner
  CoreMark {} -> Left "a step that holds a \"mark\", whose copy would give its name a second time,"
  CoreRepeat {} -> Left "a step that itself holds a \"repeat\""
  CoreMacro {} -> Left "a step that holds a macro move"
  CoreContinue {} -> Left "a step that holds a \"continue\""
  CoreTogether {} -> Left "a step that holds a \"together\""
  CorePose {} -> Left "a step that holds a \"pose\""
  CoreCheckpoint {} -> Left "a step that holds a \"checkpoint\""
  where
    size = sizeOf (carryBox carry)
    corners = [(cornerAt size c, c) | c <- [minBound .. maxBound]]
    typed (u, v) = AtSheet u v
    -- The side of the box between two of its corners, if there is one.
    sideBetween a b = listToMaybe [side | side <- [minBound .. maxBound], let (c, d) = endsOf side, (c, d) == (a, b) || (c, d) == (b, a)]
    carriedSide side =
      let (a, b) = endsOf side
          (a', b') = (carryExact carry (cornerAt size a), carryExact carry (cornerAt size b))
       in case (lookup a' corners, lookup b' corners) of
            (Just c, Just d) | Just side' <- sideBetween c d -> Right side'
            _ -> Left (a', b')
    point = \case
      CornerOf corner -> let image = carryExact carry (cornerAt size corner) in Right (maybe (typed image) CornerOf (lookup image corners))
      Centre -> let image = carryExact carry (centreOf size) in Right (if image == centreOf size then Centre else typed image)
      AtSheet u v -> Right (typed (carryExact carry (u, v)))
      MidpointOf p q -> MidpointOf <$> point p <*> point q
      MidpointOfEdge side -> Right (either (typed . uncurry midway) MidpointOfEdge (carriedSide side))
      FractionAlong r p q -> FractionAlong r <$> point p <*> point q
      Meet l1 l2 -> Meet <$> line l1 <*> line l2
      EndOfCreaseOf step p -> EndOfCreaseOf step <$> point p
      -- A @let@ is written out before a run, so a name left is a mark's,
      -- which pins one point of paper and has no image with a name.
      PointNamed _ -> Left "a step that names a mark"
    line = \case
      EdgeOf side -> Right (either (\(a, b) -> Segment (typed a) (typed b)) EdgeOf (carriedSide side))
      Segment p q -> Segment <$> point p <*> point q
      Onto p q -> Onto <$> point p <*> point q
      LineOnto l1 l2 nearest -> LineOnto <$> line l1 <*> line l2 <*> traverse point nearest
      PerpendicularThrough l p -> PerpendicularThrough <$> line l <*> point p
      PointToLineThrough p l q nearest -> PointToLineThrough <$> point p <*> line l <*> point q <*> traverse point nearest
      TwoToTwo p l1 q l2 nearest -> TwoToTwo <$> point p <*> line l1 <*> point q <*> line l2 <*> traverse point nearest
      PointToLinePerpendicular p l1 l2 -> PointToLinePerpendicular <$> point p <*> line l1 <*> line l2
      PointToLine p l -> PointToLine <$> point p <*> line l
      ExistingCrease p q -> ExistingCrease <$> point p <*> point q
      HingeOf step -> Right (HingeOf step)
      CreaseOf step -> Right (CreaseOf step)
      -- The checker refuses a model line under a mirror or a turn
      -- ('Senbazuru.Sequence.Error.UsesModelCoordinates').
      ModelSegment _ _ -> Left "a step that holds a \"model\" line"
      LineNamed name -> Right (LineNamed name)

-- | A carried move as its author would have written it, for the moves whose
-- words the carry changes: a fold, a pre-crease and an anchor. A record
-- keeps it ('Senbazuru.Sequence.Record.recordOrigin'), so that a report
-- quotes the fold the copy made, and a page reads its sense. 'Nothing' for
-- the rest, which are written as the original was.
writtenAs :: Core -> Maybe Move
writtenAs = \case
  CoreFold sense amount l layers seed -> Just (Fold sense amount l layers seed)
  CorePrecrease sense l layers seed -> Just (FoldAndUnfold sense l layers seed)
  CoreAnchor p -> Just (Anchor p)
  _ -> Nothing

-- | The creases a record's move folded, those it turned about and those it
-- drew, as stretches on the sheet in material coordinates: each with its
-- letter after the move and its change of angle, in millionths of a degree.
-- A move that turned no paper folded none. The @Double@ is the sheet's
-- tolerance.
foldedCreases :: Double -> MoveRecord -> [((V2, V2), (Assignment, Integer))]
foldedCreases room record = [((a, b), key) | (a, b, key, _) <- joinedAlong room [(p, q, keyOf e, [e]) | e <- folded, Just (p, q) <- [endsAt e]]]
  where
    before = recordBefore record
    material = IM.fromList (zip [0 ..] [sampleMaterial s | s <- surfaceSamples before])
    ends = IM.fromList (zip [0 ..] (edgesVertices (surfaceFrame before)))
    letters = IM.fromList (zip [0 ..] (edgesAssignment (surfaceFrame (recordAfter record))))
    (anglesBefore, anglesAfter) = recordAngles record
    changes = IM.fromList (zip [0 ..] (zipWith (-) anglesAfter anglesBefore))
    folded = nub (concatMap snd (recordHinge record) ++ concat [es | (_, es, _) <- recordNewCreases record])
    endsAt (EdgeId e) = do
      (VertexId a, VertexId b) <- IM.lookup e ends
      (,) <$> IM.lookup a material <*> IM.lookup b material
    keyOf (EdgeId e) = (IM.findWithDefault Unassigned e letters, round (1e6 * IM.findWithDefault 0 e changes))

-- | What the copy of a move did that the original did not, or the other way
-- about: 'Nothing' if the creases the copy's records folded are the carry's
-- image of the creases the original's folded, letter for letter and change
-- for change. Without a carry, for a plain @repeat@, the image of a crease
-- is itself. The points of the answer are in sheet lengths.
notRepeated :: Box -> Double -> Maybe Carry -> [MoveRecord] -> [MoveRecord] -> Maybe RepeatAsymmetry
notRepeated box room carry originals copies =
  listToMaybe $
    [CreaseNotCarried (said was) (said image) | (was, image, key) <- wanted, not (any (matches (image, key)) made)]
      ++ [CreaseNotAnImage (said crease) | (crease, key) <- made, not (any (\(_, image, key') -> matches (image, key') (crease, key)) wanted)]
  where
    carried = maybe id carryPoint carry
    wanted = [((a, b), (carried a, carried b), key) | ((a, b), key) <- concatMap (foldedCreases room) originals]
    made = concatMap (foldedCreases room) copies
    said (a, b) = (inSheetLengths box a, inSheetLengths box b)
    near p q = norm (p ^-^ q) <= room
    matches ((a, b), key) ((c, d), key') = key == key' && ((near a c && near b d) || (near a d && near b c))

-- | Stretches that are one stretch on the sheet, joined: each from one end
-- to the other, with what its pieces carried, in order along it. A stretch
-- is two ends, a key and a list.
--
-- Two stretches are one when they have one key, lie along one line, and meet
-- end to end, all within the tolerance given. Meeting end to end is not
-- enough, and "Senbazuru.Sequence.Run"'s @creasesOf@ says why.
joinedAlong :: (Eq k) => Double -> [(V2, V2, k, [e])] -> [(V2, V2, k, [e])]
joinedAlong room = mapMaybe whole . foldr place []
  where
    place piece groups = case partition (any (continues piece)) groups of
      (meeting, apart) -> (piece : concat meeting) : apart
    continues (a, b, key, _) (c, d, key', _) =
      key == key'
        && or [norm (p ^-^ q) <= room | p <- [a, b], q <- [c, d]]
        && all (\p -> distanceToLine (a, b) p <= room) [c, d]
    distanceToLine (p, q) x = abs (cross2 (q ^-^ p) (x ^-^ p)) / norm (q ^-^ p)
    -- A group's pieces lie along one line, so they are put in order along
    -- the first one's direction, and the whole runs from the first end to
    -- the last.
    whole group = case group of
      (from, to, key, _) : _ ->
        let along x = dot (x ^-^ from) (to ^-^ from)
            forwards (a, b, k, es) = if along b < along a then (b, a, k, reverse es) else (a, b, k, es)
            ordered = sortOn (\(a, _, _, _) -> along a) (map forwards group)
            ends = concat [[a, b] | (a, b, _, _) <- ordered]
         in Just (minimumBy (comparing along) ends, maximumBy (comparing along) ends, key, concat [es | (_, _, _, es) <- ordered])
      [] -> Nothing
