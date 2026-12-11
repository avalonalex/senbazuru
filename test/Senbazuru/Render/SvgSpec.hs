-- |
-- Tests for the SVG backend.
--
-- Two layers are tested separately on purpose. 'formatNumber' and 'escapeXml'
-- get ordinary example tests, because their contract is a list of specific
-- cases. The document as a whole gets a golden test, because its contract is
-- "these exact bytes" and enumerating that by hand would be worse than useless.
module Senbazuru.Render.SvgSpec (spec) where

import Control.Monad (forM_)
import Data.ByteString qualified as BS
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Diagram
import Senbazuru.Diagram.Layout (defaultGrid)
import Senbazuru.Diagram.Page (FittedPage (..), Height (..), fitPage)
import Senbazuru.Diagram.Style (ArrowKind (..), Layering (..), Notation (..), Theme (..), arrowFor, defaultTheme, fanned, withKind)
import Senbazuru.Fold.Load (decodeFile, decodeFoldFile, encodeFoldFile, renderLoadError)
import Senbazuru.Fold.Query (renderFoldError)
import Senbazuru.Fold.Types (FoldFile (..), Frame (..), allFrames, soleFrame)
import Senbazuru.Geometry
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Folding (foldFrame)
import Senbazuru.Origami.Stacking (defaultBudget, layerOrderFor)
import Senbazuru.Origami.Step (motionsBetween)
import Senbazuru.Render.Camera (Basis, View (..), bottomUp, defaultView, frontOn, isometric, sideOn, topDown)
import Senbazuru.Render.CreasePattern (creasePatternFrom, withArrows)
import Senbazuru.Render.Steps (Arrows (..), FoldLines (..), noteArrows, noteCaption, noteFoldLines, silentNote, stepFigures, stepPage)
import Senbazuru.Render.Svg
import Test.Golden (goldenText)
import Test.Hspec
import Test.QuickCheck
import Test.Slow (slow)

-- | Render a fixture as a crease pattern, with a fixed page so the output does
-- not depend on defaults changing.
renderFixture :: FilePath -> IO Text
renderFixture = renderFixtureFrom CreasePatternNotation topDown

-- | Render a fixture in a given notation through a given viewing basis.
--
-- Both are spelled out rather than left to 'creasePatternAuto', which is what
-- the CLI uses. A golden file should pin what the renderer draws, and the
-- heuristics that choose the notation and the view have their own tests in
-- "Senbazuru.Render.CreasePatternSpec".
renderFixtureFrom :: Notation -> Basis -> FilePath -> IO Text
renderFixtureFrom = renderFixtureWith defaultTheme

-- | The same, through a theme the caller chooses.
renderFixtureWith :: Theme -> Notation -> Basis -> FilePath -> IO Text
renderFixtureWith theme notation basis path = do
  f <- decodedFixture path
  drawFrame theme notation basis (keyFrame f)

-- | Draw one frame already in hand, at the page every golden here is measured
-- against.
--
-- The two renderers above and the round trip below all end in these same three
-- lines. 'renderStep' keeps its own copy and has to: it puts arrows on the
-- 'Diagram' before rendering, so it needs the diagram and not the text this
-- returns. It takes a 'Frame' rather than a path because the round-trip test
-- has no file to name — its second frame exists only as bytes it just wrote.
drawFrame :: Theme -> Notation -> Basis -> Frame -> IO Text
drawFrame theme notation basis fr =
  case creasePatternFrom theme defaultBudget notation basis fr of
    Left err -> fail ("render failed: " <> T.unpack (renderFoldError err))
    Right d -> pure (renderSvg testPage d)

-- | A whole page at 'testPage', around the lines of its one group: what a
-- drawing seen edge-on comes to, short enough to write out in full.
edgeOnPage :: [Text] -> Text
edgeOnPage body =
  T.unlines $
    [ "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
      "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">",
      "  <title>fixture</title>",
      "  <rect x=\"0\" y=\"0\" width=\"200\" height=\"200\" fill=\"#ffffff\"/>",
      "  <g fill=\"none\" stroke-linecap=\"round\" stroke-linejoin=\"round\">"
    ]
      <> body
      <> ["  </g>", "</svg>"]

-- | Read a fixture through the loader the CLI uses, so that a fixture in a
-- format other than FOLD needs no harness of its own.
--
-- 'decodeFile' picks the reader from the extension and falls through to
-- the FOLD decoder for @.fold@, so every golden below that predates the other
-- two readers goes down exactly the path it always did.
decodedFixture :: FilePath -> IO FoldFile
decodedFixture path = do
  bytes <- BS.readFile path
  case decodeFile path bytes of
    Left err -> fail ("decode failed: " <> T.unpack (renderLoadError err))
    Right f -> pure f

-- | Fold a crease-pattern fixture and render the result.
--
-- The whole pipeline in one line: decode, fold along the file's own angles,
-- draw what comes out. The folded frame goes through exactly the renderer a
-- file-supplied folded form does, which is the point — nothing downstream knows
-- these coordinates were computed.
renderFolded :: Basis -> FilePath -> IO Text
renderFolded = renderFoldedWith defaultTheme

-- | The same, through a theme the caller chooses, for the offset view.
renderFoldedWith :: Theme -> Basis -> FilePath -> IO Text
renderFoldedWith theme basis path = do
  f <- decodedFixture path
  folded <- either (fail . ("fold failed: " <>) . show) pure (foldFrame (keyFrame f))
  drawFrame theme FoldedFormNotation basis folded

-- | One arrow across a square model of the given size, so that two sizes can be
-- compared for anything that ought not to depend on the model's scale.
arrowDiagram :: Double -> Diagram
arrowDiagram = arrowDiagramWith SolidHead

-- | The same, ending in the given head.
arrowDiagramWith :: ArrowHead -> Double -> Diagram
arrowDiagramWith h size =
  diagramWithExtent (Box (V2 0 0) (V2 size size)) [Arrow (arrowPathWith h size)]

arrowPathWith :: ArrowHead -> Double -> ArrowPath
arrowPathWith h size =
  withHead h (arrowFor defaultTheme (V2 (0.25 * size) (0.5 * size)) (V2 (0.75 * size) (0.5 * size)))

withHead :: ArrowHead -> ArrowPath -> ArrowPath
withHead h a = a {arrowHead = h}

-- | The last path of a page, which for one arrow is its head.
headLine :: Text -> Text
headLine = maybe "" fst . unsnocLines
  where
    unsnocLines out = case reverse (filter (T.isInfixOf "<path") (T.lines out)) of
      l : rest -> Just (l, rest)
      [] -> Nothing

-- | A turn-over loop of the default theme's ink, 40 page units long, at the
-- middle of a square model of the given size, its axis as given.
loopPage :: Page -> Double -> V2 -> Text
loopPage page size axis =
  renderSvg page (diagramWithExtent (Box (V2 0 0) (V2 size size)) [Symbol (solid (Colour "#1a1a1a") 1.8) 40 (V2 (0.5 * size) (0.5 * size)) (TurnOverLoop axis)])

-- | A page holding one edge-on mark of the given size in page units, at the
-- middle of a square model of the given size.
eyePage :: Double -> Double -> Text
eyePage model size =
  renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 model model)) [Symbol (solid (Colour "#1a1a1a") 1) size (V2 (0.5 * model) (0.5 * model)) EdgeOnMark])

-- | A page holding one glyph of the given size in page units, at the middle
-- of a square model of the given size.
glyphPage :: Double -> Double -> Glyph -> Text
glyphPage model size glyph =
  renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 model model)) [Symbol (solid (Colour "#1a1a1a") 1.8) size (V2 (0.5 * model) (0.5 * model)) glyph])

-- | Each path's points, as its @d@ attribute lists them, letters dropped.
pathPointsOf :: Text -> [[V2]]
pathPointsOf out = [pairs (numbers l) | l <- T.lines out, "<path" `T.isInfixOf` l]
  where
    numbers l = case T.splitOn "d=\"" l of
      [_, rest] -> [read (T.unpack w) :: Double | w <- T.words (T.takeWhile (/= '"') rest), T.all (`elem` ("-.0123456789" :: String)) w]
      _ -> []
    pairs (x : y : rest) = V2 x y : pairs rest
    pairs _ = []

