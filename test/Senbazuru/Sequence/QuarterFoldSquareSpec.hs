-- | Quarter-fold test 2 (PRDs\/09-testing-and-acceptance.md, §2.3): a plain
-- square folded in half and in half again, run from
-- @test\/fixtures\/quarter-fold-square.foldseq@ and compared, state by state,
-- with @examples\/quarter-fold-steps.fold@, the same model folded by hand.
--
-- __Why this is not test 1 again.__ Test 1 ("Senbazuru.Sequence.WriteSpec")
-- starts from the fixture's own creases, so its frames match the fixture's
-- index by index. A run from a bare square has no creases to start from: each
-- crease appears in the state of the fold that makes it, so the run's states
-- have 4, then 6, then 9 vertices where the fixture has 9 throughout, and the
-- ids that are there are numbered differently. Nothing can be compared by
-- index.
--
-- __So the two are compared by which piece of paper each thing is.__ Every
-- vertex has a /material coordinate/: where it is on the unfolded sheet. The
-- fixture's are its key frame's coordinates, a flat unit square; a written
-- state carries its own in @senbazuru:material_coords@. Rules T1 to T5 below
-- are 09 §2.3's, each a question asked through material coordinates.
--
-- __The second fold is the point.__ It creases both layers of the folded
-- half, which no run could do before the runner creased folded paper. On the
-- layer lying top side down the crease is written with the other letter from
-- the one the reader sees folded. So state 2's four creases read M, M, V, M.
-- Two of the mountains are step 1's crease, which step 2 cut in two at the
-- centre. The other two letters are step 2's: the valley the author wrote, on
-- the layer that stays, and a mountain on the layer step 1 turned over.
--
-- __The rules are tested too.__ A rule that never fails holds nothing, so
-- each has a written state changed by hand that it, and only it where that is
-- possible, refuses.
module Senbazuru.Sequence.QuarterFoldSquareSpec (spec) where

import Control.Monad (forM_)
import Data.Aeson (Result (..), fromJSON)
import Data.Aeson.KeyMap qualified as KM
import Data.List (nub, sort, sortOn)
import Data.Map.Strict qualified as M
import Data.Ord (Down (..))
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Senbazuru.Diagram.Layout (defaultGrid)
import Senbazuru.Diagram.Page (FittedPage (..), Height (..), Page (..), defaultPage)
import Senbazuru.Diagram.Style (defaultTheme)
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.Polygon (distanceOutside, distanceToSegment)
import Senbazuru.Geometry.V3 (V3 (..), modelSpan)
import Senbazuru.Origami.Stacking (defaultBudget)
import Senbazuru.Render.Camera (defaultView)
import Senbazuru.Render.Sequence (runPage)
import Senbazuru.Render.Svg (renderSvg)
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (SequenceError)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (Run (..))
import Senbazuru.Sequence.Run (defaultRunSettings, runSequence)
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import Test.Golden (goldenText)
import Test.Hspec
import Test.SequenceExamples (quarterFold)

