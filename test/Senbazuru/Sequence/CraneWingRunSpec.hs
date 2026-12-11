-- | The crane's wing lowered by a sequence, @crane-wing.foldseq@, compared
-- with the study's wing, "CraneWing" (PRDs\/09-testing-and-acceptance.md, §9,
-- the @CraneWing@ row).
--
-- @examples\/crane.fold@ is a finished crane with both wings lying flat
-- against its body. The study lowers one wing through a quarter turn about
-- its /root/, the line where the wing leaves the body, by a recipe written
-- for this one file: it names the wing's faces by number, works out where
-- the root crosses each, and picks one of the crane's five layer orders by
-- its index. The sequence says the same fold in words an author could
-- write: the layer order by two relations, the line as the one through the
-- sheet's north-east corner at right angles to a named line, and the paper
-- as whatever is joined to the north-west corner. This spec is the check
-- that the words mean what the recipe does.
--
-- __What is the same, and what is not.__ The study is built without its
-- /join/, a line it draws along the wing's widest point that no fold makes
-- (owner decision 44), at the root it finds exactly (decision 47). Three
-- differences remain, and each is a matter of names, not of paper:
--
-- * Creasing adds nine corners: the eight new edges run end to end from
--   the sheet's north edge to its west edge, crossing the wing's creases
--   on the way. The two hand their segments to the creasing in different orders, so six
--   of those corners carry each other's numbers. A corner is matched by
--   where it lies on the sheet ('Renaming').
-- * Eight edges the crease cut or drew run the other way between the same
--   two corners.
-- * The study leaves its hinge unlettered, @U@; a sequence letters a crease
--   by the fold that made it, mountain or valley.
--
-- With those undone, the sequence's paper is the study's: the same faces,
-- edges and angles, every corner within 1e-12 through the whole turn, the
-- same layer order, and a page that is the study's but for one corner
-- lying on a straight line.
--
-- Crane-sized, so the whole file is in the slow job ("Test.Slow").
module Senbazuru.Sequence.CraneWingRunSpec (spec) where

import Control.Monad (forM_)
import CraneGallery (craneSvg)
import CraneWing
import Data.Aeson (toJSON)
import Data.Aeson.KeyMap qualified as KM
import Data.IntMap.Strict qualified as IM
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.IO qualified as TIO
import Senbazuru.Explain (Explain, explain)
import Senbazuru.Fold.Load (loadFoldFile)
import Senbazuru.Fold.Query (frameVertices)
import Senbazuru.Fold.Types
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Geometry.V3 (V3 (..), polygonNormal)
import Senbazuru.Geometry.VectorSpace
import Senbazuru.Origami.Flap
import Senbazuru.Origami.Folding
import Senbazuru.Origami.HingeSweep
import Senbazuru.Origami.Surface
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record
import Senbazuru.Sequence.Run
import Senbazuru.Sequence.Syntax (RefusalKind (..))
import Test.Golden (goldenText)
import Test.Hspec
import Test.Slow (slow)

