module CompanySpec (spec) where

import Booking.Company
import Booking.Rules (RuleBook, RuleError (..))
import Data.Text qualified as Text
import Support
import Test.Hspec

spec :: RuleBook -> Spec
spec ruleBook = do
  it "accepts a company that starts in a year with rules" $
    checkCompany ruleBook testCompany `shouldBe` Right ()
  it "needs a name" $
    checkCompany ruleBook testCompany {name = "  "} `shouldBe` Left NameMissing
  it "has texts within limits" $ do
    checkCompany ruleBook testCompany {name = Text.replicate 501 "x"} `shouldBe` Left (CompanyTextTooLong 500)
    checkCompany ruleBook testCompany {about = Text.replicate 501 "x"} `shouldBe` Left (CompanyTextTooLong 500)
  it "needs rules for its first year" $
    checkCompany ruleBook testCompany {startedIn = 2018} `shouldBe` Left (NoRulesToStartWith (NoRulesFor us 2018))
