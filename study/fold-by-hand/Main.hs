-- |
-- Module      : Main
-- Description : A throwaway spike: fold a square by hand in a browser, and write the .foldseq as you go.
--
-- Origami is something people do with their hands, and until now senbazuru
-- could only be told what to do in writing. This spike asks whether the two
-- can meet: whether a drag in a browser can become a line of a @.foldseq@
-- source, so that playing with the paper /is/ writing the sequence down.
--
-- __The server keeps the truth; the page only draws and points.__ Every
-- gesture becomes one move of the sequence language, the whole source is run
-- again by the same code @senbazuru run@ uses, and the page is sent what
-- "Senbazuru.Origami.Visible" says can be seen. So a fold the page shows is a
-- fold the runner checked, and a refusal is the runner's own refusal, in its
-- own words. Nothing about paper is worked out twice.
--
-- __A drag is \"bring this point of the paper to that one\".__ That is how
-- people fold: line a corner up with something, then crease. The language
-- already has the move, @fold P to Q@ (Huzita–Hatori operation 2: the fold
-- line is the perpendicular bisector of P and Q). Both points are named on
-- the /sheet/, so the server has to turn a point the pointer touched, which is
-- in the model as seen, back into a point of the sheet. It does that through
-- the face whose paper shows there: each written state carries every vertex's
-- folded position and its place on the sheet (@senbazuru:material_coords@),
-- and a flat-folded face is moved rigidly, so three of its corners fix the
-- map. Dropping off the paper falls back to @fold [A, B] moving P@, with A and
-- B two points of the sheet that lie on the same bisector.
--
-- __The non-obvious thing is snapping.__ The runner refuses a typed point that
-- lies within 1e-3 of a vertex without being on it (owner decision 2), because
-- that is nearly always a slip. A pointer is never exact, so the server snaps
-- every point to a vertex within 0.05, else each coordinate to a simple
-- fraction within 0.012, before it writes it. Snapping is also what makes
-- folding by hand feel right: a corner lands on the corner you aimed for.
--
-- Run it from the repository root with
-- @stack run senbazuru-fold-by-hand@ and open <http://127.0.0.1:8765/>.
-- It listens on the loopback address only.
module Main (main) where

import Control.Concurrent.MVar (MVar, modifyMVar, newMVar, readMVar)
import Control.Exception (evaluate)
import Data.Aeson (FromJSON (..), Value, eitherDecode, encode, object, withObject, (.!=), (.:), (.:?), (.=))
import Data.Aeson.KeyMap qualified as KM
import Data.Aeson.Types (parseMaybe)
import Data.Bifunctor (first)
import Data.ByteString.Lazy qualified as BL
import Data.List (find, minimumBy)
import Data.Map.Strict qualified as M
import Data.Maybe (fromMaybe, isNothing, mapMaybe)
import Data.Ord (comparing)
import Data.Ratio (approxRational, denominator, numerator)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding qualified as TE
import GHC.Clock (getMonotonicTime)
import Network.HTTP.Types (hContentType, status200, status400, status404)
import Network.Wai (Application, Response, pathInfo, requestMethod, responseLBS, strictRequestBody)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort)
import Senbazuru.Explain (explain)
import Senbazuru.Fold.Load (encodeFoldFile)
import Senbazuru.Fold.Types (FaceId (..), FoldFile (..), Frame (..), VertexId (..))
import Senbazuru.Geometry.V3 (V3 (..))
import Senbazuru.Origami.Visible (Region (..), VisibleEdge (..), VisibleForm (..), visibleForm)
import Senbazuru.Sequence.Check (checkSequence)
import Senbazuru.Sequence.Elaborate (elaborate)
import Senbazuru.Sequence.Parse (parseSequence)
import Senbazuru.Sequence.Record (runRefusal)
import Senbazuru.Sequence.Run (defaultRunSettings, runSequence)
import Senbazuru.Sequence.Write (noFileHeader, writeSequence)
import System.Environment (getArgs)
import Text.Read (readMaybe)

