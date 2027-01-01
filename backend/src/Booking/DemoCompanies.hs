-- | The companies an empty database starts with.
module Booking.DemoCompanies (demoCompanies) where

import Booking.Company
import Booking.Money
import Booking.Rules
import Booking.Samples
import Data.Time.Calendar (Year)

-- | Four companies that show what the rules do, with a sample for each year up to
-- and including this one.
demoCompanies :: Year -> [(Company, [SampleYear])]
demoCompanies thisYear =
  [ demo 100 studio Projects 30 [180, 150, 210, 260, 300, 340, 390, 430]
  , demo 200 software Subscriptions 40 [600, 900, 1400, 1900, 2600, 3200, 3900, 4700]
  , demo 300 growing ProjectsAndSubscriptions 50 [5000, 9000, 16000, 28000, 36000, 46000, 55000, 63000]
  , demo 400 canadian LongSubscriptions 40 [500, 800, 1200, 1700, 2300, 2900, 3500, 4200]
  ]
 where
  demo seeds company business invoices thousands =
    ( company
    , [ SampleYear {year, business, netTotal = Money (n * 100000), invoices, seed = seeds + fromInteger year}
      | (year, n) <- zip [company.startedIn .. thisYear] thousands
      ]
    )

  studio =
    Company
      { name = "Fernhill Design"
      , about = "A small studio. Counts income when the money arrives."
      , jurisdiction = Jurisdiction "US"
      , kind = Corporation
      , startedIn = 2019
      , wants = CashBasis
      , prepayments = Defer
      }
  software =
    studio
      { name = "Plainsail Software"
      , about = "Sells yearly plans paid up front. Uses accrual and defers what it has not earned."
      , wants = AccrualBasis
      }
  growing =
    studio
      { name = "Quickstep Systems"
      , about = "Wants the cash method, but outgrows the limit."
      }
  canadian =
    studio
      { name = "Tamarack Software"
      , about = "Sells plans of up to three years, paid up front. Wants the cash method, which Canada does not allow."
      , jurisdiction = Jurisdiction "CA"
      }
