-- | Reads the rule book from disk.
module Booking.RuleFiles (loadRuleBook) where

import Booking.Rules
import Control.Monad (filterM, forM)
import Data.Aeson (eitherDecodeFileStrict)
import Data.Bifunctor (first)
import System.Directory (doesDirectoryExist, listDirectory)
import System.FilePath (takeExtension, (</>))

-- | Load @\<root\>/\<jurisdiction\>/\<year\>.json@. The first problem found is returned,
-- with the file it was found in where there is one.
loadRuleBook :: FilePath -> IO (Either String RuleBook)
loadRuleBook root = do
  folders <- filterM (doesDirectoryExist . (root </>)) =<< listDirectory root
  sets <- forM folders $ \folder -> do
    files <- filter ((== ".json") . takeExtension) <$> listDirectory (root </> folder)
    forM files $ \file -> do
      let path = root </> folder </> file
      decoded <- eitherDecodeFileStrict path
      pure $ first ((path <> ": ") <>) $ do
        rules <- decoded
        first show (checkFileName folder file rules)
        pure rules
  pure $ sequence (concat sets) >>= first show . makeRuleBook