-- * The session

-- | One step of the source being written: a name, so that a later @unfold@
-- can point at it, and the one move it holds.
data Step = Step
  { stepName :: !Text,
    stepMove :: !Text,
    -- | The fold step this one unfolds, if it is an unfold.
    stepUnfolds :: !(Maybe Text),
    stepIsFold :: !Bool
  }

-- | Everything the server remembers: the steps so far, what running them
-- gave, and a counter for naming the next step.
data Session = Session
  { sessionSteps :: ![Step],
    sessionFile :: !FoldFile,
    sessionFrame :: !Frame,
    sessionForm :: !VisibleForm,
    sessionCounter :: !Int
  }

-- | The source the steps spell, exactly as a person could have typed it.
sourceOf :: [Step] -> Text
sourceOf steps =
  T.unlines $
    [ "foldseq 1",
      "title \"Folded by hand\"",
      "sheet square"
    ]
      <> [ "step " <> stepName s <> " { " <> stepMove s <> " }" | s <- steps
         ]

-- | Run the steps through the same pipeline as @senbazuru run@ and keep the
-- last state, with what can be seen of it. Any refusal comes back in the
-- runner's own words.
runSteps :: [Step] -> Either Text (FoldFile, Frame, VisibleForm)
runSteps steps = do
  checked <- first explain (parseSequence "by-hand.foldseq" (sourceOf steps) >>= checkSequence)
  done <- first explain (runSequence defaultRunSettings M.empty (elaborate checked))
  maybe (Right ()) (Left . explain) (runRefusal done)
  file <- first explain (writeSequence noFileHeader done)
  let frame = foldl (\_ later -> later) (keyFrame file) (otherFrames file)
  form <- first explain (visibleForm True frame (faceOrders frame))
  pure (file, frame, form)

-- | Add a step, keeping the session as it was if the runner refuses it.
appendStep :: Session -> (Int -> Step) -> Either Text Session
appendStep session makeStep = do
  let n = sessionCounter session + 1
      steps = sessionSteps session <> [makeStep n]
  (file, frame, form) <- runSteps steps
  pure (Session steps file frame form n)

-- * From a pointer to a point of the sheet

type P2 = (Double, Double)

-- | The point of the sheet whose paper shows at a point of the model, if any.
sheetPointAt :: Frame -> VisibleForm -> P2 -> Maybe P2
sheetPointAt frame form p = do
  region <- find (any (insideConvex p . map flat) . regionPieces) (formRegions form)
  sheetMap frame (regionFace region) p
  where
    flat (V3 x y _) = (x, y)

-- | Inside a convex polygon or on its boundary, whichever way round it runs.
insideConvex :: P2 -> [P2] -> Bool
insideConvex p ring = all (>= -1e-12) turns || all (<= 1e-12) turns
  where
    turns = zipWith (\a b -> cross (sub b a) (sub p a)) ring (drop 1 ring <> take 1 ring)

-- | Where a point of the model lies on the sheet, through one face. A flat
-- face is moved rigidly, so the map is affine and three corners that are not
-- in a line fix it; the largest triangle among them is the best conditioned.
sheetMap :: Frame -> FaceId -> P2 -> Maybe P2
sheetMap frame (FaceId f) p = do
  corners <- at (facesVertices frame) f
  materials <- materialCoords frame
  pairs <- traverse (\(VertexId v) -> (,) <$> (at (verticesCoords frame) v >>= two) <*> at materials v) corners
  let triangles = [(a, b, c) | (i, a) <- zip [0 :: Int ..] pairs, (j, b) <- zip [0 ..] pairs, j > i, (k, c) <- zip [0 ..] pairs, k > j]
  ((ma, sa), (mb, sb), (mc, sc)) <- largest triangles
  let det = cross (sub mb ma) (sub mc ma)
      s = cross (sub p ma) (sub mc ma) / det
      t = cross (sub mb ma) (sub p ma) / det
  pure (add sa (add (scale s (sub sb sa)) (scale t (sub sc sa))))
  where
    largest [] = Nothing
    largest ts =
      let best = minimumBy (comparing (negate . area)) ts
       in if area best > 1e-12 then Just best else Nothing
    area ((a, _), (b, _), (c, _)) = abs (cross (sub b a) (sub c a))
    two = \case
      (x : y : _) -> Just (x, y)
      _ -> Nothing