spec :: Spec
spec = describe "test 2: the quarter fold from a plain square" . beforeAll build $ do
  -- Red if the source's second step were refused, as it was before the
  -- runner creased folded paper, and as it is when the runner is made to
  -- choose one of the two layers: every item here then fails, this one first.
  it "writes three states of 4, 6 and 9 vertices, 4, 7 and 12 edges, 1, 2 and 4 faces" $ \t ->
    map counts (tFrames t) `shouldBe` [(4, 4, 1), (6, 7, 2), (9, 12, 4)]

  -- T1 to T5, on what the runner wrote. Red on any of the changes the items
  -- under "the rules refuse" make by hand, and on the source with its
  -- second fold written behind, which a later item runs.
  it "keeps rules T1 to T5 in every state" $ \t ->
    forM_ (zip3 [0 :: Int ..] (tFixture t) (tStates t)) $ \(k, theirs, ours) ->
      (k, broken (tHair t) theirs ours) `shouldBe` (k, [])

  -- T4 asks about the fixture vertices no written vertex stands on. Were
  -- there none it would hold of anything, so this says how many it asked
  -- about: the four midpoints and the centre on the bare sheet, three of them
  -- once the first crease has two, and none at the end. Red if a crease
  -- were drawn a step early: test 1's states, below, leave T4 nothing.
  it "has 5, 3 and 0 fixture vertices that T4 must place" $ \t ->
    [length (unmatched (tHair t) theirs ours) | (theirs, ours) <- zip (tFixture t) (tStates t)] `shouldBe` [5, 3, 0]

  -- The second fold seen from the paper: the layer that stays is creased as
  -- written, a valley, and the layer step 1 turned over as a mountain. Each
  -- crease is named by its two ends on the sheet. Red if "in front" were read as
  -- "behind", which swaps the letters on y = 1/2; if the letters were written
  -- with mountain and valley exchanged.
  it "creases the layer lying top side down as a mountain, at step 2" $ \t -> do
    (_, final) <- stateAt t 2
    creases final
      `shouldBe` [ ((V2 0 0.5, V2 0.5 0.5), Mountain, -180),
                   ((V2 0.5 0, V2 0.5 0.5), Mountain, -180),
                   ((V2 0.5 0.5, V2 0.5 1), Mountain, -180),
                   ((V2 0.5 0.5, V2 1 0.5), Valley, 180)
                 ]

  -- The state rule's other half, as test 1 has it. Red if a folded state
  -- were called a crease pattern.
  it "calls the flat sheet a crease pattern and the folded states folded forms" $ \t ->
    map frameClasses (tFrames t) `shouldBe` [["creasePattern"], ["foldedForm"], ["foldedForm"]]

  -- D6's prefix rule, through a fold that creases folded paper: a state's
  -- vertices are the first of the next state's, on the same paper. Red if
  -- creasing through the layers renumbered the vertices it found, as it
  -- renumbers faces.
  it "keeps each state's vertices as the first of the next state's" $ \t ->
    forM_ (zip (tStates t) (drop 1 (tStates t))) $ \(earlier, later) ->
      take (length (sMaterial earlier)) (sMaterial later) `shouldBe` sMaterial earlier

  -- The same source with its second fold written the other way is a
  -- different model: the top half goes behind, so every angle on y = 1/2 is
  -- the fixture's with its sign changed, and so is each letter there. The
  -- paper lands on the same square of the page either way, which is why T3
  -- holds: it reads coordinates, and the two models differ only in which
  -- layer is nearer. Red, with the item on state 2's creases, if the rules
  -- stopped reading angles, or the run stopped reading the sense.
  it "refuses the same run with its second fold written behind, by T1 and T5" $ \t -> do
    let changed = T.replace "fold in front edge north" "fold behind edge north" (tSource t)
    changed `shouldNotBe` tSource t
    behind <- right (written (tSheets t) changed) >>= mapM writtenState
    zipWith (rules t) (tFixture t) behind `shouldBe` [[], [], [T1, T5]]

  -- Test 1's written states pass the same rules, as they should: they are
  -- the fixture's own crease pattern with the flat creases lettered F. So
  -- T1 to T5 alone do not tell a crease made at its step from one drawn flat
  -- a step early; the counts in the first item do, and T4 has nothing to
  -- place. That is by decision (owner decision 95, PRDs\/decisions.md): the
  -- counts are the check, and there is no sixth rule, since "no written
  -- crease is flat" is false of a correct run with a pre-crease or an unfold.
  -- Red if a rule were tightened to refuse a flat crease drawn early.
  it "passes test 1's written states too, which the rules tell from these only by their counts" $ \t -> do
    theirs <- right (checkSequence quarterFold >>= runSequence defaultRunSettings (tSheets t) . elaborate >>= writeSequence noFileHeader)
    ours <- mapM writtenState (otherFrames theirs)
    zipWith (rules t) (tFixture t) ours `shouldBe` [[], [], []]
    [length (unmatched (tHair t) fixed state) | (fixed, state) <- zip (tFixture t) ours] `shouldBe` [0, 0, 0]
    map counts (otherFrames theirs) `shouldBe` replicate 3 (9, 12, 4)

  -- Test 2's page (09 §2.3): the page `run -o x.svg` writes of this source,
  -- at run's defaults, so the bytes are the CLI's. Read rasterised. Figure 1
  -- is the whole square with a mountain line up the middle and an arrow from
  -- the left half to the right with a hollow half head, since the half goes
  -- behind. Figure 2 is the half sheet, a valley line across it and a
  -- solid-headed arrow from the top half down. Figure 3 is the quarter, half
  -- of figure 1's width and height. Below each is its step's caption, and
  -- below figure 3 the closing. Red if a fold lost its line or its arrow, a head
  -- were the other kind, or the folded figures were drawn at figure 1's
  -- size.
  --
  -- Figures 2 and 3 are flat-folded, two layers and four drawn as one
  -- outline. M3's S40 (#644) fans such figures by default; this page is
  -- then the one `--no-fan` writes, as S40 keeps blintz-sequence-steps.svg.
  it "draws quarter-fold-square-steps.svg, the page run writes" $ \t -> do
    let run = tRun t
    fitted <- either (fail . T.unpack . explain) pure (runPage defaultTheme defaultBudget (defaultGrid defaultTheme) defaultView HeightToFit defaultPage {pageTitle = runTitle run} run) >>= maybe (fail "no page") pure
    goldenText "test/golden/quarter-fold-square-steps.svg" (renderSvg (fittedPage fitted) (fittedDiagram fitted))

  -- Each item changes one written state by hand and names the rules that
  -- then fail. 09 §2.3's "red when" column, on the runner's own output.
  describe "the rules refuse" $ do
    -- Step 2 creasing only the layer that stays: the west half's crease
    -- along y = 1/2 is gone, the border it cut is one edge again, and the
    -- two faces it parted are one. T1, since the fixture's edge there turns
    -- by -180 inside no written edge. T4 too, since the fixture's vertex at
    -- (0, 1/2) is now placed by a face that is no longer rigid.
    it "step 2 creasing only one layer (T1, T4)" $ \t -> do
      (theirs, ours) <- stateAt t 2
      sEdges ours `shouldBe` [(0, 5), (5, 1), (1, 6), (6, 2), (2, 4), (4, 3), (3, 8), (8, 0), (4, 7), (7, 5), (6, 7), (8, 7)]
      sFaces ours `shouldBe` [[5, 1, 6, 7], [0, 5, 7, 8], [6, 2, 4, 7], [4, 3, 8, 7]]
      let keep = [0, 1, 2, 3, 4, 5, 8, 9, 10] :: [Int]
          oneLayer =
            ours
              { sMaterial = take 8 (sMaterial ours),
                sPlaced = take 8 (sPlaced ours),
                sEdges = [e | (i, e) <- zip [0 ..] (sEdges ours), i `elem` keep] <> [(3, 0)],
                sAngles = [a | (i, a) <- zip [0 ..] (sAngles ours), i `elem` keep] <> [0],
                sLetters = [l | (i, l) <- zip [0 ..] (sLetters ours), i `elem` keep] <> [Border],
                sFaces = [[5, 1, 6, 7], [6, 2, 4, 7], [0, 5, 7, 4, 3]]
              }
      (length (sMaterial oneLayer), length (sEdges oneLayer)) `shouldBe` (8, 10)
      rules t theirs oneLayer `shouldBe` [T1, T4]

    -- A crease turned the wrong way, which the letter alone would not show.
    it "a crease at the wrong angle (T1)" $ \t -> do
      (theirs, ours) <- stateAt t 1
      rules t theirs ours {sAngles = map negate (sAngles ours)} `shouldBe` [T1]

    -- A pre-crease along the diagonal from (0, 0) to the centre, flat and
    -- lettered F: a written edge where the fixture has none.
    it "a crease the fixture does not have (T2)" $ \t -> do
      (theirs, ours) <- stateAt t 1
      let n = length (sMaterial ours)
          diagonal =
            ours
              { sMaterial = sMaterial ours <> [V2 0.5 0.5],
                sPlaced = sPlaced ours <> [V3 0.5 0.5 0],
                sEdges = sEdges ours <> [(0, n)],
                sAngles = sAngles ours <> [0],
                sLetters = sLetters ours <> [Flat]
              }
      rules t theirs diagonal `shouldBe` [T2]

    -- A vertex at (1/4, 1/4) on the sheet, where the fixture has none.
    it "a vertex off the fixture's grid (T3)" $ \t -> do
      (theirs, ours) <- stateAt t 2
      rules t theirs ours {sMaterial = sMaterial ours <> [V2 0.25 0.25], sPlaced = sPlaced ours <> [V3 0.75 0.25 0]} `shouldBe` [T3]

    -- A corner a thousandth of the tolerance's reach away is still there;
    -- a thousand times past it is misplaced.
    it "a vertex a billionth of the sheet out of place, and not one within the tolerance (T3)" $ \t -> do
      (theirs, ours) <- stateAt t 2
      let lifted by = ours {sPlaced = [if i == (2 :: Int) then V3 x y (z + by) else p | (i, p@(V3 x y z)) <- zip [0 ..] (sPlaced ours)]}
      rules t theirs (lifted 1e-9) `shouldBe` [T3]
      rules t theirs (lifted 1e-15) `shouldBe` []

    -- The folded state's vertices and edges with the unfolded sheet's one
    -- face: paper said to be one flat piece and placed as two layers. Only
    -- T4 reads faces.
    it "an uncreased region placed as if creased (T4)" $ \t -> do
      (theirs, ours) <- stateAt t 1
      rules t theirs ours {sFaces = [[0, 1, 2, 3]]} `shouldBe` [T4]

    -- The crease keeps its angle and is written as what the author meant
    -- rather than what the paper is.
    it "a mountain lettered as a valley (T5)" $ \t -> do
      (theirs, ours) <- stateAt t 1
      rules t theirs ours {sLetters = [if l == Mountain then Valley else l | l <- sLetters ours]} `shouldBe` [T5]

    -- A face of two corners places nothing: its place is not a number,
    -- which compares false with everything, so a rule asking "further than
    -- the tolerance" would pass it.
    it "a face of no area over a vertex it has to place (T4)" $ \t -> do
      (theirs, ours) <- stateAt t 1
      rules t theirs ours {sFaces = sFaces ours <> [[1, 2]]} `shouldBe` [T4]

    -- A border the run did not write passes T2, which reads written edges,
    -- so T1 has to ask for it: a fixture edge may be inside no written edge
    -- only if it is a crease.
    it "a border left out (T1)" $ \t -> do
      (theirs, ours) <- stateAt t 0
      rules t theirs ours {sEdges = drop 1 (sEdges ours), sAngles = drop 1 (sAngles ours), sLetters = drop 1 (sLetters ours)} `shouldBe` [T1]
  where
    counts frame = (length (verticesCoords frame), length (edgesVertices frame), length (facesVertices frame))
    rules t theirs ours = nub (map fst (broken (tHair t) theirs ours))
    stateAt t k = case drop k (zip (tFixture t) (tStates t)) of
      pair : _ -> pure pair
      [] -> fail ("no state " <> show (k :: Int))

