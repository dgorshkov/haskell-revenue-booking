{-# LANGUAGE PatternSynonyms #-}

-- | Months and years.
module Booking.Calendar
  ( yearOf
  , yearStart
  , yearEnd
  , monthOf
  , monthStart
  , monthEnd
  , lastMonthEnd
  ) where

import Data.Time (Day, addDays, fromGregorian)
import Data.Time.Calendar (DayPeriod (periodLastDay), Year, pattern YearMonthDay)
import Data.Time.Calendar.Month (pattern YearMonth)

yearOf :: Day -> Year
yearOf (YearMonthDay y _ _) = y

yearStart, yearEnd :: Year -> Day
yearStart y = fromGregorian y 1 1
yearEnd y = fromGregorian y 12 31

monthOf :: Day -> Int
monthOf (YearMonthDay _ m _) = m

monthStart, monthEnd :: Day -> Day
monthStart (YearMonthDay y m _) = YearMonthDay y m 1
monthEnd (YearMonthDay y m _) = periodLastDay (YearMonth y m)

-- | The latest month end up to and including this day.
lastMonthEnd :: Day -> Day
lastMonthEnd day
  | day == monthEnd day = day
  | otherwise = addDays (-1) (monthStart day)
