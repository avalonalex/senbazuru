-- |
-- Tests for the sequence language's error type, and for how an error reaches a
-- person.
--
-- Nothing here produces an error: each test builds one by hand and looks at
-- what comes out. Whether the parser raises the right one in the right place
-- is the parser's spec's to say. This one pins the three things every
-- producer of an error leans on.
--
-- __The shape of a message.__ A message is one line that can follow a colon:
-- no capital to open, no full stop to close, no path, and no word that only
-- makes sense at a command line. Nothing in the types says so, and a new
-- constructor is exactly where the rule gets broken, so every constructor of
-- 'StaticProblem' and 'Hint' is sampled. 'sampledStatic' and 'sampledHint'
-- match on every constructor with no catch-all, so a constructor added later
-- makes them incomplete, and the compiler says so. That is a reminder and not
-- a guarantee: the warning goes away when the new arm is added, whether or
-- not a sample was added beside it. The sample is the part that matters.
--
-- __The excerpt__, which is fiddly in ways that only show on a real line: the
-- caret must sit under the right character when the line holds a tab, must not
-- run past the end of the line, and must still appear for a span with no
-- width. The three examples the language's design prints are reproduced
-- character for character, location included.
--
-- __The list of refusal kinds__ is hand-written text that has to agree with
-- constructors elsewhere in the library. Some of its names exist as
-- constructors today, and a test reads each one's spelling off a real value.
-- And every kind the runner gives a refusal must be on it, or @expect
-- refused@ could never name it (#580). 'everyRefusal' holds one refusal of
-- each constructor 'refusalKindOf' looks at, and each must have its own
-- constructor's name as its kind, or none where the design lets no author
-- expect it (owner decisions 49 and 50). 'refusalKindOf' matches each of
-- those types with no catch-all, so a constructor added later warns there;
-- its sample goes here, which is again a reminder and not a guarantee.
module Senbazuru.Sequence.ErrorSpec (spec) where

import Data.Char (isAlphaNum, isUpper)
import Data.List (nub)
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Explain (Explain (..))
import Senbazuru.Fold.Query (CreaseEnd (..), FoldError (..))
import Senbazuru.Fold.Types (EdgeId (..), FaceId (..), VertexId (..))
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.Flap (FlapError (..))
import Senbazuru.Origami.Flat (FlatError (..))
import Senbazuru.Origami.Folding (FoldingError (..), StartError (..))
import Senbazuru.Origami.HingeSweep (SweepError (..))
import Senbazuru.Origami.Stacking (StackingError (..))
import Senbazuru.Origami.Surface (SurfaceError (..))
import Senbazuru.Origami.ThroughLayers (SelectLayersError (..), ThroughError (..))
import Senbazuru.Origami.Visible (CoverError (..))
import Senbazuru.Sequence.Error
import Senbazuru.Sequence.Syntax (Compass (..), Corner (..), RefusalKind (..), Span (..))
import Test.Hspec

spec :: Spec
spec = do
  describe "a message" $ do
    it "says something, for every static problem and every hint" $
      [who | (who, msg) <- everyMessage, T.null msg] `shouldBe` []

    it "does not open with a capital, so it can follow a colon" $
      [who | (who, msg) <- everyMessage, maybe False (isUpper . fst) (T.uncons msg)] `shouldBe` []

    it "ends without a full stop and stays on one line" $
      [who | (who, msg) <- everyMessage, "." `T.isSuffixOf` msg || T.any (== '\n') msg] `shouldBe` []

    -- A message is also read at a GHCi prompt and by the material study, where
    -- a command's name or a flag would mean nothing.
    it "names no command and no flag" $
      [who | (who, msg) <- everyMessage, any (`T.isInfixOf` msg) ["senbazuru", "--", " run "]] `shouldBe` []

  describe "a layer order that cannot be chosen" $ do
    let first = "\"layers (2/5, 1/8) above (3/8, 5/9)\""
        second = "\"layers (4/9, 3/8) above (1/8, 2/5)\""
        notSolved = explain . StackingNotSolved craneRelations
        shownThree = "layers (1/16, 1/8) above (3/16, 1/8) (internal faces 1 and 8), layers (1/16, 1/4) above (3/16, 1/4) (internal faces 1 and 12) or layers (1/16, 3/8) above (3/16, 3/8) (internal faces 1 and 14)"

    -- Each of the next four turns red if the message stopped quoting the
    -- author's line, or quoted a line other than the one whose faces the
    -- solver named.
    it "quotes the relation whose two points lie in one face" $
      explain (StackingNotSolved (GivenRelation "layers (2/5, 1/8) above (2/5, 1/9)" (FaceId 9, FaceId 9) : craneRelations) (RelationOnOneFace (FaceId 9)))
        `shouldBe` "\"layers (2/5, 1/8) above (2/5, 1/9)\" has both its points in one piece of paper, (internal face 9), and a relation is between two pieces that overlap"

    it "quotes the relation between faces that do not overlap, and no other" $
      notSolved (RelationNotOverlapping (FaceId 29) (FaceId 8))
        `shouldBe` second <> " is between two pieces of paper, (internal faces 29 and 8), that share none in the folded model, so neither is above the other"

    it "quotes both of two relations that say opposite things" $
      explain (StackingNotSolved (craneRelations <> [GivenRelation "layers (3/8, 5/9) above (2/5, 1/8)" (FaceId 27, FaceId 9)]) (RelationsContradict [(FaceId 9, FaceId 27), (FaceId 27, FaceId 9)] [FaceId 9, FaceId 27]))
        `shouldBe` first <> " and \"layers (3/8, 5/9) above (2/5, 1/8)\" say opposite things about (internal faces 9 and 27)"

    it "quotes every relation no stacking satisfies, and says all of only for several" $ do
      notSolved (RelationsContradict [(FaceId 9, FaceId 27), (FaceId 29, FaceId 8)] [FaceId 15, FaceId 65])
        `shouldBe` "the layers can be stacked, but not with all of " <> first <> " and " <> second <> ": the constraint between (internal faces 15 and 65) is the one that could not be met"
      notSolved (RelationsContradict [(FaceId 29, FaceId 8)] [FaceId 15, FaceId 65])
        `shouldBe` "the layers can be stacked, but not with " <> second <> ": the constraint between (internal faces 15 and 65) is the one that could not be met"

    -- Turns red if a line were quoted once for each time the solver names
    -- its pair: four quotations of two lines.
    it "quotes a relation written twice as two lines, however often the solver names its pair" $
      explain (StackingNotSolved (craneRelations <> [GivenRelation "layers (2/5, 1/8) above (3/8, 1/2)" (FaceId 9, FaceId 27)]) (RelationsContradict [(FaceId 9, FaceId 27), (FaceId 9, FaceId 27)] [FaceId 15, FaceId 65]))
        `shouldBe` "the layers can be stacked, but not with all of " <> first <> " and \"layers (2/5, 1/8) above (3/8, 1/2)\": the constraint between (internal faces 15 and 65) is the one that could not be met"

    -- A relation is matched by the pair as it was handed to the solver. Seen
    -- from the white side that is the written pair turned round, and a
    -- message that matched either way round would quote the wrong line when
    -- an author wrote a relation and its opposite. Turns red if a refusal
    -- naming a pair nothing handed over were given a quoted line anyway, or
    -- if a refusal of no relation lost the solver's words.
    it "falls back on the solver's own words for a pair no relation handed it, and for a refusal of no relation" $ do
      let unmatched =
            [ RelationOnOneFace (FaceId 27),
              RelationNotOverlapping (FaceId 27) (FaceId 9),
              RelationsContradict [(FaceId 27, FaceId 9), (FaceId 9, FaceId 27)] [FaceId 9, FaceId 27],
              RelationsContradict [(FaceId 9, FaceId 27), (FaceId 27, FaceId 10)] [FaceId 15, FaceId 65],
              NotFlat 0.5,
              StackingRefused (GaveUpStacking 12)
            ]
      [err | err <- unmatched, notSolved err /= explain err] `shouldBe` []

    -- Turns red if more than three pairs were listed, if the count of the
    -- rest were of all five, or if "at least" were dropped from a count the
    -- search did not finish.
    it "counts the stackings left, shows three open pairs and counts the rest" $ do
      explain (StillAmbiguous (Exactly 3) openOnTheCrane)
        `shouldBe` "the relations given leave 3 layer orders, and they have to leave one; another relation would narrow them, such as "
          <> shownThree
          <> ", each of which holds in some of them and the other way round in the rest, or one between any of 2 more pairs of faces"
      explain (SeveralStackings (AtLeast 5) openOnTheCrane)
        `shouldBe` "the paper has at least 5 layer orders and nothing says which is meant; a relation would narrow them, such as "
          <> shownThree
          <> ", each of which holds in some of them and the other way round in the rest, or one between any of 2 more pairs of faces"

    it "speaks of one open pair as one, of three with none left over, and of none not at all" $ do
      explain (StillAmbiguous (Exactly 2) (take 1 openOnTheCrane))
        `shouldBe` "the relations given leave 2 layer orders, and they have to leave one; another relation would narrow them, such as layers (1/16, 1/8) above (3/16, 1/8) (internal faces 1 and 8), which holds in some of them and the other way round in the rest"
      explain (SeveralStackings (Exactly 5) (take 3 openOnTheCrane))
        `shouldBe` "the paper has 5 layer orders and nothing says which is meant; a relation would narrow them, such as " <> shownThree <> ", each of which holds in some of them and the other way round in the rest"
      explain (StillAmbiguous (Exactly 2) []) `shouldBe` "the relations given leave 2 layer orders, and they have to leave one"

    -- The done-when of the stacking lane: @expect refused K@ is met when
    -- 'refusalKindOf' gives K, which is all the runner compares. Turns red
    -- if either counting refusal, or one of the solver's three, lost its
    -- kind or took another's.
    it "has the kind expect refused names, for the two counting refusals and the solver's three" $
      map
        (refusalKindOf . stepRefusal . ChoosingStacking)
        [ StillAmbiguous (Exactly 3) openOnTheCrane,
          SeveralStackings (Exactly 5) openOnTheCrane,
          StackingNotSolved craneRelations (RelationOnOneFace (FaceId 9)),
          StackingNotSolved craneRelations (RelationNotOverlapping (FaceId 9) (FaceId 27)),
          StackingNotSolved craneRelations (RelationsContradict [(FaceId 9, FaceId 27)] [FaceId 15, FaceId 65])
        ]
        `shouldBe` map (Just . RefusalKind) ["StillAmbiguous", "SeveralStackings", "RelationOnOneFace", "RelationNotOverlapping", "RelationsContradict"]

  describe "a static refusal" $ do
    it "opens with its step and the step's name, the only place a Haskell author can look" $
      explain (StaticRefused (InStep 2 (Just "c1")) NoSpan (DuplicateName "c1"))
        `shouldBe` "step 2 (c1): \"c1\" is already defined, and a name can be given only once"

    it "opens with the step alone when it has no name, and with the header for a header line" $
      map (T.takeWhile (/= ':') . explain) [StaticRefused (InStep 3 Nothing) NoSpan EmptyStep, StaticRefused InHeader NoSpan (UnknownName "tip")]
        `shouldBe` ["step 3", "header"]

    it "has no location and no excerpt when the sequence was never text" $ do
      let err = StaticRefused (InStep 2 (Just "c1")) NoSpan (DuplicateName "c1")
      (sourceLocation err, excerpt "anything" err) `shouldBe` (Nothing, Nothing)

    -- Each names the step repeated, by number and name, and the stretch of
    -- the sheet that does not map, in sheet lengths as an author types them.
    it "says what a repeat does not map, and of which step" $ do
      let said = explain . RepeatNotSymmetric 2 (Just "wing")
      said (SheetSideLeaves (V2 0 0, V2 1 0) (V2 0.5 0, V2 0.5 1))
        `shouldBe` "this is not step 2 (wing) over again: its mirror or turn does not map the sheet to itself: the sheet's side from (0, 0) to (1, 0) is carried onto the stretch from (0.5, 0) to (0.5, 1), which is no side of the sheet"
      said (CreaseNotCarried (V2 1 0.5, V2 0.5 0) (V2 0.5 1, V2 1 0.5))
        `shouldBe` "this is not step 2 (wing) over again: that step folded the crease from (1, 0.5) to (0.5, 0), and the repeat folded no crease on the stretch it is carried onto, from (0.5, 1) to (1, 0.5), with the same letter and the same change of angle"
      said (CreaseNotAnImage (V2 1 0.5, V2 0.5 0))
        `shouldBe` "this is not step 2 (wing) over again: the repeat folded the crease from (1, 0.5) to (0.5, 0), and that step folded no crease that is carried onto it with the same letter and the same change of angle"
      explain (RepeatNotSymmetric 3 Nothing (MirrorLineIsAPoint (V2 0.5 0.5)))
        `shouldBe` "this is not step 3 over again: the two points of its mirror line are both (0.5, 0.5), which names no line to mirror across"

    it "names the one thing that stops a repeat, not every thing that could" $
      explain (RepeatUnmappable "folds" CountsLayers)
        `shouldBe` "\"folds\" cannot be repeated mirrored or turned: it says top N layers, and a count of layers means different paper elsewhere"

    it "says which way a range is open" $
      explain (ParameterOutOfRange 200 (Exclusive 0) (Inclusive 180))
        `shouldBe` "200° is out of range: it must be more than 0° and at most 180°"

    -- A number in a message is spelled as the printer spells it, or an author
    -- is told about a 0.58 that appears nowhere in the printed sequence.
    it "spells a number exactly, as the printer does" $
      explain (RatioOutOfRange (158 / 100)) `shouldBe` "fraction 79/50 is outside 0 to 1"

  -- The pieces are where the paper lies, so the words ask for the line
  -- another way rather than by the printed numbers, which are written as an
  -- author writes numbers. Turns red if the words named a cause, printed an
  -- exponent, or asked for two points (owner decision 52).
  describe "a hinge that does not lie on one line" $
    it "names its pieces as the paper lies, in an author's numbers, and asks for the line another way" $
      explain (HingeNotStraight "half" [(V2 0 0.0625, V2 0.5 0.0625), (V2 0.5 0.0625, V2 0.5 0)])
        `shouldBe` "\"hinge of half\" does not lie on one line now: as the paper lies, its pieces run (0, 0.0625) to (0.5, 0.0625), (0.5, 0.0625) to (0.5, 0); name the line another way"

  -- Turns red if the line were not named, or the hint about a nearest P
  -- were given to every refusal inside another line, or to none (#570).
  describe "a refusal of a line inside another" $
    it "names that line, and asks for a nearest P only where that line needs one" $ do
      explain (InsideLine "edge east" DegenerateConstruction) `shouldBe` "the line inside it, \"edge east\", is refused: " <> explain DegenerateConstruction
      explain (InsideLine "edge east" (NeedsNearest [])) `shouldSatisfy` T.isInfixOf "\"edge east\", is refused, and a nearest P for it goes right after it, where it is written, not after the whole line: "

  describe "a parse problem" $ do
    it "is its hint, when it has one" $
      explain (problemAt NoSpan (FoundWord "90") ["an angle"] (Just (NeedsUnit 90)))
        `shouldBe` explain (NeedsUnit 90)

    -- These two sentences are the design's own, word for word.
    it "words a missing unit and an unclosed block as the design does" $
      map explain [NeedsUnit 90, UnclosedBlock "step half"]
        `shouldBe` ["an angle needs its unit: write 90°", "the \"{\" opening step half is never closed"]

    it "reaches a person unchanged through the error that wraps it" $ do
      let problem = problemAt NoSpan (FoundWord "fold") ["step", "closing"] Nothing
      explain (ParseFailed problem) `shouldBe` explain problem

    it "otherwise says what was found and what could have been there" $
      map
        explain
        [ problemAt NoSpan (FoundWord "fold") ["step", "closing"] Nothing,
          problemAt NoSpan (FoundChar '}') ["a move", "settle", "\"}\""] Nothing,
          problemAt NoSpan FoundEnd ["\"}\""] Nothing,
          problemAt NoSpan (FoundWord "fold") [] Nothing
        ]
        `shouldBe` [ "found \"fold\" where step or closing was expected",
                     "found \"}\" where a move, settle or \"}\" was expected",
                     "found the end of the source where \"}\" was expected",
                     "found \"fold\", which cannot come here"
                   ]

    it "names both code points for a character that only looks like the degree sign" $
      explain (problemAt NoSpan (FoundChar 'º') [] (Just (NotDegreeSign 'º')))
        `shouldBe` "\"º\" (U+00BA) is not the degree sign; write ° (U+00B0) or deg"

  describe "sourceLocation" $
    it "is path, line and column of where the error starts" $
      sourceLocation (ParseFailed (problemAt (Span "examples/w.foldseq" 7 20 7 24) (FoundWord "left") [] Nothing))
        `shouldBe` Just "examples/w.foldseq:7:20"

  -- The three outputs the design prints, on the sources it prints them for.
  describe "excerpt, on the design's three examples" $ do
    it "underlines a word" $
      excerptOf quarterFoldTyped (Span "quarter.foldseq" 7 20 7 24)
        `shouldBe` Just "  |\n7 |   fold behind edge left to edge east\n  |                    ^^^^"

    it "widens the gutter for a two-digit line number" $
      excerptOf (T.replicate 12 "\n" <> "  fold behind 90 corner north-west to midpoint of edge north\n") (Span "wing.foldseq" 13 15 13 17)
        `shouldBe` Just "   |\n13 |   fold behind 90 corner north-west to midpoint of edge north\n   |               ^^"

    it "points one caret at the brace of an unclosed block" $
      excerptOf quarterFoldTyped (Span "quarter.foldseq" 6 56 6 57)
        `shouldBe` Just "  |\n6 | step half \"Fold the left half behind, onto the right.\" {\n  |                                                        ^"

  describe "excerpt, where it is easy to get wrong" $ do
    -- A tab's width is the terminal's business. Copying it keeps the caret
    -- under the right character whatever that width is; a space would not.
    it "copies each tab of the source line into the caret line" $
      excerptOf "\tfold\tvalley edge left\n" (Span "t.foldseq" 1 19 1 23)
        `shouldBe` Just "  |\n1 | \tfold\tvalley edge left\n  | \t    \t            ^^^^"

    it "underlines a span that runs past its first line to the end of that line" $
      excerptOf "step {\n  unfold\n}\n" (Span "t.foldseq" 1 1 3 2)
        `shouldBe` Just "  |\n1 | step {\n  | ^^^^^^"

    it "draws one caret for a span with no width, and none past the end of the line" $
      map (excerptOf "fold\n") [Span "t.foldseq" 1 5 1 5, Span "t.foldseq" 1 3 1 40]
        `shouldBe` [Just "  |\n1 | fold\n  |     ^", Just "  |\n1 | fold\n  |   ^^"]

    it "shows the same line whether the file ends its lines with a carriage return or not" $
      excerptOf "fold left\r\nunfold\r\n" (Span "t.foldseq" 1 6 1 10)
        `shouldBe` excerptOf "fold left\nunfold\n" (Span "t.foldseq" 1 6 1 10)

    it "is nothing for a line the text does not have" $
      map (excerptOf "fold\n") [Span "t.foldseq" 9 1 9 2, Span "t.foldseq" 0 1 0 2]
        `shouldBe` [Nothing, Nothing]

  -- Decisions D20: a library's refusal reaches an author in the library's
  -- own words. Turns red if the runner put words of its own round one, or
  -- said it again its own way.
  describe "a refusal of creasing through layers" $
    it "is the library's sentence, with nothing added" $ do
      [e | e <- throughSamples, explain (ThroughLayersRefused e) /= explain e] `shouldBe` []
      [e | e <- selectLayersSamples, explain (SelectLayersRefused e) /= explain e] `shouldBe` []
      explain (stepRefusal (ThroughLayersRefused (FaceNotConvex (FaceId 3)))) `shouldBe` "step 1: " <> explain (FaceNotConvex (FaceId 3))

  describe "refusalKinds" $ do
    it "lists no kind twice" $
      length (nub refusalKinds) `shouldBe` length refusalKinds

    -- The text reads a kind as a word starting with a capital, so a name that
    -- is not one could never be written after @expect refused@.
    it "holds only names a source can spell as a kind" $
      [kind | RefusalKind kind <- refusalKinds, not (spellableKind kind)] `shouldBe` []

    it "holds the kinds the design's own examples expect" $
      filter (`notElem` refusalKinds) (map RefusalKind ["FlapCovered", "FlapEndpointOrder", "ExistingHingeFlat"]) `shouldBe` []

    -- Some of the names are constructors that exist today. Reading the
    -- spelling off a real value means a renamed constructor fails here, not
    -- months later when a sequence expects a refusal that can no longer be
    -- named.
    it "spells today's constructors as the library does" $
      filter (`notElem` refusalKinds) (map RefusalKind constructorsOfToday) `shouldBe` []

    -- Turns red if a kind is given to the wrong refusal or misspelled, if a
    -- refusal named in 'noKind' were given one again or another lost its own,
    -- or if a kind given is missing from the list, which is how #580's 25
    -- came to be reported but never nameable.
    it "gives each refusal its own constructor's name as its kind, or none, and only kinds on the list" $ do
      [label | (label, named, err) <- everyRefusal, refusalKindOf err /= kindOf named] `shouldBe` []
      [label | (label, _, err) <- everyRefusal, Just kind <- [refusalKindOf err], kind `notElem` refusalKinds] `shouldBe` []

    -- One of several lines creased together, refused: the kind is the kind
    -- of the refusal inside, since which line it was is not a kind. Turns
    -- red if wrapping a refusal lost the kind an author could expect.
    it "gives a refusal of one line among several the kind of the refusal inside" $ do
      let stops = LineStopsOnTheModel FromEnd (V2 0 0) (FaceId 0)
      refusalKindOf (stepRefusal (ThroughLayersRefused (RequestRefused 2 stops))) `shouldBe` Just (RefusalKind "LineStopsOnTheModel")
      refusalKindOf (stepRefusal (ThroughLayersRefused (RequestRefused 2 NoLayersChosen))) `shouldBe` Nothing

-- | The kind a refusal of this constructor has: its name, unless it is one
-- the design lets no author expect.
kindOf :: String -> Maybe RefusalKind
kindOf named
  | named `elem` noKind = Nothing
  | otherwise = Just (RefusalKind (T.pack named))

-- | The refusals with no kind: a reference or a move not run yet, the
-- runner's own creasing and a step not modelled, which had none before #580;
-- owner decision 49's 23 library refusals that are not refusals of the paper;
-- decision 50's two expectations not met; and a move after a turn-over or a
-- rotate (owner decision 78), which is how the steps are written and not the
-- paper.
noKind :: [String]
noKind =
  [ "NotRunYet",
    "MoveNotRunYet",
    "CreasingRefused",
    "NotModelledStop",
    "AlreadyFolded",
    "AngleWithoutPaper",
    "DegenerateFace",
    "DisconnectedFace",
    "DuplicateEdge",
    "FaceEdgeMissing",
    "FrameGeometry",
    "NoFaces",
    "NonFiniteAngle",
    "FlapDuplicateCrease",
    "FlapEmptyHinge",
    "FlapGeometry",
    "FlapInvalidProgress",
    "FlapInvalidTravel",
    "FlapInvalidTurn",
    "FlapMissingCrease",
    "FlapMissingFace",
    "FlapMissingOwner",
    "FlapMissingVertex",
    "FlapPathMismatch",
    "FlapSurface",
    "FlapSweep",
    "FlapWrongSide",
    "RefusalNotRaised",
    "RefusedDifferently",
    "MoveAfterPresentation",
    "CheckpointNotAlone",
    -- The library's refusals of choosing layers, creasing through them and
    -- carrying their order, all but LineStopsOnTheModel: the runner's own
    -- fault, or a face that is not convex, which is a gap in the library.
    -- Choosing a layer order: the paper is not flat or not sound, or the
    -- runner asked for a stacking by a number that is not there.
    "StackingRefused",
    "NotFlat",
    "NonConvexFace",
    "NoSuchStacking",
    "NoSuchComponent",
    "SelectionNotFlat",
    "FoldLineWithoutLength",
    "SeedPicksNoFace",
    "SeedFaceNotInFold",
    "SeedOutsideFace",
    "SeedOnFoldLine",
    "ChosenFaceNotInFold",
    "ChosenFaceStays",
    "SelectionCoupled",
    "LayerCountBelowOne",
    "LineAlongACrease",
    "LayersNotCounted",
    "DepthChangesAlong",
    "NoUncoupledFlap",
    "FlapCovered",
    "CannotFold",
    "PaperStillInTheAir",
    "FaceNotConvex",
    "ThroughRefused",
    "LineWithoutLength",
    "NoPaperUnderTheLine",
    "LayerNotPlaced",
    "CannotCrease",
    "NotTheWorkingFold",
    "LayerNotInThisFold",
    "NoLayersChosen",
    "RequestRefused",
    "CreasedNotAtRest",
    "ChildOutsideParents",
    "ParentsUnordered"
  ]

-- | One refusal of every constructor 'refusalKindOf' looks at, as a run
-- raises it: a label, the constructor whose name its kind must be, and the
-- refusal. A folding refusal reaches a run inside a flap's too, and there
-- takes the folding refusal's kind; and every reference's refusal reaches
-- it as a line's inside another's, once and twice over, where it keeps its
-- own kind (#570).
everyRefusal :: [(String, String, SequenceError)]
everyRefusal =
  [(named p, named p, ResolveRefused InHeader NoSpan "" p) | p <- resolveSamples]
    <> [("InsideLine " <> named p, named p, ResolveRefused InHeader NoSpan "" (InsideLine "edge east" p)) | p <- resolveSamples]
    <> [("InsideLine twice " <> named p, named p, ResolveRefused InHeader NoSpan "" (InsideLine "edge east" (InsideLine "edge west" p))) | p <- resolveSamples]
    <> [(named e, named e, stepRefusal (Selecting e)) | e <- selectionSamples]
    <> [(named f, named f, stepRefusal f) | f <- moveSamples]
    <> [(named e, named e, stepRefusal (FlapRefused e)) | e <- flapSamples]
    <> [(named e, named e, stepRefusal (FoldingRefused e)) | e <- foldingSamples]
    <> [("FlapFolding " <> named e, named e, stepRefusal (FlapRefused (FlapFolding e))) | e <- foldingSamples]
    <> [(named e, named e, stepRefusal (SelectLayersRefused e)) | e <- selectLayersSamples]
    <> [(named e, named e, stepRefusal (ThroughLayersRefused e)) | e <- throughSamples]
    <> [(label, kind, stepRefusal (ChoosingStacking e)) | (label, kind, e) <- stackingSamples]
  where
    named :: (Show a) => a -> String
    named = takeWhile isAlphaNum . show

stepRefusal :: MoveFailure -> SequenceError
stepRefusal = StepRefused 1 Nothing NoSpan

resolveSamples :: [ResolveProblem]
resolveSamples =
  [ NearMiss (0, 0) 0 (V2 0 0) 0,
    NotInOneFace (V2 0 0) 0,
    OffThePaper (V2 0 0),
    PlacementsDisagree (V2 0 0) 0,
    NoCornerThere SouthWest,
    ConstructionInTheAir 0,
    DegenerateConstruction,
    NoSolution (NoCreaseAlong Nothing),
    HingeOfNotOneMove "c1" 0,
    EdgeNotStraight South [],
    HingeNotStraight "half" [],
    NeedsNearest [],
    NearestAmbiguous (V2 0 0) [],
    NearestDisagrees (V2 0 0) (CandidateLine (V2 0 0) (V2 0 1) True) OnlyOnPaper (CandidateLine (V2 0 0) (V2 1 0) False),
    NotRunYet "\"meet\""
  ]

selectionSamples :: [SelectionError]
selectionSamples = [SeedMissing [], SeedOnTheLine (V2 0 0), SeedSplit (V2 0 0), SegmentStraddles (V2 0 0) (V2 1 0), NothingSelected, ExistingHingeFlat (EdgeId 0)]

-- | Every 'MoveFailure' but the six that wrap another type's refusal,
-- which are sampled by that type.
moveSamples :: [MoveFailure]
moveSamples =
  [ ReanchorNotFlat (V2 0 0) 30,
    CreasingRefused NoVertices,
    JoinBroken "",
    UnfoldChangedSince (EdgeId 0),
    UnfoldAcrossCheckpoint,
    CheckpointNotAlone,
    CheckpointRefused "base.fold" SheetNotLoaded,
    CheckpointOutlineDiffers "base.fold" (V2 0 0.5),
    MoveLeavesFigure (V2 (1 / 6) (1 / 3)),
    RepeatNotSymmetric 2 (Just "wing") (CreaseNotCarried (V2 1 0.5, V2 0.5 0) (V2 0.5 1, V2 1 0.5)),
    MoveAfterPresentation "turn over left-right",
    MoveNotRunYet "\"turn over\"",
    NotModelledStop "an inside reverse fold",
    RefusalNotRaised (RefusalKind "NoSolution"),
    RefusedDifferently (RefusalKind "NoSolution") (RefusalKind "SeedMissing")
  ]

-- | Every refusal of choosing a layer order: a label, the constructor whose
-- name its kind must be, and the refusal. The solver's refusals arrive
-- wrapped, and take their own names; a search that gave up is a 'FoldError'
-- wrapped twice, and takes its own too.
stackingSamples :: [(String, String, StackingChoiceError)]
stackingSamples =
  [ ("StillAmbiguous", "StillAmbiguous", StillAmbiguous (Exactly 3) openOnTheCrane),
    ("SeveralStackings", "SeveralStackings", SeveralStackings (AtLeast 5) openOnTheCrane),
    ("RelationOnOneFace", "RelationOnOneFace", StackingNotSolved craneRelations (RelationOnOneFace (FaceId 9))),
    ("RelationNotOverlapping", "RelationNotOverlapping", StackingNotSolved craneRelations (RelationNotOverlapping (FaceId 9) (FaceId 27))),
    ("RelationsContradict", "RelationsContradict", StackingNotSolved craneRelations (RelationsContradict [(FaceId 9, FaceId 27), (FaceId 29, FaceId 8)] [FaceId 15, FaceId 65])),
    ("GaveUpStacking", "GaveUpStacking", StackingNotSolved [] (StackingRefused (GaveUpStacking 0))),
    ("StackingRefused", "StackingRefused", StackingNotSolved [] (StackingRefused NoVertices)),
    ("NotFlat", "NotFlat", StackingNotSolved [] (NotFlat 0.5)),
    ("NonConvexFace", "NonConvexFace", StackingNotSolved [] (NonConvexFace (FaceId 0))),
    ("NoSuchStacking", "NoSuchStacking", StackingNotSolved [] (NoSuchStacking 0 5 5)),
    ("NoSuchComponent", "NoSuchComponent", StackingNotSolved [] (NoSuchComponent 1 1))
  ]

-- | The crane's two relations (decisions D11), as written and as the faces
-- they name.
craneRelations :: [GivenRelation]
craneRelations =
  [ GivenRelation "layers (2/5, 1/8) above (3/8, 5/9)" (FaceId 9, FaceId 27),
    GivenRelation "layers (4/9, 3/8) above (1/8, 2/5)" (FaceId 29, FaceId 8)
  ]

-- | Five open pairs. The faces are the crane's; the points are made up, each
-- different, so a message that swapped two would show it.
openOnTheCrane :: [OpenPair]
openOnTheCrane =
  [ OpenPair (FaceId 1, FaceId 8) ("(1/16, 1/8)", "(3/16, 1/8)"),
    OpenPair (FaceId 1, FaceId 12) ("(1/16, 1/4)", "(3/16, 1/4)"),
    OpenPair (FaceId 1, FaceId 14) ("(1/16, 3/8)", "(3/16, 3/8)"),
    OpenPair (FaceId 2, FaceId 9) ("(1/16, 1/2)", "(3/16, 1/2)"),
    OpenPair (FaceId 2, FaceId 13) ("(1/16, 5/8)", "(3/16, 5/8)")
  ]

-- | Every refusal of choosing the layers a fold moves.
selectLayersSamples :: [SelectLayersError]
selectLayersSamples =
  [ SelectionNotFlat (ConcaveFace (FaceId 0)),
    FoldLineWithoutLength,
    SeedPicksNoFace,
    SeedFaceNotInFold (FaceId 0),
    SeedOutsideFace (FaceId 0) 0.5,
    SeedOnFoldLine (V2 0 0),
    ChosenFaceNotInFold (FaceId 0),
    ChosenFaceStays (FaceId 0),
    SelectionCoupled (FaceId 0) (FaceId 1),
    LayerCountBelowOne 0,
    LineAlongACrease (FaceId 0) (FaceId 1),
    LayersNotCounted (UnorderedCover (FaceId 0) (FaceId 1) (V2 0 0)),
    DepthChangesAlong (FaceId 0) (V2 0 0) (V2 1 0),
    NoUncoupledFlap 4 (FaceId 0) (FaceId 1),
    FlapCovered (FaceId 0) (FaceId 1) (V2 0 0)
  ]

-- | Every refusal of creasing through layers and of carrying their order.
throughSamples :: [ThroughError]
throughSamples =
  [ CannotFold NoFaces,
    PaperStillInTheAir 0.5,
    FaceNotConvex (FaceId 0),
    ThroughRefused NoVertices,
    LineWithoutLength,
    NoPaperUnderTheLine,
    LineStopsOnTheModel FromEnd (V2 0 0) (FaceId 0),
    LayerNotPlaced (FaceId 0),
    CannotCrease NoVertices,
    NotTheWorkingFold StartMismatch,
    LayerNotInThisFold (FaceId 0),
    NoLayersChosen,
    RequestRefused 2 NoLayersChosen,
    CreasedNotAtRest (EdgeId 0),
    ChildOutsideParents (FaceId 0),
    ParentsUnordered (FaceId 0) (FaceId 1)
  ]

flapSamples :: [FlapError]
flapSamples =
  [ FlapGeometry NoVertices,
    FlapSurface (SurfaceNonConvex (FaceId 0)),
    FlapSweep InvalidSweepAxis,
    FlapMissingCrease (EdgeId 0),
    FlapNotHinge (EdgeId 0),
    FlapWrongSide (EdgeId 0) (FaceId 0),
    FlapCoupled (EdgeId 0) [],
    FlapMovingNotFlat (FaceId 0) 0,
    FlapMovesBothWays (FaceId 0) (FaceId 1),
    FlapEmptyHinge,
    FlapDuplicateCrease (EdgeId 0),
    FlapNotBoundary (EdgeId 0),
    FlapUnalignedCrease (EdgeId 0),
    FlapMissingFace (FaceId 0),
    FlapMissingOwner 0,
    FlapMissingVertex (VertexId 0),
    FlapStartMismatch,
    FlapInvalidTravel 400,
    FlapInvalidTurn 400,
    FlapInvalidProgress 2,
    FlapPathMismatch (VertexId 0),
    FlapCollision 0 [],
    FlapUnresolved 0 1 [],
    FlapEndpointOrder 0 NoVertices,
    FlapStackOrder NoVertices
  ]

foldingSamples :: [FoldingError]
foldingSamples =
  [ FrameGeometry NoVertices,
    AlreadyFolded 1,
    NoFaces,
    DegenerateFace (FaceId 0),
    FaceEdgeMissing (FaceId 0) (VertexId 0) (VertexId 1),
    DuplicateEdge (EdgeId 0) (EdgeId 1),
    DisconnectedFace (FaceId 0),
    NonFiniteAngle (EdgeId 0) (1 / 0),
    TornAt (VertexId 0) 0,
    AngleWithoutPaper (EdgeId 0) 90,
    AngleNotAchieved (EdgeId 0) 0
  ]

-- | The constructor name of each refusal in 'refusalKinds' that already
-- exists in the library, read from a real value.
constructorsOfToday :: [Text]
constructorsOfToday =
  map
    (T.takeWhile isAlphaNum . T.pack)
    [ show (FlapCoupled (EdgeId 0) [VertexId 0]),
      show (FlapNotHinge (EdgeId 0)),
      show (FlapNotBoundary (EdgeId 0)),
      show (FlapUnalignedCrease (EdgeId 0)),
      show (FlapEndpointOrder 0 NoVertices),
      show (FlapStackOrder NoVertices),
      show FlapStartMismatch,
      show (FlapMovingNotFlat (FaceId 0) 0),
      show (FlapMovesBothWays (FaceId 0) (FaceId 1)),
      show (FlapCollision 0 []),
      show (FlapUnresolved 0 1 []),
      show (TornAt (VertexId 0) 0),
      show (AngleNotAchieved (EdgeId 0) 0),
      show (LineStopsOnTheModel FromEnd (V2 0 0) (FaceId 0)),
      show (GaveUpStacking 0)
    ]

spellableKind :: Text -> Bool
spellableKind kind = case T.uncons kind of
  Just (c, rest) -> isUpper c && T.all isAlphaNum rest
  Nothing -> False

problemAt :: Span -> Found -> [Text] -> Maybe Hint -> ParseProblem
problemAt sp found expected hint =
  ParseProblem {problemSpan = sp, problemFound = found, problemExpected = expected, problemHint = hint}

-- | The excerpt of an error at this span in this source.
excerptOf :: Text -> Span -> Maybe Text
excerptOf source sp = excerpt source (ParseFailed (problemAt sp FoundEnd [] Nothing))

-- | The quarter fold as the design prints it, with @edge west@ mistyped as
-- @edge left@ on line 7. Line 6 ends in the brace the design's third example
-- points at.
quarterFoldTyped :: Text
quarterFoldTyped =
  T.unlines
    [ "foldseq 1",
      "title \"A square folded into quarters\"",
      "sheet \"examples/quarter-fold-steps.fold\"",
      "anchor (3/4, 1/4)          # south-east quarter, which neither step moves",
      "",
      "step half \"Fold the left half behind, onto the right.\" {",
      "  fold behind edge left to edge east",
      "}"
    ]

-- | Every message this module can make from a static problem or a hint, each
-- labelled with where it came from.
everyMessage :: [(String, Text)]
everyMessage =
  [("StaticProblem " <> sampledStatic p, explain p) | p <- staticSamples]
    <> [("Hint " <> sampledHint h, explain h) | h <- hintSamples]
    <> [("StackingChoiceError " <> label, explain e) | (label, _, e) <- stackingSamples]

staticSamples :: [StaticProblem]
staticSamples =
  [ UnknownName "tip",
    DuplicateName "c1",
    WrongKind "tip" LineName PointName,
    EmptyStep,
    RatioOutOfRange (3 / 2),
    NotEighths 9,
    NotQuarters 0,
    ParameterOutOfRange 200 (Exclusive 0) (Inclusive 180),
    UnknownRefusalKind (RefusalKind "FlapCoverd"),
    NestedExpectRefused (RefusalKind "NoSolution"),
    NotASingleMacro "base",
    NotAFigure "names",
    TurnsNoPaper "flipped",
    HingeOfSeveralMoves "folds",
    RepeatUnmappable "folds" UsesModelCoordinates,
    RepeatUnmappable "folds" CountsLayers,
    RepeatUnmappable "folds" IsometryByConstruction,
    RangeRunsBackwards "folds" "names",
    NotANameToken "two words",
    ReservedWordAsName "north-west",
    LayerCountNotPositive 0,
    SignNotAllowed (-90),
    UnfoldNamesNothing
  ]

hintSamples :: [Hint]
hintSamples =
  [ ViewWordForMaterial "left",
    FutureMove "squash",
    ReservedName "front",
    NeedsUnit 90,
    NotDegreeSign '˚',
    StraySign,
    ZeroDenominator,
    CountTooLarge 18446744073709551617,
    UnclosedBlock "step half",
    UnsupportedVersion 2,
    LooksLikeFold,
    FractionAlongEdge,
    DuplicateHeader "title" 2,
    HeaderAfterStep "sheet",
    NotYetSupported "a settle block",
    SpelledOtherwise "center" "centre",
    SheetMissing,
    LineOntoPoint,
    NearestWithoutTwoLines
  ]

-- | The constructor's name. Written as a match on every constructor, with no
-- catch-all, so that a constructor added to 'StaticProblem' without a sample
-- in 'staticSamples' at least warns here.
sampledStatic :: StaticProblem -> String
sampledStatic = \case
  UnknownName {} -> "UnknownName"
  DuplicateName {} -> "DuplicateName"
  WrongKind {} -> "WrongKind"
  EmptyStep -> "EmptyStep"
  RatioOutOfRange {} -> "RatioOutOfRange"
  NotEighths {} -> "NotEighths"
  NotQuarters {} -> "NotQuarters"
  ParameterOutOfRange {} -> "ParameterOutOfRange"
  UnknownRefusalKind {} -> "UnknownRefusalKind"
  NestedExpectRefused {} -> "NestedExpectRefused"
  NotASingleMacro {} -> "NotASingleMacro"
  NotAFigure {} -> "NotAFigure"
  TurnsNoPaper {} -> "TurnsNoPaper"
  HingeOfSeveralMoves {} -> "HingeOfSeveralMoves"
  RepeatUnmappable {} -> "RepeatUnmappable"
  RangeRunsBackwards {} -> "RangeRunsBackwards"
  NotANameToken {} -> "NotANameToken"
  ReservedWordAsName {} -> "ReservedWordAsName"
  LayerCountNotPositive {} -> "LayerCountNotPositive"
  SignNotAllowed {} -> "SignNotAllowed"
  UnfoldNamesNothing -> "UnfoldNamesNothing"

sampledHint :: Hint -> String
sampledHint = \case
  ViewWordForMaterial {} -> "ViewWordForMaterial"
  FutureMove {} -> "FutureMove"
  ReservedName {} -> "ReservedName"
  NeedsUnit {} -> "NeedsUnit"
  NotDegreeSign {} -> "NotDegreeSign"
  StraySign -> "StraySign"
  ZeroDenominator -> "ZeroDenominator"
  CountTooLarge {} -> "CountTooLarge"
  UnclosedBlock {} -> "UnclosedBlock"
  UnsupportedVersion {} -> "UnsupportedVersion"
  LooksLikeFold -> "LooksLikeFold"
  FractionAlongEdge -> "FractionAlongEdge"
  DuplicateHeader {} -> "DuplicateHeader"
  HeaderAfterStep {} -> "HeaderAfterStep"
  NotYetSupported {} -> "NotYetSupported"
  SpelledOtherwise {} -> "SpelledOtherwise"
  SheetMissing -> "SheetMissing"
  LineOntoPoint -> "LineOntoPoint"
  NearestWithoutTwoLines -> "NearestWithoutTwoLines"