-- | What every item reads: the source and its run, and the fixture's three
-- states. Built in 'beforeAll' and not with @runIO@, so that a run that is
-- refused fails these items and not the whole test program before it starts.
data TestTwo = TestTwo
  { tSource :: Text,
    -- | The one sheet a source here can name: test 1's.
    tSheets :: M.Map FilePath FoldFile,
    -- | The fixture's states 0, 1 and 2.
    tFixture :: [State],
    -- | The states the run wrote, as frames and by material.
    tFrames :: [Frame],
    tStates :: [State],
    -- | The run itself, which the page is drawn from.
    tRun :: Run,
    -- | 09's tolerance, a length: 1e-12 of the sheet's span, which is 1.
    tHair :: Double
  }

build :: IO TestTwo
build = do
  fixtureFile <- loadFoldFile "examples/quarter-fold-steps.fold" >>= either (fail . show) pure
  source <- TIO.readFile "test/fixtures/quarter-fold-square.foldseq"
  let sheets = M.singleton "examples/quarter-fold-steps.fold" fixtureFile
      -- The fixture keeps its sheet in the key frame and its folded states
      -- after it; all three have the key frame's flat coordinates as their
      -- material coordinates.
      flat = keyFrame fixtureFile
  run <- right (ran sheets source)
  frames <- right (otherFrames <$> writeSequence noFileHeader run)
  fixture <- mapM (stateOf (verticesCoords flat)) (flat : otherFrames fixtureFile)
  states <- mapM writtenState frames
  pure (TestTwo source sheets fixture frames states run (1e-12 * modelSpan (concatMap sPlaced (take 1 fixture))))

