-- |
-- The crane test of 'carryOrders': a model with several valid layer orders,
-- where carrying the order across a new crease is the only way to keep the
-- one the model had.
--
-- A __layer order__ says which of two overlapping faces is above, and a
-- model can have several valid ones, each called a __stacking__
-- (@docs\/glossary.md@). The folded crane has five. In one of them its tail
-- is __tucked__: every layer of the tail lies between the two sides of the
-- body, as it does on a paper crane. In the other four some of the tail is
-- outside the body. All five fold flat without paper passing through paper,
-- so a solver has no reason to prefer the tucked one, and its first answer
-- is not it.
--
-- So this is the case "Senbazuru.Origami.CarryOrdersSpec" cannot make. The
-- quarter fold there has one valid order, and a carried order that came out
-- wrong would break a rule. Here a carried order can be perfectly valid and
-- still be the wrong one of five.
--
-- Three things are easy to get wrong in reading these tests.
--
-- __No stacking is named by its number.__ The solver lists the five in an
-- order that depends on how the faces happen to be numbered, and a crease
-- renumbers the faces. Measured: the tucked stacking is third of five before
-- the crease and third after, and no other keeps its place. Each test
-- therefore tries all five and tells them apart by where the tail lies.
--
-- __The faces are found by the paper they are, not by their numbers.__ The
-- tail's faces are the eight at one corner of the sheet, and the body's four
-- are found after the crease by the corners they have on the sheet, because
-- the crease numbers every face again.
--
-- __\"Above\" turns over between the two folds, and that is not a fault.__
-- Folding holds one face still and builds the model out from it. After the
-- crease that is a different face lying the other way up, so the whole
-- creased model comes out turned over: the tail is above body face 27 in one
-- fold and below it in the other. Nothing about the paper changed. So where
-- the tail lies is asked of the paper: whether a face is on the __top side__
-- of another, the side that faces the reader on the unfolded sheet. That
-- does not care which way up the model was put down. It is worked out from
-- the folded model's up and down and from which way up the second face lies
-- there, both of which turn over together.
module Senbazuru.Origami.CraneCarryOrdersSpec (spec) where

import Control.Monad (when, (>=>))
import Data.ByteString qualified as BS
import Data.List (sort)
import Data.Map.Strict qualified as M
import Data.Maybe (isJust)
import Data.Set qualified as S
import Data.Text qualified as T
import Senbazuru.Explain (Explain, explain)
import Senbazuru.Fold.Creasing (NewCreaseAngle (..))
import Senbazuru.Fold.Load (decodeFile, renderLoadError)
import Senbazuru.Fold.Types
  ( Assignment (..),
    FaceId (..),
    FaceOrder (..),
    Frame (..),
    Stacking (..),
    VertexId (..),
    keyFrame,
  )
import Senbazuru.Geometry (V2 (..))
import Senbazuru.Origami.Folding (Folded (..), foldFrameWith)
import Senbazuru.Origami.Stacking
  ( defaultBudget,
    ruleHolds,
    rulePairs,
    solveStacking,
    solveStackingAs,
    stackingRules,
    stackingSpace,
    stateCount,
  )
import Senbazuru.Origami.ThroughLayers
import Test.Hspec
import Test.Slow (slow)

-- | 'Right', or the test fails with the refusal's own sentence.
right :: (Explain e) => Either e a -> IO a
right = either (fail . T.unpack . explain) pure

-- | One crane, before the crease or after it, with the faces the tuck is
-- about found on it.
data Crane = Crane
  { -- | The fold, without a layer order.
    craneFold :: !Folded,
    -- | The eight faces of the tail: those with a corner at the sheet's
    -- corner (0, 0). In an order that does not depend on their numbers.
    craneTail :: ![FaceId],
    -- | The four faces of the body the tail lies between. Two are on one
    -- side of it and two on the other.
    craneBody :: ![FaceId]
  }

