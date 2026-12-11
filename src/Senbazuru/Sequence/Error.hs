-- |
-- Module      : Senbazuru.Sequence.Error
-- Description : One type for every way a fold sequence can be refused, and how it reaches a person.
--
-- A fold sequence is refused in stages. Its text may not parse. It may parse
-- and still make no sense without any paper: a step that unfolds a step which
-- does not exist. Later it may make sense and still be impossible to fold.
-- Each stage is a different piece of code, and all of them hand back the same
-- 'SequenceError', so that whoever runs a sequence has one thing to catch and
-- one way to print it. That is why this module sits below the parser and the
-- checker and is imported by both: the type they share can live in neither.
--
-- This is the first half of it, the half that needs no paper: 'ParseFailed'
-- and 'StaticRefused'. The refusals that come from folding arrive with the
-- code that folds.
--
-- == A refusal reaches a person as three pieces, kept apart
--
-- 'explain' gives the message, one line. 'sourceLocation' gives
-- @path:line:col@. 'excerpt' gives the source line with a caret under the
-- offending text. A command line prints all three. They are not one string
-- for three reasons, each of which was a bug waiting to happen:
--
-- * A sequence built in Haskell has no position, so for it the last two are
--   'Nothing' and the message has to stand alone.
-- * __The message never holds the source's path, though every line a command
--   prints starts with one.__ That looks like an omission and is the design:
--   the path comes from 'sourceLocation', so no line of output names it twice,
--   and a Haskell author gets the same sentence with no prefix.
-- * A message is also read at a GHCi prompt and by the material study, where
--   a flag or a command's name would be noise. So no message here names one.
--
-- == Why a static refusal names its step as well as its span
--
-- 'StaticRefused' carries a 'Place' beside its 'Span', which looks redundant.
-- For parsed text it nearly is. For a built sequence the span is 'NoSpan', and
-- then the message's first words, @step 2 (c1)@, are the only place its author
-- can look.
--
-- == A parse problem is data, not a sentence
--
-- A 'ParseProblem' records what was found, what would have been accepted, and
-- often a 'Hint': a constructor saying which well-known mistake this is, such
-- as writing @left@ where paper is named by compass. The words are chosen
-- here, in one 'Explain' instance, so a test can match on the mistake without
-- matching on the wording, and the wording can improve without the parser
-- changing.
--
-- == The names @expect refused@ may use
--
-- A sequence can say that it expects a move to be refused, and how:
-- @expect refused FlapCovered { … }@. The checker has to tell a real kind from
-- a typo before any paper exists to refuse anything, so the names are listed
-- here, in 'refusalKinds', from the design's catalogue of refusals. Many of
-- them name a refusal whose code is not written yet; each gains its producer
-- at the milestone that folds that kind of move.
--
-- == Choosing a layer order: who refuses what
--
-- Paper folded flat lies in layers, and a model usually has several valid
-- /layer orders/ (@docs\/glossary.md@), and each complete one is called a
-- /stacking/. An author says which is meant with /relations/,
-- @layers A above B@, where A and B are points on the paper. Two pieces of
-- code can refuse that, and 'StackingChoiceError' keeps them apart (decisions
-- D11):
--
-- * The solver, 'Senbazuru.Origami.Stacking.stackingWhere', refuses what face
--   ids alone show: a relation between a face and itself, between faces that
--   share no paper, or relations no stacking satisfies. It speaks of faces by
--   their ids, which an author never wrote.
-- * The runner refuses by /counting/: the solver hands back every stacking
--   the relations leave, and that two or more is too many is the runner's
--   rule, not a fact about the paper.
--
-- __'StackingNotSolved' carries the solver's refusal and, beside it, the
-- relations as the author wrote them.__ That looks like the same thing
-- twice. It is what lets the message quote the line to change: the solver
-- says faces 9 and 27, and only the runner knows those came from
-- @layers (2\/5, 1\/8) above (3\/8, 5\/9)@.
module Senbazuru.Sequence.Error
  ( -- * The error
    SequenceError (..),
    Place (..),

    -- * Text that does not parse
    ParseProblem (..),
    Found (..),
    Hint (..),
    quote,

    -- * Text that parses and cannot mean anything
    StaticProblem (..),
    NameKind (..),
    Bound (..),
    RepeatObstacle (..),

    -- * A sheet no run can start from
    SheetProblem (..),
    FoldedBy (..),

    -- * A reference no paper answers
    ResolveProblem (..),
    CandidateLine (..),
    Unsolved (..),
    TakenBecause (..),

    -- * A state that cannot be written
    WriteProblem (..),

    -- * A move that cannot be made
    MoveFailure (..),
    SelectionError (..),
    RepeatAsymmetry (..),

    -- * A layer order that cannot be chosen
    StackingChoiceError (..),
    GivenRelation (..),
    OpenPair (..),
    HowMany (..),

    -- * The kinds a sequence may expect
    refusalKinds,
    refusalKindOf,

    -- * Where, for a person
    errorSpan,
    sourceLocation,
    excerpt,
  )
where

