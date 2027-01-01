-- | What people type: names, descriptions and reasons.
module Booking.TextLimits (blank, isTooLong, maxTextLength) where

import Data.Text (Text)
import Data.Text qualified as Text

-- | Nothing, or only spaces.
blank :: Text -> Bool
blank = Text.null . Text.strip

isTooLong :: Text -> Bool
isTooLong text = Text.compareLength text maxTextLength == GT

maxTextLength :: Int
maxTextLength = 500
