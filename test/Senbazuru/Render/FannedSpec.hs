-- |
-- Tests for the fanned figure: a flat-folded model drawn with each corner of
-- its paper moved toward the page's lower left by a step for each sheet lying
-- over it (PRDs\/06-prd-step-diagrams.md §10, acceptance tests A18 to A22 and
-- A25), and for the guard that asks a finished drawing whether a page's scale
-- has turned any face inside out ("Senbazuru.Diagram.Fan").
--
-- The fixture throughout is the helmet base as its run writes it, because its
-- last state is the figure 06 works through by hand: nine vertices at four
-- places, the sheet's four corners all on the model's tip under 0, 3, 0 and 2
-- sheets. Its counts are held by "Senbazuru.Origami.VisibleSpec"; what is
-- held here is that the drawing moves each corner by its own count and by
-- nothing else.
module Senbazuru.Render.FannedSpec (spec) where

import Data.ByteString qualified as BS
import Data.List (nub, sort)
import Data.Map.Strict qualified as M
import Senbazuru.Diagram (Diagram (..), Fan (..), FanPoint (..), Shape (..), Stroke (..), diagramWithExtent)
import Senbazuru.Diagram.Fan (FanFaults (..), fanFaults, fanFaultsOn, isFanned, withoutFaultyFans)
import Senbazuru.Diagram.Layout (defaultGrid)
import Senbazuru.Diagram.Page (Page (..), defaultPage, pageTransform)
import Senbazuru.Diagram.Style (Layering (..), Notation (..), Theme (..), defaultTheme, fanMove, fanned, layerStep, towardDeeperPaper)
import Senbazuru.Fold.Load (decodeFoldFile, loadFoldFile, readSequenceText)
import Senbazuru.Fold.Query (Face (..), frameFaces)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (Box (..), Transform (..), V2 (..), norm)
import Senbazuru.Geometry.VectorSpace ((*^), (^+^))
import Senbazuru.Origami.Folding (foldFrame)
import Senbazuru.Origami.Stacking (defaultBudget, solveStacking)
import Senbazuru.Origami.Visible (EdgeSpan (..), SheetEdge (..), VisibleEdge (..), VisibleForm (..), fanCounts, visibleForm)
import Senbazuru.Render.Camera (Basis, bottomUp, defaultView, frontOn, project, topDown)
import Senbazuru.Render.CreasePattern (creasePatternFrom)
import Senbazuru.Render.Steps (silentNote, stepFigures, stepPage, stepPageOn)
import Senbazuru.Render.Svg (renderSvg)
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Run (defaultRunSettings, runSequence)
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import Test.Hspec
import Test.Slow (slow)

-- | What the fast tests draw: the helmet base's last two states, and the
-- folded thirds pinwheel and letter fold, each with the layer order
-- senbazuru works out for it.
data Models = Models
  { helmet2 :: Frame,
    helmet3 :: Frame,
    pinwheel :: Frame,
    letter :: Frame
  }

models :: IO Models
models = do
  sheet <- loadFoldFile "examples/helmet-base.fold" >>= right
  source <- readSequenceText "helmet.foldseq" >>= right
  run <- right (parseSequence "helmet.foldseq" source >>= checkSequence >>= runSequence defaultRunSettings (M.singleton "examples/helmet-base.fold" sheet) . elaborate)
  file <- right (writeSequence noFileHeader run)
  twist <- solved "thirds-pinwheel"
  letterFold <- solved "letter-fold"
  case drop 2 (otherFrames file) of
    [st2, st3] -> pure (Models st2 st3 twist letterFold)
    _ -> fail "the helmet run did not write four states"

-- | A crease-pattern fixture folded along its own angles, with the layer
-- order senbazuru works out written into it.
solved :: String -> IO Frame
solved name = do
  bytes <- BS.readFile ("test/fixtures/" <> name <> ".fold")
  file <- either (fail . ("decode failed: " <>)) pure (decodeFoldFile bytes)
  folded <- right (foldFrame (keyFrame file))
  orders <- right (solveStacking folded)
  pure folded {faceOrders = orders}

right :: (Show e) => Either e a -> IO a
right = either (fail . show) pure

fanning :: Theme
fanning = defaultTheme {themeLayers = fanned}

