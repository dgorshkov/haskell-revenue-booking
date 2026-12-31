-- | Refusals that happen before a request reaches a handler, in the same form as
-- other problems.
module App.Refusals (refuseLarge, explainRefusals) where

import App.Problem
import Data.Aeson (encode)
import Data.Text (Text)
import Data.Text.Encoding (decodeUtf8Lenient)
import Network.HTTP.Types (Status, status413, statusCode)
import Network.Wai (Middleware, Response, requestMethod, responseLBS, responseStatus)
import Network.Wai.Middleware.RequestSizeLimit

-- | Everything that people type fits in a megabyte many times over.
refuseLarge :: Middleware
refuseLarge = requestSizeLimitMiddleware (setOnLengthExceeded tooLarge (setMaxLengthForRequest limit defaultRequestSizeLimitSettings))
 where
  limit _ = pure (Just 1000000)
  tooLarge _ _ _ respond = respond (refusal status413 "A request can have at most 1 MB.")

-- | Servant leaves these empty.
explainRefusals :: Middleware
explainRefusals app request respond = app request $ \response ->
  let because = respond . refusal (responseStatus response)
   in case statusCode (responseStatus response) of
        405 -> because ("This address cannot be used with " <> decodeUtf8Lenient (requestMethod request) <> ".")
        406 -> because "Answers are always application/json."
        415 -> because "Requests have to be JSON, with the content type application/json."
        _ -> respond response

refusal :: Status -> Text -> Response
refusal status message = responseLBS status jsonHeaders (encode (problem Unreadable message))
