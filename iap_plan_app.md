# Chesera Pro: In-App Purchases & Credits
## Flutter App Implementation Plan (`remyza`)

| | |
|---|---|
| **Status** | Plan, ready to implement |
| **Date** | 2026-11-09 |
| **App** | `remyza`: Flutter 3.47.4 / Dart 3.13.3, GetX + go_router + `http` |
| **Companion doc** | `iap_plan_backend.md`. The **API contract** (product IDs, endpoints, JSON fields, error codes) is defined there in §13 and is identical here. |

---

## Table of contents
0. [Read me first](#0-read-me-first)
1. [Prerequisites (identifiers, signing, store consoles)](#1-prerequisites-identifiers-signing-store-consoles)
2. [Dependencies](#2-dependencies)
3. [Architecture & file map](#3-architecture--file-map)
4. [Models (API contract mapping)](#4-models-api-contract-mapping)
5. [Store gateway & `IapService` (purchase engine)](#5-store-gateway--iapservice-purchase-engine)
6. [`CreditsService` (wallet state)](#6-creditsservice-wallet-state)
7. [Screens](#7-screens)
8. [Out-of-credits & no-plan UX](#8-out-of-credits--no-plan-ux)
9. [Free trial & demo UX](#9-free-trial--demo-ux)
10. [Error handling](#10-error-handling)
11. [Changes to existing files](#11-changes-to-existing-files)
12. [Testing plan](#12-testing-plan)
13. [Release checklists (App Store & Google Play)](#13-release-checklists-app-store--google-play)
14. [Implementation order](#14-implementation-order)
- [Appendix: References](#appendix-references)

---

## 0. Read me first

### 0.1 What the app must do
- **Sell "Chesera Pro"** as an auto-renewing monthly subscription (`chesera_pro_monthly`). It includes 1,000 credits per month and 1 dedicated number.
- **Sell top-up packs** `credits_250`, `credits_1000` and `credits_5000` as consumables. Packs are **for subscribers only**.
- **Sell the one-time setup fee** `pro_setup_fee` (consumable). It is **OFF at launch**; while it is off, the app shows a "Free setup" badge.
- **Show the wallet**: balance, breakdown, expiry, history and usage. Warn when credits are **below 20%**.
- **When credits run out:**
  - Sending is blocked with a clear "Buy credits" prompt.
  - Incoming messages and the whole dashboard keep working.
  - Follow-ups show as "paused".
- **Free trial:** 50 free starter credits, used in **demo mode**. The user texts their own phone from a Chesera demo number and sees the AI reply.
- **The server is the source of truth.** The app **never** grants anything itself. It sends store proof to the backend (`POST /billing/purchases/verify/`) and shows what the backend returns.

### 0.2 Decisions (same as backend doc §0.2)
| # | Decision |
|---|---|
| D1 | Trial is **demo on own phone** (no dedicated number until the user pays). |
| D2 | Top-ups are shown **only to subscribers**. A pack that is paid for is always credited by the backend. |
| D3 | The setup fee is a separate one-time consumable. It **gates number activation**, not the subscription. |
| D4 | Inbound messages at 0 credits are delivered; their charge is waived on the server. |

### 0.3 Store policy checklist (must all be true before submission)
- [ ] The paywall shows the **title, length, store-localized price, and what is included**, plus the auto-renew terms (Apple 3.1.2(c) / Schedule 2; Google Subscriptions policy).
- [ ] The paywall has working **Terms of Use (EULA)** and **Privacy Policy** links. These are **public URLs**: the current in-app legal pages need a login, which isn't good enough.
- [ ] A **Restore Purchases** button is on the paywall and in Settings.
- [ ] A **Manage subscription** link opens the App Store / Play subscription page. Google requires an easy in-app path to cancel.
- [ ] **Delete Account** is reachable from Settings (Apple 5.1.1(v); Google). Today the `/delete-account` route exists, but nothing links to it. Google also needs a **web** deletion URL (backend).
- [ ] The paywall discloses the rollover rule ("Unused monthly credits roll over for 1 month, then expire") and says "Top-up credits never expire" (Apple 3.1.1).
- [ ] Wording is "**50 free starter credits**", not "free trial", because there is no store introductory offer.
- [ ] The paywall states the **number ETA**: "Your dedicated number is usually ready within 1–3 business days".
- [ ] All purchases go through `in_app_purchase` (Apple IAP / Google Play Billing). There are no external payment links or buttons.
- [ ] A review account with a static OTP is provided in the review notes (backend §12.6).

---

## 1. Prerequisites (identifiers, signing, store consoles)

### 1.1 App identifiers (blocking: IAP will not work with placeholders)
| Item | Today | Action |
|---|---|---|
| Android `applicationId` / `namespace` | `com.example.remyza` (`android/app/build.gradle.kts:9,24`) | Change to the final ID. **Recommended: `com.chesera.app`**, which matches the backend default `UserSubscription.app_bundle_id`. Move `MainActivity.kt` to the matching package path. **The ID can't change after the first Play upload.** |
| iOS `PRODUCT_BUNDLE_IDENTIFIER` | `com.example.remyza` (pbxproj L494, 676, 698) | Same final ID. |
| iOS `DEVELOPMENT_TEAM` | missing | Set the team in Xcode → Runner → Signing & Capabilities. |
| Backend env | — | `APPLE_IAP_BUNDLE_ID` and `GOOGLE_PLAY_PACKAGE_NAME` must equal these IDs. |

### 1.2 Android release signing (blocking)
- The release build is currently signed with the **debug key** (`android/app/build.gradle.kts:37`). Play won't accept it, and IAP testing requires an app **uploaded to a Play testing track and signed with the release key**.
- Fix: create an upload keystore, add `android/key.properties` (git-ignored), add a `signingConfigs.release` block, and set `buildTypes.release.signingConfig = signingConfigs.getByName("release")`. Enroll in **Play App Signing**.
- Do **not** add `com.android.vending.BILLING` to the manifest by hand. The billing library adds it through manifest merge.

### 1.3 iOS project
- `ios/Podfile`: uncomment `platform :ios, '15.0'` (line 2). It must match `IPHONEOS_DEPLOYMENT_TARGET = 15.0`.
- Xcode → Runner → **Signing & Capabilities → + Capability → In-App Purchase**.
- iOS 15+ means **StoreKit 2** is always used. `in_app_purchase_storekit` 0.4.x makes SK2 the default, so no `enableStoreKit2()` call is needed (it is deprecated).
- Add a **StoreKit Configuration file** for local UI testing: Xcode → File → New → *StoreKit Configuration File* → "Sync with App Store Connect". Then select it under Scheme → Run → Options → *StoreKit Configuration*. Remove it from the Release scheme.

### 1.4 App Store Connect setup
1. **Agreements, Tax, and Banking:** the *Paid Apps* agreement must be **Active**. Without it, products return empty.
2. Enroll in the **App Store Small Business Program** (15% commission instead of 30%).
3. **Subscriptions** → create group **"Chesera Pro"** → product **`chesera_pro_monthly`**:
   - Duration 1 month, price **$99.00** (USD base; let Apple equalize other storefronts).
   - Localization: Display name "Chesera Pro"; Description "1,000 credits every month + your own business number".
   - **No introductory offer. Family Sharing OFF.**
   - Review screenshot: the paywall. Review notes: what credits are and how to test.
4. **In-App Purchases** → **Consumable**:
   - `credits_250` ($15.00), `credits_1000` ($45.00), `credits_5000` ($175.00). Family Sharing OFF.
   - `pro_setup_fee` ($99.00): **create, but don't submit until the setup fee is turned ON** (the reviewer must be able to find it in the build).
5. **App Information:**
   - Privacy Policy URL (public).
   - License Agreement: the standard Apple EULA is fine. Also put a Terms of Use link in the App Description (Apple requires both links in metadata).
6. **App Privacy:** declare "Purchases" (linked to the user), phone number, email, contacts/messages as applicable.
7. **Sandbox testers:** Users and Access → Sandbox. The Apple ID used must **not** be a real App Store account.
8. The backend team configures the **Server Notifications V2 URLs** and the **In-App Purchase key** (backend §19).
9. **First submission:** attach the subscription and the three packs to the app version.

### 1.5 Google Play Console setup
1. **Payments profile** (merchant account) linked.
2. Create the app with package **`com.chesera.app`** (or the final ID).
3. Upload a **release-signed AAB** that includes the billing library to **Internal testing**. Play requires this before you can create products.
4. **Monetize → Products → Subscriptions** → `chesera_pro_monthly`:
   - Base plan **`monthly`**: auto-renewing, billing period 1 month, **$99.00**.
   - Grace period and account hold on (the defaults).
   - Subscription **pause off** (recommended).
   - **No offers**. Resubscribe allowed.
5. **Monetize → Products → In-app products** (one-time): `credits_250`, `credits_1000`, `credits_5000` and `pro_setup_fee`.
   - Keep `pro_setup_fee` **inactive** until it is used.
   - Multi-quantity **off**.
6. **Setup → License testing:** add tester Google accounts with response "RESPOND_NORMALLY". Testers can use the test cards *Always approves*, *Always declines* and *Slow test card* (pending).
7. **App content:**
   - **Data safety:** declare Financial info → Purchase history, plus contacts/messages, phone and email as applicable.
   - **Account deletion URL** (public, from the backend).
8. The backend team configures RTDN (Pub/Sub) and the service account (backend §19).

### 1.6 Product IDs (shared; never hardcode prices)
| Code | Apple | Google | Kind |
|---|---|---|---|
| `chesera_pro_monthly` | `chesera_pro_monthly` | `chesera_pro_monthly` + base plan `monthly` | Subscription |
| `credits_250` / `credits_1000` / `credits_5000` | same IDs | same IDs | Consumable |
| `pro_setup_fee` | `pro_setup_fee` | `pro_setup_fee` | Consumable (one-time service) |

- The app **reads product IDs, credits and badges from `GET /billing/catalog/`**, so the admin can change them.
- The **price always comes from the store** (`ProductDetails.price`, already localized). Never show `reference_price_usd` as a price.

---

## 2. Dependencies

`pubspec.yaml`:
```yaml
environment:
  sdk: ^3.12.0            # in_app_purchase_android 0.5.5 requires Dart ^3.12 / Flutter ≥ 3.44

dependencies:
  in_app_purchase: ^3.3.1
  in_app_purchase_android: ^0.5.5     # wraps Play Billing Library 9.1.0 (PBL 8+ is mandatory since Nov 1, 2026)
  in_app_purchase_storekit: ^0.4.17   # StoreKit 2 by default; includes the iOS 27 completion fix
  url_launcher: ^6.3.1                # Manage subscription, Terms/Privacy links
```
- The platform packages are listed **explicitly**. That lets us import `GooglePlayPurchaseParam`, `GooglePlayProductDetails` and `InAppPurchaseAndroidPlatformAddition`, and it prevents a resolver from ever picking a 0.4.x Android package (PBL 7, now rejected by Play).
- Android `minSdk` resolves to 24 (Flutter default), and the plugin needs 23. That's fine.
- Unused dialog packages (`awesome_dialog`, `toastification`, `fluttertoast`) are not needed. Use the existing `SnackbarHelper` and bottom sheets.

---

## 3. Architecture & file map

This follows the existing conventions:
- interfaces in `lib/core/interfaces`
- implementations in `lib/data/repositories`
- `Get.put(..., permanent: true)` in `AppDependencies.init()`
- feature modules under `lib/modules/<feature>/{bindings,controllers,views,widgets}`
- hand-written `fromJson` using the `JsonMapX` helpers

```
lib/
├─ core/
│  ├─ constants/
│  │  ├─ api_endpoints.dart            (+ billing endpoints)
│  │  └─ app_routes.dart               (+ /paywall, /buy-credits, /credit-history)
│  ├─ interfaces/
│  │  ├─ i_billing_repository.dart     (new)
│  │  └─ i_store_gateway.dart          (new – wraps InAppPurchase for testability)
│  ├─ services/
│  │  ├─ iap_service.dart              (new – purchase engine, permanent GetxService)
│  │  ├─ credits_service.dart          (new – wallet/catalog/subscription state)
│  │  └─ app_dependencies.dart         (register the above; start purchase stream before runApp)
│  ├─ errors/
│  │  ├─ app_exceptions.dart           (+ isPaymentRequired / isInsufficientCredits / isSubscriptionRequired)
│  │  └─ network_exceptions.dart       (+ 402 fallback message)
│  └─ utils/
│     ├─ sms_segments.dart             (new – mirrors backend §7.2, shared test vectors)
│     ├─ idempotency.dart              (new – random 128-bit key per send)
│     └─ billing_prompts.dart          (new – show OutOfCreditsSheet / paywall from controllers)
├─ data/
│  ├─ datasources/
│  │  ├─ api_client.dart               (+ per-request headers + per-request timeout)
│  │  └─ store_gateway.dart            (new – real InAppPurchase implementation)
│  ├─ models/billing_models.dart       (new)
│  └─ repositories/billing_repository_impl.dart (new)
└─ modules/billing/                    (new)
   ├─ bindings/billing_binding.dart
   ├─ controllers/{paywall_controller, buy_credits_controller, credit_history_controller}.dart
   ├─ views/{paywall_view, buy_credits_view, credit_history_view}.dart
   └─ widgets/{subscription_disclosure, plan_feature_list, credit_cost_table, credit_pack_tile,
               credits_balance_card, low_credits_banner, out_of_credits_sheet,
               purchase_progress_overlay, setup_fee_step, demo_card, restore_purchases_button}.dart
```

**Endpoints** (`lib/core/constants/api_endpoints.dart`; backend §13):
```dart
static const billingCatalog      = '/billing/catalog/';
static const billingWallet       = '/billing/wallet/';
static const billingTransactions = '/billing/wallet/transactions/';
static const billingUsage        = '/billing/usage/';
static const billingEstimate     = '/billing/estimate/';
static const billingSubscription = '/billing/subscription/';
static const billingVerify       = '/billing/purchases/verify/';
static const billingSync         = '/billing/purchases/sync/';
static const demoStart           = '/billing/demo/start/';
static const demoSend            = '/billing/demo/messages/send/';
```

**Routes** (`app_routes.dart` + flat `GoRoute`s in `app_router.dart` next to `myPlan` at L113):
`/paywall`, `/buy-credits`, `/credit-history`. Each builder runs `BillingBinding().dependencies()`, the same way existing routes run their bindings.

**Repository interface** (`i_billing_repository.dart`):
```dart
abstract class IBillingRepository {
  Future<BillingCatalog> getCatalog();
  Future<WalletModel> getWallet();
  Future<Paginated<CreditTransactionModel>> getTransactions({int page = 1});
  Future<UsageSummaryModel> getUsage({String period = 'current'});
  Future<SubscriptionStatusModel> getSubscription();
  Future<CreditEstimate> estimate({required String text, required String channel, bool hasMedia = false});
  Future<VerifyResult> verifyPurchase(VerifyPurchaseRequest request);
  Future<List<VerifyResult>> syncPurchases(String platform, List<VerifyPurchaseRequest> items, {String source = 'restore'});
  Future<DemoStartResult> startDemo();
  Future<MessageModel> sendDemoMessage(String text, {required String idempotencyKey});
}
```

---

## 4. Models (API contract mapping)

`lib/data/models/billing_models.dart` uses hand-written `fromJson` with the `JsonMapX` helpers (`str`, `integer`, `boolean`, `obj`, `objList`), like the existing models. JSON keys are snake_case and Dart fields are camelCase (for example, `billing_account_token` → `billingAccountToken`, `sending_blocked_reason` → `sendingBlockedReason`, `store_finalized` → `storeFinalized`).

| Dart model | JSON source (backend §) | Key fields |
|---|---|---|
| `BillingCatalog` | `GET billing/catalog/` (§13.1) | `billingAccountToken`, `plan`, `creditPacks`, `creditCosts`, `rollover`, `trial`, `lowBalanceThresholdPercent`, `topupsRequireActiveSubscription`, `numberSetupEtaText`, `numberRetentionDaysAfterLapse`, `legal` |
| `PlanInfo` | `plan` | `code`, `name`, `description`, `monthlyCredits`, `dedicatedNumbers`, `billingPeriod`, `features`, `product` (`StoreProductRef`), `setupFee` (`enabled`, `product?`), `marketingBadge` (`enabled`, `text`) |
| `StoreProductRef` | `product`, `credit_packs[]` | `code`, `appleProductId`, `googleProductId`, `googleBasePlanId?`, `credits?`, `badge?`, `referencePriceUsd`; `String idFor(platform)` |
| `CreditCosts` | `credit_costs` | all fields as ints; `segmentMode`, `inboundChargeMode`, `whatsappWindowHours` |
| `LegalLinks` | `legal` | `termsUrl`, `privacyUrl`, `appleStandardEulaUrl`, `accountDeletionUrl` |
| `WalletModel` | `GET billing/wallet/` (§13.2) | `balance`, `breakdown` (`currentMonth`, `rollover`, `trial`, `bonus`, `purchased`), `nextExpiry?`, `referenceAllowance`, `lowBalanceThreshold`, `lowBalance`, `canSend`, `sendingBlockedReason?`, `enforcementMode`, `pausedFollowups`, `trial`, `setupFee`, `subscription` |
| `SubscriptionStatusModel` | §13.6 | `status`, `isEntitled`, `platform?`, `productId?`, `currentPeriodStart?`, `currentPeriodEnd?`, `willRenew`, `gracePeriodEndsAt?`, `isTest`, `manageUrl?` |
| `CreditTransactionModel` | §13.3 | `id`, `kind`, `status`, `amount`, `waived`, `usageType?`, `purpose?`, `description`, `balanceAfter`, `createdAt` |
| `UsageSummaryModel` | §13.4 | `period`, `totals`, `byType[]` |
| `CreditEstimate` | §13.5 | `channel`, `encoding`, `segments`, `credits`, `whatsappWindowOpen` |
| `VerifyPurchaseRequest` | §9.1 | `platform`, `productId`, `verificationData`, `transactionId?`, `source` |
| `VerifyResult` | §9.2 | `code`, `state`, `kind?`, `creditsGranted`, `finishTransaction`, `storeFinalized`, `wallet?`, `subscription?`, plus a client-side `outcome` enum `{finished, pending, retry}` |
| `DemoStartResult` | §13.8 | `sent`, `to`, `creditsCharged`, `demoLeadId`, `wallet` |

Additions to existing models:
- `PlanProgressModel` (`settings_models.dart:162`) gets an optional `billing` block (§13.9).
- `LeadModel` (`lead_model.dart:7`) gets `isDemo`.
- Enums are kept as `String` constants in one place (`BillingCodes`) matching backend §13.10, for example `BillingCodes.insufficientCredits = 'insufficient_credits'`.

---

## 5. Store gateway & `IapService` (purchase engine)

### 5.1 `IStoreGateway`, a thin wrapper used so tests can fake the store
```dart
abstract class IStoreGateway {
  String get platform;                                   // 'apple' | 'google'
  bool get isIOS;
  Stream<List<PurchaseDetails>> get purchaseStream;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);
  Future<bool> buyNonConsumable(PurchaseParam param);    // subscriptions only (setup fee + packs are consumables)
  Future<bool> buyConsumable(PurchaseParam param, {required bool autoConsume});
  Future<void> completePurchase(PurchaseDetails purchase);
  Future<void> restorePurchases({String? applicationUserName});
  Future<List<PurchaseDetails>> queryPastPurchasesAndroid(); // [] on iOS
}
```
`StoreGateway` (`lib/data/datasources/store_gateway.dart`) delegates to `InAppPurchase.instance`. On Android, `queryPastPurchasesAndroid()` uses `InAppPurchase.instance.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases()` and returns `pastPurchases`.

### 5.2 Registration & startup (`lib/core/services/app_dependencies.dart`)
The purchase stream **must be listened to before `runApp`**. Otherwise iOS/Android purchases that finished while the app was closed, or were interrupted, are missed.
```dart
// after SessionService is registered and api.onSessionExpired is wired (current L40-44)
Get.put<IBillingRepository>(BillingRepositoryImpl(api), permanent: true);
final credits = Get.put(CreditsService(Get.find<IBillingRepository>(), session), permanent: true);
final iap = Get.put(
  IapService(StoreGateway(), Get.find<IBillingRepository>(), session, credits),
  permanent: true,
);
await iap.init();   // subscribes to purchaseStream + isAvailable()
```

### 5.3 Purchase identity: `applicationUserName`
- Always pass `catalog.billingAccountToken` (a **UUID** issued by the backend) as `applicationUserName`.
  - **iOS (StoreKit 2):** it becomes `appAccountToken`. It **must be a valid UUID string**, or StoreKit silently drops it.
  - **Android:** it becomes `obfuscatedAccountId` (≤ 64 characters, no PII).
- The backend uses it to decide which Chesera account owns a purchase. This matters when two app users share one Apple ID or Google account (backend §9.5).
- **Never** pass an email, phone number or user ID.

### 5.4 Buying
```dart
Future<void> buySubscription() async {
  final cat = credits.catalog.value!;
  final sub = credits.subscription.value;
  if (sub != null && sub.isEntitled) {
    if (sub.platform != gateway.platform) return _showManagedOnOtherStore(sub); // cross-store guard
    return openManageSubscription();                                           // already subscribed here
  }
  final pd = _subscriptionProduct(cat.plan.product);          // Android: pick base plan 'monthly'
  if (pd == null) return _fail('This plan is not available right now.');
  final param = gateway.platform == 'google'
      ? GooglePlayPurchaseParam(productDetails: pd, applicationUserName: cat.billingAccountToken)
      : PurchaseParam(productDetails: pd, applicationUserName: cat.billingAccountToken);
  state.value = PurchaseInProgress(pd.id);
  await gateway.buyNonConsumable(param);   // result arrives on purchaseStream
}

Future<void> buyPack(StoreProductRef pack) async {
  // UI only offers packs to subscribers (D2); backend still credits any paid purchase.
  final pd = _productById(pack.idFor(gateway.platform));
  final param = PurchaseParam(productDetails: pd!, applicationUserName: credits.catalog.value!.billingAccountToken);
  state.value = PurchaseInProgress(pd.id);
  // iOS asserts autoConsume == true. Android: false → the SERVER consumes after verifying.
  await gateway.buyConsumable(param, autoConsume: gateway.isIOS);
}
// buySetupFee() == buyPack(catalog.plan.setupFee.product!)
```

**Android: choosing the subscription base plan.** For a subscription, `queryProductDetails` returns one `GooglePlayProductDetails` per base plan or offer. Pick the entry whose
`productDetails.subscriptionOfferDetails![subscriptionIndex!]` has `basePlanId == plan.product.googleBasePlanId` (`monthly`) and `offerId == null`.
Field names follow `in_app_purchase_android` 0.5.x; check them against the installed version.

**Loading products:**
- Call `queryProductDetails` for the plan ID, every visible pack ID and the setup-fee ID (if enabled).
- IDs in `notFoundIDs` are **hidden**. If the plan itself is missing, show the paywall's error state.
- If `isAvailable()` is false (no Play Store, restricted device), show "Purchases aren't available on this device."

### 5.5 Handling purchase updates (the state machine)
```dart
Future<void> _onPurchases(List<PurchaseDetails> list) async {
  for (final p in list) {
    switch (p.status) {
      case PurchaseStatus.pending:                       // Google "slow card", Apple Ask-to-Buy
        state.value = PurchasePending(p.productID);
      case PurchaseStatus.canceled:
        state.value = const PurchaseIdle();
        if (p.pendingCompletePurchase) await gateway.completePurchase(p);
      case PurchaseStatus.error:
        if (_isItemAlreadyOwned(p.error)) { await reconcileOwnedPurchases(); break; } // Android
        state.value = PurchaseFailed(_friendly(p.error), canRetry: true);
        if (p.pendingCompletePurchase) await gateway.completePurchase(p);
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        if (!session.isLoggedIn) { _parked[_key(p)] = p; break; }   // verify after login
        await _verifyAndFinish(p, source: p.status == PurchaseStatus.restored ? 'restore' : 'purchase');
    }
  }
}

Future<void> _verifyAndFinish(PurchaseDetails p, {required String source}) async {
  state.value = PurchaseVerifying(p.productID);
  final res = await billing.verifyPurchase(VerifyPurchaseRequest(
    platform: gateway.platform,
    productId: p.productID,
    verificationData: p.verificationData.serverVerificationData, // Android: purchaseToken · iOS SK2: signed JWS
    transactionId: p.purchaseID,
    source: source,
  ));
  switch (res.outcome) {
    case VerifyOutcome.finished:                        // 200 / 409 / 422 (backend says finish)
      if (_shouldComplete(p, res)) await gateway.completePurchase(p);
      _retry.remove(_key(p));
      credits.applyWallet(res.wallet, res.subscription);
      state.value = res.isSuccess ? PurchaseSucceeded(res) : PurchaseFailed(_messageFor(res), canRetry: false);
    case VerifyOutcome.pending:                         // 202 – wait for the next stream event
      state.value = PurchasePending(p.productID);
    case VerifyOutcome.retry:                           // 503 / timeout / offline – DO NOT complete
      _retry[_key(p)] = p;
      _scheduleRetry();                                 // 2s, 4s, 8s, 16s, 32s; then on resume/login
      state.value = const PurchaseVerifyingDelayed();   // "Confirming your purchase…"
  }
}

bool _shouldComplete(PurchaseDetails p, VerifyResult r) =>
    p.pendingCompletePurchase &&
    r.finishTransaction &&
    !(gateway.platform == 'google' && r.storeFinalized);   // server already acknowledged/consumed
```

**Rules (why they matter)**

| Rule | Reason |
|---|---|
| **Verify first, complete second.** Never call `completePurchase` before the backend answers with `finish_transaction: true`. | On iOS, finishing removes the transaction from the queue. If the backend never saw it, only the server webhook can recover it. |
| **On 503, timeout or offline: don't complete.** Retry with backoff, then on app resume (`AppLifecycleListener.onResume`) and on login. | Unfinished iOS transactions are re-delivered on the next launch. Unacknowledged Android purchases show up in `queryPastPurchases`. |
| **Android consumables use `autoConsume: false`.** The backend consumes them (`store_finalized: true`), so the app skips `completePurchase`. | Consuming before the server grants would lose a paid pack if verification fails. Server-side consume also satisfies Google's 3-day acknowledgement rule. |
| **iOS consumables use `autoConsume: true`** (the plugin asserts it). Finishing still happens only in `completePurchase`. | — |
| **Android `itemAlreadyOwned`** → `reconcileOwnedPurchases()`: `queryPastPurchasesAndroid()` → verify each purchase → the server consumes it. | An unconsumed pack (for example, the app crashed) blocks buying the same pack again. |
| **Logged out → park**, verify on login (`session.authState` listener). | Never verify under the wrong user. If it happens anyway, the backend's ownership rules protect us (`granted_to_other_account` / 409). |
| **Canceled or errored with `pendingCompletePurchase`** → complete. | Required by StoreKit to clear the queue. |

**On login** (`session.authState` becomes true):
1. Verify the parked purchases.
2. Android: `reconcileOwnedPurchases()`.
3. `credits.refreshAll()`.

**On logout:** clear the UI state and the wallet cache. Keep the parked purchases (in memory only).

### 5.6 Restore Purchases
```dart
Future<void> restore() async {
  state.value = const PurchaseRestoring();
  await gateway.restorePurchases(applicationUserName: credits.catalog.value?.billingAccountToken);
  // results arrive as PurchaseStatus.restored → _verifyAndFinish(source: 'restore')
  _restoreTimer = Timer(const Duration(seconds: 12), () async {
    await credits.refreshAll();
    state.value = credits.subscription.value?.isEntitled == true
        ? const PurchaseRestored() : const PurchaseNothingToRestore();
  });
}
```
- Consumed packs are **not** returned by either store. The backend ledger is what keeps pack history; that's expected.
- If many restored events arrive at once (Android), batch them with `billing.syncPurchases(...)` (max 50).

### 5.7 Manage subscription
- Open `subscription.manageUrl` from the backend with `url_launcher` (`LaunchMode.externalApplication`).
- Fallbacks:
  - iOS: `https://apps.apple.com/account/subscriptions`
  - Android: `https://play.google.com/store/account/subscriptions?sku=chesera_pro_monthly&package=<applicationId>`
- **Cross-store guard:** if `subscription.platform` differs from the current store, show:
  > "Your Chesera Pro plan is billed through the {App Store / Google Play}. Manage or cancel it on that device or account."
  
  Hide Subscribe. Packs can still be bought here (consumables are per store and credit the same wallet).

### 5.8 Purchase UI states (`Rx<PurchaseFlowState>`)
`PurchaseIdle` · `PurchaseInProgress` · `PurchasePending` ("Waiting for payment approval — we'll add your credits automatically") · `PurchaseVerifying` · `PurchaseVerifyingDelayed` ("Confirming your purchase… this can take a minute", with a **Check again** button → `syncPurchases`) · `PurchaseSucceeded` · `PurchaseFailed(message, canRetry)` · `PurchaseRestoring` · `PurchaseRestored` · `PurchaseNothingToRestore`.

`PurchaseProgressOverlay` blocks double taps while the state is InProgress or Verifying.

---

## 6. `CreditsService` (wallet state)

This is a permanent `GetxService`, registered in `AppDependencies`:
```dart
final catalog = Rxn<BillingCatalog>();
final wallet = Rxn<WalletModel>();
final subscription = Rxn<SubscriptionStatusModel>();

bool get canSend      => wallet.value?.canSend ?? true;           // optimistic until loaded
bool get isLow        => wallet.value?.lowBalance ?? false;
bool get isEmpty      => (wallet.value?.balance ?? 1) == 0;
String? get blockedReason => wallet.value?.sendingBlockedReason;   // insufficient_credits | subscription_required | ...
bool get canBuyPacks  => subscription.value?.isEntitled == true || !(catalog.value?.topupsRequireActiveSubscription ?? true);

Future<void> refreshAll();       // catalog + wallet (wallet includes subscription)
Future<void> refreshWallet();    // debounced 2s
void applyWallet(WalletModel? w, SubscriptionStatusModel? s);
```

**Refresh triggers:**
- Login.
- App resume (one `AppLifecycleListener` here; the app has no lifecycle handling today).
- After a send succeeds or fails with 402.
- After any purchase result.
- Pull-to-refresh on Home and My Plan.

The **catalog** is cached in memory for the session and refreshed on login. If loading fails, show a retry state; there are no hardcoded fallback prices.

---

## 7. Screens

### 7.1 Paywall: `/paywall` (`paywall_view.dart`)
Entry points:
- My Plan "Upgrade"
- Settings "My Plan"
- The out-of-credits sheet (when there is no plan)
- The SMS Number screen when unsubscribed
- The demo card's "Get my own number"

```
┌─────────────────────────────────────┐
│  ✕                                   │
│  Chesera Pro                [Free setup]   ← marketing badge (only when setup fee OFF)
│  $99.00 / month                      ← ProductDetails.price (store-localized) + period
│                                       │
│  ✓ 1,000 credits every month          ← plan.monthlyCredits
│  ✓ 1 dedicated business number        ← plan.dedicatedNumbers
│  ✓ AI auto-replies · Follow-ups · CRM  ← plan.features
│                                       │
│  What uses credits ▸ (CreditCostTable)│
│   SMS: 1 credit per 160-character segment (70 with emoji)
│   Incoming SMS: 1 · MMS: 3 · WhatsApp: 1 per 24-hour conversation · Email: free
│  Unused monthly credits roll over for 1 month, then expire.
│  Top-up credits never expire.        ← from catalog.rollover
│  Your number is usually ready within 1–3 business days.
│                                       │
│  [   Subscribe for $99.00/month   ]   │
│  (+ one-time setup $99.00 to activate your number)   ← only when setup fee ON
│                                       │
│  SubscriptionDisclosure (small text)  │
│  Terms of Use · Privacy Policy · Restore Purchases   │
└─────────────────────────────────────┘
```

**`SubscriptionDisclosure` text.** The price is always the store string, inserted at runtime.

*iOS*
> Chesera Pro is {price} per month and includes 1,000 credits each month and 1 dedicated number. Payment is charged to your Apple Account when you confirm the purchase. The subscription renews automatically every month at {price} unless you turn off auto-renew at least 24 hours before the end of the current period; your account is charged for renewal within 24 hours before the period ends. Manage or cancel anytime in your App Store account settings. Unused monthly credits roll over for 1 month, then expire. Top-up credits never expire.

*Android*
> Chesera Pro is {price} per month, billed through Google Play every month until you cancel. Includes 1,000 credits each month and 1 dedicated number. Cancel anytime in Google Play → Payments & subscriptions → Subscriptions; you keep access until the end of the paid period. Unused monthly credits roll over for 1 month, then expire. Top-up credits never expire.

**Rules**
- The numbers (credits, months) come from the catalog, so the admin can change them without an app update.
- The Terms of Use link uses `legal.termsUrl` (iOS may also show `legal.appleStandardEulaUrl`). The Privacy link uses `legal.privacyUrl`. Both are public web pages opened with `url_launcher`.
- **No** "free trial" wording, no fake countdowns, no pre-selected upsells.
- When already subscribed, show the current plan, the renewal date, "Cancels on {date}" when `willRenew == false`, a **Manage subscription** button, and **Buy credits**.
- In grace period (`grace_period`), show the banner "There's a problem with your payment. Update it in {store} to keep your plan." with a Manage button.

### 7.2 Setup-fee step: `setup_fee_step.dart` (only when `plan.setupFee.enabled`)
- **Where:** at **number activation**: My SMS Number, and the My Plan activation step `createProfile`.
- **Shown when:** the user is entitled but `wallet.setupFee.required && !wallet.setupFee.paid`.
- **Not on the subscription itself.** The subscription can be started or resumed from store settings outside the app, so the backend gates **number provisioning** (403 `setup_fee_required`).
- **UI:** "One-time setup — {store price}. Activates and registers your dedicated business number." with a **Pay setup fee** button → `iap.buyPack(setupFeeProduct)` (consumable).
- **Product missing:** if the store product isn't loaded, skip the step. The backend doesn't block in that case.
- **On the paywall:** while the fee is ON, show the extra line "+ one-time setup {price} to activate your number" so the total cost is disclosed **before** subscribing.

### 7.3 Buy credits: `/buy-credits` (`buy_credits_view.dart`)
- **Not subscribed** (and `topupsRequireActiveSubscription`): show "Top-ups are available with Chesera Pro" and an **Upgrade** button. No packs.
- **Subscribed:**
  - A `CreditPackTile` list: credits, store price, badge ("Popular", "Best value"), and price per credit computed from `ProductDetails.rawPrice`.
  - The current balance with its breakdown.
  - The line "Top-up credits never expire and are used after your monthly credits."
  - Restore Purchases at the bottom (iOS requirement for the store screen as a whole).

### 7.4 Credit history: `/credit-history` (`credit_history_view.dart`)
- A paginated list of `CreditTransactionModel` (DRF page; reuse `Paginated` and `pagination_helper`).
- Rows: description, ±amount (green for grants, red for debits), "waived" label, date.
- Filter chips: All · Purchases · Usage · Expired.

### 7.5 My Plan: `/my-plan` (existing `my_plan_view.dart`)
- **Active plan card** (L83-185):
  - Plan name from the catalog. Store-localized price (not `amount` from the old record).
  - "Renews on {date}" / "Cancels on {date}" / "Payment problem".
  - Buttons: **Upgrade** (no plan) → `/paywall`; **Manage subscription**; **Buy credits**; **Restore purchases**.
- **New credits card:** `CreditsBalanceCard` with the breakdown, next expiry, a low-balance hint and a link to the credit history.
- **Usage card** (L405-463): replace the hardcoded "—" values and the TODO at L435-436 with `GET billing/usage/?period=current`: credits used, messages sent and received, and a per-type list.
- **Features card** (L512-587): replace the hardcoded list with `catalog.plan.features`.
- **Activation steps:** `PlanController.nextAction` maps `subscription_required` → a new `NextAction.subscribe` (opens the paywall), and `createProfile` → the setup-fee step first when required.

---

## 8. Out-of-credits & no-plan UX

| Situation (from `wallet.sendingBlockedReason` or an API error code) | UI |
|---|---|
| `insufficient_credits` (402) | `OutOfCreditsSheet`: "You're out of credits. Sending is paused — incoming messages still arrive and your follow-ups will resume after you top up." Buttons: **Buy credits** (`/buy-credits`) · Not now |
| `subscription_required` (403) | Sheet: "Messaging needs Chesera Pro." Buttons: **See plan** (`/paywall`) · Not now. Trial users also see **Try the demo** |
| `setup_fee_required` (403, number activation) | `SetupFeeStep` (§7.2) |
| `number_not_ready` (wallet reason) | Composer note: "Your number is being set up — usually ready within 1–3 business days." No purchase CTA |
| Balance is low (`wallet.lowBalance`) | Home `LowCreditsBanner` (amber): "{n} credits left — below 20% of your monthly credits." with a **Top up** button |
| Balance 0 | Home banner (red) + a disabled composer with an inline note and a **Buy credits** button |
| `pausedFollowups > 0` | Line on the Home banner and the lead detail: "{n} follow-ups paused — they'll resume when you add credits." |

**Where the hooks go**
- `lib/modules/messages/controllers/chat_controller.dart:125` and `new_message_controller.dart:138`. Replace the plain `SnackbarHelper.showError(e.message)` with:
  ```dart
  } on ApiException catch (e) {
    if (e.isInsufficientCredits) { BillingPrompts.outOfCredits(); credits.refreshWallet(); }
    else if (e.isSubscriptionRequired) { BillingPrompts.subscriptionRequired(); }
    else { SnackbarHelper.showError(e.message); }
  }
  ```
- **`BillingPrompts`** (`lib/core/utils/billing_prompts.dart`) shows bottom sheets using the router's navigator context, so controllers stay context-free. The app uses `GetMaterialApp.router` + go_router; use `AppRouter.router.routerDelegate.navigatorKey.currentContext`.
- **Composer:** `chat_input_bar.dart` wraps the send button in `Obx(() => credits.canSend ? … : disabled)`, with a one-line hint and a CTA. Reading messages is never blocked.
- **Home:** insert `CreditsBalanceCard` / `LowCreditsBanner` between the greeting row and `StatsRow` (`home_view.dart:65`). `HomeController.refreshData()` also calls `credits.refreshWallet()`.
- **Idempotency:** `MessagesRepositoryImpl.sendMessage` (`messages_repository_impl.dart:55`) sends `Idempotency-Key: <generateIdempotencyKey()>` per send attempt, and reuses the same key if the user taps "retry" on the same failed bubble. The key is generated with `Random.secure()`, 16 bytes, hex; no new package needed.
- **Credit estimate (optional, P2):** under the composer, show "≈ 2 credits · 2 SMS segments" using `lib/core/utils/sms_segments.dart`. It is a Dart port of backend §7.2 with the **same 13 test vectors**. In Dart, `String.length` already counts UTF-16 code units, which is what UCS-2 counting needs. The server stays authoritative.

---

## 9. Free trial & demo UX

**Trial state:** the user is not entitled and `wallet.trial.granted == true`.

- **Home / My Plan `DemoCard`:**
  > **You have {balance} free starter credits.** See Chesera in action: we'll text your phone ({masked phone}) from our demo number. Reply like a customer would and watch Chesera answer and capture the lead.
  > [Start demo]   ·   [Get my own number →]
  - **Start demo** → `POST /billing/demo/start/`.
    - Success: "Check your phone!" + refresh the wallet. The **demo lead** ("You (demo)", `isDemo`) appears in Leads.
    - 409 `business_profile_required` → route to Business Setup first.
    - 403 `demo_unavailable` → hide the card.
    - 402 → paywall prompt ("Your starter credits are used up").
- **Demo lead chat:** `ChatController` checks `lead.isDemo` and sends through `POST /billing/demo/messages/send/` (to the user's own phone only) instead of `sentdm/messages/send/`. Show a "DEMO" chip in the app bar and the lead tile.
- **After subscribing:** hide the DemoCard. The demo lead stays, marked "Demo".
- **Copy rule:** say "free starter credits", never "free trial".

---

## 10. Error handling

`lib/core/errors/app_exceptions.dart` (next to `isForbidden` at L25):
```dart
bool get isPaymentRequired     => statusCode == 402;
bool get isInsufficientCredits => code == 'insufficient_credits';
bool get isSubscriptionRequired=> code == 'subscription_required';
bool get isSetupFeeRequired    => code == 'setup_fee_required';
bool get isStoreUnavailable    => statusCode == 503 || code == 'store_unavailable';
```

**`network_exceptions.dart`:**
- `fromResponse` already copies `body['code']` and prefers `message`/`hint`.
- Add a fallback for **402**: "You're out of credits."
- **Don't** let the existing 403 fallback text ("You do not have access to this feature.") override a backend `message`.

**`api_client.dart`:**
- Add optional `headers` and `timeout` parameters to `post()` (and `get()`). Today the timeout is fixed at 30s (L31).
- `verifyPurchase` and `syncPurchases` use **60s**. A timeout maps to `VerifyOutcome.retry`, **never** to failure.

**`BillingRepositoryImpl.verifyPurchase`, HTTP → outcome:**
| HTTP | Outcome |
|---|---|
| 200 | `finished` (state from `code`) |
| 202 | `pending` |
| 409 / 422 | `finished` (read `finish_transaction` from `e.body`; show the message) |
| 503, 5xx, timeout, `isNetwork` | `retry` |
| 401 | Handled by `ApiClient` refresh; if the session expired, park the purchase |

**User-facing messages for purchase results:**
| Code | Message |
|---|---|
| `granted` | "Done! {n} credits added." / "Welcome to Chesera Pro!" |
| `already_granted` | "This purchase is already on your account." |
| `granted_to_other_account` | "This purchase was added to the Chesera account that made it." |
| `purchase_owned_by_other_account` | "This App Store/Google Play subscription belongs to another Chesera account. Sign in with that account, or manage the subscription in your store settings." |
| `invalid_purchase` | "We couldn't verify this purchase. If you were charged, contact support — you'll be refunded." |
| `test_purchase_not_entitled` | "Test purchases aren't enabled for this account." |
| `purchase_pending` | "Waiting for payment approval. We'll add it automatically." |

---

## 11. Changes to existing files

| File | Change |
|---|---|
| `pubspec.yaml` | §2 dependencies; `environment.sdk: ^3.12.0` |
| `android/app/build.gradle.kts` | Final `applicationId`/`namespace`; release `signingConfig` (§1.2) |
| `android/app/src/main/kotlin/...` | Move `MainActivity.kt` to the new package path |
| `ios/Runner.xcodeproj` | Bundle ID, team, In-App Purchase capability, StoreKit config (Debug scheme only) |
| `ios/Podfile` | Uncomment `platform :ios, '15.0'` |
| `lib/core/services/app_dependencies.dart` | Register `IBillingRepository`, `CreditsService`, `IapService`; `await iap.init()` before `runApp` (§5.2) |
| `lib/core/services/session_service.dart` | No API change. `IapService`/`CreditsService` listen to `authState` (login → verify parked + Android reconcile + refresh; logout → clear) |
| `lib/core/constants/api_endpoints.dart` | Billing endpoints (§3) |
| `lib/core/constants/app_routes.dart` + `lib/core/router/app_router.dart` | `/paywall`, `/buy-credits`, `/credit-history` (flat `GoRoute`s near L113) |
| `lib/data/datasources/api_client.dart` | Per-request `headers` and `timeout` (§10) |
| `lib/core/errors/app_exceptions.dart`, `network_exceptions.dart` | §10 getters and the 402 fallback |
| `lib/data/repositories/messages_repository_impl.dart` | `Idempotency-Key` header; demo-lead routing (§9) |
| `lib/modules/messages/controllers/chat_controller.dart` (L125), `new_message_controller.dart` (L138) | Billing-aware error handling (§8); demo-lead send |
| `lib/modules/messages/widgets/chat_input_bar.dart` | Disabled state + CTA when `!credits.canSend`; optional estimate |
| `lib/modules/home/views/home_view.dart` (~L65), `home_controller.dart` | Balance card / low-credit banner / demo card; refresh the wallet in `refreshData()` |
| `lib/modules/settings/views/my_plan_view.dart`, `controllers/plan_controller.dart` | §7.5 (real plan, usage, features; Subscribe/Manage/Restore; `NextAction.subscribe`; setup-fee step) |
| `lib/modules/settings/views/settings_view.dart` | ACCOUNT: "My Plan" trailing shows the plan + credits; add **Buy Credits**, **Restore Purchases**; add a **Delete Account** tile (above Log Out) → `/delete-account` |
| `lib/modules/settings/controllers/settings_controller.dart` | `planLabel` from `credits.subscription` (no longer `plan_type` arrays) |
| `lib/modules/settings/views/delete_account_view.dart` | If a subscription is active: "Deleting your account does **not** cancel your {store} subscription — cancel it first" + **Manage subscription**. Add "Your unused credits, including purchased top-ups, will be permanently lost" to the "You will lose" list |
| `lib/modules/settings/views/my_sms_number_view.dart`, `controllers/sms_number_controller.dart` | Not subscribed → "Get your dedicated number with Chesera Pro" CTA → paywall; `setup_fee_required` → setup-fee step; show the "1–3 business days" ETA while provisioning |
| `lib/data/models/settings_models.dart` | `PlanProgressModel.billing` (§13.9 of the backend doc) |
| `lib/data/models/lead_model.dart` | `isDemo` |
| `lib/shared/widgets/remote_legal_content.dart` / legal views | Keep the in-app pages; paywall links use the **public** URLs from the catalog |

---

## 12. Testing plan

### 12.1 Unit tests
Follow the existing `test/mocks` pattern.
- New mocks: `test/mocks/mock_billing_repository.dart`, `test/mocks/fake_store_gateway.dart` (with a controllable `purchaseStream` `StreamController`).
- Inject the platform through the gateway (`platform`, `isIOS`) instead of `dart:io Platform`, so both stores can be tested on any host.
- Build `PurchaseDetails(productID:, purchaseID:, verificationData: PurchaseVerificationData(localVerificationData: '', serverVerificationData: 'tok', source: 'google_play'), transactionDate: '…', status: …)` and set `pendingCompletePurchase = true` where needed.

`IapService` test cases:
| # | Scenario | Expect |
|---|---|---|
| 1 | purchased → verify 200 `granted` (iOS) | `completePurchase` called once; wallet applied; `PurchaseSucceeded` |
| 2 | purchased → verify 200 `granted`, `store_finalized: true` (Android) | `completePurchase` **not** called |
| 3 | purchased → verify 200 `store_finalized: false` (Android subscription) | `completePurchase` called |
| 4 | purchased → 503 / timeout / offline | **not** completed; queued for retry; retried on resume |
| 5 | purchased → 409 `purchase_owned_by_other_account` | completed; failure message shown |
| 6 | purchased → 200 `granted_to_other_account` | completed; info message |
| 7 | pending | no verify, no complete; `PurchasePending` |
| 8 | purchased while logged out | parked; verified after `authState → true` |
| 9 | canceled with `pendingCompletePurchase` | completed; idle |
| 10 | error `itemAlreadyOwned` (Android) | `queryPastPurchasesAndroid` → verify |
| 11 | buyPack on iOS / Android | `autoConsume` true / false respectively |
| 12 | buySubscription when entitled on the other store | no store call; "managed on other store" shown |
| 13 | restore with no events in 12s | `PurchaseNothingToRestore` after a wallet refresh |

Other unit tests:
- `CreditsService`: `canSend`/`isLow`/`canBuyPacks` from wallet fixtures; refresh debounce.
- `sms_segments_test.dart`: the **13 shared vectors** from backend §7.2.
- `BillingRepositoryImpl`: HTTP status → `VerifyOutcome` mapping (§10); JSON parsing of every §13 fixture. Copy the backend doc's JSON samples into `test/fixtures/billing/*.json`.
- `ApiException` getters for 402/403 bodies.

### 12.2 Widget tests
- **Paywall (iOS and Android variants):**
  - shows the store price string and "/ month";
  - shows the credits and the number;
  - shows the rollover and top-up lines;
  - shows the disclosure text;
  - Terms and Privacy links are present and tappable;
  - the Restore button is present;
  - with the setup fee ON, the setup line is shown and the Free-setup badge is hidden.
- **Buy credits:** packs hidden when not subscribed.
- **Out-of-credits sheet:** opens on a 402 from `ChatController` with a mocked repo.
- **Settings:** the Delete Account tile exists and navigates.

### 12.3 Device testing
1. **Local UI (iOS):** run with the StoreKit configuration file. Use Xcode's Transaction Manager to test Ask-to-Buy, refunds and interrupted purchases. These transactions are signed locally (environment "Xcode"); the backend accepts them **only in DEBUG**, so treat this as **UI testing only**.
2. **iOS Sandbox / TestFlight** against the staging backend (`sandbox_purchase_policy=accept_all`). Sign in with a **Sandbox Apple Account** (Settings → App Store → Sandbox Account). Monthly subscriptions renew on an accelerated schedule (minutes; configurable per sandbox tester).
3. **Android:** upload to **Internal testing**, install from the Play link, and use a **license tester** account. Monthly test subscriptions renew about every 5 minutes. Use the test cards *Always approves*, *Always declines* and *Slow test card* (pending).

### 12.4 Scenario matrix (run on both stores; backend expectations are in backend §20.4)
| Scenario | App-side expectation |
|---|---|
| Subscribe | Paywall → store sheet → "Welcome to Chesera Pro" → My Plan shows the renewal date, balance 1,000, number activation step |
| Renewal | Balance increases on the next wallet refresh; history shows "Monthly credits" |
| Cancel in store settings | My Plan: "Cancels on {date}"; still Pro until then |
| Payment failure (grace) | Banner "Problem with your payment" + Manage |
| Buy each pack | Credits added; Android pack can be bought again immediately (server consumed it) |
| Pending payment / Ask-to-Buy | "Waiting for approval"; credits appear later without user action |
| Kill the app right after paying | On relaunch the purchase is verified automatically (or already granted by webhook) |
| Airplane mode after paying | "Confirming your purchase…"; succeeds on reconnect/resume; never lost |
| Restore on a new device | Subscription restored; packs not duplicated |
| Two Chesera accounts, one store account | Second account gets the 409 message for the subscription |
| Subscribed on iOS, open Android | "Managed on the App Store"; Subscribe hidden; packs available |
| Out of credits | Composer disabled; 402 sheet; inbound still visible; paused follow-ups banner; top-up → resume |
| Trial demo | Start demo → SMS arrives on own phone → reply → AI answers → demo lead shows the conversation → credits drop → at 0, upgrade prompt |
| Delete account with an active subscription | Warning + Manage link shown before deleting |

---

## 13. Release checklists (App Store & Google Play)

### 13.1 App Store
- [ ] Paid Apps agreement active; Small Business Program enrolled.
- [ ] Bundle ID final; IAP capability on; Release build has **no** StoreKit config file.
- [ ] Subscription group "Chesera Pro" + `chesera_pro_monthly` + 3 consumables created, with localizations, review screenshot and notes. **Attached to this version.** Family Sharing off. No intro offer.
- [ ] Metadata: Privacy Policy URL; Terms of Use (EULA) link in the description or a custom EULA; subscription details described accurately.
- [ ] App Privacy questionnaire updated (Purchases).
- [ ] **Review notes:**
  - the review account email/phone and **static OTP**;
  - "Credits are used per message; the dedicated number takes 1–3 business days (10DLC registration), so the review account is pre-provisioned";
  - how to reach the paywall and buy a pack.
- [ ] Paywall disclosure, Restore, Manage, Terms/Privacy links, Delete Account all verified on a real device.
- [ ] Backend production: Server Notifications V2 URLs set; TEST notification received; review account on the sandbox allow-list.

### 13.2 Google Play
- [ ] Release-signed AAB (Play App Signing); `targetSdk` meets the current Play requirement (Flutter default 36).
- [ ] Billing library is PBL 8+ (`in_app_purchase_android ≥ 0.5.0`; we use 0.5.5 → PBL 9.1.0).
- [ ] Subscription `chesera_pro_monthly` / base plan `monthly` active; packs active; `pro_setup_fee` inactive until used.
- [ ] RTDN topic set, with "all notifications" for subscriptions **and one-time products**; test notification received.
- [ ] Data safety form (Purchase history etc.); **account deletion URL**; in-app Delete Account.
- [ ] Subscription disclosure + in-app **Manage/Cancel** link (Subscriptions policy).
- [ ] Internal → closed testing with license testers → production.

---

## 14. Implementation order
The backend phases are in backend §21. The app work depends on backend P2 (verify, catalog and wallet endpoints).

1. **P0:** identifiers, release signing, iOS capability and Podfile, store products, testers (§1).
2. **Contract layer:** endpoints, models + fixtures, `IBillingRepository`, `ApiClient` headers/timeout, `ApiException` getters (+ tests).
3. **Purchase engine:** `IStoreGateway`, `IapService` (+ the 13 unit tests), `CreditsService`, startup registration.
4. **Screens:** Paywall + disclosure, Buy credits, Credit history, My Plan wiring, Settings tiles (incl. Delete Account), Delete-account warning.
5. **Out-of-credits UX:** 402/403 handling, composer state, Home banners, paused follow-ups.
6. **Trial/demo:** DemoCard, demo lead routing.
7. **Setup-fee step:** built and tested now, hidden while the flag is OFF.
8. **Device testing:** the full matrix on both stores → release checklists.

---

## Appendix: References
- `in_app_purchase`: https://pub.dev/packages/in_app_purchase
- `in_app_purchase_android` changelog (PBL versions): https://pub.dev/packages/in_app_purchase_android/changelog
- `in_app_purchase_storekit` changelog (StoreKit 2 default): https://pub.dev/packages/in_app_purchase_storekit/changelog
- Play Billing Library deprecation timeline: https://developer.android.com/google/play/billing/deprecation-faq
- Play Billing integration (acknowledge/consume, 3-day rule): https://developer.android.com/google/play/billing/integrate
- Play subscriptions lifecycle: https://developer.android.com/google/play/billing/lifecycle/subscriptions
- `BillingFlowParams.setObfuscatedAccountId`: https://developer.android.com/reference/com/android/billingclient/api/BillingFlowParams.Builder
- Apple `appAccountToken`: https://developer.apple.com/documentation/appstoreserverapi/appaccounttoken
- App Store Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple auto-renewable subscriptions (sign-up screen requirements): https://developer.apple.com/app-store/subscriptions/
- Apple Developer Program License Agreement, Schedule 2: https://developer.apple.com/support/terms/apple-developer-program-license-agreement/
- Google Play Payments policy: https://support.google.com/googleplay/android-developer/answer/9858738
- Google Play Subscriptions policy: https://support.google.com/googleplay/android-developer/answer/9900533
- Google Play account deletion requirements: https://support.google.com/googleplay/android-developer/answer/13327111
