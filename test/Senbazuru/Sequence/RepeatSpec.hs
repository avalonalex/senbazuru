-- | @repeat@: the named steps over again, mirrored or turned
-- ("Senbazuru.Sequence.Repeat", and 'Senbazuru.Sequence.Run.runSequence').
--
-- Every sequence here starts from the unit square, anchored at its centre,
-- so each point can be worked out by hand. Most fold a corner to the centre,
-- as a /blintz/ does: @corner south-east to centre@ folds along the line
-- from (1/2, 0) to (1, 1/2), and the triangle beyond it lands on the middle
-- of the sheet.
--
-- The strongest thing a test of a repeat can say is that it did what the
-- author would otherwise have typed. So a repeat is run beside the same
-- steps written out by hand, and the two must write the same file, byte for
-- byte, and the same report, which holds every record's line, seed, crease
-- and work counts.
module Senbazuru.Sequence.RepeatSpec (spec) where

import Data.ByteString (ByteString)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust, isNothing)
import Data.Text (Text)
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Load (encodeFoldFile)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (Box (..), V2 (..), norm, (^-^))
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (Core (..), elaborate)
import Senbazuru.Sequence.Error (MoveFailure (..), RepeatAsymmetry (..), SequenceError (..), refusalKindOf)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (MoveKind (..), Run (..), recordAngles, recordKind, recordStep, renderRunReport)
import Senbazuru.Sequence.Repeat
import Senbazuru.Sequence.Run
import Senbazuru.Sequence.Syntax (Amount (..), Compass (..), Corner (..), Isometry (..), Layers (..), Line (..), Move (..), Point (..), RefusalKind (..), Sense (..))
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import Test.Hspec
import Test.QuickCheck

spec :: Spec
spec = do
  theMap
  carrying
  running
  refusing
  onOneFigure

-- | The unit square's box, and a sheet twice as wide as it is tall, on
-- which a quarter turn is no symmetry.
unitBox, wideBox :: Box
unitBox = Box (V2 0 0) (V2 1 1)
wideBox = Box (V2 0 0) (V2 2 1)

carryIn :: Box -> Isometry -> IO Carry
carryIn box isometry = either (const (fail "no carry")) pure (carryOf box isometry)

