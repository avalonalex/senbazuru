-- |
-- Module      : Senbazuru.Cli
-- Description : Command-line interface for senbazuru.
--
-- Lives in the executable rather than the library on purpose: the library
-- should stay usable from GHCi and from other programs without dragging in an
-- argument parser. The rule of thumb is that this module contains no logic
-- worth testing — it parses flags, calls into the library, and prints.
module Senbazuru.Cli
  ( runCli,
    Command (..),
    RenderOptions (..),
    CheckOptions (..),
    CreaseOptions (..),
    ExportOptions (..),
    commandParser,
  )
where

import Control.Monad (unless, when)
import Data.Bifunctor (first)
import Data.ByteString qualified as BS
import Data.List (nubBy)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isJust)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Data.Version (makeVersion, showVersion)
import Numeric (showFFloat)
import Options.Applicative
import Senbazuru.Diagram (Colour (..), Diagram)
import Senbazuru.Diagram.Fan (FanFaults (..), fanFaultsOn)
import Senbazuru.Diagram.Layout (Grid (..), defaultGrid)
import Senbazuru.Diagram.Page (FittedPage (..), Height (..))
import Senbazuru.Diagram.Style (Layering (..), Theme (..), defaultTheme, fanned)
import Senbazuru.Explain (Explain (..), decimal, tshow)
import Senbazuru.Fold.Creasing (creaseAlong)
import Senbazuru.Fold.Load (LoadError (..), encodeFoldFile, loadFile, readSequenceText, saveFoldFile)
import Senbazuru.Fold.Query (FoldError, FrameKind (..), frameKind, frameVertices)
import Senbazuru.Fold.Types
  ( Assignment (..),
    FoldFile (..),
    Frame (..),
    allFrames,
    assignmentCode,
    replacingFrame,
    soleFrame,
  )
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.FlatFold
  ( Report,
    Tolerance (..),
    checkFrame,
    defaultTolerance,
    renderReport,
    reportViolations,
  )
import Senbazuru.Origami.Folding (FoldingError (..), foldFrame)
import Senbazuru.Origami.Stacking
  ( Budget (..),
    Choice (..),
    Stackings (..),
    componentCount,
    defaultBudget,
    layerOrderFor,
    solveStackingAs,
    stackingSpace,
    stateCount,
  )
import Senbazuru.Origami.Step (Motion, motionsAcross)
import Senbazuru.Origami.ThroughLayers (creaseThroughLayers)
import Senbazuru.Render.Camera (Basis, SeenFrom (..), View (..), defaultView, namedView, viewNames)
import Senbazuru.Render.CreasePattern (basisFor, creasePatternAuto, withArrows)
import Senbazuru.Render.Gltf (ExportMode (..), GltfError, renderGlb)
import Senbazuru.Render.Sequence (RunPageError (..), runPage, stepNotes)
import Senbazuru.Render.Steps (StepError (..), pageSide, stepPageOn)
import Senbazuru.Render.Svg (Page (..), defaultPage, renderSvg)
import Senbazuru.Sequence.Check (checkSequence, checkedSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Error (SequenceError (..), SheetProblem (..))
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (Run (..), renderRunReport, runRefusal)
import Senbazuru.Sequence.Run (RunSettings (..), defaultRunSettings, runSequence)
import Senbazuru.Sequence.RunPlan (GlbScenes (..), PageFan (..), PageFlags (..), Plan (..), RunOptions (..), checkSummary, chooseState, oppositeSideWarning, planRun, refusalLines)
import Senbazuru.Sequence.Syntax (SourceFile (..), sourceFiles)
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)

-- | What the user asked for.
data Command
  = Render RenderOptions
  | Info InfoOptions
  | Check CheckOptions
  | Export ExportOptions
  | Crease CreaseOptions
  | Fold FoldOptions
  | -- | Not @Run@: that is the runner's result type, in
    -- "Senbazuru.Sequence.Record", and the two would clash wherever both are
    -- imported.
    RunSource RunOptions
  deriving stock (Eq, Show)

-- | Options for the @crease@ subcommand.
--
-- The first verb that writes a crease pattern rather than a picture of one,
-- and so the first caller the FOLD writer has had.
data CreaseOptions = CreaseOptions
  { creaseInput :: FilePath,
    -- | 'Nothing' writes to stdout, as @render@ and @export@ do.
    creaseOutput :: Maybe FilePath,
    creaseFrame :: Maybe Int,
    creaseFrom :: (Double, Double),
    creaseTo :: (Double, Double),
    creaseAs :: Assignment,
    -- | Read the two ends on the model the pattern folds into, rather than on
    -- the pattern, and crease every layer under the line between them. What is
    -- written out is still the pattern.
    creaseFolded :: Bool
  }
  deriving stock (Eq, Show)

-- | Options for the @fold@ subcommand.
--
-- The same choices @render --fold@ makes about /which/ paper to fold, and none
-- about how it looks: this verb writes the paper itself rather than a picture
-- of it.
data FoldOptions = FoldOptions
  { foInput :: FilePath,
    -- | 'Nothing' writes to stdout, as @crease@ does.
    foOutput :: Maybe FilePath,
    foFrame :: Maybe Int,
    foStacking :: [Int],
    foBudget :: Budget
  }
  deriving stock (Eq, Show)

-- | Options for the @export@ subcommand.
--
-- A subset of 'RenderOptions': the ones that choose /which paper/ to draw,
-- and none of the ones that choose how a page looks, since a 3D model has no
-- page.
data ExportOptions = ExportOptions
  { eoInput :: FilePath,
    -- | 'Nothing' writes the bytes to stdout, as @render@ does its text.
    eoOutput :: Maybe FilePath,
    eoFrame :: Maybe Int,
    eoFold :: Bool,
    eoStacking :: [Int],
    eoBudget :: Budget,
    -- | Omit the derived visible scene and keep every material panel.
    -- Useful for inspection in viewers without a scene selector.
    eoAllLayers :: Bool
  }
  deriving stock (Eq, Show)

-- | Options for the @info@ subcommand.
data InfoOptions = InfoOptions
  { ioInput :: FilePath,
    -- | Summarise the layers of each frame /folded/, as @render --fold@ draws
    -- it, rather than of the frame as the file stores it.
    ioFold :: Bool,
    ioBudget :: Budget
  }
  deriving stock (Eq, Show)

-- | Options for the @check@ subcommand.
data CheckOptions = CheckOptions
  { coInput :: FilePath,
    coFrame :: Int,
    -- | Kawasaki's alternating sum counts as zero within this many degrees.
    -- Degrees rather than radians because that is the unit the rest of the
    -- origami world states angles in, and the unit the message prints.
    coTolerance :: Double
  }
  deriving stock (Eq, Show)

