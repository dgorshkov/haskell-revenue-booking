-- | What a person can do with an invoice.
module Booking.Invoice.Action
  ( Action (..)
  , possibleActions
  ) where

import Booking.Invoice
import Booking.Json
import Data.Aeson (ToJSON)
import Data.Maybe (isJust)
import GHC.Generics (Generic)

-- | Something a person can do with an invoice.
data Action = ChangeTerms | SendInvoice | DropChange | TakePayment | CreditCustomer | CancelInvoice
  deriving stock (Eq, Show, Enum, Bounded, Generic)
  deriving (ToJSON) via Plain Action

-- | What makes sense now. The details of a request can still be refused.
possibleActions :: Invoice -> [Action]
possibleActions = \case
  Draft _ -> [ChangeTerms, SendInvoice]
  Issued invoice ->
    [ChangeTerms]
      <> (if isJust invoice.pendingEdit then [SendInvoice, DropChange] else [])
      <> (if outstanding invoice > mempty then [TakePayment, CreditCustomer] else [])
      <> [CancelInvoice | paidOrCredited invoice == mempty]
  Void _ -> []
