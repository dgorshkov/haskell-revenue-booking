-- | JSON in request bodies, without the one character that Postgres cannot store.
module App.StorableJson (StorableJson) where

import Data.Aeson
import Data.Aeson.Types (parseEither)
import Data.Text qualified as Text
import Servant (Accept (..), JSON, MimeUnrender (..), Proxy (..))

data StorableJson

instance Accept StorableJson where
  contentTypes _ = contentTypes (Proxy @JSON)

instance (FromJSON a) => MimeUnrender StorableJson a where
  mimeUnrender _ body = do
    value <- eitherDecode body
    if storable value
      then parseEither parseJSON value
      else Left "Text cannot contain the null character (U+0000)."

storable :: Value -> Bool
storable = \case
  String text -> Text.all (/= '\0') text
  Array values -> all storable values
  Object fields -> all storable fields
  _ -> True