-- | Options for the @render@ subcommand.
data RenderOptions = RenderOptions
  { roInput :: FilePath,
    -- | 'Nothing' writes to stdout, so the tool composes in a pipeline.
    roOutput :: Maybe FilePath,
    -- | 'Nothing' means frame 0. Kept optional so that asking for a frame and
    -- asking for every frame can be told apart.
    roFrame :: Maybe Int,
    roWidth :: Double,
    roHeight :: Double,
    roMargin :: Double,
    roTransparent :: Bool,
    roHideFlat :: Bool,
    roNoFill :: Bool,
    -- | Fold the crease pattern before drawing it, instead of drawing the
    -- pattern itself.
    roFold :: Bool,
    -- | Draw the fold this step performs, worked out from the next frame.
    roArrows :: Bool,
    -- | Lay every frame out as a numbered grid instead of drawing one.
    roSteps :: Bool,
    roColumns :: Int,
    -- | Where to look from and which way up. The basis is resolved during
    -- argument parsing, so an unknown view name never reaches this record.
    roView :: View,
    -- | Which layer order to draw, one index per component that has a choice.
    -- Empty means the first of each, which is what every version so far drew.
    roStacking :: [Int],
    roBudget :: Budget,
    -- | Page units between one layer of a folded model and the next.
    --
    -- 'Nothing' when the flag was left off, which is not the same as zero: a
    -- flag left off defers to the theme, and @--offset 0@ says to draw the
    -- layers where the paper is whatever the theme would have done. They are
    -- the same picture today and a themed default would part them.
    roOffset :: Maybe Double,
    -- | Draw a flat folded model fanned: each corner of the paper a little
    -- toward the page's lower left for each sheet lying over it.
    roFan :: Bool
  }
  deriving stock (Eq, Show)

runCli :: IO ()
runCli = execParser opts >>= run
  where
    opts =
      info
        (commandParser <**> helper <**> versionOption)
        ( fullDesc
            <> progDesc "Render FOLD, .cp and .opx crease patterns to SVG diagrams"
            <> header "senbazuru - origami diagrams from crease pattern files"
        )
    versionOption =
      infoOption
        ("senbazuru " <> showVersion version)
        (long "version" <> help "Show version and exit")
    -- Hard-coded rather than pulled from the Cabal-generated Paths_senbazuru,
    -- which would stop this module loading under a bare ghci.
    version = makeVersion [0, 1, 0, 0]

-- | Every verb. The ones that read FOLD are also named in
-- 'Senbazuru.Sequence.RunPlan.refusalLines', for a FOLD file handed to @run@;
-- the test suite cannot see this module, so a verb added here belongs there
-- by hand.
commandParser :: Parser Command
commandParser =
  hsubparser
    ( command
        "render"
        (info (Render <$> renderOptions) (progDesc "Render a frame to SVG"))
        <> command
          "info"
          (info (Info <$> infoOptions) (progDesc "Summarise a file"))
        <> command
          "check"
          ( info
              (Check <$> checkOptions)
              ( progDesc
                  "Check every interior vertex against Maekawa's and Kawasaki's theorems"
              )
          )
        <> command
          "export"
          (info (Export <$> exportOptions) (progDesc "Write a frame as a 3D model (glTF binary)"))
        <> command
          "crease"
          (info (Crease <$> creaseOptions) (progDesc "Draw a crease on a pattern and write it out"))
        <> command
          "fold"
          ( info
              (Fold <$> foldOptions)
              (progDesc "Fold a crease pattern and write the folded shape out as FOLD")
          )
        <> command
          "run"
          ( info
              (RunSource <$> runOptions)
              ( progDesc
                  "Run a fold sequence source and write its states as FOLD, as a page of steps, or one as a 3D model; --check only checks it"
              )
          )
    )

foldOptions :: Parser FoldOptions
foldOptions =
  FoldOptions
    <$> inputArg
    <*> outputOption "FILE.fold"
    <*> frameOption
    <*> stackingOption
    <*> budgetOption

creaseOptions :: Parser CreaseOptions
creaseOptions =
  CreaseOptions
    <$> inputArg
    <*> outputOption "FILE.fold"
    <*> frameOption
    <*> option
      point
      ( long "from"
          <> metavar "X,Y"
          <> help "One end of the crease (use --from=-1,0 for a negative coordinate)"
      )
    <*> option
      point
      ( long "to"
          <> metavar "X,Y"
          <> help "The other end (use --to=-1,0 for a negative coordinate)"
      )
    <*> assignmentOption
    <*> switch
      ( long "folded"
          <> help
            ( "Read --from and --to on the model the pattern folds into, and"
                <> " crease every layer under that line. Writes the pattern"
            )
      )

-- | @x,y@ as a point.
--
-- A comma rather than a space so that one end is one value: four separate
-- numbers would be four things to keep in the right order, and a transposed
-- pair is a crease somewhere else that nothing would complain about.
--
-- Named options rather than positional arguments, which is not a style
-- preference. A coordinate may be negative, and every @.cp@ and @.opx@ in
-- existence is drawn on the square from @(-200, -200)@ to @(200, 200)@ — so a
-- positional @-200,-200@ is read as a flag and the verb is unusable on the
-- commonest crease patterns there are. As an option value it still needs the
-- @=@ form, @--from=-200,-200@, which is a rule of the argument parser rather
-- than one of ours; the help text says so.
point :: ReadM (Double, Double)
point = eitherReader $ \raw -> case break (== ',') raw of
  (x, ',' : y) -> (,) <$> number "x" x <*> number "y" y
  _ -> Left ("expected a point as x,y, not " <> raw)
  where
    -- Finite, for the reason --rotate and --offset are: a coordinate that
    -- is not a number reaches the geometry and every question asked of it
    -- answers NaN, which formats as 0 and stacks half a model on the origin
    -- without a word. `reads` accepts "NaN" and "Infinity" quite happily.
    number what raw = case reads raw of
      [(v, "")] | isNaN v || isInfinite v -> Left (what <> " of the point is not a number: " <> raw)
      [(v, "")] -> Right v
      _ -> Left (what <> " of the point is not a number: " <> raw)

-- | Which kind of crease to draw. One flag rather than an argument taking a
-- letter, because @--valley@ is what a book calls it and @V@ is what the file
-- calls it.
assignmentOption :: Parser Assignment
assignmentOption =
  flag' Mountain (long "mountain" <> help "A mountain fold (M)")
    <|> flag' Valley (long "valley" <> help "A valley fold (V)")
    <|> flag' Flat (long "flat" <> help "A crease that is drawn and not folded (F)")
    <|> flag' Unassigned (long "unassigned" <> help "A crease whose direction is not decided yet (U)")

exportOptions :: Parser ExportOptions
exportOptions =
  ExportOptions
    <$> inputArg
    <*> outputOption "FILE.glb"
    <*> frameOption
    <*> foldSwitch
    <*> stackingOption
    <*> budgetOption
    <*> switch (long "all-layers" <> help "Export only the complete paper scene; coincident layers may flicker in generic viewers")

checkOptions :: Parser CheckOptions
checkOptions =
  CheckOptions
    <$> inputArg
    <*> option
      auto
      ( long "frame"
          <> metavar "N"
          <> value 0
          <> showDefault
          <> help "Which frame to check (0 is the key frame)"
      )
    <*> option
      -- Rejected during parsing rather than checked later: a negative tolerance
      -- makes `abs sum > tolerance` true for every vertex, so the tool would
      -- confidently report that an alternating sum of 0.0000 degrees is not 0.
      (nonNegative "tolerance" "degrees" =<< auto)
      ( long "tolerance"
          <> metavar "DEG"
          <> value (degreesOf defaultTolerance)
          -- Spelled out rather than shown, because the default is a round
          -- number of radians and Haskell's Show would print its value in
          -- degrees as 5.729577951308233e-4.
          <> showDefaultWith (\d -> showFFloat (Just 6) d "")
          <> help
            ( "How far Kawasaki's alternating sum may sit from zero and still"
                <> " pass. Raise it for files whose coordinates are heavily rounded"
            )
      )
  where
    degreesOf t = toleranceRadians t * 180 / pi