-- | Each vertex's place on the sheet, which every state a run writes carries.
materialCoords :: Frame -> Maybe [P2]
materialCoords frame = do
  value <- KM.lookup "senbazuru:material_coords" (frameExtras frame)
  points <- parseMaybe parseJSON value :: Maybe [[Double]]
  traverse
    ( \case
        [u, v] -> Just (u, v)
        _ -> Nothing
    )
    points

-- | A point of the sheet as the source will spell it: snapped to a vertex
-- within 0.05, else each coordinate to a simple fraction within 0.012, so
-- that it is never the near miss the runner refuses.
snapped :: Frame -> P2 -> (Rational, Rational)
snapped frame p@(u, v) = case [q | q <- fromMaybe [] (materialCoords frame), dist q p < 0.05] of
  [] -> (onGrid u, onGrid v)
  near -> let (qu, qv) = minimumBy (comparing (dist p)) near in (exactly qu, exactly qv)
  where
    exactly x = approxRational x 1e-9
    onGrid x =
      case [r | d <- [2, 3, 4, 6, 8, 12, 16], let r = fromIntegral (round (x * d) :: Integer) / fromIntegral (round d :: Integer), abs (fromRational r - x) < 0.012] of
        r : _ -> clamp r
        [] -> clamp (approxRational x 5e-4)
    clamp r = max 0 (min 1 r)

-- | A point of the sheet in the language's words: a landmark when it is one.
pointText :: (Rational, Rational) -> Text
pointText = \case
  (0, 0) -> "corner south-west"
  (1, 0) -> "corner south-east"
  (1, 1) -> "corner north-east"
  (0, 1) -> "corner north-west"
  (u, v)
    | (u, v) == (1 / 2, 1 / 2) -> "centre"
    | (u, v) == (1 / 2, 0) -> "midpoint of edge south"
    | (u, v) == (1 / 2, 1) -> "midpoint of edge north"
    | (u, v) == (0, 1 / 2) -> "midpoint of edge west"
    | (u, v) == (1, 1 / 2) -> "midpoint of edge east"
    | otherwise -> "(" <> number u <> ", " <> number v <> ")"
  where
    number r
      | denominator r == 1 = tshow (numerator r)
      | otherwise = tshow (numerator r) <> "/" <> tshow (denominator r)

-- * Gestures as moves

-- | A drag, in the model's coordinates as seen.
data Drag = Drag
  { dragFrom :: !P2,
    dragTo :: !P2,
    -- | Fold the paper behind (a mountain as seen) rather than in front.
    dragBehind :: !Bool,
    dragAllLayers :: !Bool,
    -- | Crease and open again, rather than fold.
    dragPrecrease :: !Bool
  }

instance FromJSON Drag where
  parseJSON = withObject "drag" $ \o -> do
    (fx, fy) <- pair =<< o .: "from"
    (tx, ty) <- pair =<< o .: "to"
    Drag (fx, fy) (tx, ty) <$> o .: "behind" <*> o .: "allLayers" <*> o .:? "precrease" .!= False
    where
      pair = \case
        [x, y] -> pure (x, y)
        _ -> fail "a point is [x, y]"

