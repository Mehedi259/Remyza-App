# My Work Left (Chesera Pro IAP)

Things only **I** can do: accounts, consoles, keys and real-device testing. The app code is finished; see `app_work_left.md` for code follow-ups and `backend_work_left.md` for the backend developer.

Order matters: steps 1–4 unblock everything else.

---

## 1. Commit the app work
- [ ] Review the changes on branch `new_design`, then commit them. Nothing is committed yet.
- [ ] Don't commit `android/key.properties` or any `.jks` / `.keystore` file. They are already in `.gitignore`.

## 2. iOS project (Xcode)
- [ ] Open `ios/Runner.xcworkspace`, then Runner → **Signing & Capabilities**:
  - [ ] Set **Team** (Apple Developer account).
  - [ ] Confirm the Bundle Identifier is `com.chesera.app` (already set in code).
  - [ ] **+ Capability → In-App Purchase**.
- [ ] Register the App ID `com.chesera.app` in the Apple Developer portal, if Xcode doesn't do it automatically.
- [ ] (Optional, for local UI testing) File → New → **StoreKit Configuration File** → "Sync with App Store Connect".
  - Select it under Scheme → Run → Options → StoreKit Configuration.
  - **Debug scheme only**: never in Release.

## 3. Android release signing
- [ ] Create an upload keystore:
  ```bash
  keytool -genkey -v -keystore ~/chesera-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
  ```
- [ ] Create `android/key.properties` (git-ignored):
  ```properties
  storePassword=...
  keyPassword=...
  keyAlias=upload
  storeFile=~/chesera-upload.jks
  ```
- [ ] Back up the keystore and its passwords somewhere safe. Losing them means you can't update the app.
- [ ] Build a release AAB: `flutter build appbundle --release`.

> The package name `com.chesera.app` **can't change after the first Play upload**. Be sure before uploading.

## 4. App Store Connect
- [ ] **Agreements, Tax, and Banking**: the *Paid Apps* agreement must be **Active**. Without it, products come back empty.
- [ ] Enroll in the **App Store Small Business Program** (15% commission instead of 30%).
- [ ] Create the app record with bundle ID `com.chesera.app`.
- [ ] **Subscriptions** → group **"Chesera Pro"** → product `chesera_pro_monthly`:
  - 1 month, **$99.00**.
  - Display name "Chesera Pro"; description "1,000 credits every month + your own business number".
  - **No introductory offer. Family Sharing OFF.**
  - Review screenshot: the paywall. Review notes: what credits are and how to test.
- [ ] **In-App Purchases → Consumable**: `credits_250` ($15), `credits_1000` ($45), `credits_5000` ($175). Family Sharing OFF.
- [ ] Create `pro_setup_fee` ($99) as a consumable, but **don't submit it** until the setup fee is turned ON.
- [ ] **App Information**: Privacy Policy URL (public). Put a Terms of Use (EULA) link in the App Description.
- [ ] **App Privacy**: declare Purchases, phone number, email, contacts and messages (as applicable).
- [ ] **Users and Access → Sandbox**: create sandbox tester(s). Use a fresh email, not a real Apple ID.
- [ ] Generate an **In-App Purchase key** (Users and Access → Integrations) and give the backend developer:
  - the `.p8` file;
  - the Key ID;
  - the Issuer ID;
  - the App Apple ID.
- [ ] With the first submission, **attach the subscription and the 3 packs to the app version**.

## 5. Google Play Console
- [ ] **Payments profile** (merchant account) linked.
- [ ] Create the app with package `com.chesera.app`.
- [ ] Upload the release-signed AAB to **Internal testing** first. Play won't let you create products before this.
- [ ] Enroll in **Play App Signing**.
- [ ] **Monetize → Subscriptions** → `chesera_pro_monthly`:
  - Base plan **`monthly`**: auto-renewing, 1 month, **$99.00**.
  - Grace period and account hold ON (the defaults).
  - Pause OFF. No offers.
- [ ] **Monetize → In-app products**: `credits_250`, `credits_1000`, `credits_5000` (active) and `pro_setup_fee` (**inactive** for now). Multi-quantity OFF.
- [ ] **Setup → License testing**: add tester Google accounts, set to RESPOND_NORMALLY.
- [ ] **App content**:
  - [ ] Data safety: Financial info → Purchase history, plus contacts/messages, phone and email.
  - [ ] **Account deletion URL** (public web page).
- [ ] Create a **service account** with Play Console access (financial data + manage orders) and give its JSON key to the backend developer.
- [ ] Create a **Pub/Sub topic** for Real-time Developer Notifications (or let the backend developer do it). Turn on notifications for subscriptions **and** one-time products.

## 6. Legal pages (public, no login)
The backend defaults are these URLs. Make sure each one is a real public page, or change them in admin → Billing & Credits settings.
- [ ] Terms of Use: `https://trychesera.com/legal/terms`
- [ ] Privacy Policy: `https://trychesera.com/legal/privacy`
- [ ] Account deletion: `https://trychesera.com/account/delete`

## 7. Hand-offs
- [ ] Send `backend_work_left.md` to the backend developer.
- [ ] Give them the Apple key (step 4) and the Google service-account JSON (step 5).
- [ ] Agree on a **review account** with a **static OTP** for Apple/Google reviewers. It should be pre-provisioned with a number, because real number setup takes 1–3 business days.
- [ ] Ask them to set `sandbox_purchase_policy=accept_all` on **staging** so test purchases grant credits.

## 8. Device testing (after 1–7 and the backend's P0 items)
Run on **both** stores. iOS: TestFlight + sandbox account. Android: Internal testing + license tester.

| # | Scenario | Expected |
|---|---|---|
| 1 | Subscribe | "Welcome to Chesera Pro" → My Plan shows the renewal date and 1,000 credits |
| 2 | Renewal (sandbox renews every few minutes) | Balance goes up; history shows monthly credits |
| 3 | Cancel in store settings | My Plan: "Cancels on {date}" |
| 4 | Payment failure (grace) | "Payment problem" banner + Manage |
| 5 | Buy each pack | Credits added; Android can buy the same pack again right away |
| 6 | Pending payment (Slow test card / Ask-to-Buy) | "Waiting for approval"; credits arrive later on their own |
| 7 | Kill the app right after paying | Purchase is verified on the next launch |
| 8 | Airplane mode after paying | "Confirming your purchase…"; succeeds after reconnecting |
| 9 | Restore on a new device | Subscription restored; packs not duplicated |
| 10 | Two Chesera accounts, one store account | Second account gets the "belongs to another account" message |
| 11 | Subscribed on iOS, open Android | "Billed through the App Store"; Subscribe hidden |
| 12 | Out of credits | Send disabled; out-of-credits sheet; incoming still visible; top-up resumes sending |
| 13 | Delete account with an active plan | Warning + Manage link before deleting |

## 9. Store submission checklist
- [ ] Paywall: price, "/ month", credits, number, rollover line, auto-renew text, Terms, Privacy, Restore. Check each on a real device.
- [ ] Manage subscription opens the store page.
- [ ] Delete Account is reachable from Settings.
- [ ] No "free trial" wording anywhere (use "free starter credits").
- [ ] Release build has **no** StoreKit configuration file.
- [ ] Review notes:
  - the review account and static OTP;
  - "credits are used per message";
  - "the number takes 1–3 business days, so the review account is pre-provisioned";
  - how to reach the paywall.
