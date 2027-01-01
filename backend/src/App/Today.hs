-- | What day it is, as far as a server can know.
module App.Today (earliestToday, latestToday) where

import Data.Time (Day, UTCTime (utctDay), addUTCTime)

-- | It is not the same day everywhere on earth. An invoice is overdue only when the
-- day it was due is over everywhere, and a date is in the future only when that day
-- has not begun anywhere.
earliestToday, latestToday :: UTCTime -> Day
earliestToday = utctDay . addUTCTime (-12 * 60 * 60)
latestToday = utctDay . addUTCTime (14 * 60 * 60)