drawn :: Theme -> Basis -> Frame -> IO Diagram
drawn theme basis fr = right (creasePatternFrom theme defaultBudget FoldedFormNotation basis fr)

-- | A point and its move, rounded so that two computed a different way
-- compare equal: a billionth of a unit, far under anything a page shows.
type Placed = ((Integer, Integer), (Integer, Integer))

placed :: V2 -> V2 -> Placed
placed (V2 x y) (V2 dx dy) = ((r x, r y), (r dx, r dy))
  where
    r v = round (v * 1e9) :: Integer

-- | Every face of a drawing's fanned paper, as its corners where they lie and
-- their moves, sorted, so two drawings of one model compare whatever order
-- the layers were painted in.
fannedFaces :: Diagram -> [[Placed]]
fannedFaces d = sort [[placed p by | FanPoint p by <- ring] | Fanned (FanFill _ rings) <- diagramShapes d, ring <- rings]

-- | The same faces as the rule gives them: each corner where the camera sees
-- it, moved 1.5 page units toward the lower left for each sheet over its
-- vertex, counting at most 6.
expectedFaces :: Basis -> Frame -> [Int] -> IO [[Placed]]
expectedFaces basis fr counts = do
  faces <- right (frameFaces fr)
  pure (sort [[placed (project basis p) (moveBy (counts !! v)) | (VertexId v, p) <- zip (faceVertexIds f) (faceCorners f)] | f <- faces])

moveBy :: Int -> V2
moveBy count = (1.5 * fromIntegral (min 6 count)) *^ towardDeeperPaper

-- | A length in thousandths of a page unit, so a move worked out as a
-- product compares equal to the number a reader would write for it.
thousandths :: Double -> Integer
thousandths v = round (v * 1000)

