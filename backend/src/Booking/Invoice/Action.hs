-- | What a person can do with an invoice.
module Booking.Invoice.Action
  ( Action (..)
  , possibleActions
  ) where

import Booking.Invoice (Invoice, outstanding, paidOrCredited)
import Booking.Invoice qualified as Invoice
import Booking.Json
import Data.Aeson (ToJSON)
import Data.Maybe (isJust)
import GHC.Generics (Generic)

-- | The names are those of the commands. 'Edit' is also saving a draft, and 'Issue' is
-- also reissuing.
data Action = Edit | Issue | DiscardEdit | RecordPayment | IssueCreditNote | VoidInvoice
  deriving stock (Eq, Show, Enum, Bounded, Generic)
  deriving (ToJSON) via Plain Action

-- | What makes sense now. The details of a request can still be refused.
possibleActions :: Invoice -> [Action]
possibleActions = \case
  Invoice.Draft _ -> [Edit, Issue]
  Invoice.Issued invoice ->
    [Edit]
      <> (if isJust invoice.pendingEdit then [Issue, DiscardEdit] else [])
      <> (if outstanding invoice > mempty then [RecordPayment, IssueCreditNote] else [])
      <> [VoidInvoice | paidOrCredited invoice == mempty]
  Invoice.Void _ -> []
