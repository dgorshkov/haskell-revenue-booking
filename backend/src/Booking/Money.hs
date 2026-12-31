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
minus = error "not written yet"

-- | A share of an amount, rounded to the nearest cent, halves away from zero.
share :: Rational -> Money -> Money
share = error "not written yet"

-- | Split an amount into equal parts. Any cents left over go to the last part.
spreadEvenly :: Int -> Money -> [Money]
spreadEvenly = error "not written yet"

-- | One amount as a proportion of another. A proportion of nothing is all of it.
ratioOf :: Money -> Money -> Rational
ratioOf = error "not written yet"