-- | A face's corners on the unfolded sheet, sorted and rounded: a name for
-- the paper it is that survives the faces being numbered again.
cornersOnSheet :: Frame -> [VertexId] -> [(Double, Double)]
cornersOnSheet sheet ring = sort [at v | v <- ring]
  where
    at (VertexId i) = case drop i (verticesCoords sheet) of
      (x : y : _) : _ -> (rounded x, rounded y)
      _ -> (0 / 0, 0 / 0)
    rounded x = fromIntegral (round (x * 1e9) :: Integer) / 1e9

-- | The four body faces the tail lies between, by their numbers on the
-- uncreased sheet. Faces 27 and 65 are one side of the body and 29 and 66
-- the other, as @CraneWingSpec@ has them.
bodyNumbers :: [Int]
bodyNumbers = [27, 65, 29, 66]

-- | Find the tail and the body on a fold of the crane, creased or not, given
-- the uncreased sheet to name the body's paper by.
craneOn :: Frame -> Folded -> IO Crane
craneOn uncreased folded = do
  let sheet = foldedPattern folded
      numbered = zip (map FaceId [0 ..]) (map (cornersOnSheet sheet) (facesVertices sheet))
      paper k = case drop k (facesVertices uncreased) of
        ring : _ -> pure (cornersOnSheet uncreased ring)
        [] -> fail ("the crane has no face " <> show k)
      found corners = case [f | (f, c) <- numbered, c == corners] of
        [f] -> pure f
        other -> fail ("a body face was found " <> show (length other) <> " times")
  body <- traverse (paper >=> found) bodyNumbers
  pure
    Crane
      { craneFold = folded,
        -- Sorted by their corners, not their numbers, so that the same
        -- paper is in the same place in this list before the crease and
        -- after it.
        craneTail = map snd (sort [(corners, f) | (f, corners) <- numbered, (0, 0) `elem` corners]),
        craneBody = body
      }

-- | Where the tail lies against the body: for each tail face and each body
-- face, in a fixed order, whether the tail face is on the top side of the
-- body face's paper, or 'Nothing' where the order says nothing about the
-- two.
--
-- The tail face is on the top side of the body face's paper when it is
-- above it and the body face lies top side up, or below it and the body
-- face lies top side down. Turn the model over and both halves change, so
-- the answer does not. It does not depend either on which of the two faces
-- an entry happens to be written against.
tailAgainstBody :: Crane -> Frame -> [Maybe Bool]
tailAgainstBody crane folded =
  [ (== M.findWithDefault True b (topSideUp folded)) <$> M.lookup (t, b) above
    | t <- craneTail crane,
      b <- craneBody crane
  ]
  where
    above = aboveIn folded

-- | Whether the tail is tucked: between the two sides of the body. Read in
-- the folded model's own up and down, as @CraneWingSpec@ reads it, and
-- allowing for the model lying either way up: the tail above the first two
-- body faces and below the other two, or the reverse.
--
-- Being symmetric, it cannot tell a layer order from the same order with
-- every sign turned over. 'tailAgainstBody' can, and is what catches that.
tucked :: Crane -> Frame -> Bool
tucked crane folded = between True || between False
  where
    above = aboveIn folded
    is want f g = M.lookup (f, g) above == Just want
    (oneSide, otherSide) = splitAt 2 (craneBody crane)
    between up =
      and [is up t b | t <- craneTail crane, b <- oneSide]
        && and [is (not up) t b | t <- craneTail crane, b <- otherSide]

-- | Which of each two ordered faces is on the @+z@ side of the folded model,
-- both ways round.
--
-- An entry @[f, g, s]@ puts @f@ on the top side of @g@'s paper when @s@ is
-- 'Above', and that side is @+z@ when @g@ lies top side up. A face of a
-- folded form lies top side up when its corners run anticlockwise there.
aboveIn :: Frame -> M.Map (FaceId, FaceId) Bool
aboveIn folded =
  M.fromList . concat $
    [ [((f, g), fAbove), ((g, f), not fAbove)]
      | FaceOrder f g s <- faceOrders folded,
        s /= Unordered,
        let fAbove = (s == Above) == M.findWithDefault True g (topSideUp folded)
    ]

