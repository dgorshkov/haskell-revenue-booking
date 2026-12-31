-- | The company whose books we keep, and the choices it has made.
module Booking.Company
  ( Company (..)
  , Basis (..)
  , CompanyError (..)
  , checkCompany
  ) where

import Booking.Json
import Booking.Recognition (Prepayments)
import Booking.Rules
import Control.Monad (void, when)
import Data.Aeson (FromJSON, ToJSON)
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data Company = Company
  { name :: Text
  , about :: Text
  , jurisdiction :: Jurisdiction
  , kind :: EntityKind
  , startedIn :: Year
  , wants :: Basis
  -- ^ The method it would like to use. The rules may not allow it.
  , prepayments :: Prepayments
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Company

data Basis = CashBasis | AccrualBasis
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Basis

data CompanyError = NameMissing | NoRulesToStartWith RuleError
  deriving stock (Eq, Show)

checkCompany :: RuleBook -> Company -> Either CompanyError ()
checkCompany book company = do
  when (Text.null (Text.strip company.name)) $ Left NameMissing
  first NoRulesToStartWith (void (rulesFor book company.jurisdiction company.startedIn))
