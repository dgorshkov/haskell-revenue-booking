module RulesSpec (spec) where

import Booking.Money
import Booking.Rules
import Data.Map.Strict qualified as Map
import Data.Time (Day, fromGregorian)
import Gen
import Test.Hspec

spec :: RuleBook -> Spec
spec book = do
  it "covers the US from 2019 to 2027" $
    yearsCovered book us `shouldBe` [2019 .. 2027]

  it "has the cash-method limit the IRS published for each year" $
    [limitFor y | y <- [2019 .. 2027]]
      `shouldBe` [Right (Just (dollars (n * 1000000))) | n <- [26, 26, 26, 27, 29, 30, 31, 32, 33]]

  it "refuses a year without rules instead of using a neighbour" $
    (() <$ rulesFor book us 2031) `shouldBe` Left (NoRulesFor us 2031)

  it "refuses a jurisdiction without rules" $
    (() <$ rulesFor book (Jurisdiction "CA") 2025) `shouldBe` Left (NoRulesFor (Jurisdiction "CA") 2025)

  describe "building a rule book" $ do
    it "rejects two rule sets for the same year" $
      withRules 2024 $ \r -> (() <$ ruleBook [r, r]) `shouldBe` Left (TwoRuleSetsFor us 2024)

    it "rejects a gap between tax periods" $
      rejectsPeriods [((2024, 1, 1), (2024, 5, 31)), ((2024, 7, 1), (2024, 12, 31))]

    it "rejects overlapping tax periods" $
      rejectsPeriods [((2024, 1, 1), (2024, 7, 1)), ((2024, 7, 1), (2024, 12, 31))]

    it "rejects tax periods that leave the year" $
      rejectsPeriods [((2024, 1, 1), (2025, 1, 31))]

    it "accepts periods that cover the year exactly" $
      withRules 2024 $ \r ->
        (() <$ ruleBook [withPeriods [((2024, 1, 1), (2024, 6, 30)), ((2024, 7, 1), (2024, 12, 31))] r])
          `shouldBe` Right ()

    it "rejects a file whose name and contents disagree" $
      withRules 2024 $ \r -> do
        checkFileName "US" "2024.json" r `shouldBe` Right ()
        checkFileName "US" "2023.json" r `shouldBe` Left (FileNameMismatch "US/2023.json")
        checkFileName "CA" "2024.json" r `shouldBe` Left (FileNameMismatch "CA/2024.json")
 where
  limitFor y = do
    r <- rulesFor book us y
    pure $ case Map.lookup Corporation r.income.cashMethod of
      Just (UpTo test) -> Just test.limit
      _ -> Nothing

  withRules y check = either (expectationFailure . show) check (rulesFor book us y)

  rejectsPeriods ps = withRules 2024 $ \r -> 
    (() <$ ruleBook [withPeriods ps r])
      `shouldBe` Left (RatesDoNotCoverYear 2024 (Region "CA") (Category "software"))

withPeriods :: [((Integer, Int, Int), (Integer, Int, Int))] -> RuleSet -> RuleSet
withPeriods ps r = r {salesTax = [t {rates = [RatePeriod (day a) (day b) 0 | (a, b) <- ps]} | t <- take 1 r.salesTax]}

day :: (Integer, Int, Int) -> Day
day (y, m, d) = fromGregorian y m d