-- | Whether each face of a folded form lies top side up: its corners run
-- anticlockwise there, as they do on the unfolded sheet.
topSideUp :: Frame -> M.Map FaceId Bool
topSideUp folded = M.fromList (zip (map FaceId [0 ..]) (map anticlockwise (facesVertices folded)))
  where
    anticlockwise ring = area [at v | v <- ring] > 0
    at (VertexId i) = case drop i (verticesCoords folded) of
      (x : y : _) : _ -> (x, y)
      _ -> (0, 0)
    area points = sum [x1 * y2 - x2 * y1 | ((x1, y1), (x2, y2)) <- zip points (drop 1 points ++ take 1 points)]

-- | One of the crane's stackings, before the crease and carried across it.
data Carried = Carried
  { -- | The uncreased crane's folded form wearing this stacking.
    wornBefore :: !Frame,
    -- | The creased crane's folded form wearing what 'carryOrders' wrote,
    -- by the road a caller takes: written onto the creased pattern and
    -- folded.
    wornAfter :: !Frame
  }

-- | Everything the tests read, built once.
data Fixture = Fixture
  { uncreasedCrane :: !Crane,
    creasedCrane :: !Crane,
    -- | Every stacking the uncreased crane has, each carried.
    stackings :: ![Carried]
  }

-- | The crane, its wing creased at rest, and each of its stackings carried
-- across the crease.
--
-- The crease is the one a wing is folded down along: the level line at
-- folded height 1/4, through one wing's four faces and no others
-- ("Senbazuru.Origami.CreaseLayersThroughSpec"). It cuts no face of the
-- tail or the body, so those are the same paper before and after.
load :: IO Fixture
load = do
  bytes <- BS.readFile "examples/crane.fold"
  sheet <- either (fail . show . renderLoadError) (pure . keyFrame) (decodeFile "examples/crane.fold" bytes)
  parent <- right (foldFrameWith sheet)
  creased <- right (creaseLayersThrough AtRest (S.fromList (map FaceId [2, 3, 6, 7])) (V2 0 0.25, V2 2 0.25) Valley parent)
  child <- right (foldFrameWith (creasedPattern creased))
  space <- right (stackingSpace defaultBudget (foldedFrame parent))
  -- The crane's faces fall into groups that can be ordered apart from one
  -- another, and one group has all the freedom, so a stacking is picked by
  -- one number. Every one of them is tried.
  let (count, cutShort) = stateCount space
  carried <-
    traverse
      ( \k -> do
          orders <- right (solveStackingAs defaultBudget [k] (foldedFrame parent))
          let wearing = (foldedFrame parent) {faceOrders = orders}
          written <- right (carryOrders parent {foldedFrame = wearing} child)
          again <- right (foldFrameWith ((creasedPattern creased) {faceOrders = written}))
          pure Carried {wornBefore = wearing, wornAfter = foldedFrame again}
      )
      [0 .. fromInteger count - 1]
  when cutShort (fail "the crane's stackings were not all counted")
  uncreased <- craneOn (foldedPattern parent) parent
  recreased <- craneOn (foldedPattern parent) child
  pure Fixture {uncreasedCrane = uncreased, creasedCrane = recreased, stackings = carried}