infoOptions :: Parser InfoOptions
infoOptions =
  InfoOptions
    <$> inputArg
    <*> switch
      ( long "fold"
          <> help
            ( "Report the layers of each frame folded along its own angles, as"
                <> " render --fold draws it. A crease pattern has no layers"
                <> " until it is folded, so this is the only way to see what"
                <> " --stacking can choose between"
            )
      )
    <*> budgetOption

-- | How hard the layer solver may look before giving up, in guesses.
--
-- Offered on both verbs that run the solver, because a model it gives up on is
-- one @info@ has to explain and @render@ has to refuse, and a reader who raises
-- it for one wants it raised for the other.
budgetOption :: Parser Budget
budgetOption =
  Budget
    <$> option
      -- Through Integer for the reason --stacking is: `auto` at type Int wraps
      -- rather than refusing, so a budget too large to be one silently became a
      -- small one.
      (positiveBudget =<< auto)
      ( long "layer-budget"
          <> metavar "N"
          <> value (budgetGuesses defaultBudget)
          <> showDefault
          <> help
            ( "How many guesses the layer solver may make in one part of a model"
                <> " before giving up. Raise it for a model it cannot settle"
            )
      )

-- | A layer budget, which has to be a positive number of guesses.
positiveBudget :: Integer -> ReadM Int
positiveBudget n
  | n > 0 && n <= toInteger (maxBound :: Int) = pure (fromInteger n)
  | otherwise = readerError "the layer budget must be a positive number of guesses"

-- | @run@'s frame number, read through 'Integer' for the reason
-- 'positiveBudget' is. Zero is let through here: it is refused when there is
-- a count of states to name alongside it.
frameNumber :: Integer -> ReadM Int
frameNumber n
  | n >= 0 && n <= toInteger (maxBound :: Int) = pure (fromInteger n)
  | otherwise = readerError "the frame must be a whole number of frames"

-- | @run@'s column count, through 'Integer' likewise.
columnCount :: Integer -> ReadM Int
columnCount n
  | n >= 1 && n <= toInteger (maxBound :: Int) = pure (fromInteger n)
  | otherwise = readerError "columns must be a whole number, at least 1"

-- | Degrees in, radians out.
--
-- Every angle this module reads is in degrees, because that is the unit the
-- origami world states angles in and the unit the help text prints; the
-- library's camera and turns take radians, but for
-- "Senbazuru.Geometry.Rigid"'s 'rotationAboutDegrees', which takes the degrees
-- a FOLD file holds. One conversion rather than one per flag.
toRadians :: Double -> Double
toRadians d = d * pi / 180

-- | Refuse a distance or a tolerance that is not one: negative, or not a
-- number at all.
--
-- One reader for nonnegative quantities, each naming what it is and
-- what it is measured in. Rejected during parsing rather than checked later,
-- so the usage text says which flag and no file is opened first. A negative
-- tolerance would pass every vertex; a negative offset reads a
-- minus sign as a direction, which is a guess about what someone meant; and
-- NaN or Infinity reaches 'formatNumber' or the float32 packer, which write
-- them as nothing in particular.
nonNegative :: String -> String -> Double -> ReadM Double
nonNegative what unit d
  | d >= 0 && not (isNaN d) && not (isInfinite d) = pure d
  | otherwise = readerError (what <> " must be a non-negative number of " <> unit)

-- | A side of @run@'s page, which has to be longer than the page's margins
-- on both sides together.
--
-- The page keeps 'defaultPage''s margin, and a side no longer than two of
-- them leaves 'Senbazuru.Geometry.fitBox' a box of no size or less to fit the
-- figures into. A scale of zero draws every figure as a point, and a negative
-- one draws it turned round, a half turn on the page, with no error either way.
-- @render@ takes @--margin@ too, and keeps its own rule.
pageLength :: String -> Double -> ReadM Double
pageLength what d
  -- A NaN fails the comparison, and so is refused with the rest.
  | d > least && not (isInfinite d) = pure d
  | otherwise =
      readerError
        ( what
            <> " must be a number of points more than "
            <> T.unpack (decimal least)
            <> ", the page's margin of "
            <> T.unpack (decimal (pageMargin defaultPage))
            <> " on each side"
        )
  where
    least = 2 * pageMargin defaultPage

-- | Refuse an angle that is not a number.
--
-- `read` for a Double happily returns NaN, Infinity, and 1e400 — and every one
-- of those propagates through the arithmetic until it reaches 'formatNumber',
-- which prints it as 0. A file drawn with one is not wrong-looking, it is
-- blank, which is the worst way for a flag to fail.
finite :: Double -> ReadM Double
finite d
  | isNaN d || isInfinite d = readerError "the rotation must be a number of degrees"
  | otherwise = pure d

-- | A column count below one describes no page, and quietly rounding it up to
-- one would answer a question nobody asked.
atLeastOne :: Int -> ReadM Int
atLeastOne n
  | n >= 1 = pure n
  | otherwise = readerError "columns must be at least 1"

-- | The input file, in any format senbazuru reads.
--
-- The metavar says @FILE@ rather than @FILE.fold@ because
-- 'Senbazuru.Fold.Load.loadFile' picks the reader from the extension and takes
-- three: @--help@ that named only one was how a reader learned the other two
-- were unsupported.
inputArg :: Parser FilePath
inputArg =
  argument
    str
    ( metavar "FILE"
        <> help "Input crease pattern: .fold, .cp or .opx (anything else is read as FOLD)"
    )

-- | Where to write, for the verbs that write one thing.
--
-- The metavar is the argument because it is the only difference between the
-- four: every verb that writes offers @-o@ with the same long name, the same
-- short name and the same help, and says only what kind of file it produces.
-- Kept as one parser for the reason 'inputArg' and 'frameOption' are — the
-- fourth copy is where a wording change starts missing a verb.
outputOption :: String -> Parser (Maybe FilePath)
outputOption metaVar =
  optional
    ( strOption
        ( long "output"
            <> short 'o'
            <> metavar metaVar
            <> help "Output file (default: stdout)"
        )
    )

-- | Which frame, for the verbs that work on one. 'Nothing' means the key
-- frame, kept optional so that asking for a frame and asking for every frame
-- can be told apart.
frameOption :: Parser (Maybe Int)
frameOption =
  optional
    ( option
        auto
        ( long "frame"
            <> metavar "N"
            <> help "Which frame to use (default: 0, the key frame)"
        )
    )

-- | Fold the crease pattern first, for the verbs that draw a folded form.
foldSwitch :: Parser Bool
foldSwitch =
  switch
    ( long "fold"
        <> help
          ( "Fold the crease pattern along its fold angles and use the result"
              <> " instead of the pattern"
          )
    )

