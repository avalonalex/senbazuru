-- |
-- Module      : Senbazuru.Diagram.Fan
-- Description : Whether a fanned figure is fit to draw at a page's scale.
--
-- A /fanned/ figure (docs\/glossary.md) draws each corner of a flat-folded
-- model toward the page's lower left by a fixed length for each sheet lying
-- over it. The length is in page units, and the figure is whatever size its
-- page makes it. So the same figure is drawn well on one page and badly on
-- another: nine page units, the most a corner moves, is nothing beside a
-- face a hundred units across, and on a face five units across it carries
-- one corner clean past the others. The face is then drawn /inside out/,
-- its outline running the other way round, which shows the paper's mirror
-- image and, in a 'FanFill', cuts a hole where it overlaps its neighbours;
-- or its outline /crosses itself/.
--
-- Nothing that makes a fanned figure can know this, because nothing that
-- makes a figure knows the page it will go on: one page of steps has one
-- scale, chosen from all its figures together, after they are drawn. This
-- module is the question asked afterwards. 'fanFaults' counts the faces of
-- a finished drawing that are inside out or crossed at a scale, and
-- 'withoutFaultyFans' swaps each figure that has any for its unfanned twin.
-- docs\/notes\/fan-faults.md has the measurements that say this is the
-- guard to have: a whole figure at a time, because one face drawn unfanned
-- among fanned neighbours parts from them at every corner they share.
--
-- It reads a finished 'Diagram', and a 'Page' for its scale, and nothing of
-- the paper, which is why it is here and not beside the code that fans. __Every ring of a 'FanFill' is taken to be one
-- face.__ That is how "Senbazuru.Render.CreasePattern" writes them, and it
-- is what makes a ring's winding mean anything: a ring that merged two
-- faces could turn inside out in part.
module Senbazuru.Diagram.Fan
  ( FanFaults (..),
    fanFaults,
    fanFaultsOn,
    isFanned,
    withoutFaultyFans,
  )
where

import Data.Maybe (isJust)
import Senbazuru.Diagram (Diagram (..), Fan (..), FanPoint (..), Shape (..))
import Senbazuru.Diagram.Page (Page, pageTransform)
import Senbazuru.Geometry (Transform (..), V2 (..), norm, (^-^))
import Senbazuru.Geometry.Polygon (collinearOverlap, segmentsCross, signedArea)
import Senbazuru.Geometry.VectorSpace ((^+^))

-- | How many faces of a fanned drawing come out wrong at a scale.
data FanFaults = FanFaults
  { -- | Faces whose fanned outline runs the other way round from the outline
    -- where the paper lies, and does not cross itself.
    fanInsideOut :: !Int,
    -- | Faces whose fanned outline crosses itself, or folds back along
    -- itself. Counted here and not as inside out, since which way a crossed
    -- outline runs means nothing.
    fanCrossed :: !Int
  }
  deriving stock (Eq, Show)

-- | The faults of a drawing at a scale: page units for each model unit, the
-- one number a page's transform multiplies a figure by.
--
-- A face is judged in page axes, where @y@ grows downwards: its outline
-- where the paper lies, each corner scaled, against the same outline with
-- each corner's own move added. Corners that land within a hair of the one
-- before are one corner, so a face folded to nothing is not called crossed,
-- and a face left with fewer than three is neither fault: it is a line, and
-- draws as one.
fanFaults :: Double -> Diagram -> FanFaults
fanFaults scale d =
  FanFaults
    { fanInsideOut = length [() | InsideOut <- outlines],
      fanCrossed = length [() | Crossed <- outlines]
    }
  where
    outlines = [outline ring | Fanned (FanFill _ rings) <- diagramShapes d, ring <- rings]
    -- A billionth of the largest coordinate on the page, and never less than
    -- a billionth of a page unit.
    hair = 1e-9 * maximum (1 : [abs c | Fanned fan <- diagramShapes d, FanPoint (V2 x y) _ <- points fan, c <- [scale * x, scale * y]])
    points = \case
      FanLine _ ps -> ps
      FanFill _ rings -> concat rings
    onPage (V2 x y) = V2 (scale * x) (negate (scale * y))
    outline ring
      | length moved < 3 = Sound
      | crosses hair moved = Crossed
      | signedArea moved * signedArea lying < 0 = InsideOut
      | otherwise = Sound
      where
        lying = [onPage p | FanPoint p _ <- ring]
        moved = withoutRepeats hair [onPage p ^+^ by | FanPoint p by <- ring]

data Outline = Sound | InsideOut | Crossed

-- | Consecutive points within the tolerance are one point, the last and the
-- first included.
withoutRepeats :: Double -> [V2] -> [V2]
withoutRepeats tolerance = closeUp . go
  where
    go (a : b : rest)
      | norm (b ^-^ a) <= tolerance = go (a : rest)
      | otherwise = a : go (b : rest)
    go rest = rest
    closeUp ps = case (ps, reverse ps) of
      (a : _ : _, z : others) | norm (z ^-^ a) <= tolerance -> reverse others
      _ -> ps

-- | Two sides of a ring cross, or lie along one line over more than the
-- tolerance, which is how a side folded back along its neighbour shows:
-- 'segmentsCross' cannot see that, since the two never straddle each other.
crosses :: Double -> [V2] -> Bool
crosses tolerance ring =
  or
    [ apart || overlapping
      | (i, e1) <- sides,
        (j, e2) <- sides,
        i < j,
        let adjacent = j == i + 1 || (i == 0 && j == n - 1)
            apart = not adjacent && segmentsCross tolerance e1 e2
            overlapping = isJust (collinearOverlap tolerance e1 e2)
    ]
  where
    sides = zip [0 :: Int ..] (zip ring (drop 1 ring <> take 1 ring))
    n = length sides

-- | 'fanFaults' at the scale a page draws the diagram at: the question for
-- whoever holds a finished page, a single figure or a grid of them. The
-- scale is the renderer's own ('pageTransform'), so the answer is about the
-- picture that will be written.
fanFaultsOn :: Page -> Diagram -> FanFaults
fanFaultsOn page d = fanFaults (abs scale) d
  where
    V2 scale _ = tScale (pageTransform page d)

-- | Whether a drawing has any fanned paper in it.
isFanned :: Diagram -> Bool
isFanned d = not (null [() | Fanned _ <- diagramShapes d])

-- | Each fanned figure, or its unfanned twin where the fanned one has a face
-- inside out or crossed at the scale: the guard of
-- docs\/notes\/fan-faults.md, for whoever has just learned a page's scale.
--
-- The two lists are the same figures drawn twice, by a fanning theme and by
-- the same theme laid flat, in the same order. A fanned figure and its twin
-- have the same extent, since a drawing's extent is its paper's and a fan
-- moves none, so a page laid out for one list fits any mix of the two and
-- the scale asked about is the scale drawn at. Extra figures in either list
-- are dropped, as 'zip' drops them.
withoutFaultyFans :: Double -> [(Diagram, a)] -> [(Diagram, a)] -> [(Diagram, a)]
withoutFaultyFans scale = zipWith choose
  where
    choose fannedFigure@(d, _) plain
      | fanFaults scale d == FanFaults 0 0 = fannedFigure
      | otherwise = plain