cross :: V2 -> V2 -> Double
cross (V2 ax ay) (V2 bx by) = ax * by - ay * bx

-- | Render one frame of a sequence with the arrows for the step it begins.
renderStep :: Int -> FilePath -> IO Text
renderStep i path = do
  f <- decodedFixture path
  let frames = allFrames f
  (thisStep, nextStep) <- case drop i frames of
    (a : b : _) -> pure (a, b)
    _ -> fail "fixture does not have two frames from there"
  motions <- either (fail . show) pure (motionsBetween thisStep nextStep)
  d <- case creasePatternFrom defaultTheme defaultBudget CreasePatternNotation topDown thisStep of
    Left err -> fail ("render failed: " <> T.unpack (renderFoldError err))
    Right d -> pure d
  pure (renderSvg testPage (withArrows defaultTheme topDown motions d))

-- | Every frame of a file, arrows and all, laid out as one page.
--
-- Through 'stepPage', which is what the command line runs. An earlier version
-- of this helper was a hand copy of the command line's loop, and the two drifted
-- apart far enough that the copy passed a camera the real path never chose --
-- which is precisely how a golden test comes to guard nothing.
renderSteps :: FilePath -> IO Text
renderSteps path = do
  f <- decodedFixture path
  let grid = defaultGrid defaultTheme
  case stepPage defaultTheme defaultBudget grid defaultView True (allFrames f) of
    Left err -> fail ("step page failed: " <> show err)
    Right Nothing -> fail "nothing to lay out"
    Right (Just d) -> pure (renderSvg testPage {pageWidth = 400} d)

-- | The quarter fold's three frames with the notes a run of
-- test/fixtures/quarter-fold.foldseq would give them, drawn through this
-- camera and fitted to a 400-wide page with their captions under them, as a
-- run's page is fitted (06's quarter-fold-steps-noted goldens). The first fold
-- is written behind, a mountain, and the second in front, a valley; each
-- figure carries its fold's arrow of that kind and its fold-here line, where
-- the paper is before the fold, and the last figure the source's closing
-- words. The captions are the source's own; the file's frame titles are not
-- drawn, as nothing in "Senbazuru.Render.Steps" reads them.
renderNoted :: Basis -> IO Text
renderNoted basis = do
  f <- decodedFixture "test/fixtures/quarter-fold-steps.fold"
  let noted arrows foldLines caption = silentNote {noteArrows = arrows, noteFoldLines = foldLines, noteCaption = Just caption}
      notes =
        [ noted (InferArrowsAs MountainArrow) (GivenFoldLines [(MountainArrow, V3 0.5 0 0, V3 0.5 1 0)]) "Fold the left half behind, onto the right.",
          noted (InferArrowsAs ValleyArrow) (GivenFoldLines [(ValleyArrow, V3 0.5 0.5 0, V3 1 0.5 0)]) "Fold the top half down in front, onto the bottom.",
          noted NoArrows NoFoldLines "Folded into quarters."
        ]
  figures <- either (fail . show) pure (stepFigures defaultTheme defaultBudget (View (Just basis) 0) (zip (allFrames f) notes))
  either (fail . show) pure (fitPage defaultTheme (defaultGrid defaultTheme) HeightToFit testPage {pageWidth = 400} figures) >>= \case
    Just fitted -> pure (renderSvg (fittedPage fitted) (fittedDiagram fitted))
    Nothing -> fail "nothing to lay out"

-- | XML 1.0's Char production, restated here from the specification rather
-- than imported, so a test of the writer does not take the writer's word for
-- what XML allows: tab, newline, carriage return, and U+0020 to U+D7FF,
-- U+E000 to U+FFFD and U+10000 to U+10FFFF.
xmlOneChar :: Char -> Bool
xmlOneChar c = c `elem` ['\t', '\n', '\r'] || inRange '\x20' '\xD7FF' || inRange '\xE000' '\xFFFD' || inRange '\x10000' '\x10FFFF'
  where
    inRange lo hi = lo <= c && c <= hi

-- | Every character outside XML 1.0's Char production that a 'Text' can
-- hold, which has no surrogates.
forbidden :: String
forbidden = [c | c <- ['\x0' .. '\x1F'] <> ['\xFFFE', '\xFFFF'], c `notElem` ['\t', '\n', '\r']]

-- | The five characters XML text cannot hold literally, which 'escapeXml'
-- writes as entities.
markup :: String
markup = "&<>\"'"

-- | Characters on the allowed side of each of the production's boundaries,
-- and some a too-wide rule would catch: whitespace a caption may hold, DEL
-- and a C1 control, which XML 1.0 allows, the replacement character itself,
-- and the last characters of the planes.
allowed :: String
allowed = ['\t', '\n', '\r', ' ', 'a', '\x7F', '\x85', '\xA0', '\xD7FF', '\xE000', '\xFFFD', '\x10000', '\x1F600', '\x10FFFF']

-- | Deliberately not 'defaultPage': a golden file should not churn because
-- someone retunes the default margin.
testPage :: Page
testPage =
  defaultPage
    { pageWidth = 200,
      pageHeight = 200,
      pageMargin = 10,
      pageTitle = Just "fixture"
    }