-- | Which layer order, for the verbs that need one.
stackingOption :: Parser [Int]
stackingOption =
  option
    (indices . T.pack =<< str)
    ( long "stacking"
        <> metavar "N[,N...]"
        <> value []
        <> help
          ( "Which layer order to use, when a model has several: one index"
              <> " per part of it that has a choice, in the order info lists"
              <> " them. Default: the first of each"
          )
    )
  where
    -- A comma-separated list of non-negative indices, refused during parsing
    -- like every other malformed option. "1," is a typo rather than a request
    -- for a default, so an empty field is rejected rather than filled in.
    indices :: Text -> ReadM [Int]
    indices raw = traverse (one . T.unpack) (T.splitOn "," raw)
      where
        one field = case reads field of
          -- Read as an Integer and narrowed afterwards. Reading straight into
          -- an Int wraps modulo 2^64 before any check can run, so a number too
          -- large to be an index came out as a perfectly good smaller one and
          -- drew a picture nobody asked for.
          [(n, "")] | n >= 0 && n <= toInteger (maxBound :: Int) -> pure (fromInteger n)
          _ ->
            readerError
              ( "--stacking wants comma-separated whole numbers from 0, not "
                  <> show (T.unpack raw)
              )

-- | @--view@'s name, metavar and help, which @render@ and @run@ share so that
-- both take the same names under one help string. Each reads the name its own
-- way: @render@ into a basis, @run@ into a name its plan holds.
viewFlag :: Mod OptionFields a
viewFlag =
  long "view"
    <> metavar "NAME"
    <> help
      ( "Viewing angle: "
          <> T.unpack (T.intercalate ", " viewNames)
          <> " (default: chosen from the geometry -- flat models are"
          <> " viewed from above, solid ones isometrically)"
      )

-- | The options of @run@. Every flag is optional, with no default filled in,
-- so that the plan can tell @--columns 3@ typed from the default 3 and refuse
-- the first with @--check@. The defaults apply when a run writes something.
runOptions :: Parser RunOptions
runOptions =
  RunOptions
    <$> argument str (metavar "SOURCE" <> help "A fold sequence source, .foldseq")
    <*> switch
      ( long "check"
          <> help "Parse and check the source and print one line; fold no paper and open no sheet"
      )
    <*> outputOption "OUT.fold|OUT.svg|OUT.glb"
    <*> switch (long "report" <> help "Describe what each move did, on stderr, once the run is done")
    <*> optional
      ( option
          (positiveBudget =<< auto)
          ( long "layer-budget"
              <> metavar "N"
              <> help
                ( "How many guesses the layer solver may make in one part of a model"
                    <> " before giving up (default: "
                    <> show (budgetGuesses defaultBudget)
                    <> ")"
                )
          )
      )
    <*> optional
      ( option
          (frameNumber =<< auto)
          ( long "frame"
              <> metavar "N"
              <> help "With .glb, which frame to write, counted as every verb counts them (default: the last)"
          )
      )
    <*> switch (long "all-layers" <> help "With .glb, export only the complete paper scene")
    <*> optional
      ( option
          (columnCount =<< auto)
          (long "columns" <> metavar "N" <> help ("With .svg, figures across the page (default: " <> show (gridColumns (defaultGrid defaultTheme)) <> ")"))
      )
    <*> optional (option (maybeReader (\name -> T.pack name <$ namedView (T.pack name))) viewFlag)
    <*> optional
      ( option
          (pageLength "the page width" =<< auto)
          (long "width" <> metavar "PT" <> help ("With .svg, the page width (default: " <> T.unpack (decimal (pageWidth defaultPage)) <> ")"))
      )
    <*> optional
      ( option
          (pageLength "the page height" =<< auto)
          ( long "height"
              <> metavar "PT"
              <> help
                ( "With .svg, the page height, to which a page with captions shrinks its figures"
                    <> " (default: as tall as its rows need with captions, "
                    <> T.unpack (decimal (pageHeight defaultPage))
                    <> " without)"
                )
          )
      )
    <*> switch
      ( long "no-fan"
          <> help
            ( "With .svg, draw each flat figure with its layers laid flat, as"
                <> " render draws without --fan, rather than fanned toward the"
                <> " lower left"
            )
      )
    <*> optional (strOption (long "author" <> metavar "TEXT" <> help "With .fold, the file's author"))
    <*> optional (strOption (long "description" <> metavar "TEXT" <> help "With .fold, the file's description"))

renderOptions :: Parser RenderOptions
renderOptions =
  RenderOptions
    <$> inputArg
    <*> outputOption "FILE.svg"
    <*> frameOption
    <*> option
      auto
      (long "width" <> metavar "PT" <> value (pageWidth defaultPage) <> showDefault <> help "Page width")
    <*> option
      auto
      (long "height" <> metavar "PT" <> value (pageHeight defaultPage) <> showDefault <> help "Page height")
    <*> option
      auto
      (long "margin" <> metavar "PT" <> value (pageMargin defaultPage) <> showDefault <> help "Page margin")
    <*> switch
      (long "transparent" <> help "Omit the white background rectangle")
    <*> switch
      (long "hide-flat" <> help "Do not draw flat (F) or unassigned (U) creases")
    <*> switch
      ( long "no-fill"
          <> help
            ( "Draw every crease and fill nothing: a wireframe. Also the way to"
                <> " render a file whose layers cannot be stacked, since nothing"
                <> " then needs to know which is on top"
            )
      )
    <*> foldSwitch
    <*> switch
      ( long "arrows"
          <> help
            ( "Draw the fold that takes this frame to the next one, as a book"
                <> " does: the arrow goes on the picture of the paper before the"
                <> " fold. The last frame has no next one, and so no arrows"
            )
      )
    <*> switch
      ( long "steps"
          <> help
            ( "Lay every frame of the file out as one numbered page of figures,"
                <> " all at the same scale, instead of drawing a single frame"
            )
      )
    <*> option
      -- Rejected during parsing, as --tolerance is: a column count below one
      -- describes no page, and quietly rounding it up to one would answer a
      -- question nobody asked.
      (atLeastOne =<< auto)
      ( long "columns"
          <> metavar "N"
          <> value (gridColumns (defaultGrid defaultTheme))
          <> showDefault
          <> help "Figures across the page, with --steps"
      )
    <*> ( View
            <$> optional
              ( option
                  -- Resolved during parsing, so a bad name is rejected with
                  -- optparse's own usage text before any file is opened, and
                  -- roView carries a Basis rather than an unvalidated string.
                  (maybeReader (namedView . T.pack))
                  viewFlag
              )
            -- Degrees at the boundary and radians inside, as --tolerance is:
            -- degrees are what anyone turning a drawing thinks in.
            <*> option
              -- Refused during parsing, as --tolerance is: `read` for a Double
              -- accepts NaN, Infinity and 1e400, and a basis turned by one of
              -- those is all NaN. NaN coordinates format as 0, so what came out
              -- was a page with the whole model stacked on one point, and no
              -- error anywhere.
              (fmap toRadians . finite =<< auto)
              ( long "rotate"
                  <> metavar "DEG"
                  <> value 0
                  <> showDefault
                  <> help
                    ( "Turn the drawing anticlockwise on the page. A folded"
                        <> " model lands whichever way up its crease pattern was"
                        <> " drawn, and nothing in the file says which way up it"
                        <> " should be read"
                    )
              )
        )
    <*> stackingOption
    <*> budgetOption
    <*> optional
      ( option
          -- Refused during parsing like every other malformed number here, and for
          -- both reasons at once. NaN and Infinity reach 'formatNumber', which
          -- writes them as 0, so a model drawn with one arrives stacked on the page
          -- origin with nothing reporting a fault. And a negative step is not an
          -- error the arithmetic would notice -- the stack would simply open out
          -- down and to the left -- but "how far apart" is a distance, and reading
          -- a minus sign as a direction is a guess about what someone meant.
          (nonNegative "the layer offset" "points" =<< auto)
          ( long "offset"
              <> metavar "PT"
              <> help
                ( "Draw a folded model's layers this far apart on the page, so"
                    <> " that a stack that lands on one spot can be read as a"
                    <> " stack (default: 0, off). The buried sheets are drawn"
                    <> " finer than the model standing on them, so a small step"
                    <> " still reads. Needs the layers, so it goes with --fold"
                    <> " and not with --no-fill"
                )
          )
      )
    <*> switch
      ( long "fan"
          <> help
            ( "Draw a flat folded model with each corner of its paper moved"
                <> " toward the page's lower left, a little for each sheet"
                <> " lying over it, so the layers under the top one show."
                <> " A figure that cannot be fanned, or with a face the page"
                <> " would draw inside out, is drawn as without the flag. Not"
                <> " with --offset; does nothing under --no-fill"
            )
      )