theMap :: Spec
theMap = describe "a mirror or a turn as a map of the sheet" $ do
  -- PRDs/02-language-semantics.md, §9: a quarter turn about the centre of
  -- the unit square takes (x, y) to (1 - y, x). Red if a turn ran clockwise.
  it "turns a quarter anticlockwise: (x, y) to (1 - y, x) about the centre" $ do
    quarter <- carryIn unitBox (TurnedQuarters 1 Centre)
    carryPoint quarter (V2 1 0) `shouldBe` V2 1 1
    carryPoint quarter (V2 0.25 0.5) `shouldBe` V2 0.5 0.25

  -- The mirror in x = 1/2 swaps left and right and keeps heights. Red if
  -- the mirror's matrix lost its "- 1", which leaves a projection.
  it "mirrors across the line through two points" $ do
    mirror <- carryIn unitBox (MirroredAcross (MidpointOfEdge South) (MidpointOfEdge North))
    carryPoint mirror (V2 1 0) `shouldBe` V2 0 0
    carryPoint mirror (V2 0.25 0.75) `shouldBe` V2 0.75 0.75

  -- A carry keeps every distance, whatever exact points name it. Red if a
  -- mirror or turn stretched the sheet, as a wrong matrix does.
  it "keeps the distance between any two points" $
    property $
      forAll exactIsometry $ \isometry ->
        forAll ((,,,) <$> choose (0, 1) <*> choose (0, 1) <*> choose (0, 1) <*> choose (0, 1)) $ \(a, b, c, d) ->
          case carryOf unitBox isometry of
            Left _ -> discard
            Right carry -> abs (norm (carryPoint carry (V2 a b) ^-^ carryPoint carry (V2 c d)) - norm (V2 a b ^-^ V2 c d)) < 1e-9

  -- Points are in sheet lengths, where the longer side is 1: on a sheet 2
  -- wide and 1 tall the centre is (1/2, 1/4), which in the sheet's own
  -- coordinates is (1, 0.5), and a half turn about it takes the corner
  -- (2, 0) to (0, 1). Red if a carry read the file's coordinates as sheet
  -- lengths.
  it "reads its points in sheet lengths, and answers in the sheet's own coordinates" $ do
    half <- carryIn wideBox (TurnedQuarters 2 Centre)
    carryPoint half (V2 2 0) `shouldBe` V2 0 1

  it "has no map for a mirror line whose two points are one, and says which point" $
    either Just (const Nothing) (carryOf unitBox (MirroredAcross Centre (AtSheet 0.5 0.5))) `shouldBe` Just (Just (V2 0.5 0.5))

  describe "whether it maps the sheet to itself" $ do
    let square = keyFrame squareSheet
        wide = square {verticesCoords = [[0, 0], [2, 0], [2, 1], [0, 1]]}
        -- The unit square with its south side cut at (1/2, 0), as a crease
        -- ending there cuts it.
        cut =
          square
            { verticesCoords = [[0, 0], [1, 0], [1, 1], [0, 1], [0.5, 0]],
              edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 4), (4, 1), (1, 2), (2, 3), (3, 0)]],
              edgesAssignment = replicate 5 Border
            }

    it "does, for each quarter turn of a square about its centre, and each of its four mirrors" $ do
      carries <-
        mapM
          (carryIn unitBox)
          ( [TurnedQuarters k Centre | k <- [1, 2, 3]]
              ++ [MirroredAcross (CornerOf SouthWest) (CornerOf NorthEast), MirroredAcross (CornerOf SouthEast) (CornerOf NorthWest)]
              ++ [MirroredAcross (MidpointOfEdge South) (MidpointOfEdge North), MirroredAcross (MidpointOfEdge West) (MidpointOfEdge East)]
          )
      [() | carry <- carries, Just _ <- [sheetLeaves 1e-9 carry square]] `shouldBe` []

    -- Red if a carry were held to map every border /edge/ onto a border
    -- edge: the cut side's two halves are carried onto the north side,
    -- which is one edge.
    it "does, though a crease's end has cut one side of the sheet in two" $ do
      half <- carryIn unitBox (TurnedQuarters 2 Centre)
      sheetLeaves 1e-9 half cut `shouldBe` Nothing

    -- A file may letter no edge as a border. Red if a pattern with no
    -- outline to walk were one nothing leaves.
    it "does not, for a quarter turn off centre, though no edge is lettered as a border" $ do
      let bare = square {edgesAssignment = replicate 4 Unassigned}
      off <- carryIn unitBox (TurnedQuarters 1 (AtSheet (1 / 4) (1 / 4)))
      centred <- carryIn unitBox (TurnedQuarters 1 Centre)
      sheetLeaves 1e-9 off bare `shouldSatisfy` isJust
      sheetLeaves 1e-9 centred bare `shouldBe` Nothing

    -- Turned a quarter about its centre, (1, 0.5), a sheet 2 by 1 stands on
    -- its end. Red if nothing asked the sheet, or only asked its box's
    -- centre to stay put.
    it "does not, for a quarter turn of a sheet twice as wide as tall, and names a side" $ do
      quarter <- carryIn wideBox (TurnedQuarters 1 Centre)
      half <- carryIn wideBox (TurnedQuarters 2 Centre)
      sheetLeaves 1e-9 half wide `shouldBe` Nothing
      case sheetLeaves 1e-9 quarter wide of
        Just ((a, b), (a', b')) -> do
          norm (a ^-^ b) `shouldSatisfy` (`elem` [1, 2])
          (a', b') `shouldBe` (carryPoint quarter a, carryPoint quarter b)
        Nothing -> expectationFailure "a quarter turn was taken to map a 2 by 1 sheet to itself"

-- | A mirror or a turn named by exact points of the unit square.
exactIsometry :: Gen Isometry
exactIsometry = oneof [TurnedQuarters <$> choose (1, 3) <*> exactPoint, MirroredAcross <$> exactPoint <*> exactPoint]
  where
    exactPoint = oneof [CornerOf <$> arbitraryBoundedEnum, pure Centre, MidpointOfEdge <$> arbitraryBoundedEnum, AtSheet <$> fraction <*> fraction]
    fraction = (\n -> fromIntegral (n :: Int) / 8) <$> choose (0, 8)

