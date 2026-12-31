module CompanySpec (spec) where

import Booking.Company
import Booking.Rules (EntityKind (..), RuleBook, RuleError (..))
import Data.Text qualified as Text
import Gen
import Test.Hspec

spec :: RuleBook -> Spec
spec book = do
  it "accepts a company that starts in a year with rules" $
    checkCompany book company `shouldBe` Right ()
  it "needs a name" $
    checkCompany book company {name = "  "} `shouldBe` Left NameMissing
  it "has texts within limits" $ do
    checkCompany book company {name = Text.replicate 501 "x"} `shouldBe` Left (CompanyTextTooLong 500)
    checkCompany book company {about = Text.replicate 501 "x"} `shouldBe` Left (CompanyTextTooLong 500)
  it "needs rules for its first year" $
    checkCompany book company {startedIn = 2018} `shouldBe` Left (NoRulesToStartWith (NoRulesFor us 2018))
 where
  company =
    Company
      { name = "Studio"
      , about = ""
      , jurisdiction = us
      , kind = Corporation
      , startedIn = 2019
      , wants = CashBasis
      , prepayments = Defer
      }