-- | Write the layer order the reader asked for into the frame.
--
-- Rather than threading the choice down through the renderer: a frame that
-- carries @faceOrders@ is drawn by them already, so choosing one and writing it
-- in is the whole of @--stacking@. It also means the choice is made once, here,
-- where a bad index can be reported against the file the reader named.
pickStacking :: FilePath -> Budget -> [Int] -> Frame -> IO Frame
pickStacking input budget stacking frame
  | null stacking = pure frame
  | otherwise = case solveStackingAs budget stacking frame of
      Left err ->
        die
          ( "cannot use that layer order for "
              <> T.pack input
              <> ": "
              <> explain err
          )
      Right os -> pure frame {faceOrders = os}

-- | The frame a one-frame verb works on: the one asked for, folded if asked,
-- with the layer order asked for written in.
--
-- Shared by @render@ and @export@, which choose their paper the same way and
-- differ only in what they make of it.
paperFor :: FilePath -> Maybe Int -> Bool -> Budget -> [Int] -> FoldFile -> IO Frame
paperFor input frameIx fold budget stacking f = do
  chosen <- frameAt (fromMaybe 0 frameIx) f
  frame <-
    if fold
      then case foldFrame chosen of
        Left err -> die ("cannot fold " <> T.pack input <> ": " <> explain err)
        Right folded -> pure folded
      else pure chosen
  pickStacking input budget stacking frame

run :: Command -> IO ()
run = \case
  Info o -> withFoldFile (ioInput o) (TIO.putStr . summarise o)
  Render o -> withFoldFile (roInput o) (renderFile o)
  Check o -> withFoldFile (coInput o) (checkFile o)
  Export o -> withFoldFile (eoInput o) (exportFile o)
  Crease o -> withFoldFile (creaseInput o) (creaseFile o)
  Fold o -> withFoldFile (foInput o) (foldFile o)
  -- Never through 'withFoldFile': a source is not a crease pattern.
  RunSource o -> runSequenceSource o

-- | Read, parse and check a sequence source, and run it as far as the plan
-- asks.
--
-- The plan comes first, before any file is read, so that a refused flag is
-- refused whatever the source holds. A run that stops at @not modelled@ still
-- writes the states before the stop, and only then prints why it stopped and
-- exits nonzero, so the work up to the gap is kept.
runSequenceSource :: RunOptions -> IO ()
runSequenceSource options = case planRun options of
  Left err -> die (explain err)
  Right plan ->
    readSequenceText path >>= \case
      Left err -> die (explain err)
      Right source -> case parseSequence path source >>= checkSequence of
        Left err -> dieLines (refusalLines source err)
        Right checked -> case plan of
          PlanCheck -> TIO.putStrLn (checkSummary path checked)
          PlanFold output budget about -> do
            done <- runChecked source budget checked
            file <- written source about done
            writeDocument output file
            finish source done
          PlanSvg output budget flags -> do
            view <- viewNamed (flagViewName flags)
            done <- runChecked source budget checked
            -- A flag not given is the page's own default, which render's flag of
            -- the same name defaults to as well. With no --height, a page with
            -- captions is as tall as its rows need, shorter or taller than the
            -- default, and one without keeps the default's height, as
            -- render --steps draws it, unless it is seen edge on, where the
            -- arrows bring the edge-on mark and its band.
            let grid = (defaultGrid defaultTheme) {gridColumns = fromMaybe (gridColumns (defaultGrid defaultTheme)) (flagColumns flags)}
                page =
                  defaultPage
                    { pageWidth = fromMaybe (pageWidth defaultPage) (flagWidth flags),
                      pageHeight = fromMaybe (pageHeight defaultPage) (flagHeight flags),
                      -- The file's title, as render --steps titles a page.
                      pageTitle = runTitle done
                    }
                height = maybe HeightToFit (const HeightAsGiven) (flagHeight flags)
                -- A run's page fans its flat figures unless --no-fan says
                -- not (owner decisions 66 and 79), through the one constant
                -- render --fan uses. runPage guards each fanned figure at
                -- the page's scale.
                theme = case flagFan flags of
                  FanThePage -> defaultTheme {themeLayers = fanned}
                  NoFan -> defaultTheme
            fitted <- case runPage theme budget grid view height page done of
              Left (RunRefused err) -> dieLines (refusalLines source err)
              Left (PageDoesNotFit err) -> die (T.pack path <> ": " <> explain err <> "; give a taller --height, or none")
              Right Nothing -> die (T.pack path <> ": the run wrote no state with any geometry in it")
              Right (Just f) -> pure f
            when (sideOf view done == Just FromOppositeSide) $
              hPutStrLn stderr ("senbazuru: " <> T.unpack (oppositeSideWarning (flagViewName flags)))
            TIO.writeFile output (renderSvg (fittedPage fitted) (fittedDiagram fitted))
            finish source done
          PlanGlb output budget frame scenes -> do
            done <- runChecked source budget checked
            file <- written source noFileHeader done
            state <- either (die . explain) pure (chooseState frame (length (otherFrames file)))
            -- Through export's own path, so that this and export of the
            -- written file at the same --frame give the same bytes.
            chosen <- paperFor path (Just (state + 1)) False budget [] file
            let mode = case scenes of
                  GlbVisibleAndComplete -> VisiblePaper
                  GlbCompleteOnly -> CompletePaper
            case glbOf budget mode file chosen of
              Left err -> die ("cannot export " <> T.pack path <> ": " <> explain err)
              Right bytes -> BS.writeFile output bytes
            finish source done
  where
    path = runSource options
    -- The sheet, and any other file the source names, by the path as the
    -- author wrote it, read from the source's own directory, once however
    -- often it is named.
    runChecked source budget checked = do
      sheets <- M.fromList <$> mapM (loadNamed source) (nubBy (\a b -> sourceWritten a == sourceWritten b) (sourceFiles path (checkedSequence checked)))
      case runSequence defaultRunSettings {runBudget = budget} sheets (elaborate checked) of
        Left err -> dieLines (refusalLines source err)
        Right done -> do
          when (runReport options) (TIO.hPutStr stderr (T.unlines (T.pack path : map ("  " <>) (renderRunReport done))))
          pure done
    -- A file that will not load is refused at the line that named it.
    loadNamed source named =
      loadFile (sourceToOpen named) >>= \case
        Left err -> dieLines (refusalLines source (SheetRefused (sourceSpan named) (sourceWritten named) (SheetUnreadable err)))
        Right file -> pure (sourceWritten named, file)
    written source about done = either (dieLines . refusalLines source) pure (writeSequence about done)
    finish source done = maybe (pure ()) (dieLines . refusalLines source) (runRefusal done)
    -- The view the plan names, checked against 'viewNames' when the flag was
    -- read, so the refusal is for a name that came some other way.
    viewNamed = \case
      Nothing -> pure defaultView
      Just name -> case namedView name of
        Just basis -> pure (View (Just basis) 0)
        Nothing -> die ("--view " <> name <> ": the views are " <> T.intercalate ", " viewNames)
    -- Which side the page shows, asked of the frames it drew, through its one
    -- camera. Asked after runPage, which reads the same frames through the
    -- same camera and has refused any it cannot, so neither Nothing is reached.
    sideOf view done = case stepNotes done of
      Right notes -> either (const Nothing) Just (pageSide view (map fst notes))
      Left _ -> Nothing