carrying :: Spec
carrying = describe "a move carried by a mirror or a turn" $ do
  let cornerFold corner = CoreFold MountainFold ToFlat (Onto (CornerOf corner) Centre) FlapOfFirstArgument Nothing
      carried box isometry core = either (const (Left "no carry")) (`carriedMove` core) (carryOf box isometry)

  -- The copy is written as an author would write it: a corner is carried
  -- to a corner, not to the point (1, 1). Red if a turn ran clockwise, or a
  -- carried corner were left as coordinates.
  it "carries a corner to a corner, an edge to an edge and the centre to the centre" $ do
    carried unitBox (TurnedQuarters 1 Centre) (cornerFold SouthEast) `shouldBe` Right (cornerFold NorthEast)
    carried unitBox (TurnedQuarters 1 Centre) (CoreFold ValleyFold ToFlat (LineOnto (EdgeOf West) (EdgeOf East) Nothing) FlapOfFirstArgument Nothing)
      `shouldBe` Right (CoreFold ValleyFold ToFlat (LineOnto (EdgeOf South) (EdgeOf North) Nothing) FlapOfFirstArgument Nothing)
    carried unitBox (MirroredAcross (CornerOf SouthWest) (CornerOf NorthEast)) (CoreAnchor (MidpointOfEdge South)) `shouldBe` Right (CoreAnchor (MidpointOfEdge West))

  -- Red if the seed, which says which side moves, were left behind.
  it "carries a typed point and a seed, and keeps the sense" $
    carried unitBox (MirroredAcross (MidpointOfEdge South) (MidpointOfEdge North)) (CoreFold ValleyFold ToFlat (Segment (AtSheet 0.25 0) (AtSheet 0.25 1)) FlapOfFirstArgument (Just (CornerOf SouthWest)))
      `shouldBe` Right (CoreFold ValleyFold ToFlat (Segment (AtSheet 0.75 0) (AtSheet 0.75 1)) FlapOfFirstArgument (Just (CornerOf SouthEast)))

  -- About the south-west corner a quarter turn takes the square off itself:
  -- the south-east corner goes to (0, 1), a corner, and the north-east to
  -- (-1, 1), which is none and stays a point. Red if a corner's image were
  -- named by the nearest corner.
  it "leaves the image of a corner as a point where it is no corner" $
    carried unitBox (TurnedQuarters 1 (CornerOf SouthWest)) (CoreAnchor (CornerOf NorthEast)) `shouldBe` Right (CoreAnchor (AtSheet (-1) 1))

  it "keeps a turn-over, a rotate and the names of steps as written" $ do
    carried unitBox (TurnedQuarters 1 Centre) (CoreUnfold ["a"]) `shouldBe` Right (CoreUnfold ["a"])
    carried unitBox (TurnedQuarters 1 Centre) (CoreFold ValleyFold ToFlat (HingeOf "a") FlapOfFirstArgument (Just Centre))
      `shouldBe` Right (CoreFold ValleyFold ToFlat (HingeOf "a") FlapOfFirstArgument (Just Centre))

  -- Red if a mark were copied under its own name, or a repeat inside a
  -- repeat were run with the outer map forgotten.
  it "refuses, by name, a move it cannot carry" $ do
    carried unitBox (TurnedQuarters 1 Centre) (CoreMark "apex" Centre Nothing) `shouldSatisfy` either (T.isInfixOf "mark") (const False)
    carried unitBox (TurnedQuarters 1 Centre) (CoreRepeat "a" Nothing Nothing) `shouldSatisfy` either (T.isInfixOf "repeat") (const False)

  it "writes a carried fold as the fold it is" $
    (writtenAs =<< either (const Nothing) Just (carried unitBox (TurnedQuarters 2 Centre) (cornerFold SouthEast)))
      `shouldBe` Just (Fold MountainFold ToFlat (Onto (CornerOf NorthWest) Centre) FlapOfFirstArgument Nothing)

-- | A source on the unit square, anchored at its centre, run.
runText :: [Text] -> Either SequenceError Run
runText steps =
  parseSequence "repeat.foldseq" (T.unlines (["foldseq 1", "title \"A square\"", "sheet square", "anchor centre"] ++ steps))
    >>= checkSequence
    >>= runSequence defaultRunSettings M.empty . elaborate

-- | What a run writes and reports: the bytes of its file, and its report.
written :: [Text] -> IO (ByteString, [Text])
written steps = do
  run <- right (runText steps)
  bytes <- right (writeSequence noFileHeader run) >>= either (fail . show) pure . encodeFoldFile
  pure (bytes, renderRunReport run)

-- | A written state's paper: everything but its title and who checked it.
paper :: Frame -> ([[Double]], [(VertexId, VertexId)], [Assignment], [Double], [[VertexId]], [FaceOrder])
paper frame = (verticesCoords frame, edgesVertices frame, edgesAssignment frame, edgesFoldAngle frame, facesVertices frame, faceOrders frame)

