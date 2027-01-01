module MoneySpec (spec) where

import Booking.Money
import Support
import Test.Hspec
import Test.QuickCheck

spec :: Spec
spec = do
  it "adds and subtracts" $
    (dollars 5 <> Money 25) `minus` dollars 1 `shouldBe` Money 425

  it "rounds a share to the nearest cent, halves away from zero" $ do
    share (1 / 2) (Money 101) `shouldBe` Money 51
    share (1 / 2) (Money (-101)) `shouldBe` Money (-51)
    share (1 / 3) (Money 100) `shouldBe` Money 33

  it "puts leftover cents in the last part of a spread" $
    spreadEvenly 4 (Money 102) `shouldBe` map Money [25, 25, 25, 27]

  it "never loses a cent when spreading" $
    property $ \(Positive n) c ->
      mconcat (spreadEvenly n (Money c)) === Money c

  it "treats a proportion of nothing as all of it" $
    ratioOf mempty mempty `shouldBe` 1