spec :: Spec
spec = do
  describe "the fanning theme" $ do
    -- One constant, so a run's page and a flag asking for a fan cannot draw
    -- two fans. Red if either number moved without the other places that
    -- quote them (06 R-06-25, docs/notes/fan-faults.md) being told.
    it "is 1.5 page units for each sheet, counting at most 6" $ do
      fanned `shouldBe` FannedBy 1.5 6
      move <- maybe (fail "the fanning theme has no move") pure (fanMove fanning)
      map (thousandths . norm . move) [0, 1, 2, 6, 7, 15] `shouldBe` [0, 1500, 3000, 9000, 9000, 9000]
      move 1 `shouldBe` 1.5 *^ towardDeeperPaper

    -- Toward the lower left of a page whose y grows downwards: x negative
    -- and y positive. The sign that looks wrong and is not.
    it "moves toward the page's lower left" $ do
      move <- maybe (fail "the fanning theme has no move") pure (fanMove fanning)
      let V2 x y = move 1
      (x < 0, y > 0) `shouldBe` (True, True)

    -- A fan is not an offset view, and no theme is both.
    it "has no step between layers, and a theme that does not fan has no move" $ do
      layerStep fanning `shouldBe` Nothing
      fmap ($ 1) (fanMove defaultTheme) `shouldBe` Nothing
      fmap ($ 1) (fanMove defaultTheme {themeLayers = OffsetBy 4}) `shouldBe` Nothing

    -- A step that is not a length, or a cap that counts nothing, fans
    -- nothing, and says so the way layerStep does.
    it "refuses a step that is not a length and a cap below one" $
      [fmap ($ 1) (fanMove defaultTheme {themeLayers = FannedBy step cap}) | (step, cap) <- [(0, 6), (-1.5, 6), (0 / 0, 6), (1 / 0, 6), (1.5, 0)]]
        `shouldBe` replicate 5 Nothing

  beforeAll models $ do
    describe "a fanned figure (06 §10)" $ do
      -- A18. The helmet's last state: vertex 1, the corner under three
      -- sheets, is drawn 4.5 page units from where it lies, vertex 3 under
      -- two is drawn 3, vertices 6 and 7 under one 1.5, and the rest stay.
      -- On the state before, vertices 1, 7 and 8 move 1.5. Every face is
      -- drawn with each corner at its own vertex's move, so the two faces
      -- along a fold put its ends at one place and the fold is one line.
      -- Red if a face were moved whole, by its layer or by the least of its
      -- corners, which is what the offset view does.
      it "moves each corner by the sheets over it, and each face's corners by their own (A18)" $ \m -> do
        d3 <- drawn fanning topDown (helmet3 m)
        (fannedFaces d3 `shouldBe`) =<< expectedFaces topDown (helmet3 m) [0, 3, 0, 2, 0, 0, 1, 1, 0]
        d2 <- drawn fanning topDown (helmet2 m)
        (fannedFaces d2 `shouldBe`) =<< expectedFaces topDown (helmet2 m) [0, 1, 0, 0, 0, 0, 0, 1, 1]

      -- The counts are the library's own for the side the page shows.
      it "takes its counts from fanCounts for the side seen" $ \m ->
        sequence_
          [ do
              counts <- map snd <$> right (fanCounts fromAbove fr (faceOrders fr))
              d <- drawn fanning basis fr
              (fannedFaces d `shouldBe`) =<< expectedFaces basis fr counts
            | fr <- [helmet2 m, helmet3 m],
              (basis, fromAbove) <- [(topDown, True), (bottomUp, False)]
          ]

      -- A20. Seen from below the stack is counted from the other side: the
      -- corners buried from above are on top, and the ones on top buried.
      it "counts from the other side when seen from below (A20)" $ \m -> do
        d <- drawn fanning bottomUp (helmet3 m)
        (fannedFaces d `shouldBe`) =<< expectedFaces bottomUp (helmet3 m) [2, 0, 2, 1, 0, 0, 1, 1, 0]

      -- A19. A move is a length on the page. The same model 400 times the
      -- size is the same page, byte for byte. Red if a move were in model
      -- units, or scaled with the figure.
      it "draws the same page whatever units the model is in (A19)" $ \m -> do
        let larger fr = fr {verticesCoords = map (map (* 400)) (verticesCoords fr)}
        small <- drawn fanning topDown (helmet3 m)
        large <- drawn fanning topDown (larger (helmet3 m))
        renderSvg defaultPage large `shouldBe` renderSvg defaultPage small
        isFanned small `shouldBe` True

      -- Every line is a fanned one, and the paper is painted a layer at a
      -- time: a fill, then lines, then the next layer's fill over them. Red
      -- if the model's own lines were left where they lie while the paper
      -- under them moved, or every fill went under every line.
      it "fans every line with the paper, a layer at a time" $ \m -> do
        d <- drawn fanning topDown (helmet3 m)
        let kinds = [case s of Fanned (FanFill _ _) -> "fill"; Fanned (FanLine _ _) -> "line"; _ -> "other" | s <- diagramShapes d]
        nub kinds `shouldMatchList` ["fill" :: String, "line"]
        take 1 kinds `shouldBe` ["fill"]
        -- More than one fill, and a line before the last of them.
        length (filter (== "fill") kinds) `shouldSatisfy` (> 1)
        takeWhile (/= "fill") (reverse kinds) `shouldSatisfy` all (== "line")
        dropWhile (== "fill") (dropWhile (== "line") (dropWhile (== "fill") kinds)) `shouldSatisfy` (not . null)

      -- A stretch of the model's visible line can end partway along an edge,
      -- where nearer paper covers the rest. That end is no vertex and has no
      -- count; it moves by a mix of the moves of the edge's two ends, so it
      -- stays on the line between them. The letter fold has two such ends,
      -- where its top panel's edge crosses the panel under it, on an edge
      -- whose own ends move differently; the helmet base, which #644
      -- planned this on, has none. Red if the end took the move of the
      -- nearer vertex, or of the stretch's sheet.
      it "moves a stretch's end partway along an edge by a mix of the edge's ends' moves" $ \m -> do
        let fr = letter m
        counts <- map snd <$> right (fanCounts True fr (faceOrders fr))
        seen <- right (visibleForm True fr (faceOrders fr))
        d <- drawn fanning topDown fr
        let mixAt across t = ((1 - t) *^ moveBy (counts !! unVertexId (spanFrom across))) ^+^ (t *^ moveBy (counts !! unVertexId (spanTo across)))
            ends =
              [ (placed (project topDown p) (mixAt across t), t, across)
                | SheetEdge _ line (Just across) <- formSheetEdges seen,
                  (p, t) <- [(visibleFrom line, spanStart across), (visibleTo line, spanEnd across)]
              ]
            drawnEnds = [placed p by | Fanned (FanLine stroke ps) <- diagramShapes d, strokeWidth stroke >= themeCreaseWidth fanning, FanPoint p by <- ps]
            inside = [(end, across) | (end, t, across) <- ends, t > 1e-6, t < 1 - 1e-6, counts !! unVertexId (spanFrom across) /= counts !! unVertexId (spanTo across)]
        inside `shouldSatisfy` (not . null)
        [end | (end, _, _) <- ends, end `notElem` drawnEnds] `shouldBe` []

    describe "where there is no fan to draw (R-06-26)" $ do
      -- A21, restated. One page has one camera, so the cases are figures on
      -- a page with a figure that does fan. The pinwheel's flaps lie in a
      -- circle, each over the next, so its corners have no count; it is
      -- drawn as it would be with no fan, and the helmet beside it fans.
      -- Red if a figure with no fan stopped the page.
      it "draws a twist laid flat, on a page whose other figure fans (A21)" $ \m -> do
        figures <- right (stepFigures fanning defaultBudget defaultView [(pinwheel m, silentNote), (helmet3 m, silentNote)])
        plain <- right (stepFigures defaultTheme defaultBudget defaultView [(pinwheel m, silentNote), (helmet3 m, silentNote)])
        map (isFanned . fst) figures `shouldBe` [False, True]
        map fst (take 1 figures) `shouldBe` map fst (take 1 plain)

      -- Seen edge on a flat model is a line, with no side to count from.
      it "draws a figure seen edge on with no fan (A21)" $ \m -> do
        edgeOn <- drawn fanning frontOn (helmet3 m)
        plain <- drawn defaultTheme frontOn (helmet3 m)
        isFanned edgeOn `shouldBe` False
        edgeOn `shouldBe` plain

      -- Paper in the air is drawn as a theme that lays the paper flat draws
      -- it.
      it "draws paper in the air as with no fan" $ \m -> do
        let lifted = (helmet3 m) {verticesCoords = [if i == (1 :: Int) then [x, y, 0.3] else [x, y, z] | (i, [x, y, z]) <- zip [0 ..] (map (take 3 . (<> [0])) (verticesCoords (helmet3 m)))]}
        (drawn fanning topDown lifted `shouldReturn`) =<< drawn defaultTheme topDown lifted

      -- A crease pattern has no layers at all.
      it "draws a crease pattern as with no fan" $ \_ -> do
        bytes <- BS.readFile "test/fixtures/crane.fold"
        file <- either (fail . ("decode failed: " <>)) pure (decodeFoldFile bytes)
        creasePatternFrom fanning defaultBudget CreasePatternNotation topDown (keyFrame file)
          `shouldBe` creasePatternFrom defaultTheme defaultBudget CreasePatternNotation topDown (keyFrame file)

      -- A25. Nothing fans unless its theme asks: the page render --steps
      -- draws, and the figures of the default theme.
      it "fans nothing under the default theme (A25)" $ \m -> do
        page <- right (stepPage defaultTheme defaultBudget (defaultGrid defaultTheme) defaultView False [helmet2 m, helmet3 m])
        fmap isFanned page `shouldBe` Just False
        figures <- right (stepFigures defaultTheme defaultBudget defaultView [(helmet2 m, silentNote), (helmet3 m, silentNote)])
        map (isFanned . fst) figures `shouldBe` [False, False]

    -- render --steps --fan. stepPage is not told its page, and a fan is fit
    -- to draw or not by the size the page draws it at, so the flag draws
    -- through stepPageOn, which is told.
    describe "a page of steps that knows its page (stepPageOn)" $ do
      let grid = defaultGrid fanning
          tiny = defaultPage {pageWidth = 14, pageHeight = 14, pageMargin = 1}
          fansIn d = length [() | Fanned _ <- diagramShapes d]

      -- On a page of the default size every helmet figure is sound, and the
      -- page is stepPage's own, fanned. Red if the guard swapped a sound
      -- figure, or the theme never reached the figures.
      it "is stepPage's page where every fan is sound" $ \m -> do
        onPage <- right (stepPageOn defaultPage fanning defaultBudget grid defaultView False [helmet2 m, helmet3 m])
        blind <- right (stepPage fanning defaultBudget grid defaultView False [helmet2 m, helmet3 m])
        onPage `shouldBe` blind
        fmap fansIn onPage `shouldSatisfy` maybe False (> 0)

      -- On a page small enough to turn a face inside out, exactly the
      -- figures with such a face are drawn laid flat, and the page has no
      -- fault left in it. Red with no guard, and red if one figure's fault
      -- cost the whole page its fan.
      it "draws laid flat exactly the figures its page would fan inside out" $ \m -> do
        let frames = [helmet2 m, helmet3 m, letter m]
        blind <- right (stepPage fanning defaultBudget grid defaultView False frames) >>= maybe (fail "no page") pure
        onPage <- right (stepPageOn tiny fanning defaultBudget grid defaultView False frames) >>= maybe (fail "no page") pure
        fanFaultsOn tiny blind `shouldNotBe` FanFaults 0 0
        fanFaultsOn tiny onPage `shouldBe` FanFaults 0 0
        let V2 scale _ = tScale (pageTransform tiny blind)
        figures <- map fst <$> right (stepFigures fanning defaultBudget defaultView [(fr, silentNote) | fr <- frames])
        let sound = [d | d <- figures, fanFaults (abs scale) d == FanFaults 0 0]
        (length sound, length figures) `shouldSatisfy` (\(kept, every) -> kept > 0 && kept < every)
        fansIn onPage `shouldBe` sum (map fansIn sound)

      -- Without a fanning theme there is nothing to guard, on any page.
      it "is stepPage's page under a theme that does not fan" $ \m ->
        stepPageOn tiny defaultTheme defaultBudget grid defaultView True [helmet2 m, helmet3 m]
          `shouldBe` stepPage defaultTheme defaultBudget grid defaultView True [helmet2 m, helmet3 m]

  describe "the guard: a fanned figure at a page's scale (owner decision 79)" $ do
    let ring colour pts = Fanned (FanFill colour [[FanPoint p by | (p, by) <- pts]])
        figure = diagramWithExtent (Box (V2 0 0) (V2 1 1))
        paper' = themeInk defaultTheme
        still = V2 0 0
        -- A triangle with one corner moved 9 page units toward the lower
        -- left, across the side opposite it once the triangle is small.
        triangle = figure [ring paper' [(V2 0 0, still), (V2 1 0, still), (V2 1 1, V2 (-9 * sqrt 0.5) (9 * sqrt 0.5))]]
        -- A square whose opposite corners change places.
        swapped = figure [ring paper' [(V2 0 0, V2 10 0), (V2 1 0, V2 (-10) 0), (V2 1 1, still), (V2 0 1, still)]]

    -- The move is a length on the page and the face is as large as the page
    -- makes it. The triangle's moved corner travels 9 units at 45 degrees,
    -- and it meets the side opposite when the triangle's leg is 9 / sqrt 2:
    -- drawn larger the face is sound, smaller it is inside out.
    it "finds a face inside out below the scale its moved corner crosses at, and not above" $ do
      fanFaults 100 triangle `shouldBe` FanFaults 0 0
      fanFaults 7 triangle `shouldBe` FanFaults 0 0
      fanFaults 6 triangle `shouldBe` FanFaults 1 0
      fanFaults 1 triangle `shouldBe` FanFaults 1 0

    -- The scale a page draws a diagram at is the renderer's own. The unit
    -- triangle on a 120 by 120 page with a margin of 10 is drawn at 100, and
    -- on a 26 by 26 page at 6. Red if the page's size were not asked.
    it "asks a page for its scale (fanFaultsOn)" $ do
      let sized side = defaultPage {pageWidth = side, pageHeight = side, pageMargin = 10}
      fanFaultsOn (sized 120) triangle `shouldBe` fanFaults 100 triangle
      fanFaultsOn (sized 26) triangle `shouldBe` fanFaults 6 triangle
      (fanFaultsOn (sized 120) triangle, fanFaultsOn (sized 26) triangle) `shouldBe` (FanFaults 0 0, FanFaults 1 0)

    -- Crossed is counted as crossed, whatever its area says.
    it "finds a face whose outline crosses itself" $ do
      fanFaults 5 swapped `shouldBe` FanFaults 0 1
      fanFaults 1000 swapped `shouldBe` FanFaults 0 0

    -- Paper that all moves alike only slides, however far.
    it "finds no fault in a face whose corners all move alike" $
      fanFaults 0.01 (figure [ring paper' [(V2 0 0, V2 (-9) 9), (V2 1 0, V2 (-9) 9), (V2 1 1, V2 (-9) 9)]]) `shouldBe` FanFaults 0 0

    -- The guard: a faulty figure gives way to its twin, whole, and a sound
    -- one stays. Red if the guard were dropped, or chose face by face.
    it "swaps a faulty figure for its unfanned twin, and keeps a sound one" $ do
      let twin = figure [Fill paper' [[V2 0 0, V2 1 0, V2 1 1]]]
          pair = [(triangle, 'a'), (triangle, 'b')]
          twins = [(twin, 'a'), (twin, 'b')]
      withoutFaultyFans 100 pair twins `shouldBe` pair
      withoutFaultyFans 1 pair twins `shouldBe` twins

  slow $ beforeAll (solved "crane") $ describe "the folded crane, fanned" $ do
    -- A22. The crane has corners under as many as fifteen sheets. Counted
    -- whole they would be drawn 22.5 page units from where they lie; the cap
    -- stops every one at 9. Red if the cap were dropped.
    it "moves no corner more than 9 page units, though some lie under more than 6 sheets (A22)" $ \crane -> do
      counts <- map snd <$> right (fanCounts True crane (faceOrders crane))
      maximum counts `shouldSatisfy` (> 6)
      d <- drawn fanning topDown crane
      let moves = [norm by | Fanned fan <- diagramShapes d, FanPoint _ by <- case fan of FanLine _ ps -> ps; FanFill _ rings -> concat rings]
      maximum moves `shouldSatisfy` (\far -> abs (far - 9) < 1e-9)
      (fannedFaces d `shouldBe`) =<< expectedFaces topDown crane counts

    -- A fold with nothing over it has a face on each side and belongs to
    -- neither more than the other. It has to be painted after both, or the
    -- second face's fill, laid along the very same line, covers half its
    -- width. Counted here: lines at the model's weight with a later fill
    -- whose side is that line, end for end. Red if a stretch were painted
    -- with whichever of the two sheets it happened to be given to; the crane
    -- then has one such line from above and one from below.
    it "paints no fold of the model under the paper beside it" $ \crane -> do
      let covered d =
            [ line
              | (i, Fanned (FanLine stroke [FanPoint p by, FanPoint q bq])) <- zip [0 :: Int ..] (diagramShapes d),
                strokeWidth stroke >= themeCreaseWidth fanning,
                let line = sort [placed p by, placed q bq],
                (j, Fanned (FanFill _ rings)) <- zip [0 ..] (diagramShapes d),
                j > i,
                ring <- rings,
                let corners = [placed c cb | FanPoint c cb <- ring],
                (c0, c1) <- zip corners (drop 1 corners <> take 1 corners),
                sort [c0, c1] == line
            ]
      above <- drawn fanning topDown crane
      below <- drawn fanning bottomUp crane
      [l | Fanned (FanLine l _) <- diagramShapes above, strokeWidth l >= themeCreaseWidth fanning] `shouldSatisfy` (not . null)
      (covered above, covered below) `shouldBe` ([], [])

    -- The guard's reason, in docs/notes/fan-faults.md's own numbers: faces
    -- inside out and faces crossed, at the sizes a page of steps draws its
    -- figures, in page units for each sheet length (the crane's sheet is one
    -- unit). From above the crane is sound at 115, has one face inside out
    -- from 85.58 down, and three with one crossed at 33.76; from below one
    -- face crosses itself even at 115. Red if the count were of anything
    -- but the faces drawn, or the note's table were of another rule.
    it "has the faults docs/notes/fan-faults.md measured, at the sizes it measured them" $ \crane -> do
      above <- drawn fanning topDown crane
      below <- drawn fanning bottomUp crane
      [fanFaults s above | s <- [115, 85.58, 68.15, 56.62, 48.42, 42.30, 37.55, 33.76]]
        `shouldBe` [FanFaults 0 0, FanFaults 1 0, FanFaults 1 0, FanFaults 1 0, FanFaults 1 0, FanFaults 1 0, FanFaults 1 0, FanFaults 3 1]
      [fanFaults s below | s <- [115, 85.58, 68.15, 56.62, 48.42, 42.30, 37.55, 33.76]]
        `shouldBe` [FanFaults 0 1, FanFaults 0 1, FanFaults 0 1, FanFaults 0 1, FanFaults 0 1, FanFaults 0 2, FanFaults 0 2, FanFaults 1 3]
