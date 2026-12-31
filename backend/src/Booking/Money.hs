-- | Amounts of money in whole cents.
--
-- There is deliberately no 'Num' instance: adding two amounts makes sense,
-- multiplying them does not.
module Booking.Money
  ( Money (..)
  , minus
  , share
  , spreadEvenly
  , ratioOf
  ) where

import Data.Aeson (FromJSON, ToJSON)

newtype Money = Money {cents :: Integer}
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

instance Semigroup Money where
  Money a <> Money b = Money (a + b)

instance Monoid Money where
  mempty = Money 0

minus :: Money -> Money -> Money
minus (Money a) (Money b) = Money (a - b)

-- | A share of an amount, rounded to the nearest cent, halves away from zero.
share :: Rational -> Money -> Money
share ratio (Money c)
  | exact < 0 = Money (negate (halfUp (negate exact)))
  | otherwise = Money (halfUp exact)
 where
  exact = ratio * fromInteger c
  halfUp x = floor (x + 1 / 2)

-- | Split an amount into equal parts. Any cents left over go to the last part.
spreadEvenly :: Int -> Money -> [Money]
spreadEvenly parts (Money c)
  | parts <= 1 = [Money c]
  | otherwise = replicate (parts - 1) (Money each) <> [Money (c - each * fromIntegral (parts - 1))]
 where
  each = c `quot` fromIntegral parts

-- | One amount as a proportion of another. A proportion of nothing is all of it.
ratioOf :: Money -> Money -> Rational
ratioOf (Money part) (Money whole)
  | whole == 0 = 1
  | otherwise = fromInteger part / fromInteger whole