import Data.Char (ord)
import Data.Maybe (listToMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Numeric (showHex)
import Senbazuru.Explain (Explain (..), decimal, num, tshow)
import Senbazuru.Fold.Load (LoadError)
import Senbazuru.Fold.Query (FoldError (GaveUpStacking))
import Senbazuru.Fold.Types (EdgeId (..), FaceId (..))
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.Flap (FlapError (..))
import Senbazuru.Origami.Folding (FoldingError (..))
import Senbazuru.Origami.Stacking (StackingError (..))
import Senbazuru.Origami.Surface (SurfaceError)
import Senbazuru.Origami.ThroughLayers (SelectLayersError (FlapCovered), ThroughError (..))
import Senbazuru.Sequence.Syntax (Compass (..), Corner (..), Name (..), RefusalKind (..), Span (..), exactNumber)

-- | Every way a sequence can be refused: as text, as a sequence before any
-- paper is folded, or when it is run against paper.
data SequenceError
  = -- | The text is not a sequence source.
    ParseFailed ParseProblem
  | -- | The sequence cannot mean anything, whatever the paper. The 'Span' is
    -- 'NoSpan' for a sequence built in Haskell; the 'Place' is always there.
    StaticRefused Place Span StaticProblem
  | -- | The sheet the header names cannot start a run. The 'Span' is the
    -- @sheet@ line's, or 'NoSpan' for a sequence built in Haskell, and the
    -- path is as the author wrote it.
    SheetRefused Span FilePath SheetProblem
  | -- | A reference names no paper, or no one place on it: where, the span of
    -- the move or header line, the reference as written, and why.
    ResolveRefused Place Span Text ResolveProblem
  | -- | A move cannot be made: the step's number and name, the move's span,
    -- and why.
    StepRefused Int (Maybe Name) Span MoveFailure
  | -- | A state a run reached cannot be written: its number, counted from 0,
    -- as @file_frames@ numbers it, and why.
    WriteRefused Int WriteProblem
  | -- | The page of steps cannot draw a state a run wrote: its number,
    -- counted as 'WriteRefused' counts it, the step that ended at it, with
    -- that step's name, or 'Nothing' for state 0, which no step made, and why.
    -- Named by step and not by figure, as "Senbazuru.Render.Sequence" says.
    PageRefused Int (Maybe (Int, Maybe Name)) FoldError
  | -- | The page of steps cannot work out the arrow of a move: the step the
    -- move is in, by number and name, and why. Not a 'PageRefused', which is
    -- about a state's paper and names the step that ended there; an arrow
    -- shows a step's own move, on the figure that step starts from, so it is
    -- that step the author has to look at. No run is known to reach it: a
    -- move's record holds the same paper before and after, which is always
    -- comparable, and it is here so that a run that does is told so, not
    -- drawn with an arrow missing.
    ArrowRefused Int (Maybe Name) FoldError
  deriving stock (Eq, Show)

-- | Where in a sequence a static problem is, in words an author can use
-- without a file: the header, or a step counted from 1 with its name if it has
-- one. Steps are counted as written, including any that draw no picture.
data Place = InHeader | InStep Int (Maybe Name)
  deriving stock (Eq, Show)

-- | What went wrong reading text: where, what was there, what could have been,
-- and which common mistake it looks like, if any.
data ParseProblem = ParseProblem
  { problemSpan :: Span,
    problemFound :: Found,
    -- | What would have been accepted here, as short labels: @a point@,
    -- @"{"@. Shown only when there is no hint, since a hint says more.
    problemExpected :: [Text],
    problemHint :: Maybe Hint
  }
  deriving stock (Eq, Show)

-- | What the parser met. A failed keyword reports the whole word, so a message
-- says @found "left"@ and not @found \'l\'@. The end of a line has a
-- constructor of its own because a statement that stops short is a common
-- mistake, and a quoted newline is no way to say so.
data Found = FoundWord Text | FoundChar Char | FoundLineEnd | FoundEnd
  deriving stock (Eq, Show)

-- | A mistake common enough to have its own sentence.
data Hint
  = -- | @left@, @top@ and the like where paper is expected. Paper is named by
    -- compass, because a compass word stays true when the model is turned.
    ViewWordForMaterial Text
  | -- | A move the language reserves a word for and cannot express yet, such
    -- as @squash@.
    FutureMove Text
  | -- | A reserved word where a name was expected.
    ReservedName Text
  | -- | A bare number where an angle belongs. The number is kept so that the
    -- message can show the correction: @write 90°@.
    NeedsUnit Rational
  | -- | A character that looks like the degree sign and is not: @º@ (U+00BA)
    -- or @˚@ (U+02DA).
    NotDegreeSign Char
  | -- | A minus sign where the language allows none.
    StraySign
  | -- | @n\/0@. A parse problem and not a static one, because no 'Rational'
    -- can hold it, so no tree could carry it as far as the checker.
    ZeroDenominator
  | -- | A count of layers or of turns too large for the tree to hold. A parse
    -- problem for the same reason: the tree keeps a count in an 'Int', and
    -- narrowing a larger number would wrap it round to a small one in silence.
    CountTooLarge Integer
  | -- | A @{@ that is never closed, with the words that opened it:
    -- @step half@. Its span is the brace, not the end of the file, because
    -- the brace is what the author has to find.
    UnclosedBlock Text
  | -- | A first line @foldseq N@ with an N this reader does not know.
    UnsupportedVersion Integer
  | -- | The text starts with @{@: someone handed over a FOLD file.
    LooksLikeFold
  | -- | @fraction r along edge S@. Refused because nothing says which end of
    -- the edge @r@ counts from.
    FractionAlongEdge
  | -- | A header line given twice, with the line number of the first.
    DuplicateHeader Text Int
  | -- | A header line written after a step.
    HeaderAfterStep Text
  | -- | A construct the grammar has and this version does not run yet, such as
    -- a @settle@ block.
    NotYetSupported Text
  | -- | A word the language spells another way: what was written, then the
    -- language's spelling. @center@ is @centre@, @counterclockwise@ is
    -- @anticlockwise@. Those words are reserved for the sake of this hint.
    SpelledOtherwise Text Text
  | -- | The header has no @sheet@ line, the one line a source must have: a
    -- sequence has to say what paper it starts from.
    SheetMissing
  | -- | @L to P@: a line laid onto a point. A point can be laid onto a line
    -- and a line onto a line, and the other way round names no fold.
    LineOntoPoint
  | -- | @nearest@ after @P to Q@ or @P to L@. It chooses between the two ways
    -- one line can be laid onto another, and those forms have only one way.
    NearestWithoutTwoLines
  deriving stock (Eq, Ord, Show)

-- | What a name names. A point's name where a line belongs is the mistake the
-- Haskell builder's types catch and text cannot.
data NameKind = PointName | LineName | StepName
  deriving stock (Eq, Show, Enum, Bounded)

-- | One end of an allowed range, and whether the end itself is allowed.
data Bound = Inclusive Rational | Exclusive Rational
  deriving stock (Eq, Show)

-- | Why a step cannot be repeated mirrored or turned. A repeat carries the
-- step's moves to another part of the sheet by moving the /names/ in them,
-- and each of these is something a name on the sheet cannot express.
data RepeatObstacle
  = -- | The step has a @model [...]@ line, which is in the model's coordinates
    -- as seen and not a place on the sheet.
    UsesModelCoordinates
  | -- | The step says @top N layers@, and a count from the reader's side means
    -- different paper elsewhere.
    CountsLayers
  | -- | The mirror line or the centre of the turn is named by a construction,
    -- such as where two lines meet. It has to be an exact point of the sheet:
    -- a corner, the centre, @(u, v)@ or the midpoint of an edge, so that the
    -- moved names stay exact.
    IsometryByConstruction
  deriving stock (Eq, Show, Enum, Bounded)

-- | What can be wrong with a sequence that parsed, or was built, before any
-- paper is involved.
data StaticProblem
  = -- | A name nothing defines, or nothing defines /yet/: a name may be used
    -- only after the step or move that gives it.
    UnknownName Name
  | -- | A name given twice.
    DuplicateName Name
  | -- | A name of one kind where another belongs: the name, the kind wanted,
    -- the kind it is.
    WrongKind Name NameKind NameKind
  | -- | A step that does nothing: no move, or only @let@s. It would draw a
    -- picture identical to the one before it.
    EmptyStep
  | -- | @fraction r along@ with @r@ outside 0 to 1.
    RatioOutOfRange Rational
  | -- | @rotate k\/8@ with @k@ outside 1 to 7.
    NotEighths Int
  | -- | @turned k\/4@ with @k@ outside 1 to 3.
    NotQuarters Int
  | -- | A /macro-move/ is a named move that turns several creases together,
    -- such as @collapse@, and runs until its driving crease reaches an angle.
    -- This is that angle, or the angle of an in-between pose, outside what
    -- the move allows: the angle, then the lower and upper ends of the range.
    ParameterOutOfRange Rational Bound Bound
  | -- | @expect refused KIND@ with a kind that names no refusal.
    UnknownRefusalKind RefusalKind
  | -- | An @expect refused@ holding another, directly or inside a
    -- @together@: here the inner one's kind. It could never pass: whatever
    -- the inner one does, the outer sees no refusal it can name, since a met
    -- expectation is no refusal, one not met has no kind, and any other
    -- refusal with none is passed on as itself (owner decision 50).
    NestedExpectRefused RefusalKind
  | -- | @continue NAME@, where the named step is not exactly one macro-move.
    NotASingleMacro Name
  | -- | @unfold NAME@ or @repeat NAME@, where the named step draws no picture
    -- of its own and so has nothing to undo or do again.
    NotAFigure Name
  | -- | @unfold NAME@, where the named step turns no paper: it only turns the
    -- model over or on the page, names an anchor or a mark, or checks a
    -- state. It changed no crease's angle, so there is nothing to turn back,
    -- and an unfold of it would do nothing (PRDs\/02-language-semantics.md,
    -- §6.4). Caught here, since it needs no paper to see.
    TurnsNoPaper Name
  | -- | @hinge of NAME@, where the named step made several moves and so has no
    -- one line it turned paper about.
    HingeOfSeveralMoves Name
  | -- | @repeat NAME@ with a mirror or a turn, where something cannot be
    -- carried to another part of the sheet: the step, and what is in the way.
    RepeatUnmappable Name RepeatObstacle
  | -- | @repeat N..M@ where M's step comes before N's: the two names, as
    -- written. A range runs forwards through the steps, so this one holds
    -- nothing. The design's catalogue has no entry for it; it is here because
    -- it needs no paper to see.
    RangeRunsBackwards Name Name
  | -- | Only a Haskell builder can make the rest; text cannot spell them. A
    -- 'Name' that is not a name token, such as @"two words"@.
    NotANameToken Name
  | -- | A 'Name' that is a reserved word, compared ignoring case.
    ReservedWordAsName Name
  | -- | @top N layers@ with @N@ below 1.
    LayerCountNotPositive Int
  | -- | A negative number where text allows no sign, such as a fold's angle.
    SignNotAllowed Rational
  | -- | @unfold@ naming no step. The grammar wants at least one name, and a
    -- Haskell list can be empty.
    UnfoldNamesNothing
  deriving stock (Eq, Show)

instance Explain SequenceError where
  explain = \case
    ParseFailed problem -> explain problem
    StaticRefused place _ problem -> placeWords place <> ": " <> explain problem
    SheetRefused _ path problem -> "sheet " <> quote (T.pack path) <> ": " <> explain problem
    ResolveRefused place _ written problem -> placeWords place <> ": " <> written <> ": " <> explain problem
    StepRefused n name _ failure -> placeWords (InStep n name) <> ": " <> explain failure
    WriteRefused k problem -> "state " <> tshow k <> ": " <> explain problem
    PageRefused k Nothing why -> "state " <> tshow k <> ": the page cannot draw it: " <> explain why
    PageRefused _ (Just (n, name)) why -> placeWords (InStep n name) <> ": the page cannot draw the state it ends at: " <> explain why
    ArrowRefused n name why -> placeWords (InStep n name) <> ": the page cannot draw its arrow: " <> explain why
    where
      placeWords = \case
        InHeader -> "header"
        InStep n Nothing -> "step " <> tshow n
        InStep n (Just (Name name)) -> "step " <> tshow n <> " (" <> name <> ")"

instance Explain ParseProblem where
  explain problem = case problemHint problem of
    Just hint -> explain hint
    Nothing -> case problemExpected problem of
      [] -> "found " <> foundWords (problemFound problem) <> ", which cannot come here"
      labels -> "found " <> foundWords (problemFound problem) <> " where " <> oneOf labels <> " was expected"
    where
      foundWords = \case
        FoundWord word -> quote word
        FoundChar c -> quote (T.singleton c)
        FoundLineEnd -> "the end of the line"
        FoundEnd -> "the end of the source"

instance Explain StaticProblem where
  explain = \case
    UnknownName (Name name) ->
      quote name <> " is not defined here; a name can be used only after the step or move that gives it"
    DuplicateName (Name name) -> quote name <> " is already defined, and a name can be given only once"
    WrongKind (Name name) wanted actual ->
      quote name <> " names " <> kindWords actual <> ", and " <> kindWords wanted <> " is needed here"
    EmptyStep -> "this step makes no move, so it would draw the same picture as the step before it"
    RatioOutOfRange r -> "fraction " <> exactNumber r <> " is outside 0 to 1"
    NotEighths k -> "rotate " <> tshow k <> "/8: a turn is 1 to 7 eighths"
    NotQuarters k -> "turned " <> tshow k <> "/4: a turn is 1 to 3 quarters"
    ParameterOutOfRange a lower upper ->
      exactNumber a <> "° is out of range: it must be " <> lowerWords lower <> " and " <> upperWords upper
    UnknownRefusalKind (RefusalKind kind) -> quote kind <> " is not a kind of refusal"
    NestedExpectRefused (RefusalKind kind) ->
      quote ("expect refused " <> kind) <> " is inside another expect refused, which holds only the move it expects to be refused"
    NotASingleMacro (Name name) ->
      quote name <> " cannot be continued: a step can be continued only if it is exactly one macro-move"
    NotAFigure (Name name) ->
      quote name <> " draws no picture of its own, so there is nothing to unfold or repeat"
    TurnsNoPaper (Name name) ->
      quote name <> " turns no paper, so there is nothing to unfold"
    HingeOfSeveralMoves (Name name) ->
      quote name <> " makes several moves, so it has no one hinge; name the line another way"
    RepeatUnmappable (Name name) obstacle ->
      quote name <> " cannot be repeated mirrored or turned: " <> obstacleWords obstacle
    RangeRunsBackwards (Name from) (Name to) ->
      quote (from <> ".." <> to) <> " runs backwards: " <> quote to <> " comes before " <> quote from <> "; write " <> quote (to <> ".." <> from)
    NotANameToken (Name name) ->
      quote name <> " is not a name: a name is a letter, then letters, digits, - and _"
    ReservedWordAsName (Name name) -> quote name <> " is a reserved word and cannot be a name"
    LayerCountNotPositive n -> "top " <> tshow n <> " layers selects no layer; the count starts at 1"
    SignNotAllowed r ->
      exactNumber r <> " is negative, and a sign is allowed only in (u, v), in model pairs and in pose angles"
    UnfoldNamesNothing -> "unfold names no step; it needs at least one"
    where
      obstacleWords = \case
        UsesModelCoordinates -> "it has a model [...] line, which is not a place on the sheet"
        CountsLayers -> "it says top N layers, and a count of layers means different paper elsewhere"
        IsometryByConstruction -> "the mirror line or the centre of the turn is a construction, and has to be a corner, the centre, (u, v) or the midpoint of an edge"
      kindWords = \case
        PointName -> "a point"
        LineName -> "a line"
        StepName -> "a step"
      lowerWords = \case
        Inclusive r -> "at least " <> exactNumber r <> "°"
        Exclusive r -> "more than " <> exactNumber r <> "°"
      upperWords = \case
        Inclusive r -> "at most " <> exactNumber r <> "°"
        Exclusive r -> "less than " <> exactNumber r <> "°"

instance Explain Hint where
  explain = hintWords

hintWords :: Hint -> Text
hintWords = \case
  ViewWordForMaterial word ->
    quote word
      <> " names a direction on the page; paper is named by compass: edge north, east, south or west, and corner south-west, south-east, north-east or north-west"
  FutureMove word ->
    quote word <> " is reserved for a move the language cannot express yet; write not modelled " <> quote word
  ReservedName word -> quote word <> " is a reserved word and cannot be a name"
  NeedsUnit a -> "an angle needs its unit: write " <> exactNumber a <> "°"
  NotDegreeSign c ->
    quote (T.singleton c) <> " (" <> codePoint c <> ") is not the degree sign; write ° (" <> codePoint '°' <> ") or deg"
  StraySign -> "a minus sign is allowed only in (u, v), in model pairs and in pose angles"
  ZeroDenominator -> "a fraction cannot have a denominator of 0"
  CountTooLarge n -> tshow n <> " is too large to be a count of layers or of turns"
  UnclosedBlock opening -> "the " <> quote "{" <> " opening " <> opening <> " is never closed"
  UnsupportedVersion n -> "this is foldseq version " <> tshow n <> ", and only version 1 is understood"
  LooksLikeFold -> "this looks like a FOLD file, not a sequence source"
  FractionAlongEdge ->
    "fraction along an edge is not allowed, because nothing says which end it counts from; write fraction r along [P, Q]"
  DuplicateHeader line firstLine -> line <> " is given twice; the first is on line " <> tshow firstLine
  HeaderAfterStep line -> line <> " is a header line, and header lines come before the first step"
  NotYetSupported what -> what <> " is not supported yet"
  SpelledOtherwise written ours -> quote written <> " is spelled " <> quote ours <> " here"
  SheetMissing -> "there is no sheet line; a sequence has to say what paper it starts from: sheet square, or sheet and a file"
  LineOntoPoint -> "a line cannot be laid onto a point; lay the point onto the line, or name a second line"
  NearestWithoutTwoLines ->
    "nearest chooses between the two ways of laying one line onto another, and there is only one way to make this fold"
  where
    codePoint c = "U+" <> T.justifyRight 4 '0' (T.toUpper (T.pack (showHex (ord c) "")))

-- | A word of the source as a message shows it, between double quotes.
-- Exported for the parser, which quotes the keywords it expected: what was
-- found and what was expected stand in one sentence, and have to be quoted
-- alike.
quote :: Text -> Text
quote text = "\"" <> text <> "\""

-- | @a@, @a or b@, @a, b or c@
oneOf :: [Text] -> Text
oneOf = \case
  [] -> ""
  [only] -> only
  [first, second] -> first <> " or " <> second
  first : rest -> first <> ", " <> oneOf rest

-- | Why a sheet cannot start a run. A sheet is the paper before any folding,
-- and a run takes it from a file's key frame, never from its @file_frames@.
data SheetProblem
  = -- | The key frame has no vertices. The count is the file's @file_frames@,
    -- which hold its paper instead: a file of folded states, not a sheet.
    SheetHasNoVertices Int
  | -- | The key frame is folded already.
    SheetAlreadyFolded FoldedBy
  | -- | The key frame cannot be read as a crease pattern: its vertices are
    -- malformed, or its creases cannot be cut and traced into faces.
    SheetNotAPattern FoldError
  | -- | The key frame's creases bound no face: there is no paper to hold.
    SheetHasNoFaces
  | -- | The run was not handed the file the header names.
    SheetNotLoaded
  | -- | The sheet's file could not be read: why, with the path that was
    -- opened. The 'Span' around it points at the line that named it.
    SheetUnreadable LoadError
  | -- | The sheet, laid flat, will not fold.
    SheetDoesNotFold FoldingError
  | -- | The sheet, laid flat, makes no surface to write as the run's first
    -- state.
    SheetNoSurface SurfaceError
  | -- | @start folded@ keeps the file's angles, and they cannot be read: an
    -- array of the wrong length, or an angle that is not a number.
    StartAnglesUnreadable FoldingError
  | -- | @start folded@ kept the file's angles, and no one stacking of the
    -- folded paper could be chosen: why.
    StartStackingRefused StackingChoiceError
  | -- | No face has a point found clear of its outline by the sheet's
    -- tolerance, neither its vertex mean nor an ear's
    -- ('Senbazuru.Geometry.Polygon.pointInside'), so there is nowhere for the
    -- default anchor. It is refused before a header @anchor@ is read.
    NoRoomForAnchor
  deriving stock (Eq, Show)

-- | How a key frame shows it is folded: by leaving the plane, with how far,
-- or by calling itself a folded form.
data FoldedBy = ByRelief Double | ByClass
  deriving stock (Eq, Show)

instance Explain SheetProblem where
  explain = \case
    SheetHasNoVertices frames ->
      "its key frame has no vertices; the file keeps its paper in "
        <> tshow frames
        <> " file_frames, as a file of folded states does, and a sheet has to be the paper before any folding"
    SheetAlreadyFolded (ByRelief span') ->
      "its key frame is folded already, leaving the plane by " <> num span' <> "; a sheet has to be the paper before any folding"
    SheetAlreadyFolded ByClass ->
      "its key frame calls itself a folded form (frame_classes foldedForm); a sheet has to be the paper before any folding"
    SheetNotAPattern err -> "its key frame cannot be read as a crease pattern: " <> explain err
    SheetHasNoFaces -> "its creases bound no face, so there is no paper to fold"
    SheetNotLoaded -> "the run was not given this file"
    SheetUnreadable err -> explain err
    SheetDoesNotFold err -> "laid flat, it will not fold: " <> explain err
    SheetNoSurface err -> "laid flat, it makes no surface: " <> explain err
    StartAnglesUnreadable err -> "\"start folded\" keeps its fold angles, and they cannot be read: " <> explain err
    StartStackingRefused err -> "folded by its own angles, " <> explain err
    NoRoomForAnchor -> "no face has a point clear of its outline by the sheet's tolerance, a billionth of its diagonal, to hold the anchor"

-- | Why a reference names no paper, or no one place on it. Points are in
-- /sheet lengths/, the author's units: the sheet's bounding box has its
-- south-west corner at (0, 0) and its longer side 1.
data ResolveProblem
  = -- | A typed point near a vertex and not on it: the point as written, the
    -- vertex's internal id and where it is, and how far apart they are. The
    -- author almost certainly meant the vertex, and should name it by a
    -- construction rather than a rounded number.
    NearMiss (Rational, Rational) Int V2 Double
  | -- | A point that had to lie strictly inside one face, and lies inside this
    -- many, or on an edge or a corner between faces.
    NotInOneFace V2 Int
  | -- | A point on no paper.
    OffThePaper V2
  | -- | A point that the faces sharing it fold to places this far apart.
    PlacementsDisagree V2 Double
  | -- | A corner of the sheet's box where the sheet has no corner, because its
    -- outline is not a square or a rectangle.
    NoCornerThere Corner
  | -- | A construction on paper that does not lie flat: the relief, the
    -- height the folded paper spans.
    ConstructionInTheAir Double
  | -- | A construction whose two points coincide, which pins down no line,
    -- or whose two lines do.
    DegenerateConstruction
  | -- | No fold line to turn about, and why, with the lines it could have
    -- been (02 §12).
    NoSolution Unsolved
  | -- | @edge S@ as a line, where its pieces do not lie on one line now, or
    -- where no piece of the sheet's outline lies along that side: each
    -- piece's ends where they lie, in sheet lengths.
    EdgeNotStraight Compass [(V2, V2)]
  | -- | @hinge of NAME@, where the crease the named step turned about lies on
    -- more than one line now: each piece's ends where the paper lies now, in
    -- sheet lengths, each piece once. Part of the paper it runs through has
    -- moved since, by a later fold or by unfolding layers it was made
    -- through. No one line is the hinge then, and taking any piece's would
    -- make the fold depend on which way the author wrote the crease (owner
    -- decision 52). The ends are where the paper lies, not sheet points to
    -- type, so the words ask for the line another way.
    HingeNotStraight Name [(V2, V2)]
  | -- | A construction with more than one answer on the paper, and no
    -- @nearest P@ to choose: every answer, those on no paper included.
    NeedsNearest [CandidateLine]
  | -- | @nearest P@ lies as near to more than one answer: the point, in
    -- sheet lengths, and every answer.
    NearestAmbiguous V2 [CandidateLine]
  | -- | @nearest P@ written where the construction had already taken one
    -- answer, and P lies nearer another: the point, in sheet lengths, the
    -- answer taken and why, and the answer P lies nearer. A @nearest@ the
    -- rules did not need is still the author's word, and is refused rather
    -- than ignored when it points elsewhere (owner decision 41).
    NearestDisagrees V2 CandidateLine TakenBecause CandidateLine
  | -- | @hinge of NAME@ names the hinge of the named step's one move that
    -- turned paper, a fold, a pre-crease or an unfold; that step made this
    -- many. A turn-over, a rotate and an @anchor@ turn no paper.
    HingeOfNotOneMove Name Int
  | -- | A line standing inside another, such as the L of @perpendicular to L
    -- through P@ or either line of @L1 to L2@, refused: that line, printed
    -- with any @let@ name written out, and why. The refusal names it because
    -- the whole line's text would point the author at the wrong part, and a
    -- @nearest@ that L needs goes right after L, inside its parentheses or on
    -- the @let@ line that names it, not after the whole line. Its kind is the
    -- inner refusal's (#570): an @expect refused@ names what went wrong, not
    -- where.
    InsideLine Text ResolveProblem
  | -- | A form of reference this runner does not resolve yet.
    NotRunYet Text
  deriving stock (Eq, Show)

instance Explain ResolveProblem where
  explain = \case
    NearMiss (u, v) vertex at distance ->
      "("
        <> exactNumber u
        <> ", "
        <> exactNumber v
        <> ") is "
        <> num distance
        <> " sheet lengths from (internal vertex "
        <> tshow vertex
        <> ") at "
        <> point at
        <> ", too near to be another point; name the vertex by a construction instead"
    NotInOneFace at faces -> point at <> " has to lie inside one face, and lies " <> placed faces
    OffThePaper at -> point at <> " is not on the paper"
    PlacementsDisagree at distance -> "the faces sharing " <> point at <> " fold it to places " <> num distance <> " sheet lengths apart"
    NoCornerThere corner -> "the sheet has no " <> cornerWords corner <> " corner; its outline is not a rectangle, so name the point another way"
    ConstructionInTheAir relief -> "a construction needs the paper lying flat, and it stands " <> num relief <> " out of the plane"
    DegenerateConstruction -> "the construction's two points are one point, or its two lines one line, which fixes no fold line"
    NoSolution why -> explain why
    HingeOfNotOneMove (Name name) made -> "\"hinge of " <> name <> "\" needs a step that turned paper about one hinge, and " <> name <> " made " <> tshow made <> " such turns"
    EdgeNotStraight side [] -> "no piece of the sheet's outline lies along edge " <> compassWords side <> "; name the line by two points, such as " <> cornersOf side
    EdgeNotStraight side pieces ->
      "edge "
        <> compassWords side
        <> " does not lie on one line now: its pieces run "
        <> stretches pieces
        <> "; name the line by two points, such as "
        <> cornersOf side
    HingeNotStraight (Name name) [] -> quote ("hinge of " <> name) <> " does not lie on one line now; name the line another way"
    HingeNotStraight (Name name) pieces ->
      quote ("hinge of " <> name)
        <> " does not lie on one line now: as the paper lies, its pieces run "
        <> stretches pieces
        <> "; name the line another way"
    NeedsNearest answers -> "the construction has " <> tshow (length (filter candidateOnPaper answers)) <> " answers on the paper; add nearest P to choose one of them: " <> listed answers
    NearestAmbiguous at answers -> point at <> " lies as near to more than one answer; choose a point nearer one of them: " <> listed answers
    NearestDisagrees at taken because pointed ->
      point at
        <> " lies nearer another answer than the one taken, which is "
        <> explain taken
        <> ", "
        <> explain because
        <> "; the answer it lies nearer is "
        <> explain pointed
        <> "; nearest P only chooses between answers the rules leave equal, so remove it"
        <> case because of
          -- The other crosses no paper, and no wording can fold along it.
          OnlyOnPaper -> ""
          LaysStretchOntoStretch -> ", or write the second line as the stretch the first should land on"
    InsideLine written problem ->
      "the line inside it, "
        <> quote written
        <> ", is refused"
        <> case problem of
          NeedsNearest {} -> ", and a nearest P for it goes right after it, where it is written, not after the whole line"
          _ -> ""
        <> ": "
        <> explain problem
    NotRunYet what -> what <> " cannot be run yet"
    where
      point (V2 x y) = "(" <> num x <> ", " <> num y <> ")"
      -- Pieces of a line, by their ends, in the numbers an author writes:
      -- no exponent, and no rounding left by the folding.
      stretches pieces = T.intercalate ", " [typed a <> " to " <> typed b | (a, b) <- pieces]
      typed (V2 x y) = "(" <> decimal x <> ", " <> decimal y <> ")"
      listed = T.intercalate "; " . map explain
      compassWords = \case
        North -> "north"
        South -> "south"
        East -> "east"
        West -> "west"
      cornersOf = \case
        North -> "[corner north-west, corner north-east]"
        South -> "[corner south-west, corner south-east]"
        East -> "[corner south-east, corner north-east]"
        West -> "[corner south-west, corner north-west]"
      placed = \case
        0 -> "on an edge or a corner between faces"
        n -> "inside " <> tshow n <> " faces"
      cornerWords = \case
        SouthWest -> "south-west"
        SouthEast -> "south-east"
        NorthEast -> "north-east"
        NorthWest -> "north-west"

-- | A fold line as an author reads it, where the paper lies now, in sheet
-- lengths: a point on the line, the line's direction, and whether it crosses
-- paper. One answer of a construction that has several, or the one line a
-- refusal is about. An answer that crosses none is never taken, and is
-- listed so that an author who expected it sees why.
data CandidateLine = CandidateLine
  { candidateThrough :: !V2,
    candidateAlong :: !V2,
    candidateOnPaper :: !Bool
  }
  deriving stock (Eq, Show)

instance Explain CandidateLine where
  explain (CandidateLine (V2 x y) (V2 dx dy) onPaper) =
    "the line through (" <> num x <> ", " <> num y <> ") along (" <> num dx <> ", " <> num dy <> ")" <> if onPaper then "" else ", which crosses no paper"

-- | Why a fold line has no crease to turn about.
data Unsolved
  = -- | The line runs along no crease on the paper: the line, where there was
    -- one to give. One that crosses no paper says so, since it only touches
    -- the paper or runs along its outline, and no crease could run there.
    NoCreaseAlong (Maybe CandidateLine)
  | -- | No answer of the construction crosses the paper (02 §4.3, rule 2):
    -- every answer, each saying it crosses none.
    NoAnswerOnPaper [CandidateLine]
  deriving stock (Eq, Show)

instance Explain Unsolved where
  explain = \case
    NoCreaseAlong Nothing -> "the fold line runs along no crease on the paper"
    NoCreaseAlong (Just line) -> "the fold line is " <> explain line <> ", and no crease runs along it"
    NoAnswerOnPaper answers -> "the construction has no answer that crosses the paper: " <> T.intercalate "; " (map explain answers)

-- | Why a construction took an answer before reading any @nearest P@.
data TakenBecause
  = -- | It is the only answer whose line crosses the paper.
    OnlyOnPaper
  | -- | Of @L1 to L2@'s answers on the paper, it is the only one laying L1's
    -- stretch onto L2's stretch, rather than onto the line beyond it.
    LaysStretchOntoStretch
  deriving stock (Eq, Show)

instance Explain TakenBecause where
  explain = \case
    OnlyOnPaper -> "the only one crossing the paper"
    LaysStretchOntoStretch -> "the only one laying the first stretch onto the second, rather than onto the line beyond it"

-- | Why a state cannot be written as a frame. Each is a fault of the run,
-- not of the paper an author named: a run's states come from surfaces that
-- always have their angles and finite numbers, so these guard the writer's
-- promises (PRDs\/02-language-semantics.md, §11) rather than an author's
-- mistakes.
data WriteProblem
  = -- | Fewer or more fold angles than edges: how many edges, how many angles.
    WriteMissingAngles Int Int
  | -- | A number that is not finite, where it is in the written frame, and
    -- the number. The encoder refuses the same in the frame's own fields;
    -- this catches the ones it cannot see, put into a vendor key on the way.
    WriteNonFinite Text Double
  deriving stock (Eq, Show)

instance Explain WriteProblem where
  explain = \case
    WriteMissingAngles edges angles -> "it has " <> tshow edges <> " edges and " <> tshow angles <> " fold angles, and a written state gives every edge its angle"
    WriteNonFinite at x -> at <> " is " <> T.pack (show x) <> ", and a written number must be finite"

-- | Why a move cannot be made, once its references name paper.
data MoveFailure
  = -- | The paper the move would turn cannot be chosen.
    Selecting SelectionError
  | -- | The library refused the turn: its flap, its path or its end.
    FlapRefused FlapError
  | -- | The paper would not fold from its angles.
    FoldingRefused FoldingError
  | -- | Re-anchoring would hold still a face that does not lie flat, and then
    -- no side of the model would face the reader, so in front and behind
    -- would mean nothing (PRDs\/02-language-semantics.md, §2.3): the new
    -- anchor, in sheet lengths, and how far its face stands from lying flat,
    -- in degrees.
    ReanchorNotFlat V2 Double
  | -- | Creasing the paper where the fold line crosses it was refused. The
    -- runner draws those creases itself, across faces it found the line
    -- crossing, so this is a fault of the runner and not of the paper.
    CreasingRefused FoldError
  | -- | On folded paper, the library could not say which faces the fold
    -- moves ("Senbazuru.Origami.ThroughLayers", @selectLayers@): its own
    -- refusal, in its own words (decisions D20).
    SelectLayersRefused SelectLayersError
  | -- | On folded paper, the library refused to crease the layers the fold
    -- moves, or to carry the layer order across the new creases
    -- ("Senbazuru.Origami.ThroughLayers", @creaseLayersThrough@ and
    -- @carryOrders@): its own refusal, in its own words (decisions D20).
    --
    -- Not named @ThroughRefused@, as the design sketched it: 'ThroughError'
    -- has a constructor of that name already, and a module importing both
    -- could then write neither.
    ThroughLayersRefused ThroughError
  | -- | The paper lies flat and its layer order cannot be chosen: the solver
    -- refused the relations given, or they leave more than one.
    ChoosingStacking StackingChoiceError
  | -- | Folding the paper afresh from what the move accepted put it somewhere
    -- else: what differs.
    JoinBroken Text
  | -- | @unfold@ of a step whose crease a later move changed, so turning it
    -- back would undo that move too: the crease.
    UnfoldChangedSince EdgeId
  | -- | @unfold@ of a step made before a @checkpoint@: the checkpoint
    -- replaced the paper, and the fold is not on the paper there is now.
    UnfoldAcrossCheckpoint
  | -- | A @checkpoint@ shares its step with another move. A step has one
    -- figure, drawn from the paper it starts with, and a checkpoint
    -- replaces the paper, so no one figure could carry both. A @repeat@'s
    -- copies are moves of the repeat's one step, so this also refuses a
    -- repeat that copies a checkpoint beside anything else.
    CheckpointNotAlone
  | -- | A @checkpoint@'s file cannot be the paper: not handed to the run,
    -- or not a crease pattern a run can hold. The path as written.
    CheckpointRefused FilePath SheetProblem
  | -- | A @checkpoint@'s file is of another sheet: a point of one outline
    -- that is not on the other, on the sheet, in sheet lengths. The path
    -- as written.
    CheckpointOutlineDiffers FilePath V2
  | -- | A move after a step's first turns paper that an earlier move of the
    -- same step left somewhere else, so it is not where the step's figure,
    -- the state the step starts from, draws it, and its arrow would point at
    -- paper the figure does not show there (decisions D22): a point of that
    -- paper, inside a face it turns, as it lay on the sheet, in sheet
    -- lengths. A 'V2' and not a material point, since that type lives in
    -- "Senbazuru.Sequence.Record", which imports this module.
    MoveLeavesFigure V2
  | -- | A @repeat@ that is not the named steps over again
    -- (PRDs\/02-language-semantics.md, §9): its mirror or turn does not map
    -- the sheet to itself, or the copy of a move did not fold the creases
    -- the mirror or turn carries the original's to. The step repeated, by
    -- its number and its name if it has one, and what does not map.
    RepeatNotSymmetric Int (Maybe Name) RepeatAsymmetry
  | -- | A move after a turn-over or a rotate in the same step (owner decision
    -- 78): a step may end with one, and go on after none, since its figure
    -- shows the model before the turn and every arrow on it is drawn as the
    -- model was seen then. The turn-over or rotate, as written. Decided by
    -- the moves' kinds alone and not by the paper, so it has no kind
    -- @expect refused@ could name.
    MoveAfterPresentation Text
  | -- | A move, or a part of one, this runner does not make yet.
    MoveNotRunYet Text
  | -- | @not modelled \"…\"@: a step the author says senbazuru cannot fold,
    -- and its text. Not a refusal of the paper but where the run stops: the
    -- run keeps every state before it, and this is what it says on stopping
    -- (see @runRefusal@ in "Senbazuru.Sequence.Record").
    NotModelledStop Text
  | -- | @expect refused K { move }@, and the move was made: the kind expected.
    RefusalNotRaised RefusalKind
  | -- | @expect refused K { move }@, and the move was refused as another kind:
    -- the kind expected, then the kind raised.
    RefusedDifferently RefusalKind RefusalKind
  deriving stock (Eq, Show)

-- | What a @repeat@ does not map. Every point is on the sheet, in sheet
-- lengths, and a crease is the stretch between two of them.
--
-- A crease a move /folded/ is one it turned about or drew, compared by where
-- it lies on the sheet, its letter after the move and its change of angle
-- ("Senbazuru.Sequence.Repeat" has the argument).
data RepeatAsymmetry
  = -- | The two points of @mirrored across [P, Q]@ are one point, which
    -- names no line: the point.
    MirrorLineIsAPoint V2
  | -- | The mirror or turn does not map the sheet to itself: a straight side
    -- of the sheet's outline, and the stretch it is carried to, which is no
    -- side.
    SheetSideLeaves (V2, V2) (V2, V2)
  | -- | The repeated step folded a crease, and the repeat did not fold its
    -- image alike: the crease, and the stretch it is carried to.
    CreaseNotCarried (V2, V2) (V2, V2)
  | -- | The repeat folded a crease that is the image of none the repeated
    -- step folded alike: the crease.
    CreaseNotAnImage (V2, V2)
  deriving stock (Eq, Show)

instance Explain RepeatAsymmetry where
  explain = \case
    MirrorLineIsAPoint p -> "the two points of its mirror line are both " <> at p <> ", which names no line to mirror across"
    SheetSideLeaves side image -> "its mirror or turn does not map the sheet to itself: the sheet's side " <> stretch side <> " is carried onto the stretch " <> stretch image <> ", which is no side of the sheet"
    CreaseNotCarried crease image -> "that step folded the crease " <> stretch crease <> ", and the repeat folded no crease on the stretch it is carried onto, " <> stretch image <> ", with the same letter and the same change of angle"
    CreaseNotAnImage crease -> "the repeat folded the crease " <> stretch crease <> ", and that step folded no crease that is carried onto it with the same letter and the same change of angle"
    where
      at (V2 x y) = "(" <> decimal x <> ", " <> decimal y <> ")"
      stretch (a, b) = "from " <> at a <> " to " <> at b

-- | Why the paper a fold moves cannot be chosen.
data SelectionError
  = -- | A line that is not an alignment fold, such as @[P, Q]@, says nothing
    -- about which side moves, and no @moving P@ said it: with a seed for each
    -- flap the fold can move, written as the author would write it, a sheet
    -- corner, the centre or a point, so that each, written in as @moving P@,
    -- folds (02 §12, owner decisions 53 and 55). None if no seed makes it
    -- fold.
    SeedMissing [Text]
  | -- | The seed, in sheet lengths, lies on the fold line, so it is on both
    -- sides.
    SeedOnTheLine V2
  | -- | The seed, a corner where faces meet, picks paper on both sides of the
    -- line.
    SeedSplit V2
  | -- | The first line of @L1 to L2@, which names the side that moves, lies
    -- on both sides of the fold line: its ends where they lie now, in sheet
    -- lengths.
    SegmentStraddles V2 V2
  | -- | No crease along the line borders the paper the seed picks.
    NothingSelected
  | -- | A crease of the hinge is F, which lies flat with no direction and
    -- cannot be turned: the crease.
    ExistingHingeFlat EdgeId
  deriving stock (Eq, Show)

-- | Why no one layer order could be chosen for paper folded flat. The header
-- of this module says who refuses what.
data StackingChoiceError
  = -- | The solver refused: the relations as the author wrote them, in the
    -- order written, and its refusal. With no relations the list is empty,
    -- and the refusal is of the paper alone: it does not lie flat, or the
    -- search gave up.
    StackingNotSolved [GivenRelation] StackingError
  | -- | The relations given are satisfied by more than one stacking: how
    -- many, and the pairs of faces still open.
    StillAmbiguous HowMany [OpenPair]
  | -- | No relation was given and the paper has more than one stacking: how
    -- many, and the pairs of faces still open.
    SeveralStackings HowMany [OpenPair]
  deriving stock (Eq, Show)

-- | One relation, twice over: as the author wrote it, such as
-- @layers (2\/5, 1\/8) above (3\/8, 5\/9)@, and as the pair of faces handed
-- to the solver, first face on the +z side of the second.
--
-- __The pair may be the other way round from the words__: seen from the
-- white side, "A above B" reaches the solver as (face of B, face of A)
-- (@PRDs\/02-language-semantics.md@, §7). It is kept as handed over, because
-- that is how the solver's refusal names it, and a refusal is matched to the
-- author's line by comparing the two.
data GivenRelation = GivenRelation
  { relationWritten :: Text,
    relationGiven :: (FaceId, FaceId)
  }
  deriving stock (Eq, Show)

-- | Two faces that overlap and lie one way round in some of the stackings
-- left and the other way round in the rest, so a relation between them would
-- narrow the choice: the faces, and a point inside each on the sheet, written
-- as an author would write it in @layers A above B@. Which face comes first
-- says nothing about which is above.
--
-- __Not every pair of a 'Senbazuru.Origami.Stacking.Choice' need be one.__
-- Its @choicePairs@ are the pairs propagation left undecided, and the search
-- can then find a pair lying the same way in every stacking. Told that such
-- a pair holds "the other way round in the rest", an author who writes it
-- that way round is refused. So whoever builds this list keeps the pairs
-- whose answer differs among the stackings found. On the crane that is all
-- 87 of them, and all 48 that either of its two relations leaves.
data OpenPair = OpenPair
  { openFaces :: (FaceId, FaceId),
    openPoints :: (Text, Text)
  }
  deriving stock (Eq, Show)

-- | A count of stackings. The solver searches within a budget of guesses,
-- and when that runs out part-way it has found some and cannot say there are
-- no more, so the honest count is "at least".
data HowMany = Exactly Integer | AtLeast Integer
  deriving stock (Eq, Show)

instance Explain HowMany where
  explain = \case
    Exactly n -> tshow n
    AtLeast n -> "at least " <> tshow n

instance Explain OpenPair where
  explain (OpenPair (FaceId f, FaceId g) (a, b)) =
    "layers " <> a <> " above " <> b <> " (internal faces " <> tshow f <> " and " <> tshow g <> ")"

instance Explain StackingChoiceError where
  explain = \case
    StackingNotSolved given err -> case err of
      RelationOnOneFace f
        | written@(_ : _) <- writtenFor (f, f) ->
            quoted written <> " has both its points in one piece of paper, " <> face f <> ", and a relation is between two pieces that overlap"
      RelationNotOverlapping f g
        | written@(_ : _) <- writtenFor (f, g) ->
            quoted written <> " is between two pieces of paper, " <> faces [f, g] <> ", that share none in the folded model, so neither is above the other"
      -- Two relations that are each other turned round: no rule of the
      -- paper comes into it, so the sentence does not speak of one.
      RelationsContradict [r@(f, g), r'] _
        | r' == (g, f),
          one@(_ : _) <- writtenFor r,
          other@(_ : _) <- writtenFor r' ->
            quoted one <> " and " <> quoted other <> " say opposite things about " <> faces [f, g]
      -- Every line whose pair the solver named, once each and in the
      -- order written, however often the solver names a pair: an author
      -- who wrote one relation twice is shown two lines, not four.
      RelationsContradict relations between
        | not (any (null . writtenFor) relations),
          written <- [relationWritten r | r <- given, relationGiven r `elem` relations] ->
            "the layers can be stacked, but not with "
              <> (if length written > 1 then "all of " else "")
              <> quoted written
              <> ": the constraint between "
              <> faces between
              <> " is the one that could not be met"
      -- Not a refusal of a relation, or one whose relation the runner did
      -- not hand over: the solver's own words.
      _ -> explain err
      where
        -- Every line the author wrote that reached the solver as this pair.
        -- Two lines can: the same relation written twice.
        writtenFor pair = [relationWritten r | r <- given, relationGiven r == pair]
    StillAmbiguous count open ->
      "the relations given leave "
        <> explain count
        <> " layer orders, and they have to leave one"
        <> suggest "another relation" open
    SeveralStackings count open ->
      "the paper has "
        <> explain count
        <> " layer orders and nothing says which is meant"
        <> suggest "a relation" open
    where
      face (FaceId f) = "(internal face " <> tshow f <> ")"
      faces fs = "(internal faces " <> andOf [tshow f | FaceId f <- fs] <> ")"
      quoted = andOf . map quote
      -- Only the first three open pairs are shown, with how many more there
      -- are: the crane has 87, every one of them lying both ways among its
      -- five stackings.
      suggest _ [] = ""
      suggest what open =
        "; "
          <> what
          <> " would narrow them, such as "
          <> oneOf (map explain shown)
          <> (if length shown == 1 then ", which" else ", each of which")
          <> " holds in some of them and the other way round in the rest"
          <> (if more > 0 then ", or one between any of " <> tshow more <> " more pairs of faces" else "")
        where
          shown = take 3 open
          more = length open - length shown

-- | @a@, @a and b@, @a, b and c@
andOf :: [Text] -> Text
andOf = \case
  [] -> ""
  [only] -> only
  [first, second] -> first <> " and " <> second
  first : rest -> first <> ", " <> andOf rest

instance Explain MoveFailure where
  explain = \case
    Selecting err -> explain err
    ChoosingStacking err -> explain err
    FlapRefused err -> explain err
    FoldingRefused err -> explain err
    CreasingRefused err -> "creasing the paper along the fold line was refused: " <> explain err
    SelectLayersRefused err -> explain err
    ThroughLayersRefused err -> explain err
    ReanchorNotFlat (V2 x y) tilt -> "re-anchoring onto the paper at (" <> num x <> ", " <> num y <> ") would hold still a face standing " <> num tilt <> "° from flat, and then no side of the model would face the reader"
    JoinBroken what -> "folding the paper afresh from what the move accepted moved it: " <> what
    NotModelledStop what -> "\"" <> what <> "\" is not modelled, so the run stops here and keeps the moves before it"
    UnfoldChangedSince (EdgeId e) -> "(internal edge " <> tshow e <> ") has been folded again since, so turning it back would undo that fold too"
    UnfoldAcrossCheckpoint -> "the step to turn back was made before a checkpoint, which replaced the paper, so that fold is not on the paper there is now"
    CheckpointNotAlone -> "a checkpoint replaces the paper, and a step has one figure, so a checkpoint has to be the only move of its step; start a new step for it"
    CheckpointRefused path problem -> "checkpoint " <> quote (T.pack path) <> ": " <> explain problem
    CheckpointOutlineDiffers path (V2 x y) -> "checkpoint " <> quote (T.pack path) <> " is of a different sheet: (" <> num x <> ", " <> num y <> ") is on the edge of one and not of the other, and a checkpoint may change the creases but not the paper"
    RepeatNotSymmetric n name what -> "this is not step " <> tshow n <> maybe "" (\(Name written) -> " (" <> written <> ")") name <> " over again: " <> explain what
    MoveLeavesFigure (V2 x y) -> "this move turns the paper at (" <> num x <> ", " <> num y <> ") on the sheet, which an earlier move of the same step left somewhere else, so the step's figure does not show it where the move starts from; start a new step for this move"
    MoveAfterPresentation turned -> "this move comes after " <> quote turned <> " in the same step, and a step may end with one turn over or rotate but go on after none; start a new step for this move"
    MoveNotRunYet what -> what <> " cannot be run yet"
    RefusalNotRaised (RefusalKind kind) -> "the move was expected to be refused as " <> kind <> ", and was made"
    RefusedDifferently (RefusalKind expected) (RefusalKind raised) -> "the move was expected to be refused as " <> expected <> ", and was refused as " <> raised

instance Explain SelectionError where
  explain = \case
    SeedMissing [] -> "this line does not say which side moves, and no moving P makes it fold"
    SeedMissing seeds ->
      "this line does not say which side moves; add moving P, a point on the paper that moves, such as "
        <> oneOf seeds
        <> if length seeds > 1 then ", one for each flap the fold can move" else ""
    SeedOnTheLine at -> "the paper that moves is named by " <> point at <> ", which lies on the fold line and so on both sides of it"
    SeedSplit at -> point at <> " is a corner where paper on both sides of the fold line meets, so it does not say which side moves"
    SegmentStraddles a b -> "the first line runs from " <> point a <> " to " <> point b <> ", across the fold line, so it does not say which side moves; add moving P, a point on the paper that moves"
    NothingSelected -> "no crease along the line borders the paper that moves"
    ExistingHingeFlat (EdgeId e) -> "(internal edge " <> tshow e <> ") lies flat as an F crease, which has no direction to fold"
    where
      point (V2 x y) = "(" <> num x <> ", " <> num y <> ")"

-- | The names @expect refused@ may use, from the design's catalogue of
-- refusals (@PRDs\/02-language-semantics.md@, §12). Only refusals that
-- /running a move/ can raise are here. A parse or static problem inside the
-- expected move refuses the whole sequence before anything runs, so expecting
-- one would never come true.
--
-- The groups follow the type each refusal will belong to. Four of the groups
-- name constructors that exist today, in "Senbazuru.Origami.Flap",
-- "Senbazuru.Origami.Folding", "Senbazuru.Origami.ThroughLayers" and
-- "Senbazuru.Fold.Query", and a test holds this list to their spelling.
--
-- A turn's /sweep/ checks its whole path, from start to end, for paper in
-- the way ("Senbazuru.Origami.HingeSweep"). A turn it finds blocked
-- part-way, 'FlapCollision', or cannot decide within its budget,
-- 'FlapUnresolved', is a refusal of the paper too, and an author may expect
-- either (owner decision 40). Today only an unfold is blocked part-way: a
-- fold starts from paper lying flat, and flat paper meets a turning flap only
-- at the turn's two ends, where the sweep allows contact between ordered
-- layers and the layer order at each end decides.
refusalKinds :: [RefusalKind]
refusalKinds =
  map RefusalKind . concat $
    [ -- naming paper against a state
      ["NearMiss", "VertexMiss", "TwoVerticesWithin", "NotInOneFace", "OffThePaper", "PlacementsDisagree", "NoCornerThere", "HingeOfNotOneMove"],
      ["EdgeNotStraight", "CreaseNotStraight", "HingeNotStraight", "EmptyCrease", "ConstructionInTheAir"],
      ["NoSolution", "NeedsNearest", "NearestAmbiguous", "NearestDisagrees", "DegenerateConstruction", "NoCreaseThere"],
      ["MarkOnSeveralLayers", "EndTie", "LandmarkAmbiguous"],
      -- choosing which paper moves
      ["SeedMissing", "SeedOnTheLine", "SegmentStraddles", "SeedSplit", "UnorderedOverlap", "DepthChangesAlong"],
      ["SelectionCoupled", "NoUncoupledFlap", "FlapCovered", "LineStopsInSelectedFace", "NothingSelected"],
      ["ExistingHingeFlat", "LayersInTheAir"],
      -- macro-moves
      ["NoMatch", "SeveralMatches", "KeepingNotAPair", "PetalGeometryUnsupported", "DegenerateRabbitEar"],
      ["RoleCreaseChanged", "MacroStateChanged", "NotBeyondReached"],
      -- layer order
      ["RelationOnOneFace", "RelationNotOverlapping", "RelationsContradict", "StillAmbiguous", "SeveralStackings"],
      ["GaveUpStacking"],
      -- the library's own refusals of a turn, a fold or a crease
      ["FlapCoupled", "FlapNotHinge", "FlapNotBoundary", "FlapUnalignedCrease", "FlapEndpointOrder"],
      ["FlapStackOrder", "FlapStartMismatch", "FlapMovingNotFlat", "FlapMovesBothWays"],
      ["FlapCollision", "FlapUnresolved"],
      ["TornAt", "AngleNotAchieved", "LineStopsOnTheModel"],
      -- the run itself
      ["ReanchorNotFlat", "JoinBroken", "MoveLeavesFigure", "RepeatNotSymmetric", "CheckpointOutlineDiffers"],
      ["UnfoldChangedSince", "UnfoldAcrossCheckpoint", "CheckpointRefused"]
    ]

-- | The kind of refusal an error is, by the name @expect refused@ matches it
-- by: a reference that names no paper, a selection, or the library's own
-- refusal of a turn or a fold. A refusal of the text, the sequence or the
-- sheet has none, since no move is made, and neither does a move not run yet,
-- which says nothing about the paper. Nor does a library refusal that is not
-- one of the paper (owner decision 49), or an expect refused not met (owner
-- decision 50); each is passed on as itself. A kind given is its own
-- constructor's name and is in 'refusalKinds': "Senbazuru.Sequence.ErrorSpec"
-- samples one refusal of every constructor here and holds each to that. A
-- refusal that only wraps another has no kind of its own and takes the kind
-- of the refusal it wraps: a flap's that holds a folding refusal
-- ('FlapFolding'), and a line's inside another ('InsideLine').
refusalKindOf :: SequenceError -> Maybe RefusalKind
refusalKindOf =
  fmap RefusalKind . \case
    ResolveRefused _ _ _ problem -> resolveKind problem
    StepRefused _ _ _ failure -> case failure of
      Selecting err -> Just $ case err of
        SeedMissing {} -> "SeedMissing"
        SeedOnTheLine {} -> "SeedOnTheLine"
        SeedSplit {} -> "SeedSplit"
        SegmentStraddles {} -> "SegmentStraddles"
        NothingSelected -> "NothingSelected"
        ExistingHingeFlat {} -> "ExistingHingeFlat"
      ChoosingStacking err -> stackingKind err
      FlapRefused err -> flapKind err
      FoldingRefused err -> foldingKind err
      -- The runner's own fault, not the paper's: nothing an author could
      -- expect.
      CreasingRefused {} -> Nothing
      -- Paper in the way of the layers chosen is a fact about the paper,
      -- and the one an author expects of a turn the wrong way (the crane's
      -- wing towards the reader; owner decision 101). The rest have no
      -- kind: the library reads a seed the runner has already found on the
      -- paper, on a state it has already found flat.
      SelectLayersRefused FlapCovered {} -> Just "FlapCovered"
      SelectLayersRefused {} -> Nothing
      ThroughLayersRefused err -> throughKind err
      ReanchorNotFlat {} -> Just "ReanchorNotFlat"
      JoinBroken {} -> Just "JoinBroken"
      UnfoldChangedSince {} -> Just "UnfoldChangedSince"
      UnfoldAcrossCheckpoint -> Just "UnfoldAcrossCheckpoint"
      CheckpointRefused {} -> Just "CheckpointRefused"
      -- How the steps are written, as a move after a turn-over is.
      CheckpointNotAlone -> Nothing
      CheckpointOutlineDiffers {} -> Just "CheckpointOutlineDiffers"
      MoveLeavesFigure {} -> Just "MoveLeavesFigure"
      RepeatNotSymmetric {} -> Just "RepeatNotSymmetric"
      -- How the steps are written, not the paper: no expect refused can
      -- name it, so one wrapped round such a move passes it on.
      MoveAfterPresentation {} -> Nothing
      MoveNotRunYet {} -> Nothing
      -- A stop, not a refusal of the paper: no expect refused can name it,
      -- so one wrapped round it passes it on and the run stops there.
      NotModelledStop {} -> Nothing
      -- No kind (owner decision 50): only an expect refused could expect
      -- one of these, and one inside another is refused before it runs.
      RefusalNotRaised {} -> Nothing
      RefusedDifferently {} -> Nothing
    _ -> Nothing
  where
    -- A reference's refusals. A line inside another takes its own
    -- refusal's kind.
    resolveKind = \case
      NearMiss {} -> Just "NearMiss"
      NotInOneFace {} -> Just "NotInOneFace"
      OffThePaper {} -> Just "OffThePaper"
      PlacementsDisagree {} -> Just "PlacementsDisagree"
      NoCornerThere {} -> Just "NoCornerThere"
      ConstructionInTheAir {} -> Just "ConstructionInTheAir"
      DegenerateConstruction -> Just "DegenerateConstruction"
      NoSolution {} -> Just "NoSolution"
      HingeOfNotOneMove {} -> Just "HingeOfNotOneMove"
      EdgeNotStraight {} -> Just "EdgeNotStraight"
      HingeNotStraight {} -> Just "HingeNotStraight"
      NeedsNearest {} -> Just "NeedsNearest"
      NearestAmbiguous {} -> Just "NearestAmbiguous"
      NearestDisagrees {} -> Just "NearestDisagrees"
      InsideLine _ inner -> resolveKind inner
      NotRunYet {} -> Nothing
    -- The library's refusals of a turn and a fold. Those with no kind are
    -- not refusals of the paper (owner decision 49): no valid sequence
    -- reaches them, or reaches them only through a gap to be closed before
    -- the turn, by the checker, the resolver or the sheet's start: a turn of
    -- 400 degrees or of none, a fold line a hair from a vertex, a face the
    -- mesh cannot split into triangles (#579, #583 to #586). Like a move not
    -- run yet, such a refusal is passed on as itself. Each constructor is
    -- named, with no catch-all, so that a new one warns until it is placed
    -- on one side or the other.
    flapKind = \case
      FlapFolding err -> foldingKind err
      FlapGeometry {} -> Nothing
      FlapSurface {} -> Nothing
      FlapSweep {} -> Nothing
      FlapMissingCrease {} -> Nothing
      FlapNotHinge {} -> Just "FlapNotHinge"
      FlapWrongSide {} -> Nothing
      FlapCoupled {} -> Just "FlapCoupled"
      FlapMovingNotFlat {} -> Just "FlapMovingNotFlat"
      FlapMovesBothWays {} -> Just "FlapMovesBothWays"
      FlapEmptyHinge -> Nothing
      FlapDuplicateCrease {} -> Nothing
      FlapNotBoundary {} -> Just "FlapNotBoundary"
      FlapUnalignedCrease {} -> Just "FlapUnalignedCrease"
      FlapMissingFace {} -> Nothing
      FlapMissingOwner {} -> Nothing
      FlapMissingVertex {} -> Nothing
      FlapStartMismatch -> Just "FlapStartMismatch"
      FlapInvalidTravel {} -> Nothing
      FlapInvalidTurn {} -> Nothing
      FlapInvalidProgress {} -> Nothing
      FlapPathMismatch {} -> Nothing
      FlapCollision {} -> Just "FlapCollision"
      FlapUnresolved {} -> Just "FlapUnresolved"
      FlapEndpointOrder {} -> Just "FlapEndpointOrder"
      FlapStackOrder {} -> Just "FlapStackOrder"
    -- Creasing through layers and carrying the layer order. The runner hands
    -- the creasing a line with both ends clear of the model, so no run
    -- reaches 'LineStopsOnTheModel' today; it keeps the kind the catalogue
    -- gives it, for the first move that draws a stretch of line. The rest
    -- are the runner's own fault or a gap, as above.
    throughKind = \case
      CannotFold {} -> Nothing
      PaperStillInTheAir {} -> Nothing
      FaceNotConvex {} -> Nothing
      ThroughRefused {} -> Nothing
      LineWithoutLength -> Nothing
      NoPaperUnderTheLine -> Nothing
      LineStopsOnTheModel {} -> Just "LineStopsOnTheModel"
      LayerNotPlaced {} -> Nothing
      CannotCrease {} -> Nothing
      NotTheWorkingFold {} -> Nothing
      LayerNotInThisFold {} -> Nothing
      NoLayersChosen -> Nothing
      RequestRefused _ err -> throughKind err
      CreasedNotAtRest {} -> Nothing
      ChildOutsideParents {} -> Nothing
      ParentsUnordered {} -> Nothing
    -- Choosing a layer order. The counting refusals are the runner's, and
    -- the solver's three of a relation are the author's to expect, as is a
    -- search that gave up, which a larger budget may answer. The rest say
    -- the paper is not flat or not sound, or that the runner asked for a
    -- stacking by a number that is not there: not refusals of what the
    -- author wrote about the layers. A 'FoldError' has a great many
    -- constructors and one of them a kind, so that arm alone ends in a
    -- catch-all.
    stackingKind = \case
      StillAmbiguous {} -> Just "StillAmbiguous"
      SeveralStackings {} -> Just "SeveralStackings"
      StackingNotSolved _ err -> case err of
        RelationOnOneFace {} -> Just "RelationOnOneFace"
        RelationNotOverlapping {} -> Just "RelationNotOverlapping"
        RelationsContradict {} -> Just "RelationsContradict"
        StackingRefused GaveUpStacking {} -> Just "GaveUpStacking"
        StackingRefused {} -> Nothing
        NotFlat {} -> Nothing
        NonConvexFace {} -> Nothing
        NoSuchStacking {} -> Nothing
        NoSuchComponent {} -> Nothing
    foldingKind = \case
      FrameGeometry {} -> Nothing
      AlreadyFolded {} -> Nothing
      NoFaces -> Nothing
      DegenerateFace {} -> Nothing
      FaceEdgeMissing {} -> Nothing
      DuplicateEdge {} -> Nothing
      DisconnectedFace {} -> Nothing
      NonFiniteAngle {} -> Nothing
      TornAt {} -> Just "TornAt"
      AngleWithoutPaper {} -> Nothing
      AngleNotAchieved {} -> Just "AngleNotAchieved"

-- | Where the error is, or 'NoSpan' for a sequence that was never text.
errorSpan :: SequenceError -> Span
errorSpan = \case
  ParseFailed problem -> problemSpan problem
  StaticRefused _ sp _ -> sp
  SheetRefused sp _ _ -> sp
  ResolveRefused _ sp _ _ -> sp
  StepRefused _ _ sp _ -> sp
  WriteRefused {} -> NoSpan
  PageRefused {} -> NoSpan
  ArrowRefused {} -> NoSpan

-- | @path:line:col@ of where the error starts, counted from 1, with a column
-- counting characters and a tab counting as one. 'Nothing' for 'NoSpan'.
sourceLocation :: SequenceError -> Maybe Text
sourceLocation err = case errorSpan err of
  NoSpan -> Nothing
  Span path line column _ _ -> Just (T.pack path <> ":" <> tshow line <> ":" <> tshow column)

-- | The offending line of the source with a caret under the offending text,
-- the only output here that takes more than one line:
--
-- >   |
-- > 7 |   fold behind edge left to edge east
-- >   |                    ^^^^
--
-- The first argument is the text the error's positions refer to. 'Nothing'
-- for 'NoSpan', and for a position the text does not have.
--
-- __The caret line copies every tab of the source line__, which looks like a
-- slip and is what keeps the caret under the right character: a tab's width
-- is the reader's terminal's business, and a copied tab is as wide as the
-- one above it, where a space would not be.
--
-- That is the only width handled. A column counts characters, and a terminal
-- draws some characters two cells wide, so a caption in Japanese earlier on
-- the same line leaves the caret short of its word by one cell for each. The
-- line and column in 'sourceLocation' are still right, and they are what an
-- editor jumps to.
--
-- A span running past its first line is underlined to the end of that line,
-- which is how a whole step or an unclosed block points at where it opens.
excerpt :: Text -> SequenceError -> Maybe Text
excerpt source err = case errorSpan err of
  NoSpan -> Nothing
  Span _ startLine startColumn endLine endColumn -> do
    sourceLine <- lineAt startLine
    let number = tshow startLine
        gutter = T.replicate (T.length number) " " <> " |"
        before = T.take (startColumn - 1) sourceLine
        padding = T.map (\c -> if c == '\t' then '\t' else ' ') before
        toEndOfLine = T.length sourceLine - T.length before
        wanted
          | endLine == startLine = endColumn - startColumn
          | otherwise = toEndOfLine
        -- At least one caret, and none past the end of the line.
        carets = T.replicate (max 1 (min wanted toEndOfLine)) "^"
    pure (T.intercalate "\n" [gutter, number <> " | " <> sourceLine, gutter <> " " <> padding <> carets])
  where
    -- A line keeps no trailing carriage return, so a file with Windows line
    -- ends shows the same excerpt.
    lineAt n
      | n < 1 = Nothing
      | otherwise = T.dropWhileEnd (== '\r') <$> listToMaybe (drop (n - 1) (T.splitOn "\n" source))
