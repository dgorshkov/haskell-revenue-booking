module RulesSpec (spec) where

import Booking.Rules
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Time (Day)
import Support
import Test.Hspec

spec :: RuleBook -> Spec
spec ruleBook = do
  it "covers the US from 2019 to 2027" $
    yearsCovered ruleBook us `shouldBe` [2019 .. 2027]

  it "has the cash-method limit the IRS published for each year" $
    [limitFor y | y <- [2019 .. 2027]]
      `shouldBe` [Right (Just (dollars (n * 1000000))) | n <- [26, 26, 26, 27, 29, 30, 31, 32, 33]]

  it "has the rest of an increase count at once from 2021, when a company goes back to cash" $
    [isJust . (.restDueOnReturnToCash) <$> r.income.methodChange | y <- [2019 .. 2027], Right r <- [rulesFor ruleBook us y]]
      `shouldBe` map (Just . (>= 2021)) [2019 .. 2027 :: Int]

  it "refuses a year without rules instead of using a neighbour" $
    (() <$ rulesFor ruleBook us 2031) `shouldBe` Left (NoRulesFor us 2031)

  it "refuses a jurisdiction without rules" $
    (() <$ rulesFor ruleBook (Jurisdiction "XX") 2025) `shouldBe` Left (NoRulesFor (Jurisdiction "XX") 2025)

  describe "building a rule book" $ do
    it "rejects two rule sets for the same year" $
      withRules 2024 $ \r -> (() <$ makeRuleBook [r, r]) `shouldBe` Left (TwoRuleSetsFor us 2024)

    it "rejects a gap between tax periods" $
      rejectsPeriods [((2024, 1, 1), (2024, 5, 31)), ((2024, 7, 1), (2024, 12, 31))]

    it "rejects overlapping tax periods" $
      rejectsPeriods [((2024, 1, 1), (2024, 7, 1)), ((2024, 7, 1), (2024, 12, 31))]

    it "rejects tax periods that leave the year" $
      rejectsPeriods [((2024, 1, 1), (2025, 1, 31))]

    it "rejects the same tax twice for one place and product" $
      withRules 2025 $ \r -> do
        let with rules = () <$ makeRuleBook [r {salesTax = rules}]
        with [taxRule "Federal" 500, taxRule "Provincial" 700] `shouldBe` Right ()
        with [taxRule "Federal" 500, taxRule "Federal" 700]
          `shouldBe` Left (SameTaxTwice 2025 (Region "CA") software "Federal")

    it "accepts periods that cover the year exactly" $
      withRules 2024 $ \r ->
        (() <$ makeRuleBook [withPeriods [((2024, 1, 1), (2024, 6, 30)), ((2024, 7, 1), (2024, 12, 31))] r])
          `shouldBe` Right ()

    it "rejects a file whose name and contents disagree" $
      withRules 2024 $ \r -> do
        checkFileName "US" "2024.json" r `shouldBe` Right ()
        checkFileName "US" "2023.json" r `shouldBe` Left (FileNameMismatch "US/2023.json")
        checkFileName "CA" "2024.json" r `shouldBe` Left (FileNameMismatch "CA/2024.json")
 where
  limitFor y = do
    r <- rulesFor ruleBook us y
    pure $ case Map.lookup Corporation r.income.cashMethod of
      Just (UpTo test) -> Just test.limit
      _ -> Nothing

  withRules y check = either (expectationFailure . show) check (rulesFor ruleBook us y)

  rejectsPeriods ps = withRules 2024 $ \r ->
    (() <$ makeRuleBook [withPeriods ps r])
      `shouldBe` Left (RatesDoNotCoverYear 2024 (Region "CA") (Category "software"))

withPeriods :: [((Integer, Int, Int), (Integer, Int, Int))] -> RuleSet -> RuleSet
withPeriods ps r = r {salesTax = [t {rates = [RatePeriod (date a) (date b) 0 | (a, b) <- ps]} | t <- take 1 r.salesTax]}

date :: (Integer, Int, Int) -> Day
date (y, m, d) = day y m d