c1 :: Text
c1 = "step c1 \"One corner.\" { fold behind corner south-east to centre }"

running :: Spec
running = describe "a repeat, beside the same steps written out by hand" $ do
  -- A blintz from one fold: the other three corners are the first, turned
  -- by one, two and three quarters. Red if a turn ran clockwise, which
  -- swaps the second corner with the fourth; if a copy's record kept the
  -- repeat as its written move, which the report prints; if a copy cost a
  -- refold more or less than the fold written out.
  it "turned: writes the file and the report three more corner folds write" $ do
    repeated <- written [c1, "step \"Two.\" { repeat c1 turned 1/4 about centre }", "step \"Three.\" { repeat c1 turned 2/4 about centre }", "step \"Four.\" { repeat c1 turned 3/4 about centre }"]
    byHand <- written [c1, "step \"Two.\" { fold behind corner north-east to centre }", "step \"Three.\" { fold behind corner north-west to centre }", "step \"Four.\" { fold behind corner south-west to centre }"]
    repeated `shouldBe` byHand

  -- Mirrored left to right, a fold along x = 1/4 that moves the west strip
  -- is the fold along x = 3/4 that moves the east one, still in front.
  -- Red if the mirror were a turn; if the seed were not carried, which
  -- moves the other side; if a mirror swapped valley for mountain.
  it "mirrored: writes the file and the report the mirrored fold writes" $ do
    let strip = "step strip \"A strip.\" { fold in front [(1/4, 0), (1/4, 1)] moving corner south-west }"
    repeated <- written [strip, "step \"The other.\" { repeat strip mirrored across [midpoint of edge south, midpoint of edge north] }"]
    byHand <- written [strip, "step \"The other.\" { fold in front [(3/4, 0), (3/4, 1)] moving corner south-east }"]
    repeated `shouldBe` byHand

  -- The plain form does the step again where it was. The second time the
  -- crease is there already, so the copy draws none. Red if a repeat were
  -- held to /draw/ the creases the original drew, as the design first had
  -- it.
  it "plain: folds an opened corner again, along the crease it left" $ do
    repeated <- written [c1, "step u \"Open.\" { unfold c1 }", "step \"Again.\" { repeat c1 }"]
    byHand <- written [c1, "step u \"Open.\" { unfold c1 }", "step \"Again.\" { fold behind corner south-east to centre }"]
    repeated `shouldBe` byHand

  -- Two steps repeated at once, the second naming the first: a pre-crease,
  -- then a fold about the crease it left. In the copy @hinge of p@ has to
  -- mean the copy's crease, at the north-west corner. Red if a name inside
  -- a repeat still meant the original: the fold would turn the south-east
  -- crease, and be refused as no image of the original's. The report is not
  -- compared, since by hand the line has to be written by its points; and
  -- of the file only the paper is, since a state also lists the moves that
  -- made it by their place in the step, and by hand these are two moves
  -- where the repeat is one.
  it "reads a repeated step's name, inside the repeat, as the copy" $ do
    let steps = [c1Pre, "step f \"Fold it.\" { fold behind hinge of p moving corner south-east }"]
        c1Pre = "step p \"Crease.\" { pre-crease valley corner south-east to centre }"
    repeated <- right (runText (steps ++ ["step \"Both, opposite.\" { repeat p..f turned 2/4 about centre }"]) >>= writeSequence noFileHeader)
    byHand <- right (runText (steps ++ ["step \"Both, opposite.\" { pre-crease valley corner north-west to centre; fold behind [(0, 1/2), (1/2, 1)] moving corner north-west }"]) >>= writeSequence noFileHeader)
    map paper (otherFrames repeated) `shouldBe` map paper (otherFrames byHand)

  -- The copies are the repeat's own step's moves, so its name unfolds
  -- them: the north-east corner opens, and the first stays folded. Red if
  -- a repeat handed back no records, or filed them under the step repeated.
  it "files the copies under the repeat's own step, for a later unfold" $ do
    run <- right (runText [c1, "step again { repeat c1 turned 1/4 about centre }", "step { unfold again }"])
    map recordStep (runRecords run) `shouldBe` [1, 2, 3]
    let folded record = length (filter ((> 1) . abs) (snd (recordAngles record)))
    map folded (runRecords run) `shouldBe` [1, 2, 1]

  -- A repeat of a step that holds a repeat, written plain, runs it again
  -- as it was written, turn and all.
  it "runs a plain repeat of a step that holds a turned one" $ do
    run <- right (runText [c1, "step again { repeat c1 turned 1/4 about centre }", "step { unfold again }", "step { repeat again }"])
    map recordKind (runRecords run) `shouldBe` [Turn, Turn, Turn, Turn]
    fmap (map (snd . recordAngles) . take 1 . reverse . runRecords) (runText [c1, "step again { repeat c1 turned 1/4 about centre }"])
      `shouldBe` Right (map (snd . recordAngles) (take 1 (reverse (runRecords run))))