-- | Fold one frame and write the folded shape out as a FOLD file.
--
-- @render --fold@ folds a pattern, works out how its layers stack, draws the
-- result and throws all of it away. This is the same computation with the
-- answer kept, which is what every other tool in the field consumes: Flat-Folder
-- and ORIPA both export a folded state, and #38, #53 and #56 each need one.
--
-- __One frame comes out, and it is the folded shape.__ The issue asked for two,
-- the folded shape and the pattern it came from, and that is worse in three
-- ways. @--steps@ draws frames in file order and 'allFrames' puts the key frame
-- first, so a folded frame followed by its pattern is a picture of the model
-- coming /undone/. The key frame's 'frameExtras' are the unknown keys of the
-- whole file rather than of a frame, so demoting it writes file keys inside a
-- frame entry. And the two candidate patterns — the frame that went in, and the
-- cut one that 'Senbazuru.Origami.Folding.foldedPattern' hands back — are
-- different files on @examples\/unit-square.fold@, so "keep the pattern" is not
-- even one instruction. The input file still holds the pattern; nothing is lost
-- that the reader did not already have.
--
-- The layer order is solved and written in. That is the point of the verb as
-- much as the coordinates are: @--stacking@ has always been able to choose an
-- order that nothing could then save. 'layerOrderFor' declines rather than
-- guesses for a model it does not cover, and a model it declines gets no
-- @faceOrders@.
--
-- What the /file/ cannot say is which of two silences it holds. A solved order
-- with nothing in it — a folded shape no part of which overlaps any other — is
-- written as no @faceOrders@ key, exactly as a declined one is, because the
-- writer omits an empty array. So "no two faces overlap" and "nobody worked it
-- out" reach a reader identically, and a reader who needs them apart has to ask
-- the solver again.
foldFile :: FoldOptions -> FoldFile -> IO ()
foldFile o f = do
  folded <- paperFor (foInput o) (foFrame o) True (foBudget o) (foStacking o) f
  orders <- case layerOrderFor (foBudget o) folded of
    Left err -> die ("cannot fold " <> T.pack (foInput o) <> ": " <> explain err)
    Right os -> pure os
  writeDocument (foOutput o) (soleFrame (folded {faceOrders = fromMaybe [] orders}) f)

-- | Draw a crease on one frame and write the whole document back out.
--
-- The other frames are carried through untouched. A document may be a sequence
-- of steps, and creasing one of them is not a statement about the others —
-- though it does leave a file whose frames no longer describe one model, which
-- is the file the author asked for and not ours to second-guess.
creaseFile :: CreaseOptions -> FoldFile -> IO ()
creaseFile o f = do
  let index = fromMaybe 0 (creaseFrame o)
  frame <- frameAt index f
  creased <- either refuse pure (drawn frame)
  writeDocument (creaseOutput o) (replacingFrame index creased f)
  where
    toV2 (x, y) = V2 x y

    -- Both verbs are "draw a line and hand back a pattern", so the only thing
    -- that differs is which surface the two ends are read on. They refuse for
    -- different reasons, though, so each renders its own error and this joins
    -- the two into the message a caller sees.
    drawn frame
      | creaseFolded o =
          first explain $
            creaseThroughLayers (toV2 (creaseFrom o)) (toV2 (creaseTo o)) (creaseAs o) frame
      | otherwise =
          first explain $
            creaseAlong (toV2 (creaseFrom o)) (toV2 (creaseTo o)) (creaseAs o) frame

    refuse why = die ("cannot crease " <> T.pack (creaseInput o) <> ": " <> why)

-- | Write one frame out as a 3D model.
--
-- Bytes rather than text, so the output goes through 'BS.writeFile'; the SVG
-- path is the only other place the command line writes a file, and it keeps
-- its own text-shaped one.
exportFile :: ExportOptions -> FoldFile -> IO ()
exportFile o f = do
  frame <- paperFor (eoInput o) (eoFrame o) (eoFold o) (eoBudget o) (eoStacking o) f
  let mode = if eoAllLayers o then CompletePaper else VisiblePaper
  case glbOf (eoBudget o) mode f frame of
    Left err -> die ("cannot export " <> T.pack (eoInput o) <> ": " <> explain err)
    Right bytes -> maybe BS.putStr BS.writeFile (eoOutput o) bytes

-- | One frame of a file as a @.glb@, as @export@ writes it and @run -o .glb@
-- does too: titled with the frame's title, else the file's, since a file's
-- title very often lives on the file and not the frame. One function, so
-- that the two verbs give the same bytes for the same frame.
glbOf :: Budget -> ExportMode -> FoldFile -> Frame -> Either GltfError BS.ByteString
glbOf budget mode f frame = renderGlb budget mode (frameTitle frame <|> fileTitle f) frame

-- | Write a FOLD document where the reader asked for it, or abort.
--
-- The counterpart of 'withFoldFile', shared by the two verbs that write a
-- document rather than a picture. 'exportFile' deliberately keeps its own
-- one-liner instead: it writes a @.glb@, which is bytes and not a document.
writeDocument :: Maybe FilePath -> FoldFile -> IO ()
writeDocument output document = case output of
  Nothing -> either (die . explain) BS.putStr (encodeFoldFile document)
  Just path ->
    saveFoldFile path document >>= \case
      Left err -> die (explain err)
      Right () -> pure ()

-- | Load a file or abort with a message on stderr.
--
-- 'loadFile' rather than 'Senbazuru.Fold.Load.loadFoldFile', so every verb
-- takes a @.cp@ or an @.opx@ wherever it takes a @.fold@.
withFoldFile :: FilePath -> (FoldFile -> IO ()) -> IO ()
--
-- A sequence source handed to a verb that reads crease patterns gets the one
-- piece of advice the library cannot give, since its messages name no
-- command. The path is not repeated: the message has named it already.
withFoldFile path k =
  loadFile path >>= \case
    Left err@(IsSequenceSource _) -> die (explain err <> "; to check or run it, use senbazuru run")
    Left err -> die (explain err)
    Right f -> k f