spec :: Spec
spec = slow $ beforeAll load $ describe "the crane's wing, lowered by a sequence" $ do
  -- The sequence never says a height. Its line goes through where the
  -- sheet's north-east corner, the tip of the head, has folded to; the
  -- study's root is found from folded edges crossing. Red if the sequence
  -- folded about another line, such as the old y = 1/4.
  it "folds about the root the study finds" $ \Fixture {..} -> do
    let creased = surfaceFrame (recordBefore record)
    at <- right (frameVertices creased)
    let ends = [y | EdgeId e <- hingeOf record, (VertexId u, VertexId v) <- take 1 (drop e (edgesVertices creased)), i <- [u, v], V3 _ y _ <- take 1 (drop i at)]
    length ends `shouldBe` 16
    maximum (map (abs . subtract root) ends) `shouldSatisfy` (< 1e-12)

  -- Every corner of the sequence's paper is a corner of the study's, at
  -- the same place on the sheet, and every corner the file had keeps its
  -- number. In the study's names the faces are the study's, ring for ring;
  -- the edges join the same corners, edge for edge; and the angles are
  -- equal. Red if the sequence creased other faces, a face more or fewer,
  -- or put the anchor's face anywhere but first.
  it "creases the same paper as the study, up to the names of six new corners" $ \Fixture {..} -> do
    let creased = surfaceFrame (recordBefore record)
        start = foldedFrame (craneStart wing)
        fromFile = length (verticesCoords (keyFrame crane))
    sort (IM.elems (toStudy names)) `shouldBe` [0 .. length (verticesCoords start) - 1]
    worstMatch names `shouldSatisfy` (< 1e-12)
    [(i, j) | (i, j) <- IM.toList (toStudy names), i < fromFile, i /= j] `shouldBe` []
    length [() | (i, j) <- IM.toList (toStudy names), i /= j] `shouldBe` 6
    length (verticesCoords creased) `shouldBe` fromFile + 9
    length (facesVertices creased) `shouldBe` 72 + 8
    map (map (rename names)) (facesVertices creased) `shouldBe` facesVertices start
    map (unordered . both (rename names)) (edgesVertices creased) `shouldBe` map unordered (edgesVertices start)
    length [() | (e, e') <- zip (map (both (rename names)) (edgesVertices creased)) (edgesVertices start), e /= e'] `shouldBe` 8
    edgesFoldAngle creased `shouldBe` edgesFoldAngle start

  -- The one difference that is not a name: the hinge's letter. Red if the
  -- sequence lettered any other crease differently from the file, or left
  -- its own fold unlettered.
  it "differs from the study only in lettering the crease it folds" $ \Fixture {..} -> do
    let ours = edgesAssignment (surfaceFrame (recordBefore record))
        theirs = edgesAssignment (foldedFrame (craneStart wing))
        differing = [(EdgeId e, a, b) | (e, a, b) <- zip3 [0 ..] ours theirs, a /= b]
    sort [e | (e, _, _) <- differing] `shouldBe` sort (hingeOf record)
    sort (hingeOf record) `shouldBe` sort (craneHinge wing)
    [b | (_, _, b) <- differing] `shouldBe` replicate 8 Unassigned
    sort [a | (_, a, _) <- differing] `shouldBe` replicate 4 Mountain ++ replicate 4 Valley

  -- The turn itself: the same eight faces turn, from the same start, and
  -- sampled through the quarter turn every corner is where the study's is
  -- and every two touching faces lie the same way round. The start is the
  -- tucked layer order, which the sequence reached by two relations and
  -- the study by its index. Red if the sequence turned other paper, the
  -- other way, further, or from another of the crane's five layer orders.
  it "turns the same paper through the same poses, in the same layer order" $ \Fixture {..} -> do
    sort (flapMovingFaces turn) `shouldBe` sort (flapMovingFaces (craneOpening wing))
    length (flapMovingFaces turn) `shouldBe` 8
    craneSide wing `shouldSatisfy` (`elem` flapMovingFaces turn)
    forM_ [0, 1 / 3, 2 / 3, 1] $ \t -> do
      ours <- surfaceFrame <$> right (flapAt turn t)
      theirs <- surfaceFrame <$> right (flapAt (craneOpening wing) t)
      apart <- cornersApart names ours theirs
      apart `shouldSatisfy` (< 1e-12)
      zipWith (-) (edgesFoldAngle ours) (edgesFoldAngle theirs) `shouldSatisfy` all ((< 1e-12) . abs)
      oursAbove <- lyingOver ours
      theirsAbove <- lyingOver theirs
      M.size oursAbove `shouldSatisfy` (> 400)
      oursAbove `shouldBe` theirsAbove
    -- And the record ends where the turn does.
    apart <- cornersApart names (surfaceFrame (recordAfter record)) . surfaceFrame =<< right (flapAt (craneOpening wing) 1)
    apart `shouldSatisfy` (< 1e-12)

  -- Both checked the whole turn, not only its ends, and found it clear.
  -- Red if the sequence's turn had been accepted on its end states alone.
  it "sweeps the whole turn clear, as the study does" $ \Fixture {..} -> do
    sweepOutcome (flapCheck turn) `shouldBe` SweepClear
    sweepOutcome (flapCheck (craneOpening wing)) `shouldBe` SweepClear
    sweepIntervals (flapCheck turn) `shouldBe` 1
    sweepIntervals (flapCheck (craneOpening wing)) `shouldBe` 1

  -- The other wing lies in the way of this one turning towards the reader.
  -- The study tries that turn and requires its refusal; the sequence says
  -- so in its source, and the run kept the refusal it expected and got.
  -- Red if the wrong direction ran, or was refused for some other reason.
  -- The two refusals are of different kinds, and both are right: the study
  -- calls the library's turn directly and is stopped by the layer order
  -- where the turn starts, and the runner asks first what covers the paper
  -- chosen (owner decision 101), which names the face in the way.
  it "expects the turn towards the reader refused, as the study finds it" $ \Fixture {..} -> do
    -- Nothing is asserted of the study's side: 'buildCraneWingWith' fails,
    -- and the fixture with it, unless its own try was refused this way.
    runExpected run `shouldBe` [ExpectedRefusal 1 1 (RefusalKind "FlapCovered")]

  -- Owner decision 48: the study's page of the wing at its root is a
  -- golden, and the sequence's page is compared with it. Each is four
  -- figures, the wing at 0, 30, 60 and 90 degrees. The sequence's are
  -- drawn in the study's names with the hinge unlettered, the three
  -- differences above undone and nothing else. What reaches the page is
  -- where its corners are and which paper lies over which, and both are
  -- the sequence's own. Red if either moved a stroke; fold angles do not
  -- reach a page, and the turn's example above is what checks them.
  it "draws the study's page of the wing at its root, but for one corner on a straight line" $ \Fixture {..} -> do
    theirs <- rightT (craneStates wing)
    theirPage <- rightT (craneSvg (craneFile theirs))
    goldenText "test/golden/checked-crane-root.svg" theirPage
    poses <- mapM (right . flapAt turn) [0, 1 / 3, 2 / 3]
    let ours = zip (map fst theirs) (poses ++ [recordAfter record])
        asTheirs = [inStudyNames names (foldedFrame (craneStart wing)) title sheet | (title, sheet) <- ours]
    ourPage <- rightT (craneSvg (craneFile theirs) {otherFrames = asTheirs})
    -- Byte for byte but for one corner. The two papers' positions differ
    -- in the fourteenth place, and in figure 1 that leaves one outline of
    -- the sequence's with a corner the study's has not, lying on the
    -- straight line between its neighbours: the same shape, drawn with a
    -- point more. So the pages are compared with such corners dropped from
    -- both. The first count says no element came or went, and the last
    -- that dropping corners hid a difference in one line at most.
    length (T.lines ourPage) `shouldBe` length (T.lines theirPage)
    withoutStraightCorners ourPage `shouldBe` withoutStraightCorners theirPage
    length [() | (mine, theirs') <- zip (T.lines ourPage) (T.lines theirPage), mine /= theirs'] `shouldSatisfy` (<= 1)
  where
    hingeOf = concatMap snd . recordHinge
    both f (a, b) = (f a, f b)
    unordered (a, b) = (min a b, max a b)

-- | The crane, the sequence's run of it and its one record, the turn that
-- record checked, the study's wing at its root without the join, and the
-- names that take a corner of the sequence's paper to the study's.
data Fixture = Fixture
  { crane :: FoldFile,
    run :: Run,
    record :: MoveRecord,
    turn :: CheckedFlap,
    wing :: CraneWing,
    root :: Double,
    names :: Renaming
  }

load :: IO Fixture
load = do
  crane <- loadFoldFile "examples/crane.fold" >>= right
  source <- TIO.readFile "crane-wing.foldseq"
  run <- right (parseSequence "crane-wing.foldseq" source >>= checkSequence >>= runSequence defaultRunSettings (M.singleton "examples/crane.fold" crane) . elaborate)
  record <- case runRecords run of
    [one] -> pure one
    records -> fail ("expected the run to make one record, and it made " <> show (length records))
  turn <- case recordEvidence record of
    SweptHinge checked -> pure checked
    other -> fail ("expected a swept turn, got " <> show other)
  root <- rightT (wingRoot (keyFrame crane))
  wing <- rightT (buildCraneWingWith WithoutWidestJoin root (keyFrame crane))
  theirs <- map (\(V3 x y _) -> V2 x y) <$> right (frameVertices (foldedPattern (craneStart wing)))
  let ours = map sampleMaterial (surfaceSamples (recordBefore record))
      nearest p = minimum [(norm (p ^-^ q), j) | (j, q) <- zip [0 ..] theirs]
      matches = map nearest ours
  pure Fixture {names = Renaming (IM.fromList (zip [0 ..] (map snd matches))) (maximum (map fst matches)), ..}

-- | Which corner of the study's paper each corner of the sequence's is: the
-- one nearest it on the sheet, and how far the worst match is. The spec
-- checks it is one to one and exact to 1e-12 before leaning on it.
data Renaming = Renaming {toStudy :: IM.IntMap Int, worstMatch :: Double}

rename :: Renaming -> VertexId -> VertexId
rename names (VertexId i) = VertexId (IM.findWithDefault i i (toStudy names))

-- | The furthest any corner of the first frame is from the corner of the
-- second it is renamed to.
cornersApart :: Renaming -> Frame -> Frame -> IO Double
cornersApart names ours theirs = do
  here <- right (frameVertices ours)
  there <- IM.fromList . zip [0 ..] <$> right (frameVertices theirs)
  pure (maximum [maybe (1 / 0) (norm . (p ^-^)) (IM.lookup j there) | (i, p) <- zip [0 ..] here, let VertexId j = rename names (VertexId i)])

-- | A pose of the sequence's, as a frame in the study's names: its own
-- positions, sheet coordinates, angles and layer orders, on the study's
-- corners, edges and faces, which the spec has shown are the sequence's
-- renamed, and with the study's letters, which differ at the hinge alone.
inStudyNames :: Renaming -> Frame -> Text -> Surface V2 -> Frame
inStudyNames names study title sheet =
  ours
    { verticesCoords = byStudy (verticesCoords ours),
      edgesVertices = edgesVertices study,
      edgesAssignment = edgesAssignment study,
      facesVertices = facesVertices study,
      frameTitle = Just title,
      frameExtras = KM.insert "senbazuru:material_coords" (toJSON (byStudy [[materialU s, materialV s] | s <- surfaceSamples sheet])) (frameExtras ours)
    }
  where
    ours = surfaceFrame sheet
    byStudy values = IM.elems (IM.fromList [(j, value) | (i, value) <- zip [0 ..] values, let VertexId j = rename names (VertexId i)])

-- | Which way round each two ordered faces of a pose lie, in a form two
-- frames can be compared by: for faces f < g, whether f is on the side of g
-- that g's normal points to.
--
-- FOLD's @[f, g, s]@ speaks of f against g's normal, and a frame may list a
-- pair either way round. Read the other way, "g against f's normal", the
-- answer is the same when the two normals point opposite ways and the
-- opposite when they point the same way: step from g to f along g's normal
-- and you step from f to g against it.
lyingOver :: Frame -> IO (M.Map (FaceId, FaceId) Bool)
lyingOver frame = do
  at <- IM.fromList . zip [0 ..] <$> right (frameVertices frame)
  let normal (FaceId f) = polygonNormal [p | ring <- take 1 (drop f (facesVertices frame)), VertexId v <- ring, Just p <- [IM.lookup v at]]
  pure . M.fromList $
    [ if f < g then ((f, g), fOnNormalSide) else ((g, f), fOnNormalSide == (dot (normal f) (normal g) < 0))
      | FaceOrder f g s <- faceOrders frame,
        s /= Unordered,
        let fOnNormalSide = s == Above
    ]

-- | A page with every corner that lies on the straight line between its
-- neighbours dropped from every closed outline: the same shapes, each drawn
-- with the fewest points. An outline is written @M x y L x y … Z@, and a
-- path may hold several. A corner counts as on the line when it is within
-- two thousandths of a pixel of it, the page's coordinates being written to
-- three places, and lies between its neighbours: a corner past a neighbour
-- is a spike, which is part of the shape and stays. A line this cannot
-- read is handed back as it was, so it is compared exactly.
withoutStraightCorners :: Text -> Text
withoutStraightCorners = T.unlines . map line . T.lines
  where
    line text = fromMaybe text $ case T.breakOn " d=\"M " text of
      (front, rest)
        | not (T.null rest),
          (outlines, back) <- T.breakOn "\"" (T.drop 4 rest),
          " Z" `T.isSuffixOf` outlines -> do
            rings <- traverse outline (filter (not . T.null) (T.splitOn " Z" outlines))
            Just (front <> " d=\"" <> T.unwords rings <> back)
      _ -> Nothing
    outline ring = do
      corners <- traverse point (T.splitOn " L " (T.drop 2 (T.strip ring)))
      Just ("M " <> T.intercalate " L " (map shown (settle corners)) <> " Z")
    point text = case map (reads . T.unpack) (T.words text) of
      [[(x, "")], [(y, "")]] -> Just (V2 x y)
      _ -> Nothing
    shown (V2 x y) = number x <> " " <> number y
    number v = let text = T.pack (show (v :: Double)) in fromMaybe text (T.stripSuffix ".0" text)
    settle ring = let fewer = once ring in if length fewer == length ring then ring else settle fewer
    once ring = [b | (a, b, c) <- zip3 (last ring : ring) ring (drop 1 ring ++ take 1 ring), not (straight a b c)]
    straight a b c =
      abs (cross2' (b ^-^ a) (c ^-^ a)) <= 2e-3 * norm (c ^-^ a)
        && dot (b ^-^ a) (c ^-^ b) > 0
    cross2' (V2 ax ay) (V2 bx by) = ax * by - ay * bx

rightT :: Either Text a -> IO a
rightT = either (fail . T.unpack) pure

right :: (Explain e) => Either e a -> IO a
right = either (fail . T.unpack . explain) pure
