-- | Shorthand and generators shared by the specs.
module Gen
  ( dollars
  , us
  ) where

import Booking.Money
import Booking.Rules

dollars :: Integer -> Money
dollars n = Money (n * 100)

us :: Jurisdiction
us = Jurisdiction "US"
