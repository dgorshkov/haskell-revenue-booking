-- | Shorthand and generators shared by the specs.
module Gen (dollars) where

import Booking.Money

dollars :: Integer -> Money
dollars n = Money (n * 100)
