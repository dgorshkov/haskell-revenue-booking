module Main (main) where

import MoneySpec qualified
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "Money" MoneySpec.spec