spec :: Spec
spec = do
  describe "formatNumber" $ do
    it "drops trailing zeros" $
      formatNumber 1.5 `shouldBe` "1.5"

    it "drops the decimal point when nothing follows it" $
      formatNumber 42 `shouldBe` "42"

    it "never uses scientific notation" $
      -- show (0.0001 :: Double) is "1.0e-4", which would make the output format
      -- depend on the magnitude of the number.
      formatNumber 0.0001 `shouldNotSatisfy` T.isInfixOf "e"

    it "rounds to three decimals" $
      formatNumber (1 / 3) `shouldBe` "0.333"

    it "normalises negative zero, which a y-flip can produce" $ do
      -- -0.0 == 0.0 is True, so this difference is invisible to tests that
      -- compare Doubles, but very visible in a golden file.
      formatNumber (-0.0) `shouldBe` "0"
      formatNumber (negate 0.0001) `shouldBe` "0"

    it "collapses non-finite values rather than writing NaN into an attribute" $ do
      formatNumber (0 / 0) `shouldBe` "0"
      formatNumber (1 / 0) `shouldBe` "0"

  describe "escapeXml" $ do
    it "escapes the characters that would break the document" $
      escapeXml "a & b < c > d \" e ' f"
        `shouldBe` "a &amp; b &lt; c &gt; d &quot; e &apos; f"

    it "leaves ordinary text alone" $
      escapeXml "Yoshizawa" `shouldBe` "Yoshizawa"

    -- Every character XML 1.0 cannot carry that a Text can hold: the C0
    -- controls but tab, newline and carriage return, and U+FFFE and U+FFFF.
    -- Each becomes one U+FFFD, in its place. Red if one were kept, which
    -- makes the document not XML, or dropped, which hides that it was there.
    it "replaces each character XML 1.0 cannot carry with U+FFFD" $
      forM_ forbidden $ \c ->
        (c, escapeXml (T.pack ['a', c, 'b'])) `shouldBe` (c, "a\xFFFD\&b")

    -- Every character XML 1.0 can carry but the five the first test covers,
    -- one by one: the whole of each range of the Char production, not only
    -- the sides of its boundaries. Red if the replacement took more than it
    -- must, at a boundary or inside a range. A surrogate is skipped before
    -- it is made into text, since Text would turn it into U+FFFD itself.
    it "keeps every character XML 1.0 can carry" $
      take 5 [c | c <- [minBound .. maxBound], xmlOneChar c, c `notElem` markup, escapeXml (T.singleton c) /= T.singleton c]
        `shouldBe` []

    -- Whatever the text, what comes out is XML 1.0's: for text drawn from
    -- every range the Char production draws a line through, no character
    -- falls outside it.
    it "writes only characters XML 1.0 can carry, whatever the text" $
      forAll (T.pack <$> listOf (elements (forbidden <> allowed <> markup))) $ \t ->
        T.all xmlOneChar (escapeXml t)

    -- Text with nothing to escape or replace comes out as it went in. Drawn
    -- from the allowed characters alone, so that every case tests it, where
    -- mixed text would almost always hold something to change.
    it "leaves text with nothing to escape as it is" $
      forAll (T.pack <$> listOf (elements allowed)) $ \t ->
        escapeXml t === t

  describe "renderSvg" $ do
    let square =
          diagramWithExtent
            (Box (V2 0 0) (V2 1 1))
            [ Polyline (solid (Colour "#000000") 1) [V2 0 0, V2 1 0],
              Polyline (Stroke (Colour "#000000") 1 (Dash [4, 2])) [V2 0 0, V2 1 1]
            ]

    it "emits a viewBox matching the page size" $
      renderSvg testPage square `shouldSatisfy` T.isInfixOf "viewBox=\"0 0 200 200\""

    it "emits stroke-dasharray only for dashed strokes" $ do
      let out = renderSvg testPage square
      T.count "stroke-dasharray" out `shouldBe` 1
      out `shouldSatisfy` T.isInfixOf "stroke-dasharray=\"4 2\""

    it "draws with the transform pageTransform gives, at its scale" $ do
      -- A drawing twice as wide as it is tall fills the 180-unit content box
      -- across and only half of it down, so one model unit is 90 page units,
      -- y flipped, and the drawing is centred top to bottom.
      let wide = diagramWithExtent (Box (V2 0 0) (V2 2 1)) [Polyline (solid (Colour "#000000") 1) [V2 0 0, V2 2 0]]
          toPage = pageTransform testPage wide
          V2 x0 y0 = applyTransform toPage (V2 0 0)
          V2 x1 y1 = applyTransform toPage (V2 2 0)
      tScale toPage `shouldBe` V2 90 (-90)
      renderSvg testPage wide `shouldSatisfy` T.isInfixOf (T.unwords ["M", formatNumber x0, formatNumber y0, "L", formatNumber x1, formatNumber y1])
      renderSvg testPage wide `shouldSatisfy` T.isInfixOf "M 10 145 L 190 145"

    -- A caption is drawn as a label and a file's title as the page's
    -- title, so a control character in either reaches the document through
    -- one of escapeXml's two text paths: in a caption, any but the white
    -- space its wrap breaks at, vertical tab and form feed among it. Red if
    -- either path skipped it.
    it "writes a control character in a label or the title as U+FFFD" $ do
      let bell = diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Label (Colour "#000000") 14 (V2 0 0) "Reopen\x7 it."]
          out = renderSvg testPage {pageTitle = Just "A\x7 title"} bell
      out `shouldSatisfy` T.isInfixOf "<title>A\xFFFD title</title>"
      out `shouldSatisfy` T.isInfixOf ">Reopen\xFFFD it.</text>"
      out `shouldSatisfy` T.all xmlOneChar

    it "flips the y axis, so model (0,0) is at the bottom of the page" $
      -- The content box is 10..190. Model y = 0 is the bottom of the extent, so
      -- it must land at page y = 190, not 10.
      renderSvg testPage square `shouldSatisfy` T.isInfixOf "M 10 190 L 190 190"

    it "fills a polygon and closes its path" $ do
      let tri =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Fill (Colour "#abcdef") [[V2 0 0, V2 1 0, V2 0 1]]]
          out = renderSvg testPage tri
      out `shouldSatisfy` T.isInfixOf "M 10 10 L 10 190 L 190 190 Z"
      out `shouldSatisfy` T.isInfixOf "fill=\"#abcdef\""
      -- No stroke on the path: the group sets fill="none" and leaves stroke at
      -- its initial "none", so a polygon that names only a fill is unstroked.
      -- The outline of a face comes from the crease edges that run along it.
      T.count "stroke=" out `shouldBe` 0

    it "emits several rings as subpaths of one path" $ do
      -- Not a tidiness point. Two shapes of one colour sharing an edge are each
      -- antialiased against the background, and the shared edge comes out as a
      -- pale seam; one path with two subpaths is rasterised as one region. See
      -- the note on 'Fill' in "Senbazuru.Diagram".
      let two =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Fill (Colour "#abcdef") [[V2 0 0, V2 1 0, V2 0 1], [V2 1 0, V2 1 1, V2 0 1]]]
          out = renderSvg testPage two
      T.count "<path" out `shouldBe` 1
      out `shouldSatisfy` T.isInfixOf "M 10 10 L 10 190 L 190 190 Z M 10 10 L 190 190 L 190 10 Z"

    it "writes identical filled paths for cyclic starts and reversed winding" $ do
      let ring = [V2 0 0, V2 1 0, V2 1 1, V2 0 1]
          draw vertices = renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Fill (Colour "#abcdef") [vertices]])
          starts vertices = [drop i vertices ++ take i vertices | i <- [0 .. length vertices - 1]]
      mapM_ (\vertices -> draw vertices `shouldBe` draw ring) (starts ring ++ starts (reverse ring))

    it "chooses a stable fill start when distinct corners round to the same page point" $ do
      let ring = [V2 0 0, V2 1 0, V2 1 1, V2 0 1, V2 0 (1 - 1e-10)]
          draw vertices = renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Fill (Colour "#abcdef") [vertices]])
      forM_ [0 .. length ring - 1] $ \i -> draw (drop i ring ++ take i ring) `shouldBe` draw ring

    it "draws an arrow as a curve and a solid head" $ do
      let out = renderSvg testPage (arrowDiagram 1)
      -- A quadratic Bezier, not a straight line: the mark means the paper turns
      -- through the air rather than sliding along the page.
      out `shouldSatisfy` T.isInfixOf " Q "
      -- Two paths: the stroked curve and the filled head.
      T.count "<path" out `shouldBe` 2
      T.count "fill=\"#1a1a1a\"" out `shouldBe` 1

    -- 06's A4. The two-unit rule, in the one shape that needs both units at
    -- once: a head measured in model units would be a speck on a large sheet
    -- and would swallow a small one. Whole pages, since a hollow head has no
    -- fill to pick its line out by. Red if any head, or any part of one, were
    -- sized in model units.
    it "draws every head the same on the page however big the model is" $
      forM_ [minBound .. maxBound] $ \h ->
        (h, renderSvg testPage (arrowDiagramWith h 1)) `shouldBe` (h, renderSvg testPage (arrowDiagramWith h 400))

    -- A hollow head is stroked like the curve and filled with nothing: the
    -- group's fill="none" holds. A width no theme uses, so that the head
    -- cannot be taking its width from anywhere but the arrow. Red if one were
    -- filled in any colour, or drawn in the curve's dash.
    it "draws a hollow head as an outline, in the curve's ink and width" $
      forM_ [HollowHalfHead, HollowDoubleHead] $ \h -> do
        let dashed = (arrowPathWith h 1) {arrowStroke = Stroke (Colour "#123456") 2.5 (Dash [3, 2])}
            out = renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Arrow dashed])
        (h, T.isInfixOf "fill=" (headLine out)) `shouldBe` (h, False)
        (h, length (filter (T.isInfixOf "<path") (T.lines out))) `shouldBe` (h, 2)
        (h, headLine out) `shouldSatisfy` (\(_, l) -> all (`T.isInfixOf` l) ["stroke=\"#123456\"", "stroke-width=\"2.5\"", " Z\""])
        (h, T.isInfixOf "stroke-dasharray" (headLine out)) `shouldBe` (h, False)

    -- A head clamped to a short arrow is the full head scaled down, its
    -- outline with it: this arrow's head is clamped to 3.68 of the theme's
    -- 11, so its outline is 1.8 x 3.68 / 11 wide. Red if a clamped hollow
    -- head kept the curve's 1.8, which fills a whole head of that size in and
    -- draws an unfold as a valley.
    it "draws a clamped hollow head with its outline scaled down with it" $
      forM_ [HollowHalfHead, HollowDoubleHead] $ \h -> do
        let out = renderSvg defaultPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Arrow (withHead h (arrowFor defaultTheme (V2 0.5 0.5) (V2 0.52 0.5)))])
        (h, T.isInfixOf "stroke-width=\"0.602\"" (headLine out)) `shouldBe` (h, True)
        (h, T.count "stroke-width=\"1.8\"" out) `shouldBe` (h, 1)

    -- The heads' geometry, measured on the page from the path data rather than
    -- pinned as bytes: the half head runs from the end of the curve to the tip
    -- and out to one barb, square to the head's axis, on the side the arrow
    -- bows to; the double head is the whole outline, its back edge centred on
    -- the end of the curve. Drawn each way and bowed to each side of its
    -- travel: 'across' turns round with a reversed arrow, so only an arrow
    -- bowed the other way needs its barb on the other side of 'across'. Red
    -- if the barb went to a fixed side of 'across', inside the curve, or
    -- anywhere but 0.4 of a head-length from the base, or the head were not 11
    -- long.
    it "puts the hollow heads where a book does, the barb outside the curve" $
      forM_ [(bulge, ends) | bulge <- [themeArrowBow defaultTheme, negate (themeArrowBow defaultTheme)], ends <- [(V2 0.25 0.5, V2 0.75 0.5), (V2 0.75 0.5, V2 0.25 0.5)]] $ \(bulge, (from, to)) -> do
        let page h = renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Arrow (withHead h (arrowFor defaultTheme {themeArrowBow = bulge} from to))])
        case (pathPointsOf (page HollowHalfHead), pathPointsOf (page HollowDoubleHead)) of
          ([[start, via, end], [base, tip, barb]], [[_, _, end'], [tip', left, right]]) -> do
            let axis = tip ^-^ base
                bow = signum (cross (end ^-^ start) (via ^-^ start))
            norm (base ^-^ end) `shouldSatisfy` (< 1e-3)
            norm axis `shouldSatisfy` (\l -> abs (l - 11) < 1e-3)
            norm (barb ^-^ base) `shouldSatisfy` (\l -> abs (l - 4.4) < 1e-3)
            dot (barb ^-^ base) axis `shouldSatisfy` (\d -> abs d < 1e-2)
            signum (cross (end ^-^ start) (barb ^-^ start)) `shouldBe` bow
            tip' `shouldBe` tip
            norm (0.5 *^ (left ^+^ right) ^-^ end') `shouldSatisfy` (< 1e-3)
            norm (left ^-^ right) `shouldSatisfy` (\l -> abs (l - 8.8) < 1e-3)
          other -> expectationFailure ("expected a curve and a head of three points each, got " <> show other)

    -- A straight arrow has no outside, and its barb's side would come from
    -- rounding, so eight identical arrows in a row came out on both sides.
    -- They go where every arrow 'arrowFor' bows goes, left of travel. Red if
    -- the side were read from the sign of a dot product that is zero but for
    -- rounding.
    it "puts a straight arrow's barb on its left, wherever it sits" $ do
      let straight i = withKind MountainArrow (arrowFor defaultTheme {themeArrowBow = 0} (V2 (0.1 * i) 0.3) (V2 (0.1 * i + 0.2 * cos (pi / 6)) (0.3 + 0.2 * sin (pi / 6))))
          heads = [h | (n, h) <- zip [0 :: Int ..] (pathPointsOf (renderSvg defaultPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) (map (Arrow . straight) [0 .. 7])))), odd n]
          -- Page y grows downwards, so left of travel is a negative cross.
          side ps = case ps of
            [base, tip, barb] -> signum (cross (tip ^-^ base) (barb ^-^ base))
            _ -> 0
      map side heads `shouldBe` replicate 8 (-1)

    -- 06's A4 for the loop: the same whole page at model sizes 1 and 400.
    -- Only the axis's direction counts, so at size 400 the axis is given both
    -- as it is and 400 times longer, and both pages equal size 1's. Red if
    -- the loop's size came from the page transform: from its scale, or from
    -- the axis mapped through it with its length kept, which the axis as it
    -- is catches, being 400 times shorter on that page. Red too if the size
    -- came from the axis's own length, which the longer axis catches.
    it "draws a turn-over loop the same on the page however big the model is" $
      forM_ [V2 0 1, V2 1 1, V2 0.3 0.7] $ \axis ->
        (axis, loopPage testPage 400 axis, loopPage testPage 400 (400 *^ axis)) `shouldBe` (axis, loopPage testPage 1 axis, loopPage testPage 1 axis)

    -- 06's A4 for the edge-on mark: the same whole page at model sizes 1
    -- and 400. Red if the eye were sized or placed through the page's scale.
    it "draws an edge-on mark the same on the page however big the model is" $
      eyePage 400 14 `shouldBe` eyePage 1 14

    -- The eye as drawn: on testPage a unit square fills the 180-unit content
    -- box from (10, 10), so the model's middle is (100, 100). The eye's
    -- corners are half its size either side of it, each lid's control point
    -- 0.56 of its size above or below, and its pupil's radius 0.13 of it. A
    -- size that is not a length draws nothing, as for the loop.
    it "draws the edge-on mark as an eye around its point, and nothing at a size that is not a length" $ do
      let page = eyePage 1 14
      pathPointsOf page `shouldBe` [[V2 93 100, V2 100 107.84, V2 107 100, V2 100 92.16, V2 93 100]]
      T.isInfixOf "<circle cx=\"100\" cy=\"100\" r=\"1.82\" fill=\"#1a1a1a\"/>" page `shouldBe` True
      forM_ [0, -1, 0 / 0, 1 / 0] $ \size ->
        (show size, T.count "<path" (eyePage 1 size) + T.count "<circle" (eyePage 1 size)) `shouldBe` (show size, 0)

    -- 06's A4 for the rotate and repeat marks: the same whole page at model
    -- sizes 1 and 400. Red if either were sized or placed by the page's scale.
    it "draws the rotate and repeat marks the same on the page however big the model is" $
      forM_ [RotateMark (-3), RotateMark 7, RepeatMark 1 2, RepeatMark 10 12] $ \glyph ->
        (glyph, glyphPage 400 24 glyph) `shouldBe` (glyph, glyphPage 1 24 glyph)

    -- The rotate mark: every point of its arc and head within half its size
    -- of its point, (100, 100) on testPage, the reach the layout leaves room
    -- for; its amount inside as written; and a turn the other way its mirror
    -- image across the vertical through the point, the words unchanged. Red
    -- if the head poked out of its room, the amount were reduced, or the sign
    -- turned no sense round.
    it "draws a rotate mark within its reach, its amount inside, the other sense its mirror" $ do
      let page = glyphPage 1 24 (RotateMark (-3))
          points = concat (pathPointsOf page)
          mirrored = concat (pathPointsOf (glyphPage 1 24 (RotateMark 3)))
          near (V2 a b) (V2 c d) = abs (a - c) < 1e-9 && abs (b - d) < 1e-9
      (length points > 20, all (\(V2 x y) -> sqrt ((x - 100) ** 2 + (y - 100) ** 2) <= 12 + 1e-9) points) `shouldBe` (True, True)
      T.isInfixOf ">3/8</text>" page `shouldBe` True
      T.isInfixOf ">2/8</text>" (glyphPage 1 24 (RotateMark 2)) `shouldBe` True
      and (zipWith near [V2 (200 - x) y | V2 x y <- points] mirrored) `shouldBe` True
      length mirrored `shouldBe` length points

    -- Which way the mark turns on the page: a positive turn is anticlockwise
    -- as the reader sees it, and SVG's y grows down the page, so its arc's
    -- points, its control points among them, wind with a negative signed
    -- area; a negative turn winds the other way. A page whose margins turn
    -- the drawing round keeps the sense, a half turn being no mirror. And the
    -- arc's gap is at the top: it starts and ends above its point, on either
    -- side of it. Red if every sense were reversed, the page's y flip
    -- ignored, or the gap elsewhere.
    it "turns a positive rotate mark anticlockwise on the page, its gap at the top" $ do
      let arcOf page = case pathPointsOf page of
            arc : _ -> arc
            [] -> []
          winding ps = sum (zipWith (\(V2 x0 y0) (V2 x1 y1) -> x0 * y1 - x1 * y0) ps (drop 1 ps ++ take 1 ps))
          turned = renderSvg testPage {pageMargin = 150} (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Symbol (solid (Colour "#1a1a1a") 1.8) 24 (V2 0.5 0.5) (RotateMark 3)])
      map (signum . winding . arcOf) [glyphPage 1 24 (RotateMark 3), glyphPage 1 24 (RotateMark (-3)), turned] `shouldBe` [-1, 1, -1]
      case arcOf (glyphPage 1 24 (RotateMark 3)) of
        first : rest@(_ : _) ->
          let V2 x0 y0 = first
              V2 x1 y1 = last rest
           in (y0 < 100, y1 < 100, signum (x0 - 100) /= signum (x1 - 100)) `shouldBe` (True, True, True)
        other -> expectationFailure ("expected an arc, got " <> show other)

    -- A marked point's dot: a filled circle as wide as its size, centred on
    -- its point, (100, 100) on testPage, the same at model sizes 1 and 400
    -- (A4), and nothing at a size that is not a length.
    it "draws a marked point's dot as a filled circle around its point" $ do
      T.isInfixOf "<circle cx=\"100\" cy=\"100\" r=\"1.8\" fill=\"#1a1a1a\"/>" (glyphPage 1 3.6 PointDot) `shouldBe` True
      glyphPage 400 3.6 PointDot `shouldBe` glyphPage 1 3.6 PointDot
      forM_ [0, -1, 0 / 0, 1 / 0] $ \size -> (show size, T.count "<circle" (glyphPage 1 size PointDot)) `shouldBe` (show size, 0)

    -- A turn a run never makes, and a size that is not a length, draw
    -- nothing; so does a repeat at such a size.
    it "draws no rotate mark for a turn of no eighths or of eight or more, and no mark at a size that is not a length" $ do
      forM_ [0, 8, -8, minBound] $ \k ->
        (k, T.count "<path" (glyphPage 1 24 (RotateMark k)) + T.count "<text" (glyphPage 1 24 (RotateMark k))) `shouldBe` (k, 0)
      forM_ [0, -1, 0 / 0, 1 / 0] $ \size ->
        forM_ [RotateMark 3, RepeatMark 1 2] $ \glyph ->
          -- Beyond the page's own background, which every page has.
          (show size, glyph, T.count "<path" (glyphPage 1 size glyph) + T.count "<rect" (glyphPage 1 size glyph) - 1 + T.count "<text" (glyphPage 1 size glyph)) `shouldBe` (show size, glyph, 0)

    -- The repeat mark: a box as wide and tall as 'glyphReach' says, centred
    -- on its point, holding the range, or the one figure when the range is
    -- one. Red if the box and the layout's room disagreed about its width.
    it "draws a repeat mark as a box as wide as its words, holding the range" $ do
      let V2 hw hh = glyphReach 24 (RepeatMark 10 12)
          page = glyphPage 1 24 (RepeatMark 10 12)
          -- The mark's box, stroked, not the page's white background.
          rectOf l = [(x, y, w, h) | "<rect" `T.isInfixOf` l, " stroke=" `T.isInfixOf` l, Just x <- [number "x" l], Just y <- [number "y" l], Just w <- [number "width" l], Just h <- [number "height" l]]
          number key line = case T.splitOn (" " <> key <> "=\"") line of
            [_, rest] -> Just (read (T.unpack (T.takeWhile (/= '"') rest)) :: Double)
            _ -> Nothing
          rects = concatMap rectOf (T.lines page)
          close (x, y, w, h) (a, b, c, d) = all (\(p, q) -> abs (p - q) < 1e-9) [(x, a), (y, b), (w, c), (h, d)]
      and (zipWith close rects [(100 - hw, 100 - hh, 2 * hw, 2 * hh)]) `shouldBe` True
      length rects `shouldBe` 1
      T.isInfixOf ">10\x2013\&12</text>" page `shouldBe` True
      T.isInfixOf ">5</text>" (glyphPage 1 24 (RepeatMark 5 5)) `shouldBe` True

    -- The loop lies across its axis as the page shows it. TurnOverLoop (V2 1 1)
    -- names an axis running up and to the right, y up as the model's is, so
    -- the loop rises up and to the right of its point and the stem runs on
    -- down and to the right. Measured from the path data: the loop's top is
    -- the end of its second segment, and the point is halfway from the tail to
    -- the head's tip. Red if the axis's y were not flipped onto the page,
    -- which turns the loop down and to the right.
    it "lays the loop across its axis as the page shows it, y flipped" $
      case pathPointsOf (loopPage testPage 1 (V2 1 1)) of
        [tail' : _ : _ : _ : _ : _ : top : _, tip : _] -> do
          let at = 0.5 *^ (tail' ^+^ tip)
              V2 tx ty = top ^-^ at
              V2 hx hy = tip ^-^ at
          (tx > 0, ty < 0) `shouldBe` (True, True)
          (hx > 0, hy > 0) `shouldBe` (True, True)
          norm (tip ^-^ tail') `shouldSatisfy` (\l -> abs (l - 40) < 1e-3)
        other -> expectationFailure ("expected a stem and a head, got " <> show other)

    -- On a page whose margins are wider than half of it, the drawing comes out
    -- turned round, a half turn, and the loop turns with it: an axis up and to
    -- the right on the model is down and to the left on that page. Red if the
    -- axis's y were always negated, or its x never, rather than both turned by
    -- the signs of the page's scales.
    it "turns the loop with a drawing the page turns round" $
      case pathPointsOf (loopPage testPage {pageMargin = 150} 1 (V2 1 1)) of
        [tail' : _ : _ : _ : _ : _ : top : _, tip : _] ->
          let V2 tx ty = top ^-^ (0.5 *^ (tail' ^+^ tip)) in (tx < 0, ty > 0) `shouldBe` (True, True)
        other -> expectationFailure ("expected a stem and a head, got " <> show other)

    -- Only the axis's direction counts: a huge vector keeps it, and a vector
    -- with none is taken as up the page. A loop of no size, or of a size that
    -- is not a number, draws nothing.
    it "reads the axis's direction alone, and draws a loop of no size as nothing" $ do
      -- Diagonal, so that a vector whose squared length overflows, if it were
      -- not first divided down, could not pass for the fallback, up the page.
      loopPage testPage 1 (V2 1e300 1e300) `shouldBe` loopPage testPage 1 (V2 1 1)
      loopPage testPage 1 (V2 0 0) `shouldBe` loopPage testPage 1 (V2 0 1)
      loopPage testPage 1 (V2 (0 / 0) 1) `shouldBe` loopPage testPage 1 (V2 0 1)
      loopPage testPage 1 (V2 1 (0 / 0)) `shouldBe` loopPage testPage 1 (V2 0 1)
      loopPage testPage 1 (V2 (1 / 0) 1) `shouldBe` loopPage testPage 1 (V2 0 1)
      forM_ [0, -1, 0 / 0, 1 / 0] $ \size ->
        (show size, T.count "<path" (renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Symbol (solid (Colour "#1a1a1a") 1.8) size (V2 0.5 0.5) (TurnOverLoop (V2 0 1))]))) `shouldBe` (show size, 0)

    -- A tail is the head of the same curve run backwards: an arrow and its
    -- reverse, the same control point with the ends and heads swapped, draw
    -- the same two heads and the same curve the other way, whatever the two
    -- heads are; and like a head, a tail is the same on the page however big
    -- the model is. Red if the tail were aimed down the chord rather than
    -- the curve, put its barb inside the curve, or did not shorten the curve
    -- at its start.
    it "draws a tail as the head of the same curve run backwards" $
      forM_ [(h, t) | h <- [minBound .. maxBound], t <- [minBound .. maxBound]] $ \(h, t) -> do
        let forward size = (arrowPathWith h size) {arrowTail = Just t}
            backward size = (forward size) {arrowFrom = arrowTo (forward size), arrowTo = arrowFrom (forward size), arrowHead = t, arrowTail = Just h}
            page path size = renderSvg testPage (diagramWithExtent (Box (V2 0 0) (V2 size size)) [Arrow (path size)])
        case (pathPointsOf (page forward 1), pathPointsOf (page backward 1)) of
          ([curve, headOf, tailOf], [curve', headOf', tailOf']) -> do
            ((h, t), headOf, tailOf) `shouldBe` ((h, t), tailOf', headOf')
            ((h, t), curve) `shouldBe` ((h, t), reverse curve')
          other -> expectationFailure ("expected a curve and two heads each way, got " <> show other)
        ((h, t), page forward 1) `shouldBe` ((h, t), page forward 400)

    -- An arrow with a head at each end clamps each to a third of its length
    -- on the page, so a third is left for the curve between them, as one
    -- head is clamped to half. This arrow spans 7.36 page units, under one
    -- head's 11. Red if two heads were each clamped to half, which leaves the
    -- curve no length, or the curve did not run between their back edges.
    it "keeps a third of a short arrow for the curve between two heads" $ do
      let stubby = (withHead HollowDoubleHead (arrowFor defaultTheme (V2 0.5 0.5) (V2 0.52 0.5))) {arrowTail = Just HollowDoubleHead}
          out = renderSvg defaultPage (diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Arrow stubby])
      case pathPointsOf out of
        [[start, _, end], [tip, l, r], [tailTip, l', r']] -> do
          let chord = norm (tip ^-^ tailTip)
              back = 0.5 *^ (l ^+^ r)
              back' = 0.5 *^ (l' ^+^ r')
          chord `shouldSatisfy` (\c -> abs (c - 7.36) < 1e-2)
          norm (tip ^-^ back) `shouldSatisfy` (\d -> abs (d - chord / 3) < 1e-2)
          norm (tailTip ^-^ back') `shouldSatisfy` (\d -> abs (d - chord / 3) < 1e-2)
          norm (end ^-^ back) `shouldSatisfy` (< 1e-2)
          norm (start ^-^ back') `shouldSatisfy` (< 1e-2)
        other -> expectationFailure ("expected a curve and two heads, got " <> show other)

    it "shrinks the head rather than drawing the arrow backwards" $ do
      -- The head is a fixed size in page units, and a small flap on a large
      -- sheet can move less far than that. This arrow spans 7.36 page units and
      -- the theme's head is 11, so unclamped the curve would be pulled back past
      -- its own start and drawn in reverse underneath a head that swallowed it.
      --
      -- Pinned exactly, because the number that matters is easy to state: the
      -- curve starts at x = 200 and must end to the right of it. It ended at
      -- 197.5 before the head was clamped.
      let stubby =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Arrow (arrowFor defaultTheme (V2 0.5 0.5) (V2 0.52 0.5))]
          out = renderSvg defaultPage stubby
      out `shouldSatisfy` T.isInfixOf "M 200 200 Q 203.68 198.16 204.069 198.354"
      T.count "<path" out `shouldBe` 2

    it "writes a label as text, escaped" $ do
      -- Emitted as <text> rather than as outlines, so the file stays small and
      -- the number stays selectable -- and so the content has to be escaped,
      -- because a label can carry a frame title straight out of a user's file.
      let labelled =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Label (Colour "#1a1a1a") 14 (V2 0 1) "1 & <2>"]
          out = renderSvg testPage labelled
      out `shouldSatisfy` T.isInfixOf "<text x=\"10\" y=\"10\" font-size=\"14\""
      out `shouldSatisfy` T.isInfixOf ">1 &amp; &lt;2&gt;</text>"

    it "skips a polygon with fewer than three points" $ do
      let sliver =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Fill (Colour "#abcdef") [[V2 0 0, V2 1 1]]]
      T.count "<path" (renderSvg testPage sliver) `shouldBe` 0

    it "skips a polyline with fewer than two points" $ do
      let speck =
            diagramWithExtent
              (Box (V2 0 0) (V2 1 1))
              [Polyline (solid (Colour "#000000") 1) [V2 0 0]]
      T.count "<path" (renderSvg testPage speck) `shouldBe` 0

    it "moves an offset shape by exactly the page units it was given" $ do
      -- The plain line runs "M 10 190 L 190 190". Three page units right and
      -- five up puts it here, and the five is negative because page y grows
      -- downwards.
      let line = Polyline (solid (Colour "#000000") 1) [V2 0 0, V2 1 0]
          nudged = diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Offset (V2 3 (-5)) line]
      renderSvg testPage nudged `shouldSatisfy` T.isInfixOf "M 13 185 L 193 185"

    it "moves the drawing without rescaling the page to fit it" $ do
      -- Forty page units, on a drawing 180 wide. The line is still 180 wide and
      -- now runs off the right of a 200-unit page, which is the deal: an offset
      -- view opens a stack out and may spill, where a page that grew to admit
      -- it would shrink the model every time a reader asked to see more of it.
      let line = Polyline (solid (Colour "#000000") 1) [V2 0 0, V2 1 0]
          far = diagramWithExtent (Box (V2 0 0) (V2 1 1)) [Offset (V2 40 0) line]
      renderSvg testPage far `shouldSatisfy` T.isInfixOf "M 50 190 L 230 190"

    it "adds nothing of its own to the document" $ do
      -- A nudge of nothing has to produce the same bytes as no nudge at all.
      -- The wrapper emits no element and moves the transform instead, so
      -- everything inked in page units -- the width, the dashes, an arrowhead --
      -- is what it would have been in place.
      let wrapped = square {diagramShapes = map (Offset (V2 0 0)) (diagramShapes square)}
      renderSvg testPage wrapped `shouldBe` renderSvg testPage square

    it "escapes the title, which comes from a user-supplied file" $ do
      let page = testPage {pageTitle = Just "Fish & <chips>"}
      renderSvg page square
        `shouldSatisfy` T.isInfixOf "<title>Fish &amp; &lt;chips&gt;</title>"

  -- 06's A24 and R-06-28: a fanned shape moves each point by its own
  -- displacement, exactly as an Offset moves a whole shape.
  describe "a fanned shape" $ do
    let unit = Box (V2 0 0) (V2 1 1)
        ink = Colour "#1a1a1a"
        draw shape = renderSvg testPage (diagramWithExtent unit [shape])
        -- Toward the lower left, as a fanned figure's moves are, so y is
        -- positive. No fan moves 0.7 down; it is chosen because it puts a y on
        -- a rounding tie, which no multiple of a fan's 1.5 does on this page.
        d = V2 (-4.5) 0.7
        fanAll = map (`FanPoint` d)
        -- Every x but 0.9 is one where 180 x + 10, moved 4.5 left, lands on a
        -- rounding tie, and so is the y 0.345925, where 190 - 180 y is moved
        -- 0.7 down: the order the sum is done in decides the last digit
        -- written. The fill's rings share the line's points or add their own.
        line = [V2 0.300025 0.345925, V2 0.300175 0.5, V2 0.300275 0.75]
        anticlockwise = [V2 0.300025 0.345925, V2 0.9 0.25, V2 0.300175 0.75]
        clockwise = [V2 0.300375 0.1, V2 0.300325 0.9, V2 0.9 0.1]
        -- No area in the model, exactly; moved alike, its corners round to an
        -- area of about 9e-13 on the page, one that runs clockwise there.
        flat = [V2 0.1 0.5, V2 0.2 0.6, V2 0.5 0.9]

    it "is tested on points where moving the point and moving the page differ" $ do
      -- What lets the next two tests fail: a writer that added the
      -- displacement to each point once it was on the page would write these.
      let toPage = pageTransform testPage (diagramWithExtent unit [])
          xs place = [formatNumber x | V2 x _ <- map place (line <> take 2 clockwise)]
          y place = [formatNumber v | V2 _ v <- map place (take 1 line)]
      xs (applyTransform (movedBy d toPage)) `shouldBe` ["59.504", "59.532", "59.55", "59.568", "59.558"]
      xs (\q -> applyTransform toPage q ^+^ d) `shouldBe` ["59.505", "59.531", "59.549", "59.567", "59.559"]
      y (applyTransform (movedBy d toPage)) `shouldBe` ["128.433"]
      y (\q -> applyTransform toPage q ^+^ d) `shouldBe` ["128.434"]

    it "writes an Offset's bytes when every point moves alike, as a line" $
      draw (Fanned (FanLine (solid ink 1) (fanAll line)))
        `shouldBe` draw (Offset d (Polyline (solid ink 1) line))

    it "writes an Offset's bytes when every point moves alike, as a fill of three rings" $ do
      -- The second ring is clockwise, so the writer turns it round. The third
      -- has no area in the model and is left as written, though on the page
      -- it runs clockwise by a rounding: red if a ring whose points all move
      -- alike were judged where it is drawn.
      draw (Fanned (FanFill ink (map fanAll [anticlockwise, clockwise, flat])))
        `shouldBe` draw (Offset d (Fill ink [anticlockwise, clockwise, flat]))

    it "keeps each point's displacement when a ring is dropped or turned round" $ do
      -- The first ring has two points and is dropped. The second is
      -- clockwise, each corner moved its own way, and is written turned round:
      -- (0, 0) at (10, 190) moved (1, 0), (0, 1) at (10, 10) moved (0, 2) and
      -- (1, 1) at (190, 10) moved (-3, 0). Red if the points were turned round
      -- without their displacements, or the dropped ring's displacements were
      -- handed to the next ring's points.
      let short = [FanPoint (V2 0.5 0.5) (V2 7 7), FanPoint (V2 0.6 0.6) (V2 8 8)]
          turned = [FanPoint (V2 0 0) (V2 1 0), FanPoint (V2 0 1) (V2 0 2), FanPoint (V2 1 1) (V2 (-3) 0)]
      draw (Fanned (FanFill ink [short, turned]))
        `shouldSatisfy` T.isInfixOf "<path d=\"M 10 12 L 11 190 L 187 10 Z\" fill=\"#1a1a1a\"/>"

    it "turns a ring round by where it lies, not by where it is drawn" $ do
      -- An anticlockwise triangle whose apex, (100, 172) on the page, is moved
      -- 30 down, past its base: drawn, the ring runs the other way, a face
      -- fanning has turned inside out. It is written as it lies, not turned
      -- back, which would hide that. Owner decision 79 has a page draw such a
      -- figure unfanned, a guard S38 of #644 builds
      -- (docs/notes/fan-faults.md).
      let insideOut = [FanPoint (V2 0 0) (V2 0 0), FanPoint (V2 1 0) (V2 0 0), FanPoint (V2 0.5 0.1) (V2 0 30)]
      draw (Fanned (FanFill ink [insideOut]))
        `shouldSatisfy` T.isInfixOf "<path d=\"M 10 190 L 190 190 L 100 202 Z\""

    it "judges a ring with no area in the model where it is drawn" $ do
      -- Three corners on one line, the last moved 20 down the page: no way
      -- round in the model, a triangle on the page. Written either way round
      -- it comes out the same, turned to run as the square does, so it adds
      -- to the paper rather than cutting a hole in it.
      let square = [FanPoint p (V2 0 0) | p <- [V2 0 0, V2 1 0, V2 1 1, V2 0 1]]
          sliver = [FanPoint (V2 0.2 0.5) (V2 0 0), FanPoint (V2 0.5 0.5) (V2 0 0), FanPoint (V2 0.8 0.5) (V2 0 20)]
      draw (Fanned (FanFill ink [square, sliver]))
        `shouldBe` draw (Fanned (FanFill ink [square, reverse sliver]))
      draw (Fanned (FanFill ink [square, sliver]))
        `shouldSatisfy` T.isInfixOf "M 10 10 L 10 190 L 190 190 L 190 10 Z M 100 100 L 46 100 L 154 120 Z"

  describe "end-to-end golden output" $ do
    it "renders unit-square.fold exactly as recorded" $
      renderFixture "test/fixtures/unit-square.fold"
        >>= goldenText "test/golden/unit-square.svg"

    it "renders diagonal-cp.fold exactly as recorded" $
      renderFixture "test/fixtures/diagonal-cp.fold"
        >>= goldenText "test/golden/diagonal-cp.svg"

    -- The only golden whose fixture is not FOLD, and the only test anywhere
    -- that takes a .cp all the way to a document. The specs in
    -- "Senbazuru.Import.CpSpec" pin the vertices and the creases; nothing but
    -- this would notice the reader keeping those and still drawing the model
    -- upside down, or at the wrong size, or without its border.
    it "renders bird-base.cp, whose fixture is not a FOLD file at all" $
      renderFixture "test/fixtures/bird-base.cp"
        >>= goldenText "test/golden/bird-base.svg"

    -- The whole chain the docs promise, in one file: a .cp with no vertices
    -- and no faces of its own is read, its endpoints merged, its faces traced,
    -- its angles taken from its assignments, folded, stacked, and drawn with
    -- the buried lines removed. Nothing shorter covers it -- the specs either
    -- side of this one check the pieces, and every one of them can stay green
    -- while the picture comes out mirrored, inside out, or a wireframe.
    it "folds bird-base.cp, which records neither faces nor angles" $
      renderFolded topDown "test/fixtures/bird-base.cp"
        >>= goldenText "test/golden/bird-base-folded.svg"

    -- Four faces meeting at one vertex, which is what pins the ordering: every
    -- fill comes before every crease, so the creases radiating from the centre
    -- are not painted over by the face next door.
    it "renders quarter-fold.fold, whose four faces meet at a point" $
      renderFixture "test/fixtures/quarter-fold.fold"
        >>= goldenText "test/golden/quarter-fold.svg"

    -- The first step of a folding sequence, with the arrow that makes it an
    -- instruction rather than a picture. Everything in this file is derived:
    -- the arrow comes from subtracting two frames, and neither frame says a
    -- word about arrows because FOLD has no way to.
    it "renders the first step of a sequence, arrow and all" $
      renderStep 0 "test/fixtures/quarter-fold-steps.fold"
        >>= goldenText "test/golden/quarter-fold-step-1.svg"

    -- The whole pipeline: three frames, each drawn, each given the arrow for the
    -- fold it asks for, all laid out at one scale and numbered. What comes out
    -- is a page of instructions, and nothing in the file mentions a step number
    -- or an arrow.
    it "renders a whole folding sequence as one numbered page" $
      renderSteps "test/fixtures/quarter-fold-steps.fold"
        >>= goldenText "test/golden/quarter-fold-steps.svg"

    -- Stated kinds, drawn as seen (06 R-06-9, A6). From above, figure 1's
    -- mountain fold has the hollow half head and the mountain dash, figure
    -- 2's valley the solid head and the valley dash, and the captions sit
    -- under their figures. Red if a stated mountain drew a solid head, or a
    -- line took its crease's letter.
    it "renders the quarter fold with its folds' kinds and captions, from above" $
      renderNoted topDown >>= goldenText "test/golden/quarter-fold-steps-noted.svg"

    -- The same notes seen from below: the page shows the paper's other side,
    -- so figure 1's mountain is drawn as a valley, solid head and valley
    -- dash, and figure 2's valley as a mountain, while the captions read as
    -- written. Red if heads or dashes were not swapped, or a caption was.
    it "renders the same notes from below, valley and mountain swapped" $
      renderNoted bottomUp >>= goldenText "test/golden/quarter-fold-steps-noted-bottom.svg"

    -- The bird base's sixteen states, with the arrow inferred between each
    -- pair. No other golden draws this file with arrows. A pair moved by one
    -- rigid motion of the whole model is a change of presentation, a
    -- turn-over or a rotation, and gets no arrow (PRD 05, L3); none of these
    -- pairs is one, so every arrow here stays (PRD 09 section 1.3). Turns red
    -- if a fold is taken for a turn-over.
    it "renders the bird base's sequence with every inferred arrow" $
      renderSteps "examples/bird-base-sequence.fold"
        >>= goldenText "test/golden/bird-base-sequence-arrows.svg"

    -- The blintz run's six states, as the runner wrote them to
    -- examples/blintz-sequence.fold (#512): a square whose four corners are
    -- folded behind to its centre one at a time, then the first reopened.
    -- They go through the same 'stepPage' call `render --steps --arrows`
    -- makes. checked-blintz.svg draws the same run, but as a study gallery:
    -- eleven figures from the gallery's own camera. So this is the only
    -- golden pinning the file's own page, pinned before M3 reroutes
    -- 'stepPage' (#636, PRD 09 section 1.3). Every pair folds or unfolds one
    -- corner, so none is a presentation change and all five arrows stay.
    -- Turns red if a fold is taken for a turn-over.
    it "renders the blintz run's written states with every inferred arrow" $
      renderSteps "examples/blintz-sequence.fold"
        >>= goldenText "test/golden/blintz-sequence-arrows.svg"

    -- These two are 3D folded forms. Before the camera existed they rendered as
    -- flattened top-down projections; these goldens pin the isometric view that
    -- replaced that. They also pin the folded-form notation: every edge solid,
    -- no dash arrays anywhere, because the dashes mean "a fold still to be made"
    -- and these models are already folded.
    -- Computed geometry rather than geometry read from a file: the quarter fold
    -- collapses to one quadrant with four layers, so the golden is a small
    -- square of coincident edges. If the sign convention ever flips, half the
    -- model lands somewhere else and this file changes. The four fills all
    -- cover the same square; what the golden pins is their order, worked out
    -- from the creases, which reads bottom-left, bottom-right, top-right,
    -- top-left quadrant.
    it "renders quarter-fold.fold after folding it" $
      renderFolded topDown "test/fixtures/quarter-fold.fold"
        >>= goldenText "test/golden/quarter-fold-folded.svg"

    -- Three panels of different widths, so the layer order is visible: the
    -- long third panel is painted last and covers most of the other two. Fold
    -- a strip of paper in three and look.
    it "renders letter-fold.fold after folding it" $
      renderFolded topDown "test/fixtures/letter-fold.fold"
        >>= goldenText "test/golden/letter-fold-folded.svg"

    -- Seen edge-on, as --view front and --view side look, the folded letter is
    -- a line and neither side of the paper shows, so which panels get painted
    -- is a choice: Render.CreasePattern counts edge-on as above. These are the
    -- pages main drew before that rule was rewritten over
    -- Render.Camera.seenFrom, written out here rather than as golden files,
    -- since PRD 06's A2 allows only the goldens its table lists. Counting
    -- edge-on as below paints other panels from the front, and both pages in
    -- the underside's colour, #e5ded1, so both turn red.
    it "draws the folded letter fold edge-on as seen from above, from the front and the side" $ do
      renderFolded frontOn "test/fixtures/letter-fold.fold"
        >>= ( `shouldBe`
                edgeOnPage
                  [ "    <path d=\"M 10 100 L 10 100 L 40 100 L 40 100 Z M 190 100 L 190 100 L 40 100 L 40 100 Z\" fill=\"#faf8f3\"/>",
                    "    <path d=\"M 40 100 L 40 100\" stroke=\"#1a1a1a\" stroke-width=\"1\"/>",
                    "    <path d=\"M 10 100 L 190 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 190 100 L 190 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 190 100 L 10 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 10 100 L 10 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>"
                  ]
            )
      renderFolded sideOn "test/fixtures/letter-fold.fold"
        >>= ( `shouldBe`
                edgeOnPage
                  [ "    <path d=\"M 10 100 L 10 100 L 190 100 L 190 100 Z M 10 100 L 10 100 L 190 100 L 190 100 Z\" fill=\"#faf8f3\"/>",
                    "    <path d=\"M 10 100 L 190 100\" stroke=\"#1a1a1a\" stroke-width=\"1\"/>",
                    "    <path d=\"M 10 100 L 10 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 10 100 L 190 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 190 100 L 190 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>",
                    "    <path d=\"M 190 100 L 10 100\" stroke=\"#1a1a1a\" stroke-width=\"1.6\"/>"
                  ]
            )

    -- The first real model: the traditional crane from Flat-Folder's corpus,
    -- 72 faces folded flat and stacked by the solver. The table says it has
    -- five valid stackings; this pins the one the solver chooses, so a change
    -- to how it chooses among them shows up as a diff rather than silently.
    it "renders the crane after folding it" $
      renderFolded topDown "test/fixtures/crane.fold"
        >>= goldenText "test/golden/crane-folded.svg"

    -- The crane again, fanned: each corner of its paper drawn toward the
    -- lower left by 1.5 page units for each sheet over it, counting at most
    -- six (PRDs/06 §10). The picture that shows what a fan is for and what
    -- it costs on a deep model. Read rasterised before it was kept: the
    -- outline of crane-folded.svg where nothing lies over it, and fine
    -- lines spreading to the lower left under the wings and the body, where
    -- the sheets are stacked. Red if a buried sheet were drawn at the
    -- model's own weight, which turns those lines into black bands. Slow
    -- with the other crane-sized fixtures.
    slow $
      it "renders the crane fanned" $
        renderFoldedWith (defaultTheme {themeLayers = fanned}) topDown "test/fixtures/crane.fold"
          >>= goldenText "test/golden/crane-folded-fanned.svg"

    -- The claim the `fold` verb turns on, and the reason its acceptance
    -- criterion is stated in bytes: a folded shape written out as FOLD and read
    -- back draws the same picture as the one still in memory. Every number in
    -- the file has been through the writer's rounding and the decoder's parse,
    -- and the picture is what says whether any of it mattered.
    --
    -- What this does *not* pin, despite the temptation to claim it: a lost
    -- signed zero. The writer does turn -0.0 into 0 -- Scientific's coefficient
    -- is an Integer and has no sign -- and folding does produce negative zeros.
    -- But formatNumber normalises -0.0 to "0" on the way to the page as well,
    -- so both sides of this comparison are blind to the sign in the same way.
    -- Catching that needs the frames compared, not the pictures.
    --
    -- The two sides differ in one more way on purpose. The frame in memory
    -- carries no faceOrders and has its layers solved while it is drawn; the
    -- one from the file carries all 892 of them and is drawn by what it says.
    -- Equal output means the writer preserved the solved order too.
    --
    -- The document is assembled by soleFrame, which is what the verb itself
    -- calls. Building it by hand here is how this test would come to guard a
    -- shape the CLI stopped writing -- see renderSteps above, which learnt it.
    it "draws a folded crane the same after a trip through the FOLD writer" $ do
      f <- decodedFixture "test/fixtures/crane.fold"
      folded <- either (fail . ("fold failed: " <>) . show) pure (foldFrame (keyFrame f))
      orders <-
        either (fail . ("stacking failed: " <>) . T.unpack . renderFoldError) pure $
          layerOrderFor defaultBudget folded
      let saved = soleFrame (folded {faceOrders = fromMaybe [] orders}) f
      bytes <- either (fail . show) pure (encodeFoldFile saved)
      reread <- case decodeFoldFile bytes of
        Left err -> fail ("decode failed: " <> err)
        Right g -> pure (keyFrame g)
      viaFile <- drawFrame defaultTheme FoldedFormNotation topDown reread
      direct <- drawFrame defaultTheme FoldedFormNotation topDown folded
      viaFile `shouldBe` direct

    -- The one golden that exercises the underside, and the only one with both
    -- paper colours in it. Turning a model over is not the same picture upside
    -- down: a different set of faces is on top, and each shows whichever side
    -- of the sheet happens to face the reader. A regression that swapped the
    -- two colours, or that read the side of the paper backwards, leaves every
    -- other golden here byte for byte identical.
    it "renders the kabuto from underneath, where both sides of the paper show" $
      renderFolded bottomUp "test/fixtures/kabuto.fold"
        >>= goldenText "test/golden/kabuto-underside.svg"

    -- The offset view, on the model that has nothing else to show: folded, the
    -- quarter fold is four squares in exactly the same place, so the golden
    -- above is one square and this one is four, stepped up and to the right in
    -- the order the solver found -- bottom-left quadrant lowest. The two paper
    -- colours alternate, because each quadrant turns over as it folds.
    it "renders the quarter fold with its layers stepped apart" $
      renderFoldedWith (defaultTheme {themeLayers = OffsetBy 4}) topDown "test/fixtures/quarter-fold.fold"
        >>= goldenText "test/golden/quarter-fold-offset.svg"

    -- The middle panel of the letter fold is buried whole, so the ordinary
    -- picture has two outlines in it and this one has three.
    it "renders the letter fold with its layers stepped apart" $
      renderFoldedWith (defaultTheme {themeLayers = OffsetBy 4}) topDown "test/fixtures/letter-fold.fold"
        >>= goldenText "test/golden/letter-fold-offset.svg"

    -- The offset view's fallback, and the only golden that reaches it. simple.fold
    -- has paper in the air, so there are no visible regions to tell the model
    -- from the stack it stands on: every line is drawn at full weight, and the
    -- paper goes down one face at a time rather than one area per layer. That
    -- last part is what this pins. Three of its four faces are unordered and so
    -- share a layer, and they overlap once projected -- merging them into one
    -- area, which is right for a model folded flat, discards the depth order
    -- among them and paints the far face over the near one.
    it "renders a folded form in the air with its layers stepped apart" $
      renderFixtureWith
        (defaultTheme {themeLayers = OffsetBy 8})
        FoldedFormNotation
        isometric
        "test/fixtures/simple.fold"
        >>= goldenText "test/golden/simple-iso-offset.svg"

    it "renders simple.fold from the isometric view" $
      renderFixtureFrom FoldedFormNotation isometric "test/fixtures/simple.fold"
        >>= goldenText "test/golden/simple-iso.svg"

    it "renders squaretwist.fold from the isometric view" $
      renderFixtureFrom FoldedFormNotation isometric "test/fixtures/squaretwist.fold"
        >>= goldenText "test/golden/squaretwist-iso.svg"