spec :: Spec
spec = slow $ beforeAll load $ describe "the crane, its wing creased at rest" $ do
  it "has five stackings, and its tail is tucked in one of them" $ \fixture -> do
    length (craneTail (uncreasedCrane fixture)) `shouldBe` 8
    length (craneTail (creasedCrane fixture)) `shouldBe` 8
    length (facesVertices (foldedPattern (craneFold (creasedCrane fixture)))) `shouldBe` 76
    -- Red if the tuck were read so loosely that every stacking passed, or
    -- so strictly that none did: the tests below would then show nothing.
    map (tucked (uncreasedCrane fixture) . wornBefore) (stackings fixture) `shouldSatisfy` ((== [1, 4]) . counts)

  it "keeps the tail tucked exactly when it was" $ \fixture ->
    -- Each of the five, carried: tucked after the crease if and only if it
    -- was before. Red if a pair between the tail and the body were lost,
    -- which reads as not tucked, or if a carried order came out as a
    -- different one of the five.
    map (tucked (creasedCrane fixture) . wornAfter) (stackings fixture)
      `shouldBe` map (tucked (uncreasedCrane fixture) . wornBefore) (stackings fixture)

  it "leaves every tail face on the side of each body face it was on" $ \fixture -> do
    -- The same question asked of the paper, pair by pair, and with no
    -- allowance for the model lying the other way up: none is needed. Red
    -- if one sign were turned over on the way across, or every sign, or one
    -- pair lost.
    let was c = tailAgainstBody (uncreasedCrane fixture) (wornBefore c)
        is c = tailAgainstBody (creasedCrane fixture) (wornAfter c)
    map is (stackings fixture) `shouldBe` map was (stackings fixture)
    -- And the comparison is of something: each of the eight tail faces
    -- overlaps each of the four body faces, so every stacking orders all
    -- 32 pairs.
    map (length . filter isJust . was) (stackings fixture) `shouldBe` replicate 5 32

  it "comes out turned over, which is why the tuck is not read as above and below" $ \fixture -> do
    -- The header's third point, pinned so that it is met here and not in a
    -- failing test somewhere else. In the tucked stacking the first tail
    -- face is on one side of the first body face before the crease and on
    -- the other after it, in the folded model's own up and down. Red if
    -- folding came to hold the same face still, in which case the header
    -- and 'tucked' can be made simpler.
    let world crane frame = case (craneTail crane, craneBody crane) of
          (t : _, b : _) -> M.lookup (t, b) (aboveIn frame)
          _ -> Nothing
        tuckedOnes = [c | c <- stackings fixture, tucked (uncreasedCrane fixture) (wornBefore c)]
    [(world (uncreasedCrane fixture) (wornBefore c), world (creasedCrane fixture) (wornAfter c)) | c <- tuckedOnes]
      `shouldSatisfy` all (\(a, b) -> isJust a && b == fmap not a)

  it "obeys every rule of the creased crane, whichever stacking it carried" $ \fixture -> do
    -- A rule is a fact any valid layer order of a flat-folded model has to
    -- obey, and the layer solver works them out from the model alone.
    rules <- right (stackingRules (foldedFrame (craneFold (creasedCrane fixture))))
    length rules `shouldSatisfy` (> 7000)
    -- The rules are the creased model's own, worked out without any carried
    -- order. Red if a pair a rule asks about were not carried, or a sign
    -- were wrong.
    [ (length [r | r <- rules, any (`M.notMember` above) (rulePairs r)], length [r | r <- rules, not (ruleHolds (\f g -> M.findWithDefault False (f, g) above) r)])
      | c <- stackings fixture,
        let above = aboveIn (wornAfter c)
      ]
      `shouldBe` replicate 5 (0, 0)

  it "is a stacking the solver also finds, and not the one it finds first" $ \fixture -> do
    let child = foldedFrame (craneFold (creasedCrane fixture))
    first' <- right (solveStacking child)
    -- Why the order is carried and not solved for again: asked afresh, the
    -- solver's answer for the creased crane has the tail outside the body.
    -- Red if the solver came to prefer the tucked stacking, which would
    -- make carrying a convenience here and not a need.
    tucked (creasedCrane fixture) child {faceOrders = first'} `shouldBe` False
    -- And the carried orders are not something new. Each is one of the five
    -- the creased crane has, and the five carried are all five.
    (count, _) <- stateCount <$> right (stackingSpace defaultBudget child)
    count `shouldBe` 5
    fresh <- traverse (\k -> aboveIn . (\orders -> child {faceOrders = orders}) <$> right (solveStackingAs defaultBudget [k] child)) [0 .. fromInteger count - 1]
    [length [() | f <- fresh, f == aboveIn (wornAfter c)] | c <- stackings fixture] `shouldBe` replicate 5 1
    S.size (S.fromList (map (M.toList . aboveIn . wornAfter) (stackings fixture))) `shouldBe` 5
  where
    -- How many are tucked and how many are not.
    counts flags = [length (filter id flags), length (filter not flags)]