refusing :: Spec
refusing = describe "a repeat that is not the steps over again" $ do
  let refusal steps = either Just (const Nothing) (runText steps)

  -- A quarter turn about (1/4, 1/4) takes the square off itself. Red if
  -- the sheet were never asked, or the refusal named the repeat's own step
  -- in place of the step repeated.
  it "is refused as RepeatNotSymmetric where the turn does not map the sheet to itself, naming the step and a side" $
    case refusal [c1, "step { repeat c1 turned 1/4 about (1/4, 1/4) }"] of
      Just err@(StepRefused 2 Nothing _ (RepeatNotSymmetric 1 (Just "c1") (SheetSideLeaves (a, b) (a', b')))) -> do
        refusalKindOf err `shouldBe` Just (RefusalKind "RepeatNotSymmetric")
        norm (a ^-^ b) `shouldBe` 1
        -- A side of the unit square has both ends at corners, and its image
        -- has an end that is not on the sheet at all.
        [p | p@(V2 x y) <- [a', b'], x < 0 || y < 0 || x > 1 || y > 1] `shouldNotBe` []
        explain err `shouldSatisfy` T.isPrefixOf "step 2: this is not step 1 (c1) over again: its mirror or turn does not map the sheet to itself: the sheet's side from ("
      other -> expectationFailure ("expected RepeatNotSymmetric for the sheet, got " <> maybe "a run" (T.unpack . explain) other)

  it "meets expect refused RepeatNotSymmetric" $
    fmap (length . runExpected) (runText [c1, "step { expect refused RepeatNotSymmetric { repeat c1 turned 1/4 about (1/4, 1/4) } }"]) `shouldBe` Right 1

  it "is refused where the mirror line's two points are one" $
    case refusal [c1, "step { repeat c1 mirrored across [centre, (1/2, 1/2)] }"] of
      Just (StepRefused 2 Nothing _ (RepeatNotSymmetric 1 (Just "c1") (MirrorLineIsAPoint p))) -> p `shouldBe` V2 0.5 0.5
      other -> expectationFailure ("expected a mirror line that is a point, got " <> maybe "a run" (T.unpack . explain) other)

  -- @unfold c1@ names a step outside the repeat, so the turned copy opens
  -- the same corner again, which lies open: it does nothing, where the
  -- original turned the crease from (1, 1/2) to (1/2, 0), whose image is
  -- the crease from (1/2, 1) to (1, 1/2) at the next corner round. Red if
  -- a copy were taken on trust once its names were carried.
  it "is refused where the copy did not fold the image of a crease the step folded, naming both" $
    case refusal [c1, "step u { unfold c1 }", "step { repeat u turned 1/4 about centre }"] of
      Just err@(StepRefused 3 Nothing _ (RepeatNotSymmetric 2 (Just "u") (CreaseNotCarried (a, b) (a', b')))) -> do
        [a, b] `shouldMatchList` [V2 1 0.5, V2 0.5 0]
        [a', b'] `shouldMatchList` [V2 0.5 1, V2 1 0.5]
        explain err `shouldSatisfy` T.isInfixOf "this is not step 2 (u) over again: that step folded the crease from ("
      other -> expectationFailure ("expected a crease not carried, got " <> maybe "a run" (T.unpack . explain) other)

  -- 09's M4 (c). The corner is folded in front, the model turned over, and
  -- the fold repeated turned half way about the centre. The copy is folded
  -- in front as well, as its reader sees it, and its reader is now behind
  -- the sheet: on the paper the first is a valley and the copy a mountain,
  -- turned the other way. Red if senses were compared as seen, which is
  -- to say if neither the letter nor the change of angle were compared.
  -- Dropping either alone leaves this green, because on paper folded flat
  -- the two move together: a fold's letter is the sign of its turn, and a
  -- pre-crease is lettered F and turns nothing.
  it "is refused where the copy is the same fold as seen and the opposite fold on the paper" $ do
    let front = "step a { fold in front corner south-east to centre }"
    case refusal [front, "step { turn over left-right }", "step { repeat a turned 2/4 about centre }"] of
      Just (StepRefused 3 Nothing _ (RepeatNotSymmetric 1 (Just "a") (CreaseNotCarried (a, b) (a', b')))) -> do
        [a, b] `shouldMatchList` [V2 1 0.5, V2 0.5 0]
        [a', b'] `shouldMatchList` [V2 0 0.5, V2 0.5 1]
      other -> expectationFailure ("expected a crease not carried, got " <> maybe "a run" (T.unpack . explain) other)
    -- Without the turn-over the same repeat runs.
    refusal [front, "step { repeat a turned 2/4 about centre }"] `shouldSatisfy` isNothing

  -- The other way about. Step @idle@ unfolds a corner that lies open, and
  -- so folds no crease; by the time it is repeated the corner is folded
  -- again, and the copy opens it. Red if only the original's creases were
  -- looked for in the copy, and never the copy's in the original.
  it "is refused where the copy folded a crease the step did not, naming it" $
    case refusal [c1, "step u { unfold c1 }", "step idle { unfold c1 }", "step { repeat c1 }", "step { repeat idle }"] of
      Just (StepRefused 5 Nothing _ (RepeatNotSymmetric 3 (Just "idle") (CreaseNotAnImage (a, b)))) -> [a, b] `shouldMatchList` [V2 1 0.5, V2 0.5 0]
      other -> expectationFailure ("expected a crease that is no image, got " <> maybe "a run" (T.unpack . explain) other)

  -- A mark's copy would give its name a second time, and a repeat inside a
  -- mirrored or turned repeat is not carried yet: each is refused as not
  -- run yet, which no expect refused can name. Red if either were run.
  it "refuses a repeat of a step that holds a mark, and a turned one of a step that holds a repeat, as not run yet" $ do
    let notYet steps = case refusal steps of
          Just err@(StepRefused _ _ _ (MoveNotRunYet _)) -> (refusalKindOf err, explain err)
          other -> (Nothing, maybe "a run" explain other)
    notYet ["step m { mark apex = corner south-east }", "step { repeat m }"]
      `shouldBe` (Nothing, "step 2: a \"repeat\" of a step that holds a \"mark\", whose copy would give its name a second time, cannot be run yet")
    notYet [c1, "step again { repeat c1 turned 1/4 about centre }", "step { repeat again turned 2/4 about centre }"]
      `shouldBe` (Nothing, "step 3: a \"repeat\", mirrored or turned, of a step that itself holds a \"repeat\" cannot be run yet")

