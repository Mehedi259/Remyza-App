# App Work Left — Chesera Pro IAP & Credits (Flutter)

**Status:** all app code from `iap_plan_app.md` is implemented on branch `new_design` (not committed yet).
- 105 billing and related tests pass.
- `flutter analyze` is clean.
- Debug APK and iOS (no-codesign) builds succeed.

What's below is follow-up work, mostly waiting on store setup (`my_work_left.md`) or backend fixes (`backend_work_left.md`).

---

## 1. Blocked on store setup / backend: real-device verification
None of this can be tested until the store products exist and staging has `sandbox_purchase_policy=accept_all`.
- [ ] Run the 13-scenario matrix in `my_work_left.md` §8 on iOS (TestFlight + sandbox) and Android (Internal testing + license tester).
- [ ] Check specifically:
  - [ ] Android consumables: `autoConsume: false`. The server consumes them. Confirm the same pack can be bought again right after (`store_finalized: true` → app skips `completePurchase`).
  - [ ] iOS: `completePurchase` runs only after a verify 200/409/422, never on 5xx or a timeout.
  - [ ] Kill the app mid-purchase → on relaunch `IapService.init()` picks it up from `purchaseStream` and verifies it.
  - [ ] Log out with a purchase in flight → it's parked, then verified after the next login.
  - [ ] Android `itemAlreadyOwned` → `reconcileOwnedPurchases()` recovers it.
  - [ ] Cross-store: subscribed on Apple and opened on Android → "Billed through the App Store", Subscribe hidden.
  - [ ] Restore: subscription restored; packs never duplicated.
- [ ] Fix any copy or layout issues found on small screens (iPhone SE, small Androids) and with large text.

## 2. Remove workarounds once the backend is fixed
Each one is harmless to leave, but should go once the backend item ships.

| Backend item | Workaround in the app | Where |
|---|---|---|
| 402 body stringified (`"success": "False"`) | `failed = success == false \|\| success == 'False'` | `lib/core/errors/network_exceptions.dart` |
| 403 without `code: subscription_required` | A code-less 403 from a user without a plan is treated as "needs a plan" | `lib/core/utils/billing_prompts.dart` (`handleSendError`) |
| `transaction_id` serializer rejects null | `toItemJson` omits a null `transaction_id` | `lib/data/models/billing_models.dart` |

Also update the matching tests in `test/core/errors/network_exceptions_test.dart` and `test/data/models/billing_models_test.dart`.

## 3. Demo flow (after backend adds `billing/demo/*` and `is_demo`)
The code is done: `DemoCard`, `DemoController`, demo-lead send routing in `ChatController`, the DEMO chip in the chat and leads list.
- [ ] Verify end to end:
  - start demo → SMS arrives on your own phone;
  - reply → AI answer;
  - app reply from the demo lead → goes through `billing/demo/messages/send/`;
  - credits are charged;
  - 402 at 0 credits.
- [ ] Check the 409 `business_profile_required` path: the card should send the user to the business profile setup.
- [ ] Until then, the backend should set `demo_enabled=false` so the card stays hidden.

## 4. `number_not_ready` / `subscription_required` composer note
`composer_billing_note.dart` already handles every `sending_blocked_reason`. Today the backend only sends `insufficient_credits`.
- [ ] After backend item 6, check that each reason shows the right note and action:
  - subscribe;
  - pay setup;
  - "number is being set up";
  - buy credits.

## 5. Small optional enhancements
- [ ] **Credit estimate under the composer:** e.g. "2 credits · 1 segment". `lib/core/utils/sms_segments.dart` (GSM-7/UCS-2, tested with 13 vectors) is ready. Show it next to the character count in `chat_view.dart` and the new-message screen. Use `billing/estimate/` only for WhatsApp/MMS.
- [ ] **Paused follow-ups on lead detail:** `CreditsService.pausedFollowups` gives the account total. A per-lead "Follow-ups paused — out of credits" line needs a per-lead flag from the backend. Ask for it if wanted.
- [ ] **Usage period selector** on My Plan (current/previous), after backend item 16 makes `?period=` work.
- [ ] **Push notification taps** (`credits_low`, `credits_exhausted`, `subscription_billing_issue`) → deep-link to `/buy-credits` or `/my-plan`, once the backend sends them.

## 6. Tests and housekeeping
- [ ] **164 empty test files** in `test/` (pre-existing, not from this work) fail with "Undefined name main" when you run the whole folder. Either fill them in or delete them, so plain `flutter test` passes. For now, run:
  ```bash
  flutter test $(find test -name "*_test.dart" -size +0)
  ```
- [ ] Add an integration test (`integration_test/`) for paywall → subscribe → verify against a StoreKit config file (iOS) once products exist.
- [ ] Commit the work in logical commits:
  - native IDs + signing;
  - contract layer;
  - purchase engine;
  - screens;
  - out-of-credits;
  - demo;
  - tests.

## 7. Release checklist (app side)
- [ ] Bump `version:` in `pubspec.yaml`.
- [ ] `flutter build appbundle --release` (needs `android/key.properties`).
- [ ] `flutter build ipa --release` (needs the Team + In-App Purchase capability set in Xcode).
- [ ] The Release scheme has **no** StoreKit configuration file.
- [ ] Production API base URL in `api_endpoints.dart` / env.
- [ ] No "free trial" wording anywhere (search: `grep -rni "free trial" lib`).
- [ ] Paywall shows: store price, "/ month", 1,000 credits, number, rollover line, auto-renew disclosure, Terms, Privacy, Restore.

## 8. Keep an eye on
- `in_app_purchase` and its platform packages (`in_app_purchase_android` 0.5.5 uses Play Billing Library 9; `in_app_purchase_storekit` 0.4.17 uses StoreKit 2). Google requires a minimum Billing Library version every year, so update it before Google's deadline.
- If `setup_fee.enabled` is turned on in admin, activate `pro_setup_fee` in both stores **first**. The app shows the setup step automatically.

## Key files (for reference)
- Engine:
  - `lib/core/services/iap_service.dart`
  - `lib/core/services/credits_service.dart`
  - `lib/data/datasources/store_gateway.dart`
- Contract:
  - `lib/data/models/billing_models.dart`
  - `lib/data/repositories/billing_repository_impl.dart`
  - `lib/core/constants/api_endpoints.dart`
- UI:
  - `lib/modules/billing/` (paywall, buy credits, credit history, widgets)
  - `lib/modules/settings/views/my_plan_view.dart`
- Send errors: `lib/core/utils/billing_prompts.dart`
- Tests:
  - `test/core/services/iap_service_test.dart`
  - `test/modules/billing/billing_views_test.dart`
  - `test/mocks/fake_store_gateway.dart`
  - `test/mocks/mock_billing_repository.dart`
