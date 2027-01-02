module InvoiceSpec (spec) where

import Booking.Invoice
import Booking.Invoice.Action (possibleActions)
import Booking.Invoice.Action qualified as Action
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.Json ()
import Booking.Money
import Booking.Rules
import Data.Aeson (Value, eitherDecode, eitherDecodeFileStrict, encode, object, toJSON, withObject, (.:), (.=))
import Data.Aeson.Types (parseEither)
import Data.Either (isRight)
import Data.List (sort)
import Data.List.NonEmpty (NonEmpty (..))
import Data.Proxy (Proxy (..))
import Data.Text (Text)
import Data.Text qualified as Text
import GHC.Generics
import GHC.TypeLits (KnownSymbol, symbolVal)
import Gen
import Support
import Test.Hspec
import Test.QuickCheck hiding (replay)

spec :: Spec
spec = do
  describe "drafts" $ do
    it "can be saved again and again" $
      history [saveDraft basic, saveDraft bigger, saveDraft basic]
        `shouldBe` Right (Draft (Dated (day 2025 1 1) basic))

    it "have to be issued before they can be paid" $
      history [saveDraft basic, pay (day 2025 1 5) (dollars 10)] `shouldBe` Left NotIssued

  describe "issuing" $ do
    it "fixes the number, the date and the tax" $
      fmap summary (history [saveDraft basic, issue])
        `shouldBe` Right ("2025-0001", day 2025 1 1, day 2025 1 1, dollars 1100)

    it "happens once" $
      history [saveDraft basic, issue, issue] `shouldBe` Left NotADraft

    it "is blocked when no tax rule covers the invoice" $
      decide noRules (day 2025 1 1) Issue (Just (drafted basic))
        `shouldBe` Left (RulesMissing (NoSalesTaxRule (Region "CA") software 2025))

  describe "editing an issued invoice" $ do
    it "leaves the issued version in force until it is reissued" $ do
      fmap summary (history [saveDraft basic, issue, edit bigger])
        `shouldBe` Right ("2025-0001", day 2025 1 1, day 2025 1 1, dollars 1100)
      fmap summary (history [saveDraft basic, issue, edit bigger, reissue])
        `shouldBe` Right ("2025-0001", day 2025 1 1, day 2025 1 10, dollars 2200)

    it "needs a pending edit before it can be reissued" $
      history [saveDraft basic, issue, reissue] `shouldBe` Left NothingToReissue

    it "cannot take the total below what is settled" $
      history [saveDraft bigger, issue, pay (day 2025 1 5) (dollars 1500), edit basic, reissue]
        `shouldBe` Left (BelowPaidOrCredited (dollars 1500))

    it "leaves the invoice as it was when the edit is discarded" $ do
      history [saveDraft basic, issue, edit bigger, dropIt] `shouldBe` history [saveDraft basic, issue]
      history [saveDraft basic, issue, dropIt] `shouldBe` Left NothingToDiscard
      history [saveDraft basic, issue, edit bigger, reissue, (day 2025 1 11, DiscardEdit)] `shouldBe` Left NothingToDiscard

    it "is refused when nothing is different" $ do
      history [saveDraft basic, issue, edit basic] `shouldBe` Left NothingChanged
      history [saveDraft basic, issue, edit bigger, edit bigger] `shouldBe` Left NothingChanged

    it "throws the change away when everything is put back" $
      history [saveDraft basic, issue, edit bigger, edit basic] `shouldBe` history [saveDraft basic, issue]

  describe "the day a version was saved" $ do
    it "is the first on which a draft can be issued, and can be moved by saving again" $ do
      history [(day 2025 1 10, SaveDraft basic), (day 2025 1 9, Issue)] `shouldBe` Left (BeforeItWasSaved (day 2025 1 10))
      history [(day 2025 1 10, SaveDraft basic), (day 2025 1 9, SaveDraft basic), (day 2025 1 9, Issue)] `shouldSatisfy` isRight

    it "is the first on which an edit can be issued or discarded" $ do
      let changedOn d = [saveDraft basic, issue, (d, Edit bigger)]
      history (changedOn (day 2025 1 11) <> [reissue]) `shouldBe` Left (BeforeItWasSaved (day 2025 1 11))
      history (changedOn (day 2025 1 11) <> [dropIt]) `shouldBe` Left (BeforeItWasSaved (day 2025 1 11))
      history (changedOn (day 2025 1 11) <> [(day 2025 1 10, Edit bigger), reissue]) `shouldSatisfy` isRight

  describe "the day of the latest version" $ do
    it "is the first on which the next change can be saved, or the invoice voided" $ do
      let twice = [saveDraft basic, issue, edit bigger, reissue]
      history (twice <> [(day 2025 1 9, Edit basic)]) `shouldBe` Left (BeforeLastIssue (day 2025 1 10))
      history (twice <> [(day 2025 1 9, VoidInvoice "twice")]) `shouldBe` Left (BeforeLastIssue (day 2025 1 10))
      history (twice <> [(day 2025 1 10, Edit basic), reissue]) `shouldSatisfy` isRight

    it "does not hold back payments and credit notes, which are often entered late" $ do
      history [saveDraft basic, issue, edit bigger, reissue, pay (day 2025 1 5) (dollars 10), credit (day 2025 1 6) (dollars 10)]
        `shouldSatisfy` isRight

  describe "settling" $ do
    it "accepts part payments up to the total and no further" $ do
      fmap left (history [saveDraft basic, issue, pay (day 2025 1 5) (dollars 600), pay (day 2025 1 6) (dollars 500)])
        `shouldBe` Right mempty
      history [saveDraft basic, issue, pay (day 2025 1 5) (dollars 600), pay (day 2025 1 6) (dollars 501)]
        `shouldBe` Left (MoreThanOutstanding (dollars 500))

    it "counts credit notes towards the total" $
      history [saveDraft basic, issue, credit (day 2025 1 5) (dollars 200), pay (day 2025 1 6) (dollars 901)]
        `shouldBe` Left (MoreThanOutstanding (dollars 900))

    it "rejects amounts that are not positive" $
      history [saveDraft basic, issue, pay (day 2025 1 5) (Money 0)] `shouldBe` Left AmountNotPositive

    it "rejects a payment dated before the invoice" $
      history [saveDraft basic, issue, pay (day 2024 12 31) (dollars 1)]
        `shouldBe` Left (BeforeIssueDate (day 2025 1 1))

  describe "voiding" $ do
    it "is possible while nothing is settled, and is final" $ do
      fmap isVoid (history [saveDraft basic, issue, voided]) `shouldBe` Right True
      history [saveDraft basic, issue, voided, pay (day 2025 1 5) (dollars 1)] `shouldBe` Left InvoiceIsVoid

    it "is refused once something has been paid" $
      history [saveDraft basic, issue, pay (day 2025 1 5) (dollars 1), voided]
        `shouldBe` Left AlreadyPaidOrCredited

    it "drops a pending edit, and does not go back before it" $ do
      history [saveDraft basic, issue, edit bigger, voided] `shouldBe` history [saveDraft basic, issue, voided]
      history [saveDraft basic, issue, edit bigger, (day 2025 1 1, VoidInvoice "twice")]
        `shouldBe` Left (BeforeItWasSaved (day 2025 1 2))

    it "needs a reason, like a credit note" $ do
      history [saveDraft basic, issue, (day 2025 1 20, VoidInvoice "  ")] `shouldBe` Left ReasonMissing
      history [saveDraft basic, issue, (day 2025 1 20, IssueCreditNote (CreditNote (dollars 1) ""))] `shouldBe` Left ReasonMissing

  describe "possible actions" $ do
    it "are editing and issuing a draft" $
      possibleActions (drafted basic) `shouldBe` [Action.Edit, Action.Issue]

    it "offer to reissue only when there is a pending edit" $ do
      (possibleActions <$> history [saveDraft basic, issue])
        `shouldBe` Right [Action.Edit, Action.RecordPayment, Action.IssueCreditNote, Action.VoidInvoice]
      (possibleActions <$> history [saveDraft basic, issue, edit bigger])
        `shouldBe` Right [Action.Edit, Action.Issue, Action.DiscardEdit, Action.RecordPayment, Action.IssueCreditNote, Action.VoidInvoice]

    it "are none on a void invoice" $
      (possibleActions <$> history [saveDraft basic, issue, voided]) `shouldBe` Right []

    it "agree with what is accepted" $
      forAll genLife $ \events -> case replay events of
        Left e -> counterexample (show e) False
        Right invoice -> conjoin
          [ counterexample (show action) $ (action `elem` possibleActions invoice) === isRight (attempt action invoice)
          | action <- [minBound .. maxBound]
          , action /= Action.Issue -- Issuing can also be refused for what the edit says.
          ]

  describe "checks on every request" $ do
    it "rejects dates in the future" $
      history [(day 2031 1 1, SaveDraft basic)] `shouldBe` Left (InTheFuture (day 2031 1 1))

    it "rejects dates before the company's first year, for the request and for the work" $ do
      history [(day 2018 12 31, SaveDraft basic)] `shouldBe` Left (DateBeforeFirstYear 2019)
      history [saveDraft (content (day 2018 12 31) (dollars 1000))] `shouldBe` Left (DateBeforeFirstYear 2019)

    it "rejects line items without a positive price" $
      history [saveDraft (basic `priced` [Money 0])] `shouldBe` Left AmountNotPositive

    it "rejects work that ends before it starts" $
      history [saveDraft basic {work = Work (day 2025 2 1) (day 2025 1 1)}]
        `shouldBe` Left WorkEndsBeforeItStarts

    it "rejects work that ends more than ten years ahead" $ do
      let endingOn end = history [saveDraft basic {work = Work (day 2025 1 1) end}]
      endingOn (day 2040 1 1) `shouldSatisfy` isRight
      endingOn (day 2040 1 2) `shouldBe` Left (TooFarAhead (day 2040 1 1))
      endingOn (day 120266 12 31) `shouldBe` Left (TooFarAhead (day 2040 1 1))

    it "rejects a payment that falls due more than ten years ahead" $ do
      let payableIn days = history [saveDraft basic {paymentDays = days}]
      payableIn (365 * 15) `shouldSatisfy` isRight -- Counted from 2025. Today is in 2030.
      payableIn 1000000000 `shouldBe` Left (TooFarAhead (day 2040 1 1))

    it "rejects a total above the limit" $ do
      history [saveDraft (basic `priced` [maxNetTotal])] `shouldSatisfy` isRight
      history [saveDraft (basic `priced` [maxNetTotal, Money 1])] `shouldBe` Left (TotalTooHigh maxNetTotal)

    it "needs a customer and a description that are more than spaces" $ do
      history [saveDraft basic {customer = Customer " " (Region "CA")}] `shouldBe` Left CustomerMissing
      history [saveDraft basic {lines = LineItem "" software (dollars 1) :| []}] `shouldBe` Left DescriptionMissing

    it "has texts and line items within limits" $ do
      let long = Text.replicate 500 "x"
          longer = long <> "x"
          with n = basic {lines = LineItem "work" software (dollars 1) :| replicate (n - 1) (LineItem "work" software (dollars 1))}
      history [saveDraft basic {customer = Customer long (Region "CA"), lines = LineItem long software (dollars 1) :| []}] `shouldSatisfy` isRight
      history [saveDraft basic {customer = Customer longer (Region "CA")}] `shouldBe` Left (TextTooLong 500)
      history [saveDraft basic {lines = LineItem longer software (dollars 1) :| []}] `shouldBe` Left (TextTooLong 500)
      history [saveDraft basic, issue, (day 2025 1 20, VoidInvoice longer)] `shouldBe` Left (TextTooLong 500)
      history [saveDraft (with 100)] `shouldSatisfy` isRight
      history [saveDraft (with 101)] `shouldBe` Left (TooManyLineItems 100)

    it "has to differ from the draft that is there" $ do
      history [saveDraft basic, saveDraft basic] `shouldBe` Left NothingChanged
      history [saveDraft basic, (day 2025 1 2, SaveDraft basic)] `shouldBe` Right (Draft (Dated (day 2025 1 2) basic))

    it "looks again when a draft or an edit from an older version is issued" $ do
      let endless = basic {work = Work (day 2025 1 1) (day 120266 12 31)}
          ask command = decide (testContext (day 2030 1 1)) (day 2025 1 1) command
      ask Issue (Just (drafted endless)) `shouldBe` Left (TooFarAhead (day 2040 1 1))
      ask Reissue (Just (Issued (issuedWith (day 2025 1 1) basic []) {pendingEdit = Just (Dated (day 2025 1 1) endless)}))
        `shouldBe` Left (TooFarAhead (day 2040 1 1))

  describe "stored events" $ do
    -- Events are never rewritten. When this fails, old invoices can no longer be read:
    -- change the code, not the file. Only a new kind of event is added to it.
    it "keep the form in which they are stored" $ do
      stored <- storedEvents
      [(toJSON <$> (eitherDecode (encode event) :: Either String Event.Event)) | event <- stored] `shouldBe` map Right stored

    it "have an example of every kind" $ do
      stored <- storedEvents
      traverse (parseEither (withObject "event" (.: "type"))) stored
        `shouldSatisfy` either (const False) ((== sort (constructors (Proxy @(Rep Event.Event)))) . sort)

    it "can still be read when they were stored with one tax per line item" $ do
      let issuedContent = content (day 2025 11 1) (dollars 1000)
          source = Citation "WAC" ""
          stored =
            object
              [ "type" .= ("Reissued" :: Text)
              , "value"
                  .= object
                    [ "terms" .= issuedContent
                    , "taxes" .= [object ["basisPoints" .= (650 :: Int), "amount" .= (6500 :: Int), "decidedOn" .= day 2025 11 1, "citation" .= source]]
                    ]
              ]
          oneTax = LineTax {name = "Sales tax", basisPoints = 650, amount = dollars 65, decidedOn = day 2025 11 1, citation = source}
      eitherDecode (encode stored) `shouldBe` Right (Event.Reissued Event.ReissueDetails {content = issuedContent, taxes = [LineTaxes [oneTax]]})

    it "survive a round trip through JSON" $
      forAll genLife $ \events -> eitherDecode (encode events) === Right events

    it "are refused when they do not form a possible history" $
      replay [RecordedEvent (day 2025 1 1) (noon (day 2025 1 1)) (Event.PaymentReceived (dollars 1))]
        `shouldBe` Left (ImpossibleEvent 0)

    it "never settle more than the total, whatever happened" $
      forAll genLife $ \events -> case replay events of
        Right (Issued i) -> counterexample (show i) (paidOrCredited i <= grossTotal i && paidOrCredited i >= mempty)
        _ -> property True
 where
  attempt action invoice = decide (testContext (day 2040 1 1)) (day 2040 1 1) (request action invoice) (Just invoice)
  request action invoice = case (action, invoice) of
    (Action.Edit, Draft _) -> SaveDraft basic
    (Action.Edit, _) -> Edit basic
    (Action.Issue, Draft _) -> Issue
    (Action.Issue, _) -> Reissue
    (Action.DiscardEdit, _) -> DiscardEdit
    (Action.RecordPayment, _) -> RecordPayment (Money 1)
    (Action.IssueCreditNote, _) -> IssueCreditNote (CreditNote (Money 1) "discount")
    (Action.VoidInvoice, _) -> VoidInvoice "mistake"

  drafted t = Draft (Dated (day 2025 1 1) t)
  saveDraft t = (day 2025 1 1, SaveDraft t)
  issue = (day 2025 1 1, Issue)
  edit t = (day 2025 1 2, Edit t)
  dropIt = (day 2025 1 3, DiscardEdit)
  reissue = (day 2025 1 10, Reissue)
  voided = (day 2025 1 20, VoidInvoice "sent twice")
  pay d m = (d, RecordPayment m)
  credit d m = (d, IssueCreditNote (CreditNote m "discount"))
  history = run (testContext (day 2030 1 1))
  noRules = (testContext (day 2030 1 1)) {salesTaxOn = \_ _ -> Left (NoSalesTaxRule (Region "CA") software 2025)}

  basic = content (day 2025 1 1) (dollars 1000)
  bigger = content (day 2025 1 1) (dollars 2000)

  priced t prices = case [LineItem "Work" software p | p <- prices] of
    l : ls -> t {lines = l :| ls}
    [] -> t

  summary = \case
    Issued i -> let InvoiceNumber n = i.number in (n, i.issuedOn, i.lastIssuedOn, grossTotal i)
    other -> error ("expected an issued invoice, got " <> show other)
  left = \case
    Issued i -> outstanding i
    other -> error ("expected an issued invoice, got " <> show other)
  isVoid = \case
    Void _ -> True
    _ -> False

storedEvents :: IO [Value]
storedEvents = either fail pure =<< eitherDecodeFileStrict "test/stored-events.json"

-- | The names of a type's constructors, which are also their names in JSON.
class Constructors f where
  constructors :: Proxy f -> [String]

instance (Constructors f) => Constructors (D1 meta f) where
  constructors _ = constructors (Proxy @f)

instance (Constructors f, Constructors g) => Constructors (f :+: g) where
  constructors _ = constructors (Proxy @f) <> constructors (Proxy @g)

instance (KnownSymbol name) => Constructors (C1 (MetaCons name fixity isRecord) f) where
  constructors _ = [symbolVal (Proxy @name)]