onOneFigure :: Spec
onOneFigure = describe "a repeat's copies, held to the repeat's one figure" $ do
  let refusal steps = either Just (const Nothing) (runText steps)

  -- A repeat is one figure (PRDs/02-language-semantics.md, §9), and its
  -- copies are that step's moves, so the second is held to the figure as
  -- any second move is: the fold and its unfold were two steps, and the
  -- copy of the unfold turns paper the copy of the fold has moved. Red if
  -- only a repeat's first copy were held to the figure.
  it "refuses a copy that turns paper an earlier copy left elsewhere, as MoveLeavesFigure" $
    case refusal [c1, "step u { unfold c1 }", "step { repeat c1..u turned 2/4 about centre }"] of
      Just err@(StepRefused 3 Nothing _ (MoveLeavesFigure _)) -> refusalKindOf err `shouldBe` Just (RefusalKind "MoveLeavesFigure")
      other -> expectationFailure ("expected MoveLeavesFigure, got " <> maybe "a run" (T.unpack . explain) other)

  -- Owner decision 78: a step goes on after no turn-over. Red if the
  -- copies were not told of a turn-over an earlier copy made.
  it "refuses a copy after the copy of a turn-over, as MoveAfterPresentation" $
    case refusal ["step flip { turn over left-right }", "step f { fold in front corner south-east to centre }", "step { repeat flip..f }"] of
      Just (StepRefused 3 Nothing _ (MoveAfterPresentation turned)) -> turned `shouldBe` "turn over left-right"
      other -> expectationFailure ("expected MoveAfterPresentation, got " <> maybe "a run" (T.unpack . explain) other)

right :: (Show e) => Either e a -> IO a
right = either (fail . show) pure