-- | The nth frame, or abort saying how many the file actually has.
--
-- The lower bound is not decoration: @drop@ on a negative index returns the
-- whole list, so without it @--frame -5@ quietly works on frame 0 while every
-- message says @-5@.
frameAt :: Int -> FoldFile -> IO Frame
frameAt i f = case drop i frames of
  (fr : _) | i >= 0 -> pure fr
  _ ->
    die $
      "no frame "
        <> tshow i
        <> "; this file has "
        <> tshow (length frames)
  where
    frames = allFrames f

renderFile :: RenderOptions -> FoldFile -> IO ()
renderFile o f = do
  -- Refused rather than resolved, as every other pair that describes two
  -- different pictures is. An arrow is drawn at the coordinates the paper
  -- actually has; --offset draws every sheet a step away from those, so the
  -- arrow would start on bare page between two of them. Putting it on the sheet
  -- it leaves is a real answer and not one this has worked out.
  when (roArrows o && maybe False (/= 0) (roOffset o)) $
    die "--arrows draws on the paper where it is, and --offset draws it where it is not"
  -- Two ways of showing the layers, and one drawing cannot be both: a fan
  -- moves each corner by its own amount and --offset moves each sheet whole.
  -- --offset 0 asks for neither and is let through.
  when (roFan o && maybe False (/= 0) (roOffset o)) $
    die "--fan and --offset are two ways of showing the layers; use one or the other"
  if roSteps o then renderStepPage o f else renderOneFrame o f

-- | Every frame of the file as one numbered page of figures.
--
-- The work is 'stepPage', in the library, where it can be tested and where
-- there is one copy of it. What is left here is refusing flag combinations and
-- turning an error into a message.
renderStepPage :: RenderOptions -> FoldFile -> IO ()
renderStepPage o f = do
  -- Refused rather than silently ignored: --steps uses every frame, so a
  -- request for one particular frame cannot also be honoured.
  when (isJust (roFrame o)) (die "--steps lays out every frame; --frame selects one")
  when (roFold o) (die "--steps draws the frames a file already has; --fold computes a new one")
  -- Every frame has its own layer order and its own components, so one list of
  -- indices cannot mean anything across a page of them. --layer-budget does
  -- apply, and is passed through below: it says how hard to look, which is the
  -- same question for every frame.
  unless
    (null (roStacking o))
    (die "--steps lays out every frame, and --stacking chooses an order for one")
  let theme = themeFor o
      grid = (defaultGrid theme) {gridColumns = roColumns o}
      page = pageFor o (fileTitle f)
  -- 'stepPageOn' and not 'stepPage', for --fan: a fanned figure is fit to
  -- draw or not by the size this page draws it at.
  case stepPageOn page theme (roBudget o) grid (roView o) (roArrows o) (allFrames f) of
    Left (StepError i err) ->
      die
        ( "cannot render frame "
            <> tshow i
            <> " of "
            <> T.pack (roInput o)
            <> ": "
            <> explain err
        )
    Right Nothing ->
      die (T.pack (roInput o) <> " has no frame with any geometry in it")
    Right (Just d) -> emitWith o page d

renderOneFrame :: RenderOptions -> FoldFile -> IO ()
renderOneFrame o f = do
  -- Refused rather than resolved. --arrows describes the step from this frame
  -- to the next one in the file, and --fold replaces this frame with one
  -- computed from it, so together they would draw a motion whose start point is
  -- not where the paper is any more.
  when (roFold o && roArrows o) $
    die "--fold and --arrows describe different frames; use one or the other"
  drawn <- paperFor (roInput o) (roFrame o) (roFold o) (roBudget o) (roStacking o) f
  motions <- stepMotions o drawn (drop (fromMaybe 0 (roFrame o) + 1) (allFrames f))
  let theme = themeFor o
      pg = pageFor o (frameTitle drawn <|> fileTitle f)
      draw t = case creasePatternAuto t (roBudget o) (roView o) drawn of
        Left err -> die (cannotRender o err)
        Right d
          | null motions -> pure d
          | otherwise -> do
              basis <- basisOf o drawn
              pure (withArrows t basis motions d)
  d <- draw theme
  -- A fanned figure is fit to draw or not by the size its page draws it at
  -- (Senbazuru.Diagram.Fan). Where this page would turn a face inside out
  -- or across itself, the figure is drawn as it is without --fan.
  if fanFaultsOn pg d == FanFaults 0 0
    then emitWith o pg d
    else draw theme {themeLayers = LaidFlat} >>= emitWith o pg

-- | Each flag turns one thing off or one thing on. Written as guards rather
-- than as assignments so that a flag left off defers to whatever defaultTheme
-- says, instead of asserting today's value of it.
themeFor :: RenderOptions -> Theme
themeFor o = hideFlat (noFill (fan (offset defaultTheme)))
  where
    hideFlat t
      | roHideFlat o = t {themeShowFlat = False, themeShowUnassigned = False}
      | otherwise = t

    noFill t
      | roNoFill o = t {themePaper = Nothing}
      | otherwise = t

    -- After the offset, so --fan --offset 0 fans; a nonzero offset with it
    -- was refused before this is asked. Not under --no-fill, which asks for
    -- no layer order, and a fan is nothing but the layer order drawn. The
    -- step and the cap are 'fanned', the one place they are written.
    fan t
      | roFan o && not (roNoFill o) = t {themeLayers = fanned}
      | otherwise = t

    -- The one flag that adds rather than subtracts. Still a guard, because a
    -- flag left off has to defer to the theme -- and the Maybe is what lets it,
    -- since --offset 0 is a reader saying "not opened out" and has to override
    -- a theme that would have opened it. Which is why 0 says LaidFlat rather
    -- than OffsetBy 0: the two draw the same picture, but only one of them says
    -- what the reader asked for.
    offset t = maybe t (\d -> t {themeLayers = layering d}) (roOffset o)
    layering d
      | d == 0 = LaidFlat
      | otherwise = OffsetBy d

pageFor :: RenderOptions -> Maybe Text -> Page
pageFor o title =
  defaultPage
    { pageWidth = roWidth o,
      pageHeight = roHeight o,
      pageMargin = roMargin o,
      pageBackground = if roTransparent o then Nothing else Just (Colour "#ffffff"),
      pageTitle = title
    }

-- | The motions to draw on this frame, given the frames that come after it.
--
-- The final picture of a sequence shows the finished model, and a book draws no
-- arrow on it. Neither do we. Across a growing crease graph, as @--steps@
-- infers its arrows ('motionsAcross').
stepMotions :: RenderOptions -> Frame -> [Frame] -> IO [Motion]
stepMotions o frame later
  | not (roArrows o) = pure []
  | otherwise = case later of
      [] -> pure []
      (next : _) -> case motionsAcross frame next of
        Left err ->
          die ("cannot work out the step in " <> T.pack (roInput o) <> ": " <> explain err)
        Right ms -> pure ms

-- | The arrows have to be projected the same way the drawing was. 'basisFor' is
-- the decision creasePatternAuto makes, asked again rather than reimplemented,
-- so the two cannot drift apart.
basisOf :: RenderOptions -> Frame -> IO Basis
basisOf o frame = case frameVertices frame of
  Left err -> die (cannotRender o err)
  Right verts -> pure (basisFor (roView o) verts)