-- | A source's run, as the states of the file it writes.
written :: M.Map FilePath FoldFile -> Text -> Either SequenceError [Frame]
written sheets text = ran sheets text >>= fmap otherFrames . writeSequence noFileHeader

-- | A source's run.
ran :: M.Map FilePath FoldFile -> Text -> Either SequenceError Run
ran sheets text = parseSequence "quarter-fold-square.foldseq" text >>= checkSequence >>= runSequence defaultRunSettings sheets . elaborate

-- | One state of the fixture or of the written file, with ids as plain
-- numbers: where each vertex is on the unfolded sheet and where it is now,
-- and each edge's ends, angle and letter. The fixture's states share one list
-- of material coordinates; a written state brings its own.
data State = State
  { sMaterial :: [V2],
    sPlaced :: [V3],
    sEdges :: [(Int, Int)],
    sAngles :: [Double],
    sLetters :: [Assignment],
    sFaces :: [[Int]]
  }

-- | 09 §2.3's rules.
data Rule = T1 | T2 | T3 | T4 | T5
  deriving stock (Eq, Ord, Show)

-- | Every way the written state breaks the rules against the fixture's
-- state, each with the edge or vertex it is about. Empty when all five hold.
-- The first argument is the tolerance, a length: 1e-12 of the sheet's span.
broken :: Double -> State -> State -> [(Rule, String)]
broken hair theirs ours = sort (t1 <> t2 <> t3 <> t4 <> t5)
  where
    segment state (a, b) = (sMaterial state !! a, sMaterial state !! b)
    fixtureEdges = zip3 [0 :: Int ..] (map (segment theirs) (sEdges theirs)) (zip (sAngles theirs) (sLetters theirs))
    writtenEdges = zip3 [0 :: Int ..] (map (segment ours) (sEdges ours)) (zip (sAngles ours) (sLetters ours))
    -- A fixture edge is inside a written edge when both its ends are on it.
    inside (a, b) whole = distanceToSegment whole a <= hair && distanceToSegment whole b <= hair
    -- T1: each fixture edge lies inside exactly one written edge, which has
    -- its angle; or inside none, and is a crease at angle 0, one not made
    -- yet. A border is never "not made yet".
    t1 =
      [ (T1, "fixture edge " <> show i <> " is inside written edges " <> show (map fst holders))
        | (i, piece, (angle, letter)) <- fixtureEdges,
          let holders = [(j, turned) | (j, whole, (turned, _)) <- writtenEdges, inside piece whole],
          not (map snd holders == [angle] || (null holders && angle == 0 && letter /= Border))
      ]
    -- T2: the fixture edges inside a written edge cover it.
    t2 =
      [ (T2, "written edge " <> show j <> " is covered for " <> show covered <> " of " <> show (len whole))
        | (j, whole, _) <- writtenEdges,
          let covered = sum [len piece | (_, piece, _) <- fixtureEdges, inside piece whole],
          not (within (abs (covered - len whole)))
      ]
    -- T3: each written vertex is one fixture vertex's paper, where the
    -- fixture has it.
    t3 =
      [ (T3, "written vertex " <> show v <> " is fixture vertices " <> show (map fst same))
        | (v, m, p) <- zip3 [0 :: Int ..] (sMaterial ours) (sPlaced ours),
          let same = [(u, q) | (u, n, q) <- zip3 [0 :: Int ..] (sMaterial theirs) (sPlaced theirs), gap2 m n <= hair],
          not (length same == 1 && all (\(_, q) -> gap3 p q <= hair) same)
      ]
    -- T4: every other fixture vertex is where the written faces holding its
    -- paper put it. A point on a written edge is in the faces either side,
    -- and each must agree. Asked as "not within", here and in T2, so that a
    -- place that is not a number, which a face of no area gives, fails.
    t4 =
      [ (T4, "fixture vertex " <> show u <> " is placed at " <> show places)
        | (u, n, q) <- unmatched hair theirs ours,
          let places = [place face n | face <- sFaces ours, distanceOutside (map (sMaterial ours !!) face) n <= hair],
          null places || not (all (within . gap3 q) places)
      ]
    -- A face is rigid, so three of its corners place every point of it: the
    -- point is the first corner plus s of the way to the second and t of the
    -- way to the third, on the sheet and so in space. The three chosen span
    -- the largest triangle, so that they are never in a line.
    place face (V2 x y) = case sortOn (Down . abs . area) [(a, b, c) | a <- face, b <- face, a < b, c <- face, b < c] of
      [] -> V3 (0 / 0) (0 / 0) (0 / 0)
      corners@(a, b, c) : _ ->
        let V2 ax ay = sMaterial ours !! a
            V2 bx by = sMaterial ours !! b
            V2 cx cy = sMaterial ours !! c
            twice = area corners
            s = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / twice
            t = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / twice
            V3 px py pz = sPlaced ours !! a
            V3 qx qy qz = sPlaced ours !! b
            V3 rx ry rz = sPlaced ours !! c
         in V3 (px + s * (qx - px) + t * (rx - px)) (py + s * (qy - py) + t * (ry - py)) (pz + s * (qz - pz) + t * (rz - pz))
    -- Twice a triangle's area on the sheet, signed: positive when its
    -- corners run anticlockwise. 'place' divides by it, sign and all, and
    -- takes the triangle where it is largest either way, so one of no area
    -- is chosen only when the face has no other.
    area (a, b, c) =
      let V2 ax ay = sMaterial ours !! a
          V2 bx by = sMaterial ours !! b
          V2 cx cy = sMaterial ours !! c
       in (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
    -- T5: a written edge has the letter the state rule gives each fixture
    -- edge inside it.
    t5 =
      [ (T5, "written edge " <> show j <> " is " <> show lettered <> " over fixture edge " <> show i)
        | (j, whole, (_, lettered)) <- writtenEdges,
          (i, piece, (angle, letter)) <- fixtureEdges,
          inside piece whole,
          atAngle letter angle /= lettered
      ]
    -- The state rule, written out here and not called from the library,
    -- which is what wrote the letters being checked: a border stays a
    -- border, and any other edge is a mountain turned below zero, a valley
    -- above it and flat at it. The fixture's angles are 0 and 180 either
    -- way, so the rule's band about zero is not needed.
    atAngle letter angle
      | letter == Border = Border
      | angle < 0 = Mountain
      | angle > 0 = Valley
      | otherwise = Flat
    len (a, b) = gap2 a b
    -- False of a distance that is not a number, which is the point: see T4.
    within gap = gap <= hair

-- | The fixture's vertices that no written vertex stands on, each with its
-- material coordinate and the fixture's position for it.
unmatched :: Double -> State -> State -> [(Int, V2, V3)]
unmatched hair theirs ours =
  [ (u, n, q)
    | (u, n, q) <- zip3 [0 ..] (sMaterial theirs) (sPlaced theirs),
      all (\m -> gap2 m n > hair) (sMaterial ours)
  ]

gap2 :: V2 -> V2 -> Double
gap2 (V2 ax ay) (V2 bx by) = sqrt ((ax - bx) ^ (2 :: Int) + (ay - by) ^ (2 :: Int))

gap3 :: V3 -> V3 -> Double
gap3 (V3 ax ay az) (V3 bx by bz) = sqrt ((ax - bx) ^ (2 :: Int) + (ay - by) ^ (2 :: Int) + (az - bz) ^ (2 :: Int))

-- | A state's creases, each as its two ends on the sheet, the lesser first,
-- with its letter and angle, in order of their ends.
creases :: State -> [((V2, V2), Assignment, Double)]
creases state =
  sortOn
    (\((V2 ax ay, V2 bx by), _, _) -> (ax, ay, bx, by))
    [ (if key a <= key b then (a, b) else (b, a), letter, angle)
      | ((v, w), letter, angle) <- zip3 (sEdges state) (sLetters state) (sAngles state),
        letter /= Border,
        let a = sMaterial state !! v,
        let b = sMaterial state !! w
    ]
  where
    key (V2 x y) = (x, y)

-- | A frame as a 'State', given its vertices' material coordinates as the
-- file writes them, @[x, y]@ each.
stateOf :: [[Double]] -> Frame -> IO State
stateOf material frame = do
  onSheet <- mapM point2 material
  placed <- mapM point3 (verticesCoords frame)
  pure
    State
      { sMaterial = onSheet,
        sPlaced = placed,
        sEdges = [(unVertexId a, unVertexId b) | (a, b) <- edgesVertices frame],
        sAngles = edgesFoldAngle frame,
        sLetters = edgesAssignment frame,
        sFaces = map (map unVertexId) (facesVertices frame)
      }
  where
    point2 [x, y] = pure (V2 x y)
    point2 other = fail ("a material coordinate that is not [x, y]: " <> show other)
    -- The fixture writes [x, y]; a written state [x, y, z].
    point3 [x, y] = pure (V3 x y 0)
    point3 [x, y, z] = pure (V3 x y z)
    point3 other = fail ("a vertex that is not [x, y] or [x, y, z]: " <> show other)

-- | A written state, with the material coordinates it carries.
writtenState :: Frame -> IO State
writtenState frame = case fromJSON <$> KM.lookup "senbazuru:material_coords" (frameExtras frame) of
  Just (Success material) -> stateOf material frame
  _ -> fail "a written state without material coordinates"

right :: Either SequenceError a -> IO a
right = either (fail . T.unpack . explain) pure
