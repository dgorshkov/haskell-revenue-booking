{-# LANGUAGE UndecidableInstances #-}

-- | One place that decides how our types look as JSON.
module Booking.Json
  ( Plain (..)
  , Tagged (..)
  , plainOptions
  , taggedOptions
  ) where

import Data.Aeson
import Data.Aeson.Types (Parser)
import GHC.Generics (Generic, Rep)

-- | Records, and enumerations written as plain strings. An unknown field is an
-- error, so a typing mistake in a rule file is caught when it is loaded.
newtype Plain a = Plain a

-- | Choices with contents: @{"type": "UpTo", "value": {...}}@.
newtype Tagged a = Tagged a

plainOptions :: Options
plainOptions = defaultOptions {rejectUnknownFields = True}

taggedOptions :: Options
taggedOptions =
  defaultOptions
    { sumEncoding = TaggedObject {tagFieldName = "type", contentsFieldName = "value"}
    , allNullaryToStringTag = False
    , tagSingleConstructors = True
    }

instance (Generic a, GToJSON' Value Zero (Rep a)) => ToJSON (Plain a) where
  toJSON (Plain a) = genericToJSON plainOptions a

instance (Generic a, GFromJSON Zero (Rep a)) => FromJSON (Plain a) where
  parseJSON v = Plain <$> (genericParseJSON plainOptions v :: Parser a)

instance (Generic a, GToJSON' Value Zero (Rep a)) => ToJSON (Tagged a) where
  toJSON (Tagged a) = genericToJSON taggedOptions a

instance (Generic a, GFromJSON Zero (Rep a)) => FromJSON (Tagged a) where
  parseJSON v = Tagged <$> (genericParseJSON taggedOptions v :: Parser a)