cannotRender :: RenderOptions -> FoldError -> Text
cannotRender o err = "cannot render " <> T.pack (roInput o) <> ": " <> explain err

emitWith :: RenderOptions -> Page -> Diagram -> IO ()
emitWith o pg d = maybe TIO.putStr TIO.writeFile (roOutput o) (renderSvg pg d)

checkFile :: CheckOptions -> FoldFile -> IO ()
checkFile o f = do
  frame <- frameAt (coFrame o) f
  case checkFrame (Tolerance (coTolerance o * pi / 180)) frame of
    Left err ->
      die ("cannot check " <> T.pack (coInput o) <> ": " <> explain err)
    Right report -> do
      TIO.putStr (formatReport (coInput o) (coFrame o) report)
      -- A non-zero exit so `senbazuru check` composes into a build or a
      -- pre-commit hook without anyone having to grep the output.
      unless (null (reportViolations report)) exitFailure

-- | The report, with a heading saying which file and frame it is about.
--
-- The body comes from 'renderReport'. The wording there is load-bearing and is
-- tested; what is left here is the heading and two spaces of indent.
formatReport :: FilePath -> Int -> Report -> Text
formatReport path frameIx report =
  T.unlines $
    (T.pack path <> ", frame " <> tshow frameIx)
      : map ("  " <>) (renderReport report)

-- | A short human summary of a file, for poking at unfamiliar FOLD data.
summarise :: InfoOptions -> FoldFile -> Text
summarise o f =
  T.unlines $
    [ T.pack (ioInput o),
      "  title:   " <> fromMaybe "(none)" (fileTitle f),
      "  creator: " <> fromMaybe "(none)" (fileCreator f),
      "  classes: " <> commas (fileClasses f),
      "  frames:  " <> tshow (length (allFrames f))
    ]
      <> concatMap frameLines (zip [0 :: Int ..] (allFrames f))
  where
    frameLines (i, fr) =
      [ "  frame " <> tshow i <> ": " <> fromMaybe "(untitled)" (frameTitle fr),
        "    classes:  " <> commas (frameClasses fr),
        "    vertices: " <> tshow (length (verticesCoords fr)),
        "    edges:    " <> tshow (length (edgesVertices fr)),
        "    faces:    " <> tshow (length (facesVertices fr)),
        "    creases:  " <> histogram (edgesAssignment fr),
        -- Reported because it is the difference between a folded form drawn as
        -- paper and one drawn as a wireframe, and there is otherwise no way to
        -- find that out short of opening the JSON.
        "    layers:   " <> layers
      ]
        -- The one line that says what --stacking may be given, and the reason
        -- info grew a --fold: without it the indices are not discoverable
        -- anywhere. Shown only when there is something to choose, since most
        -- models have exactly one layer order and a line saying so every time
        -- would be noise.
        --
        -- Counted differently from the layers line above, on purpose. That one
        -- counts components the way Flat-Folder does, with the settled pairs
        -- among them, so that its published figures can be compared with ours.
        -- This one counts what a reader can act on, which is only the
        -- components with more than one answer in them.
        <> [ "    stacking: "
               <> plural (length choices) "component"
               <> " with a choice; --stacking takes "
               <> T.intercalate ", " (map range choices)
             | not (null choices)
           ]
      where
        (layers, choices) = layersOf fr
        range c =
          "0-"
            <> tshow (length (choiceStates c) - 1)
            -- The budget stopped the count, so there may be more than this.
            <> (if choiceCapped c then "+" else "")

    histogram as
      | null as = "(none recorded)"
      | otherwise = T.unwords [entry a n | a <- [minBound .. maxBound], let n = count a as, n > 0]
      where
        entry a n = assignmentCode a <> "=" <> tshow n
        count :: Assignment -> [Assignment] -> Int
        count a = length . filter (== a)

    -- With --fold the layers line describes the folded form, since that is
    -- where layers exist at all. Only that line: everything above it counts
    -- what the file stores, and folding does not change any of it.
    layersOf fr
      | not (ioFold o) = stackingOf fr
      | otherwise = case foldFrame fr of
          -- A frame that is already a folded form is the thing --fold asks to
          -- see, so it is described rather than refused. A multi-frame sequence
          -- is a crease pattern followed by folded steps, and the flag would
          -- otherwise break exactly the frames it is meant to be about.
          Left (AlreadyFolded _) -> stackingOf fr
          Left err -> ("(cannot be folded: " <> explain err <> ")", [])
          Right folded -> stackingOf folded

    -- A folded form with no faceOrders has its layers worked out at render
    -- time, and this is the one place to find out whether that will succeed
    -- and, if not, why -- the renderer falls back to a wireframe without a word
    -- when the solver does not cover a model.
    --
    -- Returns the components alongside the line, so that the two lines above
    -- come from one solve rather than two: they are two readings of the same
    -- answer.
    stackingOf :: Frame -> (Text, [Choice])
    stackingOf fr = case faceOrders fr of
      os@(_ : _) -> (tshow (length os) <> " faceOrders", [])
      [] -> case frameVertices fr of
        -- Said as such, rather than falling through to the crease-pattern
        -- line: a frame whose vertices cannot be read is not a crease pattern,
        -- and this would be the one line of the summary to hide that.
        Left err -> ("(none; the vertices cannot be read: " <> explain err <> ")", [])
        Right verts
          | frameKind (frameClasses fr) verts == FoldedForm -> case stackingSpace (ioBudget o) fr of
              Right space -> ("(none in the file; " <> worked space <> ")", stackingsChoices space)
              Left err ->
                ("(none in the file, and none worked out: " <> explain err <> ")", [])
          | otherwise -> ("(none, and a crease pattern needs none)", [])

    -- What the solver made of a frame that carries no faceOrders: how many
    -- pairs of faces overlap, how few of them are actually open questions, and
    -- how many different models that leaves.
    worked space =
      plural pairs "overlapping pair"
        <> " in "
        <> plural (componentCount space) "component"
        <> ", "
        <> (if capped then "at least " else "")
        <> plural states "valid order"
      where
        pairs = length (stackingsForced space) + sum [length (choicePairs c) | c <- stackingsChoices space]
        (states, capped) = stateCount space

    -- Over any number type, because one of these counts pairs and components as
    -- Int and the other counts orders as Integer -- there being models with
    -- more orders than an Int can hold.
    plural :: (Show a, Num a, Eq a) => a -> Text -> Text
    plural n what = tshow n <> " " <> what <> (if n == 1 then "" else "s")

    commas [] = "(none)"
    commas xs = T.intercalate ", " xs

die :: Text -> IO a
die msg = hPutStrLn stderr ("senbazuru: " <> T.unpack msg) >> exitFailure

-- | Several lines, the first marked as 'die' marks one and the rest, an
-- excerpt of a source with its caret, printed as they are.
dieLines :: [Text] -> IO a
dieLines = \case
  [] -> exitFailure
  message : excerptLines -> do
    hPutStrLn stderr ("senbazuru: " <> T.unpack message)
    mapM_ (hPutStrLn stderr . T.unpack) excerptLines
    exitFailure
