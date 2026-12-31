-- | What people type: names, descriptions and reasons.
module Booking.Texts (blank, tooLong, mostCharacters) where

import Data.Text (Text)
import Data.Text qualified as Text

-- | Nothing, or only spaces.
blank :: Text -> Bool
blank = Text.null . Text.strip

tooLong :: Text -> Bool
tooLong text = Text.compareLength text mostCharacters == GT

mostCharacters :: Int
mostCharacters = 500
