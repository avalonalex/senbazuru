-- |
-- Tests for carrying a fold's layer order across new creases: 'carryOrders'.
--
-- A __layer order__ says which of two overlapping faces is above; FOLD writes
-- it as @faceOrders@. A crease cuts faces and renumbers them, which loses the
-- order, and 'carryOrders' gives each piece the place of the face it was cut
-- from ("Senbazuru.Origami.ThroughLayers", \"Carrying the layer order across
-- the new creases\"). The fold before the crease is the __parent__ and the
-- fold after it the __child__.
--
-- The evidence is the layer solver's own __rules__
-- ('Senbazuru.Origami.Stacking.stackingRules'): the facts any valid order of
-- a flat-folded model has to obey. The carried order was never shown to the
-- solver, so every rule of the creased model holding under it is a check
-- from outside. On the quarter fold there is more: that model has one valid
-- order, before and after, so the carried order has to /be/ the solver's.
module Senbazuru.Origami.CarryOrdersSpec (spec) where

import Data.ByteString qualified as BS
import Data.Foldable (for_)
import Data.Map.Strict qualified as M
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Creasing (NewCreaseAngle (..))
import Senbazuru.Fold.Load (decodeFile, renderLoadError)
import Senbazuru.Fold.Types
  ( Assignment (..),
    EdgeId (..),
    FaceId (..),
    FaceOrder (..),
    Frame (..),
    Stacking (..),
    VertexId (..),
    keyFrame,
  )
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.Flat (Panel (..), Sheet (..), flatSheet)
import Senbazuru.Origami.Folding (Folded (..), StartError (..), foldFrameWith)
import Senbazuru.Origami.Stacking (ruleHolds, rulePairs, solveStacking, stackingRules)
import Senbazuru.Origami.ThroughLayers
import Test.Hspec

-- | A crease pattern from a file.
sheetFrom :: FilePath -> IO Frame
sheetFrom path = do
  bytes <- BS.readFile path
  case decodeFile path bytes of
    Left err -> fail (show (renderLoadError err))
    Right f -> pure (keyFrame f)

-- | A crease pattern, folded.
folding :: Frame -> IO Folded
folding fr = either (fail . T.unpack . explain) pure (foldFrameWith fr)

right :: Either ThroughError a -> IO a
right = either (fail . T.unpack . explain) pure

-- | A fold with a layer order on its folded form: the solver's first.
--
-- This is how 'carryOrders' wants its parent, with the order on
-- 'foldedFrame'.
solved :: Folded -> IO Folded
solved folded = do
  orders <- either (fail . T.unpack . explain) pure (solveStacking (foldedFrame folded))
  pure folded {foldedFrame = (foldedFrame folded) {faceOrders = orders}}

-- | The quarter fold, a square folded in half and in half again, with its
-- layer order. Its four faces lie in one stack.
quarter :: IO Folded
quarter = sheetFrom "test/fixtures/quarter-fold.fold" >>= folding >>= solved

-- | The square folded in half along its diagonal, with its layer order.
half :: IO Folded
half = sheetFrom "test/fixtures/diagonal-cp.fold" >>= folding >>= solved

faces :: [Int] -> S.Set FaceId
faces = S.fromList . map FaceId

-- | A parent creased along a line through chosen faces, and folded again.
creasedFrom :: NewCreaseAngle -> [Int] -> (V2, V2) -> Folded -> IO Folded
creasedFrom how chosen line parent = do
  creased <- right (creaseLayersThrough how (faces chosen) line Valley parent)
  folding (creasedPattern creased)

-- | Which of each two ordered faces is on the @+z@ side, read from a folded
-- form's own @faceOrders@. Both ways round, so a lookup need not sort.
--
-- FOLD's entry @[f, g, s]@ puts @f@ on the side @g@'s normal points to when
-- @s@ is 'Above', and that normal points to @+z@ when @g@ lies top side up.
aboveIn :: Frame -> IO (M.Map (FaceId, FaceId) Bool)
aboveIn folded = do
  sheet <- either (fail . T.unpack . explain) pure (flatSheet folded)
  let up = M.fromList [(panelId p, panelFaceUp p) | p <- sheetPanels sheet]
  pure . M.fromList . concat $
    [ [((f, g), fAbove), ((g, f), not fAbove)]
      | FaceOrder f g s <- faceOrders folded,
        s /= Unordered,
        let fAbove = (s == Above) == M.findWithDefault True g up
    ]

-- | The child's folded form with the carried order on it, by the road a
-- caller takes: write the orders onto the child's pattern and fold.
wearing :: Folded -> [FaceOrder] -> IO Frame
wearing child orders = foldedFrame <$> folding ((foldedPattern child) {faceOrders = orders})

-- | Every line the quarter fold is creased along here: the faces chosen and
-- the line, in the folded model's coordinates. The folded quarter fold is
-- the square from (0.5, 0) to (1, 0.5).
quarterLines :: [(String, [Int], (V2, V2))]
quarterLines =
  [ ("every layer, corner to corner", [0, 1, 2, 3], (V2 0.5 0, V2 1 0.5)),
    ("two layers of the four", [0, 1], (V2 0.5 0, V2 1 0.5)),
    ("one layer", [2], (V2 0.5 0, V2 1 0.5)),
    ("every layer, straight up", [0, 1, 2, 3], (V2 0.6 0, V2 0.6 0.5))
  ]

spec :: Spec
spec = do
  describe "the quarter fold, creased at rest" $
    beforeAll quarter $
      for_ quarterLines $ \(name, chosen, line) -> describe name $ do
        it "obeys every rule of the creased fold" $ \parent -> do
          child <- creasedFrom AtRest chosen line parent
          orders <- right (carryOrders parent child)
          above <- wearing child orders >>= aboveIn
          rules <- either (fail . T.unpack . explain) pure (stackingRules (foldedFrame child))
          -- The rules are the creased model's own, worked out without the
          -- carried order. Red if a sign were flipped on the way across, or an
          -- entry kept its parent's direction where the pieces' numbers run
          -- the other way.
          length rules `shouldSatisfy` (> 0)
          -- Every pair a rule asks about has to have been carried, or the rule
          -- was not tested. Red if a pair were lost.
          [r | r <- rules, any (`M.notMember` above) (rulePairs r)] `shouldBe` []
          [r | r <- rules, not (ruleHolds (\f g -> M.findWithDefault False (f, g) above) r)] `shouldBe` []

        it "is the one order the creased fold has" $ \parent -> do
          child <- creasedFrom AtRest chosen line parent
          orders <- right (carryOrders parent child)
          carried <- wearing child orders >>= aboveIn
          -- The quarter fold has one valid order, and drawing lines on it
          -- gives it no other, so the solver's answer on the child is the only
          -- right one. Compared as which face is above which, since the two
          -- lists write the same fact with the faces either way round. Red if
          -- a pair were lost, added or turned over.
          fresh <- solved child >>= aboveIn . foldedFrame
          carried `shouldBe` fresh

        it "is refused when the creases were folded over as they were drawn" $ \parent -> do
          -- 'FlatForAssignment' writes each new crease at 180 or -180, so the
          -- paper beyond it moved. Red if the guard were skipped: the fold is
          -- a good flat fold and an order would come back for it.
          child <- creasedFrom FlatForAssignment chosen line parent
          case carryOrders parent child of
            Left (CreasedNotAtRest (EdgeId e)) ->
              -- A new edge: the quarter fold has twelve, numbered from 0.
              e `shouldSatisfy` (>= 12)
            other -> expectationFailure ("expected CreasedNotAtRest, got " <> show other)

  describe "the entries it writes" $ beforeAll quarter $ do
    it "are one for each two pieces of different faces lying together" $ \parent -> do
      -- Corner to corner through every layer: four faces become eight
      -- triangles in two stacks of four, the two sides of the line. Each
      -- stack has six pairs, so twelve entries, and no entry joins the two
      -- pieces of one face, which lie side by side. Red if pieces of one
      -- face were ordered, or two stacks' pieces were.
      child <- creasedFrom AtRest [0, 1, 2, 3] (V2 0.5 0, V2 1 0.5) parent
      orders <- right (carryOrders parent child)
      length orders `shouldBe` 12

    it "are the fold's own when nothing was creased" $ \parent -> do
      -- A fold carried onto itself: every face is its own parent. Red if
      -- an entry were dropped, repeated or rewritten.
      carryOrders parent parent `shouldBe` Right (faceOrders (foldedFrame parent))

    it "are the crane's own, 892 of them, when nothing was creased" $ \_ -> do
      -- The same on a model with 72 faces and five valid orders, where a
      -- lost pair has somewhere to hide.
      crane <- sheetFrom "examples/crane.fold" >>= folding >>= solved
      length (faceOrders (foldedFrame crane)) `shouldBe` 892
      carryOrders crane crane `shouldBe` Right (faceOrders (foldedFrame crane))

  describe "the winding the signs are written against" $ beforeAll quarter $ do
    let line = (V2 0.5 0, V2 1 0.5)
        -- A pattern with one face's corners listed the other way round. It
        -- is the same paper and folds to the same model.
        turnRound f fr = fr {facesVertices = [if i == f then reverse ring else ring | (i, ring) <- zip [0 :: Int ..] (facesVertices fr)]}

    it "signs for the child's pattern, so folding it gives the same order" $ \parent -> do
      child <- creasedFrom AtRest [0, 1, 2, 3] line parent
      straight <- right (carryOrders parent child)
      -- Face 5 is the second face of three of the twelve entries.
      length [() | FaceOrder _ (FaceId 5) _ <- straight] `shouldBe` 3
      turned <- folding (turnRound 5 (foldedPattern child))
      foldedPattern turned `shouldNotBe` foldedPattern child
      carried <- right (carryOrders parent turned)
      -- Written against a pattern that lists face 5 clockwise, those three
      -- entries read the other way, and only those.
      [(f, g) | (FaceOrder f g s, FaceOrder _ _ s') <- zip straight carried, s /= s']
        `shouldBe` [(f, g) | FaceOrder f g _ <- straight, g == FaceId 5]
      -- And folding undoes it: the two folded forms say the same thing.
      -- Red if the signs were handed back as the folded form reads them.
      onTurned <- wearing turned carried
      onStraight <- wearing child straight
      faceOrders onTurned `shouldBe` faceOrders onStraight

    it "does not care which way round the parent's pattern lists a face" $ \parent -> do
      -- The parent's order is read from its folded form, whose faces are
      -- always listed anticlockwise, and its pattern's faces are turned
      -- anticlockwise before a piece is looked for inside them. Red if a
      -- clockwise face held no pieces, which is 'ChildOutsideParents'.
      turned <- folding (turnRound 1 (foldedPattern parent))
      let parent' = turned {foldedFrame = (foldedFrame turned) {faceOrders = faceOrders (foldedFrame parent)}}
      foldedFrame parent' `shouldBe` foldedFrame parent
      child <- creasedFrom AtRest [0, 1, 2, 3] line parent
      carryOrders parent' child `shouldBe` carryOrders parent child

  describe "what it refuses" $ beforeAll quarter $ do
    let line = (V2 0.5 0, V2 1 0.5)
        nudge = \case
          (x : rest) : others -> (x + 1e-6 : rest) : others
          other -> other
        moved folded = folded {foldedFrame = (foldedFrame folded) {verticesCoords = nudge (verticesCoords (foldedFrame folded))}}

    it "a parent or a child with one vertex moved" $ \parent -> do
      -- A millionth of the sheet, on the folded form only. Red if either
      -- fold were taken on trust.
      child <- creasedFrom AtRest [0, 1, 2, 3] line parent
      carryOrders (moved parent) child `shouldBe` Left (NotTheWorkingFold StartMismatch)
      carryOrders parent (moved child) `shouldBe` Left (NotTheWorkingFold StartMismatch)

    it "an old crease whose angle changed" $ \_ -> do
      -- The square folded in half, and the same pattern with its one fold
      -- laid flat again. The crease is a piece of the parent's, the whole
      -- of it, at another angle. Red if only new creases were asked their
      -- angle: the child is a flat sheet, nothing overlaps, and the answer
      -- would be an empty order.
      parent <- half
      let flat = (foldedPattern parent) {edgesFoldAngle = map (const 0) (edgesFoldAngle (foldedFrame parent))}
          fold = [EdgeId e | (e, angle) <- zip [0 ..] (edgesFoldAngle (foldedFrame parent)), angle /= 0]
      child <- folding flat
      length fold `shouldBe` 1
      carryOrders parent child `shouldBe` Left (CreasedNotAtRest (head' fold))

    it "a face that is a piece of no one face" $ \parent -> do
      -- The uncreased square as the child of the quarter fold. Its edges
      -- pass: each side is in no one edge of the parent, whose sides are
      -- cut at their middles, and lies flat. But the middle of its one face
      -- is the point where the parent's four faces meet, inside none of
      -- them. Red if a face with no one parent were passed over or handed
      -- a parent anyway. It does not pin how strict "inside" is: were a
      -- point on an edge counted inside, four parents would be found here,
      -- and several is refused as none is.
      let square =
            (foldedPattern parent)
              { verticesCoords = [[0, 0], [1, 0], [1, 1], [0, 1]],
                edgesVertices = [(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 3), (3, 0)]],
                edgesAssignment = replicate 4 Border,
                edgesFoldAngle = replicate 4 0,
                facesVertices = [map VertexId [0, 1, 2, 3]]
              }
      child <- folding square
      carryOrders parent child `shouldBe` Left (ChildOutsideParents (FaceId 0))

    it "a parent with a face that is not convex" $ \parent -> do
      -- An L of three unit squares, one face, with nothing folded, and the
      -- same L with a line drawn at rest from (0, 1) to (1, 1), which cuts
      -- it into two rectangles. Finding a piece's parent asks whether a
      -- point is inside a ring by a test that is only right for a convex
      -- one: the long rectangle's middle, (1, 0.5), is on the line of the
      -- L's inward edge and would be called outside it. Red if the parent's
      -- faces were not asked first: the refusal would be
      -- 'ChildOutsideParents', which blames the wrong thing.
      let ell = [[0, 0], [2, 0], [2, 1], [1, 1], [1, 2], [0, 2]]
          ring n = [(VertexId a, VertexId ((a + 1) `mod` n)) | a <- [0 .. n - 1]]
          sheetOf coords edgeList faceList angles kinds =
            (foldedPattern parent)
              { verticesCoords = coords,
                edgesVertices = edgeList,
                edgesAssignment = kinds,
                edgesFoldAngle = angles,
                facesVertices = map (map VertexId) faceList
              }
      whole <- folding (sheetOf ell (ring 6) [[0, 1, 2, 3, 4, 5]] (replicate 6 0) (replicate 6 Border))
      cut <-
        folding
          ( sheetOf
              (ell <> [[0, 1]])
              ([(VertexId a, VertexId b) | (a, b) <- [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 0), (6, 3)]])
              [[0, 1, 2, 3, 6], [6, 3, 4, 5]]
              (replicate 8 0)
              (replicate 7 Border <> [Valley])
          )
      carryOrders whole cut `shouldBe` Left (FaceNotConvex (FaceId 0))

    it "two faces lying together that the parent's order leaves out" $ \parent -> do
      -- The quarter fold's order has six entries, one for each two of its
      -- four faces. Without the one for faces 0 and 1 their pieces still
      -- lie together. Red if a missing entry were passed over.
      let without = [o | o <- faceOrders (foldedFrame parent), (orderFace o, orderRelativeTo o) /= (FaceId 0, FaceId 1)]
          silent = [if (orderFace o, orderRelativeTo o) == (FaceId 0, FaceId 1) then o {orderStacking = Unordered} else o | o <- faceOrders (foldedFrame parent)]
          wearingOnly orders = parent {foldedFrame = (foldedFrame parent) {faceOrders = orders}}
      length without `shouldBe` 5
      child <- creasedFrom AtRest [0, 1, 2, 3] line parent
      carryOrders (wearingOnly without) child `shouldSatisfy` unordered 0 1
      -- An entry saying the two are not ordered is not an order. Red if
      -- its sign were carried as though it were.
      carryOrders (wearingOnly silent) child `shouldSatisfy` unordered 0 1

    it "in words" $ \_ -> do
      explain (CreasedNotAtRest (EdgeId 12))
        `shouldBe` ( "(internal edge 12) of the creased pattern is neither a piece of a crease the pattern"
                       <> " had before, at that crease's fold angle, nor a new crease lying flat"
                       <> " at 0. So paper moved when it was creased, and the layer order from"
                       <> " before does not describe it"
                   )
      explain (ChildOutsideParents (FaceId 3))
        `shouldBe` ( "(internal face 3) of the creased pattern does not lie inside exactly one face of the"
                       <> " pattern before it, so there is no face to take its place in the"
                       <> " layer order from"
                   )
      explain (ParentsUnordered (FaceId 0) (FaceId 1))
        `shouldBe` ( "pieces of (internal faces 0 and 1) lie over one another after the crease, and the"
                       <> " layer order from before does not say which of those two faces is above"
                   )

  describe "what it does not notice" $
    it "a child that has lost one of the parent's creases" $ do
      -- Pinned so that closing the gap is a visible change. The guard asks
      -- whether each edge of the /child/ is accounted for by the parent, and
      -- never the other way round. Here the parent is the quarter fold and
      -- the child the square with one diagonal, laid flat: none of the
      -- parent's four folds is on it. Each of its two faces has its middle
      -- inside one face of the parent, nothing overlaps, and the answer is
      -- an empty order, which is right for the child as a model and is not
      -- the parent's order carried anywhere.
      parent <- quarter
      diagonal <- sheetFrom "test/fixtures/diagonal-cp.fold"
      child <- folding diagonal {edgesFoldAngle = map (const 0) (edgesVertices diagonal)}
      carryOrders parent child `shouldBe` Right []
  where
    unordered p q = \case
      Left (ParentsUnordered a b) -> S.fromList [a, b] == faces [p, q]
      _ -> False
    head' = \case
      x : _ -> x
      [] -> EdgeId (-1)
