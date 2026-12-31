-- | Refusals that happen before a request reaches a handler.
module App.Refusals (refuseLarge) where

import App.Problem
import Data.Aeson (encode)
import Network.HTTP.Types (status413)
import Network.Wai (Middleware, responseLBS)
import Network.Wai.Middleware.RequestSizeLimit

-- | Everything that people type fits in a megabyte many times over.
refuseLarge :: Middleware
refuseLarge = requestSizeLimitMiddleware (setOnLengthExceeded tooLarge (setMaxLengthForRequest limit defaultRequestSizeLimitSettings))
 where
  limit _ = pure (Just 1000000)
  tooLarge _ _ _ respond =
    respond (responseLBS status413 jsonHeaders (encode (problem Unreadable "A request can have at most 1 MB.")))