-- | The move a drag means: @fold P to Q@ when it ends on the paper, else
-- @fold [A, B] moving P@ along the same bisector.
moveFor :: Session -> Drag -> Either Text Text
moveFor session drag = do
  p <- maybe (Left "Start the drag on the paper.") Right (sheetPointAt frame form (dragFrom drag))
  let verb = if dragPrecrease drag then "pre-crease " else "fold "
      sense = if dragBehind drag then "behind" else "in front"
      -- A pre-crease takes no layers clause: it opens again, whatever it creased.
      layers = if dragAllLayers drag && not (dragPrecrease drag) then " all layers" else ""
      fromP = pointText (snapped frame p)
  case sheetPointAt frame form (dragTo drag) of
    Just q | snapped frame q /= snapped frame p -> Right (verb <> sense <> " " <> fromP <> " to " <> pointText (snapped frame q) <> layers)
    _ -> do
      (a, b) <- across
      Right (verb <> sense <> " [" <> a <> ", " <> b <> "]" <> layers <> " moving " <> fromP)
  where
    frame = sessionFrame session
    form = sessionForm session
    -- Two points of the sheet on the bisector of the drag, a little in from
    -- where the line leaves the paper.
    across =
      let (fx, fy) = dragFrom drag
          (tx, ty) = dragTo drag
          mid = ((fx + tx) / 2, (fy + ty) / 2)
          len = dist (fx, fy) (tx, ty)
          dir = (-(ty - fy) / len, (tx - fx) / len)
          hits = mapMaybe (\t -> sheetPointAt frame form (add mid (scale t dir))) [-3, -2.995 .. 3]
          inset = length hits `div` 20
       in case drop inset (take (length hits - inset) hits) of
            first' : rest@(_ : _) | len > 1e-6 -> Right (pointText (exact first'), pointText (exact (foldl (\_ x -> x) first' rest)))
            _ -> Left "That fold line does not cross the paper."
    exact = snapped frame

-- * HTTP

main :: IO ()
main = do
  args <- getArgs
  let port = case args of
        [p] | Just n <- readMaybe p -> n
        _ -> 8765
      page = "study/fold-by-hand/index.html"
  session <- case runSteps [] of
    Left err -> fail (T.unpack err)
    Right (file, frame, form) -> newMVar (Session [] file frame form 0)
  putStrLn ("Folding by hand at http://127.0.0.1:" <> show port <> "/")
  runSettings (setHost "127.0.0.1" (setPort port defaultSettings)) (app page session)

app :: FilePath -> MVar Session -> Application
app page var req respond = case (requestMethod req, pathInfo req) of
  ("GET", []) -> BL.readFile page >>= respond . responseLBS status200 [(hContentType, "text/html; charset=utf-8")]
  ("GET", ["api", "state"]) -> readMVar var >>= respond . stateResponse Nothing 0
  ("GET", ["api", "source.foldseq"]) -> readMVar var >>= respond . plain . BL.fromStrict . TE.encodeUtf8 . sourceOf . sessionSteps
  ("GET", ["api", "folded.fold"]) -> do
    session <- readMVar var
    respond $ case encodeFoldFile (sessionFile session) of
      Left err -> responseLBS status400 [] (BL.fromStrict (TE.encodeUtf8 (explain err)))
      Right bytes -> responseLBS status200 [(hContentType, "application/json")] (BL.fromStrict bytes)
  ("POST", ["api", "try"]) -> withDrag $ \drag -> do
    -- A preview: what the fold would give, run but not kept.
    session <- readMVar var
    timed $ case moveFor session drag of
      Left err -> Left (err, Nothing)
      Right move -> case appendStep session (\n -> Step (name n) move Nothing (not (dragPrecrease drag))) of
        Left err -> Left (err, Just move)
        Right next -> Right (next, move)
  ("POST", ["api", "fold"]) -> withDrag $ \drag -> change $ \session -> do
    move <- moveFor session drag
    appendStep session (\n -> Step (name n) move Nothing (not (dragPrecrease drag)))
  ("POST", ["api", "undo"]) -> change $ \session -> case sessionSteps session of
    [] -> Left "Nothing to undo."
    steps -> do
      let kept = take (length steps - 1) steps
      (file, frame, form) <- runSteps kept
      pure session {sessionSteps = kept, sessionFile = file, sessionFrame = frame, sessionForm = form}
  ("POST", ["api", "unfold"]) -> change $ \session ->
    let undone = mapMaybe stepUnfolds (sessionSteps session)
     in case [stepName s | s <- reverse (sessionSteps session), stepIsFold s, stepName s `notElem` undone] of
          [] -> Left "No fold left to unfold."
          target : _ -> appendStep session (\n -> Step (name n) ("unfold " <> target) (Just target) False)
  ("POST", ["api", "turn"]) -> change $ \session -> appendStep session (\n -> Step (name n) "turn over left-right" Nothing False)
  ("POST", ["api", "rotate"]) -> change $ \session -> appendStep session (\n -> Step (name n) "rotate 2/8 turn anticlockwise" Nothing False)
  ("POST", ["api", "reset"]) -> change $ \_ -> do
    (file, frame, form) <- runSteps []
    pure (Session [] file frame form 0)
  _ -> respond (responseLBS status404 [] "not found")
  where
    name n = "s" <> tshow n
    plain = responseLBS status200 [(hContentType, "text/plain; charset=utf-8")]
    withDrag k =
      strictRequestBody req >>= \body -> case eitherDecode body of
        Left err -> respond (responseLBS status400 [] (BL.fromStrict (TE.encodeUtf8 (T.pack err))))
        Right drag -> k drag
    -- Run a change; keep the old session, and say why, if it is refused.
    change f = do
      started <- getMonotonicTime
      (session, refusal) <- modifyMVar var $ \old -> case f old of
        Left err -> pure (old, (old, Just err))
        Right new -> pure (new, (new, Nothing))
      reply (stateValue refusal) started session
    timed result = do
      started <- getMonotonicTime
      case result of
        Left (err, move) -> do
          session <- readMVar var
          reply (\ms s -> stateValue (Just err) ms s <> ["move" .= move]) started session
        Right (next, move) -> reply (\ms s -> stateValue Nothing ms s <> ["move" .= move, "preview" .= True]) started next
    -- The run is lazy, so the clock stops only once the reply is encoded:
    -- the time is the run's and the drawing's, not the network's.
    reply fields started session = do
      _ <- evaluate (BL.length (encode (object (fields 0 session))))
      ended <- getMonotonicTime
      respond (json (fields ((ended - started) * 1000) session))

stateResponse :: Maybe Text -> Double -> Session -> Response
stateResponse refusal ms session = json (stateValue refusal ms session)

stateValue :: Maybe Text -> Double -> Session -> [(KM.Key, Value)]
stateValue refusal ms session =
  [ "ok" .= isNothing refusal,
    "error" .= refusal,
    "ms" .= ms,
    "source" .= sourceOf (sessionSteps session),
    "steps" .= length (sessionSteps session),
    "regions" .= map region (formRegions (sessionForm session)),
    "edges" .= map edge (formEdges (sessionForm session))
  ]
  where
    region r = object ["face" .= unFaceId (regionFace r), "top" .= regionTopSide r, "pieces" .= map (map xy) (regionPieces r)]
    edge e = object ["kind" .= visibleAssignment e, "from" .= xy (visibleFrom e), "to" .= xy (visibleTo e)]
    xy (V3 x y _) = [x, y]

json :: [(KM.Key, Value)] -> Response
json = responseLBS status200 [(hContentType, "application/json")] . encode . object

-- * Small things

at :: [a] -> Int -> Maybe a
at xs i
  | i < 0 = Nothing
  | otherwise = case drop i xs of
      x : _ -> Just x
      [] -> Nothing

sub, add :: P2 -> P2 -> P2
sub (a, b) (c, d) = (a - c, b - d)
add (a, b) (c, d) = (a + c, b + d)

scale :: Double -> P2 -> P2
scale k (a, b) = (k * a, k * b)

cross :: P2 -> P2 -> Double
cross (a, b) (c, d) = a * d - b * c

dist :: P2 -> P2 -> Double
dist p q = let (dx, dy) = sub p q in sqrt (dx * dx + dy * dy)

tshow :: (Show a) => a -> Text
tshow = T.pack . show
