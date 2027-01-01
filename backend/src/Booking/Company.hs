-- | The company whose books we keep, and the choices it has made.
module Booking.Company
  ( Company (..)
  , Basis (..)
  , Prepayments (..)
  , CompanyError (..)
  , checkCompany
  ) where

import Booking.Json
import Booking.Rules
import Booking.TextLimits
import Control.Monad (void, when)
import Data.Aeson (FromJSON, ToJSON)
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)
import Web.HttpApiData (FromHttpApiData (..))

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

-- | What the company does with money that arrives before the work is done. How
-- long that income may wait is up to the rules.
data Prepayments = IncludeOnReceipt | Defer
  deriving stock (Eq, Show, Generic, Enum, Bounded)
  deriving (ToJSON, FromJSON) via Plain Prepayments

data Basis = CashBasis | AccrualBasis
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Basis

-- | Written @cash@ or @accrual@ in a URL.
instance FromHttpApiData Basis where
  parseUrlPiece = \case
    "cash" -> Right CashBasis
    "accrual" -> Right AccrualBasis
    other -> Left ("expected cash or accrual, not " <> other)

data CompanyError = NameMissing | CompanyTextTooLong Int | NoRulesToStartWith RuleError
  deriving stock (Eq, Show)

checkCompany :: RuleBook -> Company -> Either CompanyError ()
checkCompany ruleBook company = do
  when (blank company.name) $ Left NameMissing
  when (isTooLong company.name || isTooLong company.about) $ Left (CompanyTextTooLong maxTextLength)
  first NoRulesToStartWith (void (rulesFor ruleBook company.jurisdiction company.startedIn))
