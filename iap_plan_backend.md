# Chesera Pro — In-App Purchases & Credits
## Backend Implementation Plan (Django · `Remyza-Backend`)

| | |
|---|---|
| **Status** | Plan, ready to implement |
| **Date** | 2026-11-09 |
| **Backend repo** | `Remyza-Backend` (Django 6, DRF, SimpleJWT, Celery, Postgres, Sent.dm) |
| **Admin panel** | `dashboard/` (Next.js 16) in the same repo |
| **Companion doc** | `iap_plan_app.md` (Flutter). Both docs share **one contract**: product IDs, endpoints, JSON fields and error codes are identical. |

---

## Table of contents
0. [Read me first](#0-read-me-first)
1. [Current state (what the API does today)](#1-current-state-what-the-api-does-today)
2. [Store product catalog](#2-store-product-catalog)
3. [Architecture overview](#3-architecture-overview)
4. [Data model](#4-data-model)
5. [Admin-editable configuration](#5-admin-editable-configuration)
6. [Credit engine](#6-credit-engine)
7. [Pricing & metering](#7-pricing--metering)
8. [Out-of-credits and no-plan behaviour](#8-out-of-credits-and-no-plan-behaviour)
9. [Store purchase verification](#9-store-purchase-verification)
10. [Store server notifications (webhooks)](#10-store-server-notifications-webhooks)
11. [Entitlement (who is "Pro")](#11-entitlement-who-is-pro)
12. [Free trial & demo mode](#12-free-trial--demo-mode)
13. [Client API contract (JSON)](#13-client-api-contract-json)
14. [Admin API & dashboard](#14-admin-api--dashboard)
15. [Background jobs (Celery)](#15-background-jobs-celery)
16. [Account deletion](#16-account-deletion)
17. [Security checklist](#17-security-checklist)
18. [Environment variables & dependencies](#18-environment-variables--dependencies)
19. [Store console setup (backend-owned parts)](#19-store-console-setup-backend-owned-parts)
20. [Testing plan](#20-testing-plan)
21. [Rollout phases & checklists](#21-rollout-phases--checklists)
- [Appendix A — Unrelated issues found while reading the API](#appendix-a--unrelated-issues-found-while-reading-the-api)
- [Appendix B — References](#appendix-b--references)

---

## 0. Read me first

### 0.1 What we are building
- **One plan, "Chesera Pro":** an auto-renewing monthly subscription sold through **Apple In-App Purchase** and **Google Play Billing**. It includes 1,000 credits per month and 1 dedicated number.
  - It has a $99 one-time setup fee, **OFF at launch**.
  - While the fee is OFF, the app shows a "Free setup" marketing badge.
- **Credits** are charged when messages are sent or received. Every cost is a separate admin setting, and inbound and outbound always have separate settings.

  | Usage | Default cost |
  |---|---|
  | SMS outbound | 1 credit per segment |
  | SMS inbound | 1 credit |
  | MMS | 3 credits |
  | WhatsApp | 1 credit per 24-hour conversation |
  | Email | 0 credits |

- **Rollover:** unused monthly credits carry over for 1 month, then expire. The on/off switch and the number of months are editable.
- **Top-up packs** (consumable IAPs): 250 credits for $15, 1,000 for $45 and 5,000 for $175. Pack credits **never expire** and are spent **only after the monthly allocation runs out**.
- **Free trial:** 50 credits with no card and **no dedicated number**. Trial credits are spent in **demo mode**: the user messages their *own* phone from a Chesera demo number and sees the AI reply and the lead-capture flow.
- **When credits run out:**
  - Sending pauses.
  - Inbound still arrives.
  - The dashboard stays fully usable.
  - The app prompts the user to buy more.
  - Follow-ups **pause** instead of failing.
  - A warning goes out when credits drop **below 20%**.

### 0.2 Decisions locked with the product owner
| # | Decision |
|---|---|
| D1 | **Trial = demo on own phone.** Trial users can only message their own verified phone, through a shared Chesera **demo** sender. Replies route back by the sender's phone. |
| D2 | **Top-up packs are for subscribers only.** This is enforced in the catalog and UI. The backend **always credits a paid purchase**, even if the plan lapsed during checkout. Pack credits survive a lapse and work again after resubscribing. |
| D3 | **The setup fee is a separate one-time consumable IAP** (`pro_setup_fee`), hidden while OFF. It **gates dedicated-number provisioning, not the subscription**, because a subscription can be started or resumed from the store's settings outside the app. |
| D4 | **Inbound at 0 balance** is delivered and its charge is recorded as **waived**. The balance never goes negative. |

### 0.3 Honest suggestions & risks (please read)
1. **Prices cannot be edited from the admin panel.** With IAP, Apple and Google own the price (App Store Connect / Play Console), and the app must show the store's *localized* price. The admin panel controls everything else: credits per plan or pack, credit costs, rollover, trial, warnings, which packs are visible, badges, the setup-fee switch, and a *reference* price used only for analytics.
   - To change a price, change it in **both** consoles. Store rules then apply: Apple may require subscriber consent for increases, and Google uses **opt-in** increases by default (existing subscribers keep the old price unless they accept).
   - To change "what $15 buys", edit the pack's credits in admin. That takes effect immediately.
2. **Expiring monthly credits and Apple's rules.** Guideline 3.1.1 says *credits purchased via IAP may not expire*. Our **top-ups never expire**, so they comply. Guideline 3.1.2(a) says *subscriptions may include consumable credits*, so the monthly credits are framed as the **plan's monthly allowance**. The rollover rule must be disclosed on the paywall. The residual review risk is moderate; clear disclosure is the mitigation.
3. **Don't call it a "free trial" in store terms.** We are *not* using a store introductory offer; the 50 credits come from the backend. Say "**50 free starter credits**" in the app so reviewers don't expect a subscription trial.
4. **The dedicated number is not instant.** 10DLC registration takes **1–3 business days**. This must be stated **before purchase** ("Usually ready within 1–3 business days"), otherwise expect refund requests and review rejections.
5. **App Review needs a working login.** Login is OTP by SMS or email, so we need an allow-listed **review account** with a static OTP and a pre-provisioned number (§12.6).
6. **Fees.** Enroll in the **Apple Small Business Program** (15% instead of 30%). Google charges 15% on subscriptions (10% service fee + 5% billing fee in the US since 2026-06-30). Net on $99 is about **$84.15** on both stores.
7. **US external purchase links** are currently allowed on both stores but are still in litigation. The design is provider-agnostic, so web checkout (for example Stripe) for US users can be added later to save fees. It is **not** in this scope.
8. **Refund abuse on packs.** Apple sends `CONSUMPTION_REQUEST` when a customer asks for a refund. We may answer only with the customer's consent. Phase 2: add a consent line to the Terms and answer with usage data to reduce refund abuse.
9. **MMS is not wired today.** The Sent.dm client has no media parameter and the webhook parser extracts no media. The MMS costs (3 credits) and code paths are built, but nothing triggers them until media support is added (§7.10).
10. **Ship enforcement in shadow mode first** (§21). The meter logs "would charge" for a week before it blocks anyone.

### 0.4 Glossary
| Term | Meaning |
|---|---|
| **Bucket** | A batch of credits from one source (trial, a month, a pack, admin) with a `remaining` count and an optional `expires_at`. |
| **Ledger** | An append-only list of `CreditTransaction` rows. Each row can touch several buckets through `CreditTransactionLine` rows. |
| **Reservation** | A debit taken *before* calling Sent.dm. It is **settled** if the send succeeds and **released** (refunded) if it fails. |
| **Entitlement** | Whether a user is currently "Pro", computed from verified store data only. |
| **Billing account token** | A per-user UUID sent as `applicationUserName` → Apple `appAccountToken` / Google `obfuscatedAccountId`. It ties store purchases to Chesera users. |

---

## 1. Current state (what the API does today)

### 1.1 Existing endpoints this work touches
All paths are under `/api/v1/`.

| Endpoint | Today | Change |
|---|---|---|
| `POST user-subscription/` (`subscription/views.py` `UserSubscriptionViewSet`) | Saves whatever the app sends. `is_subscription_active` and `expiry_date` come from the client. No store verification. | **Close for clients (410 Gone)**. Keep `GET` (own history, read-only). Replaced by `POST billing/purchases/verify/`. |
| `GET me/` (`accounts/views.py:824`) | Returns `has_active_subscription`, `plan_type` and `expires_at`. **Bug:** trailing commas at L854-855 turn `plan_type` and `expires_at` into 1-element arrays. | Fix the bug. Add a `billing` summary block. Remove the legacy free-trial fields. |
| `GET me/plan-and-progress/` (`accounts/views.py:1044`) | Subscription step plus Sent.dm activation steps. | Add a `billing` block (wallet summary + subscription). The subscription step uses verified entitlement. |
| `DELETE me/` (`accounts/views.py:877`) | `user.delete()`, which cascades everything, including subscription records. | Records that must outlive the user switch to SET_NULL (§16). |
| `POST client/auth/verify-otp/` (`accounts/views.py:172`) | Registers or logs in. | On first successful **register** verification, grant the trial (§12.1). Add the review-account static OTP (§12.6). |
| `POST sentdm/messages/send/` and `send-sandbox/` (`sentdm/views.py:687,733`) | Sends via `send_sentdm_message` with no lead and the AUTO channel. | Meter it (§7.6): resolve the lead, use a concrete channel, take an `Idempotency-Key`. Return 402 on insufficient credits. |
| `POST sentdm/profiles/create/` (`sentdm/views.py:385`) | Requires `HasActivePaidSubscription`. Provisions the number. | Also requires the setup fee to be paid (when enabled) and a non-test entitlement unless allowed (§11.5). |
| `POST sentdm/webhooks/inbound/` (`sentdm/views.py:787`) | Stores inbound, runs the AI reply, all in one DB transaction. | Two-phase refactor plus metering (§7.5). Demo branch (§12). |
| `GET admin/subscriptions/`, `admin/revenue/*`, `admin/users/*` | Hardcoded labels `"$79/month"` and `"14 days free"` (`subscription/views.py:178,182`) and `"$84/month"` (`accounts/views.py:453`). | Read from `BillingPlan`. Revenue comes from verified `StoreTransaction` rows. |
| `GET/PATCH admin/settings/general/` (`core/views.py:45`) | Singleton settings pattern (`GeneralSettings.get_solo()`). | Reuse the pattern for `CreditSettings`. |
| `GET terms/`, `GET privacy/` (`supports/views.py`) | **Require login.** | Add **public** pages (`/legal/terms`, `/legal/privacy`). Both stores need reachable URLs (§16, §19). |

### 1.2 Gaps this plan closes
- No credits, balance, ledger, metering, segment counting or WhatsApp conversation record.
- No server-side verification of Apple/Google purchases; no store webhooks; no `cryptography`/Google auth libraries.
- `SentDMWebhookEvent.event_id` is not unique. A repeated webhook delivery re-runs the AI reply (and would double-charge).
- `process_sentdm_webhook_event` (`sentdm/services.py:1621`) holds one DB transaction across an LLM call and a Sent.dm HTTP call.
- Follow-ups have no "paused" state. The every-minute beat job can run overlapping batches.
- No public legal or account-deletion URLs. No App Review login path.

---

## 2. Store product catalog

Create the same IDs in both consoles so the app and backend share one list.

| Code | Type | Apple product ID | Google product ID | Price (store-set) | Grants |
|---|---|---|---|---|---|
| `chesera_pro_monthly` | Auto-renewable subscription | `chesera_pro_monthly` (group **"Chesera Pro"**, 1 month) | `chesera_pro_monthly`, base plan **`monthly`** (auto-renewing, P1M) | $99.00 | Pro entitlement + 1,000 credits per paid period |
| `credits_250` | Consumable | `credits_250` | `credits_250` (one-time) | $15.00 | 250 non-expiring credits |
| `credits_1000` | Consumable | `credits_1000` | `credits_1000` | $45.00 | 1,000 non-expiring credits |
| `credits_5000` | Consumable | `credits_5000` | `credits_5000` | $175.00 | 5,000 non-expiring credits |
| `pro_setup_fee` | Consumable (one-time service) | `pro_setup_fee` | `pro_setup_fee` | $99.00 | Sets `setup_fee_paid_at`; unlocks number provisioning |

**Notes**
- **No introductory offers or free-trial offers in either store.** The trial is backend credits only.
- **Family Sharing: OFF** for every product. The backend also rejects `inAppOwnershipType = FAMILY_SHARED`.
- **Google multi-quantity: OFF** for packs (quantity is always 1).
- **`pro_setup_fee` is consumable on purpose.** A non-consumable belongs to the Apple ID forever, which conflicts when two Chesera accounts share an Apple ID. The backend records "paid" once per Chesera account. Create the product now, but **submit it for review only when the fee is turned ON**, with an app build that shows it. A reviewer must be able to see it.
- **Google grace period / account hold:** keep the defaults (hold = 60 days minus grace). The backend handles both states (§11.1).
- `$15 / $45 / $99 / $175` are valid price points on both stores; double-check them in the price picker.

---

## 3. Architecture overview

```
                    ┌──────────────── Flutter app ────────────────┐
                    │ in_app_purchase → purchaseStream            │
                    │ POST billing/purchases/verify  (JWS/token)  │
                    └───────────────┬─────────────────────────────┘
                                    │
 Apple ASSN v2 ──► POST billing/webhooks/apple ─┐
 Google RTDN  ──► POST billing/webhooks/google ─┤      (verify signature/JWT, store, 200 fast)
                                                ▼
                         ┌── subscription app (store side) ──┐
                         │ verification.py  apple.py google.py│
                         │ reconciler: sync_subscription_from_store()
                         │ StoreTransaction / UserSubscription │
                         └──────────────┬─────────────────────┘
                                        │ grant / revoke (idempotent)
                         ┌──────────────▼─────────────────────┐
                         │ credits app (wallet side)           │
                         │ CreditAccount → Buckets → Ledger    │
                         │ pricing.py  segments.py  metering.py│
                         └──────────────┬─────────────────────┘
                                        │ reserve / settle / release / charge_inbound
             ┌──────────────────────────┼───────────────────────────────┐
     user send (sentdm views)   follow-ups (beat)   inbound webhook + AI reply   demo
```

**Django apps**
- **`subscription`** (existing, extended) is the store side: plans, store products, verification, notifications and entitlement.
- **`credits`** (new) is the wallet side: settings, accounts, buckets, ledger, pricing, metering, WhatsApp windows, trial and demo, alerts.
- **`sentdm`**, **`crm`**, **`accounts`** and **`notifications`** get small, targeted changes at the hook points (§7.4).

---

## 4. Data model

> All new models extend `common.BaseModel` unless noted. "FK SET_NULL" means `on_delete=models.SET_NULL, null=True, blank=True`.

### 4.1 `subscription` app

#### `BillingPlan` (new)
| Field | Type | Default / notes |
|---|---|---|
| `code` | Char(50), unique | `chesera_pro` |
| `name` | Char(100) | `Chesera Pro` |
| `description` | Text | Marketing copy shown on the paywall |
| `monthly_credits` | PositiveInt | `1000`. Snapshotted into each monthly bucket at grant time |
| `dedicated_numbers` | PositiveSmallInt | `1` |
| `features` | JSON (list[str]) | Paywall bullet list (admin-editable) |
| `reference_price_usd` | Decimal(10,2) | `99.00`. **Analytics and fallback display only; the store price wins** |
| `setup_fee_enabled` | Bool | `False` |
| `free_setup_badge_enabled` | Bool | `True` (shown only while the setup fee is OFF) |
| `free_setup_badge_text` | Char(60) | `Free setup` |
| `is_active` | Bool | `True` |
| `sort_order` | SmallInt | `0` |

#### `StoreProduct` (new): one row per product *code*, carrying both stores' IDs
| Field | Type | Notes |
|---|---|---|
| `code` | Char(80), unique | e.g. `credits_250` |
| `kind` | Choice | `subscription` · `credit_pack` · `setup_fee` |
| `plan` | FK `BillingPlan` SET_NULL | For `subscription` and `setup_fee` |
| `apple_product_id` | Char(150), unique when not blank | |
| `google_product_id` | Char(150), unique when not blank | |
| `google_base_plan_id` | Char(80) | Subscriptions only, e.g. `monthly` |
| `credits` | PositiveInt | Packs: credits granted. Subscription: ignored (uses `plan.monthly_credits`) |
| `reference_price_usd` | Decimal(10,2) | Analytics only |
| `badge_text` | Char(40), blank | e.g. "Best value" |
| `is_active` | Bool | Inactive means it is hidden in the catalog **but still honoured** if bought (late or offline purchases) |
| `sort_order` | SmallInt | |

#### `UserSubscription` (existing, extended)
Changes:
- `user` → **SET_NULL** (was CASCADE).
- `organization` → **SET_NULL** (was CASCADE). Without this, the `Organization.owner` cascade still deletes the row.
- New fields:

| Field | Type | Notes |
|---|---|---|
| `store_product` | FK `StoreProduct` SET_NULL | |
| `entitlement_state` | Choice | `pending`, `active`, `grace_period`, `billing_retry`, `on_hold`, `paused`, `canceled` (auto-renew off, still active until period end), `expired`, `revoked`, `superseded` |
| `current_period_start` / `current_period_end` | DateTime | `expiry_date` is kept in sync for existing admin code |
| `grace_period_expires_at` | DateTime null | |
| `app_account_token` | UUID null, indexed | Apple `appAccountToken` / Google `obfuscatedExternalAccountId` |
| `linked_purchase_token` | Text, blank | Google upgrade/resubscribe chain |
| `superseded_by` | FK self SET_NULL | |
| `verified_at` | DateTime null | **Only verified rows count for entitlement** |
| `last_synced_at` | DateTime null | |
| `is_test` | Bool | Sandbox / license-tester purchase |

Constraints:
- `UniqueConstraint(["medium","original_transaction_id"], condition=~Q(original_transaction_id=""))`
- `UniqueConstraint(["medium","purchase_token"], condition=~Q(purchase_token=""))`

Keep maintaining `is_subscription_active` (= entitled) and `status` for backward compatibility with the admin analytics.

#### `StoreTransaction` (new): one row per verified store charge (each subscription period, each pack, the setup fee)
| Field | Type | Notes |
|---|---|---|
| `platform` | Choice `apple`/`google` | |
| `kind` | Choice | Same values as `StoreProduct.kind` |
| `store_product` | FK SET_NULL | |
| `product_id` | Char | Raw store product ID |
| `user` | FK User SET_NULL | Null while **unclaimed** (webhook arrived before the app verified) |
| `subscription` | FK `UserSubscription` SET_NULL | |
| `transaction_id` | Char(255) | Apple `transactionId` / Google `orderId` (for subscriptions, the period's `latestSuccessfulOrderId`). If no orderId yet: `token:<sha256(token)>` |
| `original_transaction_id` | Char | Apple |
| `purchase_token` | Text | Google |
| `app_account_token` | UUID null | |
| `environment` | Choice | `production` · `sandbox` · `xcode` |
| `is_test` | Bool | |
| `state` | Choice | `pending`, `pending_claim`, `granted`, `rejected`, `refunded`, `revoked` |
| `purchase_date`, `period_start`, `period_end` | DateTime | Periods for subscriptions |
| `price_amount` / `currency` | Decimal / Char | Apple `price` (milli-units ÷ 1000) and `currency`; Google `recurringPrice` for subscriptions, else the reference price (flagged `estimated`) |
| `credits_granted` | Int | |
| `credit_bucket` | FK `credits.CreditBucket` SET_NULL | |
| `finalized_at` | DateTime null | Google acknowledge/consume done |
| `finalize_attempts` | SmallInt | |
| `refunded_at`, `rejection_code` | | |
| `raw` | JSON | The decoded store payload (never raw secrets) |

Constraint: `UniqueConstraint(["platform","transaction_id"])`.

#### `StoreNotification` (new): the raw webhook log
`platform`, `notification_id` (Apple `notificationUUID` / Pub/Sub `messageId`, **unique per platform**), `notification_type`, `subtype`, `environment`, `signed_at`, `status` (`received`/`processed`/`failed`/`ignored`), `attempts`, `error`, `payload` (decoded JSON), `processed_at`.

### 4.2 `credits` app (new)

#### `CreditSettings`: singleton (`get_solo()` like `core.GeneralSettings`)
All fields are listed in §5.

#### `CreditAccount`
| Field | Type | Notes |
|---|---|---|
| `user` | O2O User CASCADE | Created at signup (`get_or_create` helper used everywhere) |
| `billing_account_token` | UUID, unique, default `uuid4` | **Never regenerate.** Sent to the stores as `applicationUserName` |
| `balance` | Int ≥ 0 | Cache. Recomputed inside every locked operation |
| `low_balance_alerted` | Bool | Re-armed when a grant lifts the balance to or above the threshold |
| `exhausted_alerted` | Bool | Same re-arm rule |
| `setup_fee_paid_at` | DateTime null | |
| `trial_granted_at` | DateTime null | |

Wallet lookup from messaging code: `profile.organization.owner` → `CreditAccount` (Organization.owner is OneToOne to User).

#### `CreditBucket`
| Field | Type | Notes |
|---|---|---|
| `account` | FK CASCADE | |
| `source` | Choice | `trial`, `subscription`, `topup`, `admin_grant`, `refund_reversal` |
| `granted` / `remaining` | PositiveInt | CheckConstraint `0 ≤ remaining ≤ granted` |
| `expires_at` | DateTime null | `null` = never expires |
| `priority` | SmallInt | Tie-breaker among non-expiring buckets: trial 10, admin_grant 20, refund_reversal 30, topup 90 |
| `period_start` / `period_end` | DateTime null | Subscription buckets |
| `store_transaction` | FK SET_NULL | |
| `idempotency_key` | Char(200), unique | e.g. `grant:pack:apple:2000000812345678` |
| `revoked_at` | DateTime null | |
| `note` | Char(255) | Admin reason |

Index: `(account, expires_at)`.

#### `CreditTransaction` (ledger header) and `CreditTransactionLine`
| Field | Type | Notes |
|---|---|---|
| `account` | FK CASCADE | |
| `kind` | Choice | `grant`, `debit`, `inbound_charge`, `release`, `expire`, `revoke`, `adjust` |
| `status` | Choice | `reserved` → `settled` / `released` (debits); grants and others are `settled` |
| `amount` | Int (signed) | Debits are negative |
| `waived` | Int ≥ 0 | The part of an inbound charge not collected (D4) |
| `usage_type` | Choice null | `sms_outbound`, `sms_inbound`, `mms_outbound`, `mms_inbound`, `whatsapp_conversation_inbound`, `whatsapp_conversation_outbound`, `email_outbound`, `email_inbound` |
| `purpose` | Choice null | `direct`, `follow_up`, `ai_reply`, `demo`, `control` |
| `channel` / `direction` | Char | |
| `units` / `unit_rate` | Int | e.g. 3 segments × 1. **The rate is snapshotted** |
| `counterparty_e164` | Char(20), indexed | For the inbound cap and analytics |
| `organization`, `lead` | FK SET_NULL | |
| `reference_type` / `reference_id` | Char | e.g. `sentdm_message` / id |
| `idempotency_key` | Char(200), unique | See §6.5 |
| `balance_after` | Int | |
| `sandbox` | Bool | Sent.dm sandbox or store test |
| `created_by` | FK User SET_NULL | Admin adjustments |
| `settled_at` | DateTime null | |
| `metadata` | JSON | Encoding, segments, Sent.dm IDs, `uncertain` flag |

`CreditTransactionLine`: `transaction` FK CASCADE, `bucket` FK CASCADE, `amount` (signed). It records exactly which buckets were touched, so a release restores the same buckets.

Index: `(account, counterparty_e164, created_at)`.

#### `WhatsAppConversationWindow`
`account` FK, `organization` FK SET_NULL, `lead` FK SET_NULL, `contact_e164`, `opened_at`, `expires_at`, `opened_by` (`lead`/`business`), `charge_transaction` FK SET_NULL.

Index: `(account, contact_e164, expires_at)`.

#### `TrialClaim`
`phone_hmac` (Char(64), **unique**) = HMAC-SHA256(server secret, E.164 phone), `user` FK SET_NULL, `claimed_at`. It survives account deletion, so re-registering can't re-claim the trial. Disclose this retention in the Privacy Policy.

#### `DemoOptOut`
`phone_hmac` (unique) and `created_at`. This is the global opt-out for the demo number (STOP).

### 4.3 Changes to existing models
| Model | Change | Migration notes |
|---|---|---|
| `accounts.User` | Add `phone_e164` (Char(20), unique, nullable) and `phone_verification_method` (`sms`/`admin_fallback`/`review`) | Data migration normalizes the existing `phone_number` with `phonenumbers` (default region from `country_code`). Unparseable numbers get null plus a warning log |
| `crm.Lead` | Add `is_demo` (Bool, default False, indexed) | |
| `crm.AutomatedFollowUpStatus` | Add `SENDING = "sending"` and `PAUSED = "paused"` | `max_length=20` already fits |
| `crm.AutomatedFollowUp` | Add `paused_at` (DateTime null) and `pause_reason` (`no_credits` / `subscription_inactive`, blank) | |
| `sentdm.SentDMWebhookEvent` | `event_id` unique when not blank (filled from the `x-webhook-id` header) | Dedupe existing rows first |
| `notifications.NotificationType` | Add `credits_low`, `credits_exhausted`, `followups_paused`, `purchase_completed`, `subscription_renewed`, `subscription_billing_issue`, `subscription_expired`, `ai_reply_skipped` | Add matching `NotificationTemplates` methods (use `safe_notify`) |
| `subscription.UserSubscription` | See §4.1 | Existing unverified rows: `verified_at = NULL`, so they **stop granting access** (§11.3) |

---

## 5. Admin-editable configuration

Everything in this section is editable from the dashboard (§14).
- The settings are cached in Redis (`credits:settings:v1`) and the cache is cleared on save.
- Every change writes a `core.AuditLog` row with the before and after values.
- Values are **snapshotted** into each charge or grant, so history never changes.

### 5.1 `CreditSettings` (singleton)
| Group | Field | Default | Meaning |
|---|---|---|---|
| **Mode** | `enforcement_mode` | `shadow` | `shadow` = calculate and log "would charge" but never block or debit. `enforce` = live. Admins can switch back to `shadow` as an emergency kill-switch |
| **SMS** | `sms_outbound_per_segment` | 1 | Credits per outbound SMS segment (RCS is billed the same as SMS) |
| | `sms_inbound_per_message` | 1 | Credits per inbound SMS |
| | `sms_inbound_charge_mode` | `per_message` | Or `per_segment` |
| | `sms_segment_mode` | `carrier` | `carrier` = GSM-7/UCS-2 segmentation (what carriers and Sent.dm bill). `fixed_160` = ceil(characters ÷ 160) |
| **MMS** | `mms_outbound` | 3 | Per outbound MMS |
| | `mms_inbound` | 3 | Per inbound MMS |
| **WhatsApp** | `whatsapp_inbound_conversation` | 1 | Charged once when a **lead's** message opens a conversation window |
| | `whatsapp_outbound_conversation` | 1 | Charged once when the **agent's** message opens a window |
| | `whatsapp_window_hours` | 24 | Window length, counted from the opening message |
| **Email** | `email_outbound` / `email_inbound` | 0 / 0 | Ready for future email-to-lead |
| **Abuse** | `inbound_charge_cap_per_sender_per_day` | 20 | After this many charged inbound messages from one sender in 24h, the rest are delivered and waived |
| **Allowance** | `rollover_enabled` | True | |
| | `rollover_months` | 1 | Months unused monthly credits survive after their period ends |
| | `renewal_grace_hours` | 72 | Only when rollover is OFF: monthly credits stay usable this long past `period_end` while a renewal is being confirmed |
| **Alerts** | `low_balance_threshold_percent` | 20 | Warn when the balance is **below** this % of the reference allowance (the plan's monthly credits, or the trial credits for trial users) |
| | `low_balance_email_enabled` | True | |
| | `exhausted_email_enabled` | True | |
| **Trial / demo** | `trial_enabled` | True | |
| | `trial_credits` | 50 | |
| | `trial_credit_expiry_days` | null | null = never expires |
| | `demo_enabled` | True | |
| | `demo_daily_message_cap` | 30 | Safety cap on demo sends per user per day |
| **Follow-ups** | `paused_followup_max_age_days` | 30 | Paused follow-ups older than this (from `paused_at`) are cancelled |
| **Subscription** | `number_retention_days_after_lapse` | 30 | Days a lapsed user keeps their number before it is flagged for release |
| | `topups_require_active_subscription` | True | Catalog/UI rule (D2) |
| | `sandbox_purchase_policy` | `allowlist` | `allowlist` / `accept_all` (staging) / `reject` |
| | `sandbox_allowlist_user_ids` | `[]` | Review account and internal testers |
| | `sandbox_allows_number_provisioning` | False | Test entitlements can't trigger real 10DLC provisioning |
| | `apple_commission_percent` / `google_commission_percent` | 15 / 15 | Net-revenue estimates in analytics |
| **Display** | `number_setup_eta_text` | `Usually ready within 1–3 business days` | Shown on the paywall |
| | `terms_url`, `privacy_url`, `account_deletion_url` | — | **Public** URLs, used by the app and the store metadata |

### 5.2 `BillingPlan` and `StoreProduct`
Both are listed in §4.1. The admin can edit:
- the plan's monthly credits, number of numbers, features, setup-fee switch and badge;
- each pack's credits, badge, visibility and order;
- the store product IDs. Changing these is dangerous; the UI shows a warning.

---

## 6. Credit engine

`credits/services/wallet.py`. This is the only code allowed to change balances.

### 6.1 Buckets and spending order
**Spend order:** `ORDER BY expires_at ASC NULLS LAST, priority ASC, id ASC`. In practice:

1. **Rolled-over** monthly credits (they expire first).
2. **Current month's** credits.
3. Trial, admin bonus and refund-reversal credits (non-expiring, priority < 90).
4. **Purchased top-ups** (non-expiring, priority 90).

This satisfies "purchased credits are only used after the monthly allocation runs out".

**Live balance** = `SUM(remaining) WHERE revoked_at IS NULL AND (expires_at IS NULL OR expires_at > now())`. Expired buckets are never spendable, even if the sweep job is late.

### 6.2 Monthly grant, rollover and expiry
Each **paid** subscription period (first purchase, each renewal, billing recovery) creates one bucket:

```
granted    = plan.monthly_credits            # snapshot
expires_at = period_end + relativedelta(months=rollover_months)   if rollover_enabled
           = period_end + renewal_grace_hours                     otherwise
idempotency_key = f"grant:sub:{platform}:{period_txn_id}"   # Apple transactionId / Google latestSuccessfulOrderId
```

- **Example (rollover ON, 1 month):** January's bucket (Jan 1 → Feb 1) expires **Mar 1**. Unused January credits are spent first in February, then expire.
- **Rollover OFF:** when the next period's grant lands, the previous subscription bucket is expired immediately. The `renewal_grace_hours` cap covers the gap while Apple or Google confirm the renewal, so users never see 0 at midnight.
- **No grant** during grace period or billing retry. Credits are granted only when money is collected (`DID_RENEW` / `SUBSCRIPTION_RECOVERED` / `RENEWED`).
- **Config edits** apply from the next grant (values are snapshotted). The admin UI says so.

### 6.3 Operations
| Function | Used by | Behaviour |
|---|---|---|
| `grant(account, source, amount, *, expires_at, priority, key, store_txn=None, period=None)` | Purchases, renewals, trial, admin | Creates a bucket and a `grant` transaction, re-arms alerts, and enqueues `resume_paused_followups(account)` |
| `reserve(account, amount, *, usage, purpose, key, refs) → txn` | Every billable outbound | Raises `InsufficientCredits(required, available)` if the live balance < amount. Otherwise it takes credits from buckets in spend order and writes `status=reserved` |
| `settle(txn)` | After the Sent.dm call is accepted | `status=settled` |
| `release(txn, reason)` | When the Sent.dm call fails | Puts the amounts back into the **same buckets** (a bucket that has expired meanwhile is swept later) |
| `charge_inbound(account, amount, *, key, counterparty, refs)` | Inbound | Never raises. It collects `min(amount, balance)` and records the rest in `waived`. Writes `kind=inbound_charge`, settled |
| `revoke_store_grant(store_txn)` | Refunds and revocations | Removes the bucket's remaining credits. If part was already spent, the shortfall is taken from other buckets in spend order, **never below 0**. A non-zero shortfall is logged and admins are notified (possible refund abuse) |
| `adjust(account, delta, reason, admin, expires_at=None)` | Admin | Positive creates an `admin_grant` bucket. Negative debits in spend order (floored at 0) |
| `expire_due_buckets()` | Beat | One account per transaction. Writes `expire` rows and zeroes `remaining` |

In `enforcement_mode = shadow`:
- `reserve` and `charge_inbound` only write a `metadata.shadow = true` log row with **amount 0**.
- `InsufficientCredits` is never raised, so nobody is blocked.

### 6.4 Concurrency rules (avoiding deadlocks and double spend)
1. **Lock order is always:** `StoreTransaction`/`UserSubscription` row → `CreditAccount` row (`select_for_update()`) → that account's `CreditBucket` rows (`select_for_update()` … `ORDER BY id`).
2. **Short transactions only.** Every ledger operation is its own `transaction.atomic()`. **Never hold an account lock across network I/O** (Sent.dm, OpenAI, Apple, Google).
3. **Recompute the balance under the lock** (the sum of live buckets) and write `balance_after`. Don't rely on increments.
4. **Idempotency:** each operation first looks up its `idempotency_key`. If it exists, it returns the existing transaction. A racing duplicate fails on the unique index. Catch `IntegrityError` inside a savepoint (`atomic()`) and return the existing row.
5. The expiry sweep locks **one account at a time**, in the same order.

### 6.5 Idempotency keys (one source of truth)
| Event | Key |
|---|---|
| User-initiated send | `send:{account_id}:{Idempotency-Key header}`. Without the header: `send:{account_id}:{uuid4}` |
| Follow-up | `followup:{followup_id}` |
| AI reply | `ai_reply:{inbound_provider_message_id}` |
| Demo send | `demo:{account_id}:{Idempotency-Key or uuid4}` |
| Inbound charge | `inbound:{provider_message_id or x-webhook-id}` |
| WhatsApp window charge | `wa_window:{window_id}` |
| Subscription period grant | `grant:sub:{platform}:{period_txn_id}` |
| Pack grant | `grant:pack:{platform}:{transaction_id}` |
| Setup fee | `setup_fee:{platform}:{transaction_id}` |
| Trial | `trial:{user_id}` |
| Expiry | `expire:{bucket_id}` |
| Revoke | `revoke:{platform}:{transaction_id}` |

The **same** user idempotency key is also passed to Sent.dm, so a retried HTTP call never sends twice.

### 6.6 Low-balance and empty alerts
After every committed debit or inbound charge (`transaction.on_commit` → Celery task `credits.send_balance_alerts`):

```
reference = plan.monthly_credits if entitled else settings.trial_credits
threshold = ceil(reference * low_balance_threshold_percent / 100)   # 200 for 1,000 credits
if balance == 0 and not exhausted_alerted   → notify credits_exhausted (in-app + email); set flag
elif balance < threshold and not low_balance_alerted → notify credits_low; set flag
```

- **Re-arm:** a `grant` that lifts the balance back to or above the threshold clears both flags.
- **Channels:** in-app `Notification` (existing REST list) and email. Push will follow once FCM exists, because `Device.fcm_token` is never set today.
- **Copy:** "You have {balance} credits left (below 20%). Top up to keep messages and follow-ups flowing."

---

## 7. Pricing & metering

`credits/services/pricing.py`, `segments.py` and `metering.py`.

### 7.1 Rate table (from `CreditSettings`)
| Channel | Outbound | Inbound |
|---|---|---|
| SMS / RCS | `segments × sms_outbound_per_segment` | `sms_inbound_per_message` (or × segments if `per_segment`) |
| MMS | `mms_outbound` | `mms_inbound` |
| WhatsApp | `whatsapp_outbound_conversation` **if this message opens a window**, else 0 | `whatsapp_inbound_conversation` **if this message opens a window**, else 0 |
| Email | `email_outbound` | `email_inbound` |

### 7.2 SMS segment algorithm
The backend and the app must match exactly; the shared test vectors below are used in both test suites.

```python
GSM7_BASIC = set("@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !\"#¤%&'()*+,-./0123456789:;<=>?"
                 "¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà")
GSM7_EXT = set("^{}\\[~]|€\f")          # each costs 2 septets

def count_segments(text: str, mode: str = "carrier") -> tuple[str, int, int]:
    """returns (encoding, units, segments)"""
    if not text:
        return ("GSM-7", 0, 0)
    if mode == "fixed_160":
        n = len(text)                     # Unicode code points
        return ("FIXED", n, -(-n // 160))
    if all(c in GSM7_BASIC or c in GSM7_EXT for c in text):
        units = sum(2 if c in GSM7_EXT else 1 for c in text)
        return ("GSM-7", units, 1 if units <= 160 else -(-units // 153))
    units = len(text.encode("utf-16-le")) // 2   # UTF-16 code units (emoji = 2)
    return ("UCS-2", units, 1 if units <= 70 else -(-units // 67))
```

**Shared test vectors**
| # | Input | Mode | Expected (encoding, units, segments) |
|---|---|---|---|
| 1 | `Hello` | carrier | GSM-7, 5, 1 |
| 2 | `a` × 160 | carrier | GSM-7, 160, 1 |
| 3 | `a` × 161 | carrier | GSM-7, 161, 2 |
| 4 | `a` × 306 | carrier | GSM-7, 306, 2 |
| 5 | `a` × 307 | carrier | GSM-7, 307, 3 |
| 6 | `€` × 80 | carrier | GSM-7, 160, 1 |
| 7 | `€` × 81 | carrier | GSM-7, 162, 2 |
| 8 | `😀` | carrier | UCS-2, 2, 1 |
| 9 | `😀` × 35 | carrier | UCS-2, 70, 1 |
| 10 | `😀` × 36 | carrier | UCS-2, 72, 2 |
| 11 | `a` × 69 + `ç` | carrier | UCS-2, 70, 1 (lowercase ç is not GSM-7) |
| 12 | `a` × 70 + `ç` | carrier | UCS-2, 71, 2 |
| 13 | `a` × 161 | fixed_160 | FIXED, 161, 2 |

> The carrier rule of not splitting an extension character across segments is ignored. The difference is at most 1 segment in rare edge cases and is accepted.

### 7.3 WhatsApp conversation windows
- **Key:** (account, `contact_e164`). The lead is stored when known.
- **Window:** `[opened_at, opened_at + whatsapp_window_hours)`, fixed, **not extended** by later messages.
- **Check-or-open under the account lock:**
  - If an open window exists, the message costs 0.
  - Otherwise, open a window (`opened_by` = `lead` for inbound, `business` for outbound) and charge the matching rate **once**.
  - The lock means two simultaneous messages can't open two windows.
- **Failure handling:** if an outbound message that opened a window fails at Sent.dm, the reservation is released **and the window is deleted**.

Worked example (defaults: inbound 1, outbound 1, 24h):

| Time | Event | Window | Credits |
|---|---|---|---|
| Mon 09:00 | Lead sends WhatsApp | Opens (lead) until Tue 09:00 | **1** (inbound conversation) |
| Mon 09:01 | AI auto-reply | Inside | 0 |
| Mon 15:00 | Agent replies twice | Inside | 0 |
| Tue 08:59 | Lead replies | Inside | 0 |
| Tue 09:30 | Agent sends | Closed → opens (business) until Wed 09:30 | **1** (outbound conversation) |

If the admin sets `whatsapp_inbound_conversation = 0`, conversations started by leads (and every reply inside them) become free, while agent-started conversations still cost 1.

> Meta requires a template outside the customer-service window. That is a Sent.dm/Meta concern and doesn't change billing.

### 7.4 Hook map: exactly where charges go
| # | Code location (today) | Billing behaviour | Change |
|---|---|---|---|
| H1 | `sentdm/views.py:733` `SentDMSendMessageAPIView.post` / `:687` sandbox → `sentdm/services.py:963` `send_sentdm_message` | Outbound, `purpose=direct` | §7.6: resolve lead + concrete channel → `reserve` → Sent.dm → `settle`/`release`. **402** on `InsufficientCredits` |
| H2 | `sentdm/services.py:1049` `send_automated_follow_up` (called by `:1171` `send_due_automated_follow_ups`) | Outbound, `purpose=follow_up` | §7.7: claim → `reserve`; on `InsufficientCredits` → **pause**, not fail |
| H3 | `sentdm/services.py:1494` `send_ai_reply_for_inbound` | Outbound, `purpose=ai_reply` | Runs in **phase B** (§7.5). On `InsufficientCredits` → skip (`reason=insufficient_credits`); notify `ai_reply_skipped` at most once per day |
| H4 | `sentdm/services.py:1422` `send_control_autoresponse` (STOP/HELP) | **Free, never blocked** | No reservation. Logs a zero-amount `purpose=control` row for analytics |
| H5 | `sentdm/services.py:1367` `store_inbound_sentdm_message` | Inbound | Return `(message, created)`. Only when `created`, call `charge_inbound` (or open a WhatsApp window). **Skip** if: STOP/HELP keyword, sender over the daily cap (waived), or **no active subscription** (lapsed number → not charged) |
| H6 | `accounts/services.py:19` registration OTP (system profile) | **Not billed** | None |
| H7 | `sentdm/services.py:1760` welcome message (disabled today) | Outbound, `purpose=direct` | If re-enabled, it must use the same reserve/settle wrapper |
| H8 | New: `credits/services/demo.py` | Demo outbound and inbound | §12 |

**One wrapper for every outbound send** (`credits/services/metering.py`):

```python
def metered_send(*, account, quote, purpose, key, send_fn, refs):
    """quote = pricing.quote_outbound(...). send_fn performs the Sent.dm call."""
    if quote.credits == 0:
        return send_fn()
    txn = wallet.reserve(account, quote.credits, usage=quote.usage_type,
                         purpose=purpose, key=key, refs=refs)          # short atomic, commits
    try:
        result = send_fn()                                             # network I/O, no locks held
    except SentDMReadTimeout:
        result = retry_once_same_idempotency_key(send_fn)              # Sent.dm dedupes by key
        if result is None:
            wallet.release(txn, reason="timeout_uncertain")            # metadata.uncertain = True
            raise
    except (SentDMClientError, ImproperlyConfigured, ValidationError):
        wallet.release(txn, reason="provider_error")
        raise
    wallet.settle(txn, provider_message_id=result.message_id)          # short atomic
    return result
```

> Sent.dm's client raises `SentDMClientError` for timeouts too (`sentdm/client.py:47`). Add a `SentDMReadTimeout` subclass so the wrapper can tell the cases apart.

### 7.5 Two-phase inbound webhook (`process_sentdm_webhook_event`, `sentdm/services.py:1621`)
**Today:** one `transaction.atomic()` wraps storing the message, the LLM call (`:1503`) and the Sent.dm HTTP call. A database error inside the `try/except` around the AI reply (`:1652-1655`) breaks the transaction and rolls everything back, including a charge for an SMS that was actually delivered.

**New flow:**
```
Phase A — short atomic():
  1. dedupe: SentDMWebhookEvent.event_id unique (x-webhook-id); if already processed → return
  2. if profile_id == SENTDM_DEMO_PROFILE_ID → demo branch (§12.4) and return
  3. resolve profile → lead/conversation (existing helpers)
  4. message, created = store_inbound_sentdm_message(...)
  5. if created: charge_inbound(...) or WhatsApp window check-or-open   (skips per H5)
  6. STOP/HELP handling: apply_opt_out / mark; queue control auto-reply
  7. mark event "stored"; COMMIT
Phase B — no outer transaction:
  8. control auto-reply (free) OR
  9. if created and AI enabled: metered_send(purpose="ai_reply", key=f"ai_reply:{message_id}", ...)
     (LLM call happens inside send_fn → no locks held)
 10. mark event processed (own short atomic)
```

- The AI reply runs **only when the inbound message was newly created**, so a repeated webhook can't trigger a second reply.
- Webhook processing stays async in Celery, as today.

### 7.6 User-initiated send (`SentDMSendMessageAPIView`)
1. Read the `Idempotency-Key` header (the app sends a UUID per send attempt).
2. Normalize `to` to E.164 and **resolve the lead**: `Lead(organization=org, contact_number in {to, variants})`.
3. **Choose a concrete channel before quoting.**
   - WhatsApp only if the agent's WhatsApp is active (`is_agent_whatsapp_active`) and either the requested channel is `whatsapp` or the window is open.
   - Otherwise SMS.
   - **AUTO is never sent to Sent.dm while `enforcement_mode=enforce`**, because Sent.dm's channel choice can't be settled afterwards (non-inbound webhooks are ignored today, `:1629-1631`).
4. Check the plan: `HasActivePaidSubscription` returns **403 `subscription_required`** (§8).
5. Call `metered_send(...)` → **402 `insufficient_credits`** on `InsufficientCredits`.
6. Change the Sent.dm idempotency key from `chesera-{prefix}-{user.id}-{int(time.time())}` (`:971`) to `chesera-send-{account_id}-{Idempotency-Key}`. The old key collapses two different sends made in the same second.
7. Link the created `SentDMMessage` to the lead and conversation (it isn't linked today).

### 7.7 Follow-ups: claim, pause, resume
**Claiming.** In `send_due_automated_follow_ups` (`:1171`):

```python
with transaction.atomic():
    ids = list(AutomatedFollowUp.objects.select_for_update(skip_locked=True)
               .filter(follow_up_status=SCHEDULED, scheduled_time__lte=now)
               .values_list("id", flat=True)[:limit])
    AutomatedFollowUp.objects.filter(id__in=ids).update(follow_up_status=SENDING)
```

Then send each one outside the transaction. This stops overlapping every-minute beat runs from double-sending.

**Sending** (`send_automated_follow_up`, `:1049`):
- Insert two checks **before** the Sent.dm call: active subscription, then `metered_send(key=f"followup:{id}")`.
- On `subscription_required` → `pause(reason="subscription_inactive")`.
- On `InsufficientCredits` → `pause(reason="no_credits")`.
- **Pausing** sets this row **and every later `scheduled` row for the same lead** to `paused` with `paused_at=now` and `pause_reason`. It writes a `LeadActivity` ("Follow-ups paused — out of credits") and sends a `followups_paused` notification, at most once per day per account.

**Resuming** (`credits.tasks.resume_paused_followups(account_id)`). It is triggered by every `grant` and by entitlement activation, plus a 10-minute safety beat:

```
rows = paused rows for the account's org whose pause_reason is now satisfied
for each lead group:
    first = min(scheduled_time)
    shift = now + 2min − first
    each row.scheduled_time += shift; status = scheduled; clear paused_*
rows paused longer than paused_followup_max_age_days → canceled ("expired while paused")
```

The shift keeps the Day 1/3/7/14 gaps, so a long pause doesn't fire four messages at once.

**Opt-out.** `apply_opt_out` (`:1596`) must also cancel rows in `paused` and `sending` status (today it cancels only `scheduled`).

### 7.8 Charged vs not charged (summary)
| Charged | Not charged |
|---|---|
| Agent sends (SMS/RCS/MMS/WhatsApp-window/email) | STOP/HELP keyword messages **and** their auto-replies |
| AI auto-replies | Registration OTP and other system messages |
| Automated follow-ups | Demo-number control replies |
| Inbound SMS/MMS, inbound-opened WhatsApp windows | Inbound to a **lapsed** subscription's number |
| Demo messages (trial credits) | Inbound over the per-sender daily cap (waived) |
| | Retries of the same send (idempotent) |

### 7.9 Delivery failures
- **Charged:** messages Sent.dm *accepts*, even if carrier delivery fails later. This is the industry norm, and outbound delivery status isn't processed today.
- **Released (refunded):** if Sent.dm rejects the request (4xx/5xx/connection error).

### 7.10 MMS
- The pricing branch exists (`has_media=True` → MMS rate), but nothing triggers it yet.
- Adding media later requires:
  1. a `media_urls` parameter in `SentDMClient.send_message`;
  2. media extraction in `extract_sentdm_webhook_message`.
- Check the field names against Sent.dm's API documentation.

---

## 8. Out-of-credits and no-plan behaviour

A narrow custom exception handler returns these bodies exactly. It handles only `BillingAPIError` subclasses and delegates everything else to DRF's default handler, so existing endpoints don't change. The Flutter `NetworkExceptions` already reads the top-level `message` and `code`.

**402 — insufficient credits** (send, demo send)
```json
{
  "success": false,
  "code": "insufficient_credits",
  "message": "You're out of credits. Top up to keep sending — incoming messages still arrive.",
  "data": { "required": 2, "available": 1, "subscription_active": true, "can_buy_topups": true }
}
```

**403 — no plan** (`HasActivePaidSubscription` raises `SubscriptionRequired`)
```json
{ "success": false, "code": "subscription_required",
  "message": "Messaging needs an active Chesera Pro plan." }
```

**403 — setup fee** (number provisioning while the fee is ON and unpaid)
```json
{ "success": false, "code": "setup_fee_required",
  "message": "Complete the one-time setup to activate your dedicated number." }
```

**What keeps working at 0 credits:**
- Every GET (dashboard, leads, conversations, contacts, settings).
- Inbound messages (stored; charges waived).
- STOP/HELP replies.
- Purchases.
- **What pauses:** follow-ups (§7.7). AI replies are skipped.

---

## 9. Store purchase verification

`subscription/services/verification.py`, `apple.py` and `google.py`.

### 9.1 Endpoints
```
POST /api/v1/billing/purchases/verify/   (IsAuthenticated, throttle 30/min/user)
POST /api/v1/billing/purchases/sync/     (IsAuthenticated; restore/replay list, ≤ 50 items)
```

**Request (verify)**
```json
{
  "platform": "apple",
  "product_id": "credits_250",
  "verification_data": "<Apple signed transaction JWS | Google purchaseToken>",
  "transaction_id": "2000000812345678",
  "source": "purchase"
}
```
- `transaction_id` is `PurchaseDetails.purchaseID`: the Apple transaction ID, or the Google orderId (may be null while a Google purchase is pending).
- `source` is one of `purchase` · `restore` · `replay`.

**Request (sync):** `{ "platform": "google", "source": "restore", "purchases": [ {…same item fields…} ] }` → a per-item `results` array (same item shape as verify), plus `wallet` and `subscription`.

### 9.2 Response contract
| HTTP | `code` / `data.state` | `finish_transaction` | Meaning / client action |
|---|---|---|---|
| 200 | `granted` | true | Credits or entitlement granted |
| 200 | `already_granted` | true | Idempotent repeat |
| 200 | `granted_to_other_account` | true | A consumable owned (by token) by another Chesera account was credited **to that account**. The app shows "This purchase was added to the account that bought it." |
| 200 | `test_purchase_not_entitled` | true | A sandbox purchase from a user not on the allow-list |
| 202 | `purchase_pending` | false | Google pending payment / Apple Ask-to-Buy. Wait for the stream |
| 409 | `purchase_owned_by_other_account` | true | A subscription bound to another existing Chesera account |
| 422 | `invalid_purchase` | true | Bad signature, wrong bundle/package, unknown product, revoked/refunded, `FAMILY_SHARED` |
| 503 | `store_unavailable` | **false** | Apple/Google outage, rate limit, or 404 on a brand-new transaction. **Retry later; don't finish** |

`data` always includes:
- `state`, `kind`, `credits_granted`
- `finish_transaction`
- **`store_finalized`** (Android only; true when the server already acknowledged or consumed the purchase, so the app must **not** call `completePurchase`)
- `wallet` (§13.2) and `subscription` (§13.6).

### 9.3 Apple flow (StoreKit 2: `verification_data` is the signed transaction JWS)
1. **Verify the JWS** with `SignedDataVerifier` from `app-store-server-library`. It checks the chain to the Apple Root CA, the signature, `bundleId` and `environment`.
   - Try the Production verifier first. On an `INVALID_ENVIRONMENT` error, use the Sandbox verifier.
   - Accept `Xcode` only when `DEBUG`.
2. **Ask Apple for the authoritative state:** `AppStoreServerAPIClient.get_transaction_info(transactionId)`. This catches refunds and revocations that happened after the JWS was signed.
3. **Check:**
   - `productId` maps to a `StoreProduct` (active or inactive).
   - `inAppOwnershipType == PURCHASED`.
   - There is no `revocationDate`.
4. **Sandbox policy:** if `environment == Sandbox`, apply `sandbox_purchase_policy`. Users not on the allow-list get `test_purchase_not_entitled`.
5. **Ownership:** §9.5.
6. **Grant by type:**
   - **Consumable pack** → `StoreTransaction(transaction_id)` + `grant(topup)` with key `grant:pack:apple:{transactionId}`.
   - **Setup fee** → set `setup_fee_paid_at` (idempotent).
   - **Subscription** → upsert `UserSubscription(original_transaction_id)`. Call `get_all_subscription_statuses(originalTransactionId)` and map the state (§11.1). Store the period from `purchaseDate`/`expiresDate`.
     - **Grant the period** only if this transaction's `expiresDate > now`.
     - **Never back-fill old periods on restore.**
7. Respond with `finish_transaction=true` (Apple: the app always calls `completePurchase` → `Transaction.finish()`).

> iOS 15 is the minimum, so StoreKit 2 is always used and the base64 app receipt path isn't needed. For defence, if `verification_data` doesn't look like a JWS, try `ReceiptUtility.extract_transaction_id_from_app_receipt()` and continue from step 2. `verifyReceipt` is deprecated; don't use it.

### 9.4 Google flow (`verification_data` is the purchase token)
Use the `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{package}/…` API (service account, scope `androidpublisher`):

| Product type | Read | Finalize |
|---|---|---|
| Subscription | `GET purchases/subscriptionsv2/tokens/{token}` | `POST purchases/subscriptions/{productId}/tokens/{token}:acknowledge` (if `acknowledgementState` is pending; the first purchase only) |
| Pack / setup fee | `GET purchases/products/{productId}/tokens/{token}` (or `purchases/productsv2/tokens/{token}`) | `POST purchases/products/{productId}/tokens/{token}:consume` (also satisfies the 3-day acknowledgement rule) |

1. **Subscriptions:**
   - Check `lineItems[].productId` and `offerDetails.basePlanId == "monthly"`.
   - `subscriptionState` maps per §11.1.
   - `externalAccountIdentifiers.obfuscatedExternalAccountId` is the ownership token.
   - The period key is `lineItems[0].latestSuccessfulOrderId` (`latestOrderId` is deprecated); the period end is `lineItems[0].expiryTime`.
   - `testPurchase` present → `is_test`.
2. **One-time:**
   - `purchaseState`: 0 = purchased, 1 = canceled, 2 = **pending** → 202.
   - `purchaseType`: 0 = test → `is_test`.
   - Also read `obfuscatedExternalAccountId`, `orderId` and `consumptionState`.
3. **`linkedPurchaseToken`** (resubscribe/upgrade): mark the old `UserSubscription` `superseded` with `superseded_by=new`, so one store subscription never counts twice. Carry the ownership over.
4. Grant (same as Apple) **then finalize in a separate step**.
   - If finalizing fails (network), keep `finalized_at = NULL` and let `retry_store_finalization` (beat, every 10 min) retry. Grant is idempotent, so retries are safe. Google auto-refunds if a purchase is not acknowledged within **3 days**; alert admins at 24h.
5. Respond with `store_finalized = (finalized_at is not null)`.

### 9.5 Ownership rules (shared store accounts, deleted users, offer codes)
The token is `CreditAccount.billing_account_token`, sent by the app as `applicationUserName`.
- **iOS:** it must be a **UUID string**, or StoreKit 2 silently drops it.
- **Android:** it must be ≤ 64 characters with no PII. A UUID is fine.

| Situation | Rule |
|---|---|
| Token present and it **matches the caller** | Proceed |
| Token present, belongs to **another existing** account | **Subscription →** 409 `purchase_owned_by_other_account` (the subscription stays with its owner). **Consumable / setup fee →** credit the **token owner**; 200 `granted_to_other_account` |
| Token present, owner **deleted** | The first verifying user claims it: rebind `app_account_token` in our DB. Apple: optionally call **Set App Account Token** (App Store Server API ≥ 1.16; check the exact semantics before relying on it) |
| **No token** (offer-code redemption, promoted IAP, resubscribe from store settings) | Apple: bind to the first verifying user if the `original_transaction_id` is unbound, else apply the owner rule. Google: follow the `linkedPurchaseToken` chain to an existing owner, else bind to the caller |
| `inAppOwnershipType = FAMILY_SHARED` | 422 `invalid_purchase` (Family Sharing is off) |

### 9.6 Setup-fee purchase
When the fee is enabled and `setup_fee_paid_at` is empty:
1. The app sells `pro_setup_fee` at the **number activation** step (§11.5).
2. Verify → set `setup_fee_paid_at`. Consume on Google; finish on Apple.
3. **Refund** → clear `setup_fee_paid_at` and notify admins. An already-provisioned number is not auto-released.

---

## 10. Store server notifications (webhooks)

Both endpoints:
- `authentication_classes = []`, `AllowAny`, CSRF-exempt.
- **Verify, store in `StoreNotification` (dedupe), enqueue `subscription.tasks.process_store_notification`, return 200 in under 1s.**
- Processing is idempotent and always goes through **one reconciler**.

### 10.1 Apple — `POST /api/v1/billing/webhooks/apple/`
- **Setup:** set App Store Server Notifications **V2** in App Store Connect, with the **Production URL** and the **Sandbox URL** both pointing at this endpoint (the sandbox one on staging, or prod with the allow-list).
- **Verify:** `SignedDataVerifier.verify_and_decode_notification(signedPayload)`, then decode `signedTransactionInfo` and `signedRenewalInfo`.
- **Dedupe:** `notificationUUID`. Apple retries production notifications up to 5 times (1, 12, 24, 48 and 72 hours), and any 200–206 response counts as success.

| `notificationType` (subtype) | Action |
|---|---|
| `SUBSCRIBED` (`INITIAL_BUY`, `RESUBSCRIBE`) | Reconcile. Grant the period. If no account matches `appAccountToken`, create `StoreTransaction(state=pending_claim)`; it is claimed on app verify |
| `DID_RENEW` (empty, `BILLING_RECOVERY`) | Reconcile. **Grant the new period**. Notify `subscription_renewed` |
| `DID_FAIL_TO_RENEW` (`GRACE_PERIOD`) | State `grace_period` (still entitled until `gracePeriodExpiresDate`). Notify `subscription_billing_issue` |
| `DID_FAIL_TO_RENEW` (empty) | State `billing_retry` (not entitled). Notify |
| `GRACE_PERIOD_EXPIRED` | State `billing_retry`/`expired` per status |
| `EXPIRED` (any subtype) | State `expired`. Pause follow-ups (`subscription_inactive`). Start the number-retention clock |
| `DID_CHANGE_RENEWAL_STATUS` | Set `auto_renew`. The app shows "Cancels on {date}" |
| `REFUND` | Refund the referenced transaction: subscription period → `revoke_store_grant`, plus entitlement per status; pack → clawback; setup fee → clear the flag |
| `REFUND_REVERSED` | Re-grant (new key `grant:reversal:…`) |
| `REVOKE` | Same as a refund (Family Sharing is off, so this is rare) |
| `ONE_TIME_CHARGE` | Packs and setup fee: **grant if not already granted** (covers an app killed before verify) |
| `CONSUMPTION_REQUEST` | Log only (phase 2: answer with consent; §0.3 #8) |
| `PRICE_INCREASE`, `OFFER_REDEEMED`, `RENEWAL_EXTENDED`, `DID_CHANGE_RENEWAL_PREF`, `TEST` | Log; reconcile where relevant |

### 10.2 Google — `POST /api/v1/billing/webhooks/google/` (Pub/Sub push)
- **Authentication:** enable the push subscription's **authentication** (OIDC token from a dedicated service account, audience = this URL). Verify it with `google.oauth2.id_token.verify_oauth2_token(token, Request(), audience=GOOGLE_PUBSUB_AUDIENCE)`, then check `email == GOOGLE_PUBSUB_PUSH_SERVICE_ACCOUNT` and `email_verified`.
- **Body:** `{"message": {"data": "<base64 DeveloperNotification>", "messageId": "…"}, "subscription": "…"}`.
- **Dedupe:** `messageId`.
- **Check:** `packageName`.
- RTDN only says "something changed". **Always fetch the purchase** before acting.

| Notification | Action |
|---|---|
| `subscriptionNotification` 4 `PURCHASED`, 2 `RENEWED`, 1 `RECOVERED`, 7 `RESTARTED` | Reconcile from `subscriptionsv2.get`. Grant the period for `latestSuccessfulOrderId` if not granted. Acknowledge if pending |
| 6 `IN_GRACE_PERIOD` | `grace_period` (entitled) |
| 5 `ON_HOLD` | `on_hold` (not entitled). Pause follow-ups |
| 10 `PAUSED`, 11 `PAUSE_SCHEDULE_CHANGED` | `paused` (not entitled) / log. Recommended: turn subscription pause off in the base-plan settings; handle it anyway |
| 3 `CANCELED`, 18 `CANCELLATION_SCHEDULED` | `canceled` (auto-renew off, entitled until `expiryTime`) |
| 13 `EXPIRED` | `expired` |
| 12 `REVOKED` | `revoked` + `revoke_store_grant` for the current period |
| 20 `PENDING_PURCHASE_CANCELED` | Mark the pending transaction canceled |
| 9 `DEFERRED`, 17 `ITEMS_CHANGED`, 19 `PRICE_CHANGE_UPDATED`, 22 `PRICE_STEP_UP_CONSENT_UPDATED` | Reconcile / log |
| `oneTimeProductNotification` 1 `PURCHASED` | Fetch → grant (owner from `obfuscatedExternalAccountId`) → **consume** |
| `oneTimeProductNotification` 2 `CANCELED` | Mark canceled |
| `voidedPurchaseNotification` | Refund: `productType` 1 = subscription (revoke period), 2 = one-time (clawback). `refundType` 2 (partial quantity) doesn't apply because quantity is always 1 |
| `testNotification` | Log |

> Turn on **"Get all notifications for subscriptions and one-time products"** in Play Console, or one-time product notifications won't arrive.

### 10.3 The reconciler: `sync_subscription_from_store(platform, *, original_transaction_id=None, purchase_token=None, source)`
The verify endpoint, the webhooks, the daily job and the admin "resync" button all call this one function:
1. Lock the `UserSubscription` row (create it if missing).
2. Fetch the store truth: Apple *Get All Subscription Statuses*, Google `subscriptionsv2.get`.
3. Map the state (§11.1). Write the period, grace, `auto_renew`, `is_test` and `last_synced_at`.
4. Ensure a `StoreTransaction` exists for the current paid period. If it is not yet granted **and** the state is entitled **and** `period_end > now` → `grant`.
5. On an entitlement change: activation → resume follow-ups; deactivation → pause follow-ups (`subscription_inactive`) and start the number-retention clock.

---

## 11. Entitlement (who is "Pro")

### 11.1 State mapping
| Store state | `entitlement_state` | Entitled? |
|---|---|---|
| Apple status **1** Active | `active` (or `canceled` if `autoRenewStatus = 0`) | ✅ |
| Apple status **4** Billing Grace Period | `grace_period` | ✅ until `gracePeriodExpiresDate` |
| Apple status **3** Billing Retry | `billing_retry` | ❌ |
| Apple status **2** Expired | `expired` | ❌ |
| Apple status **5** Revoked | `revoked` | ❌ |
| Google `SUBSCRIPTION_STATE_ACTIVE` | `active` | ✅ |
| Google `SUBSCRIPTION_STATE_IN_GRACE_PERIOD` | `grace_period` | ✅ |
| Google `SUBSCRIPTION_STATE_CANCELED` | `canceled` | ✅ until `expiryTime` |
| Google `SUBSCRIPTION_STATE_ON_HOLD` | `on_hold` | ❌ |
| Google `SUBSCRIPTION_STATE_PAUSED` | `paused` | ❌ |
| Google `SUBSCRIPTION_STATE_EXPIRED` / `PENDING_PURCHASE_CANCELED` | `expired` | ❌ |
| Google `SUBSCRIPTION_STATE_PENDING` | `pending` | ❌ |

Also: `is_test` rows are entitled only for allow-listed users (`sandbox_purchase_policy`).

### 11.2 `SubscriptionValidationService` rewrite (`subscription/services/purchase.py`)
```python
ENTITLED = {"active", "grace_period", "canceled"}

def get_current_subscription(user):
    now = timezone.now()
    return (UserSubscription.objects
        .filter(user=user, verified_at__isnull=False, entitlement_state__in=ENTITLED)
        .filter(Q(current_period_end__gt=now) | Q(grace_period_expires_at__gt=now))
        .exclude(is_test=True, user_id__notin=allowlist_if_policy())   # pseudo
        .order_by("-current_period_end").first())
```

`HasActivePaidSubscription` (`sentdm/permissions.py`), `/me/` and `plan-and-progress` keep calling this service, so they all switch to verified data at once.

### 11.3 Legacy endpoint and data migration
- `POST /api/v1/user-subscription/`: return **410 Gone**, `{"success": false, "code": "endpoint_removed", "message": "Use /api/v1/billing/purchases/verify/"}`. `GET` stays (own records, read-only).
- **Migration:** existing client-reported rows get `verified_at = NULL`, so they **lose paid access**. This app version hasn't shipped IAP yet, so only test data is affected. After the release, testers use **Restore Purchases** to re-verify.
- Remove the legacy trial pieces:
  - `get_free_trail_subscription` and the related stubs;
  - the `/me/` keys `free_trail_claimed`, `free_trial_session` and `free_trial_number`;
  - `UserSubscription.release_free_trial`;
  - the `core` free-trial number pool and the `TwilioConfiguration.trial_*` fields (keep the tables, stop using them).

### 11.4 Lapse and the dedicated number
- **On lapse:**
  - Sending returns 403 `subscription_required`.
  - Inbound is still stored but **not charged**.
  - Follow-ups pause (`subscription_inactive`).
  - Pack credits are kept (D2). Monthly buckets keep their own expiry.
- **Number retention:** the daily job flags numbers lapsed for more than `number_retention_days_after_lapse` days (default 30) as `release_pending` and notifies admins.
  - Actually releasing the Sent.dm sender profile or number needs Sent.dm's API; check it with Sent.dm. Admins release manually until then.
  - **Disclose before purchase:** "If your plan ends, we keep your number for 30 days."

### 11.5 Number provisioning gate (`POST sentdm/profiles/create/`)
All of these must be true:
1. Entitled (§11.2).
2. If `plan.setup_fee_enabled`: `setup_fee_paid_at` is set → otherwise **403 `setup_fee_required`**. If the `pro_setup_fee` store product is unavailable (inactive / not loaded), don't block; log it.
3. If the subscription `is_test` and `sandbox_allows_number_provisioning` is False → 403 `number_not_available_for_test_purchase` (the review account is pre-provisioned; §12.6).

---

## 12. Free trial & demo mode

### 12.1 Trial grant
In `ClientVerifyOTPAPIView` (`accounts/views.py:172`), on the **first successful REGISTER verification**:
- **Skip** if `trial_enabled` is False, or if a `TrialClaim(phone_hmac)` already exists (re-registration after deletion).
- Otherwise:
  - create the `TrialClaim`;
  - `grant(source=trial, amount=trial_credits, expires_at=now+trial_credit_expiry_days or None, priority=10, key=f"trial:{user.id}")`;
  - set `trial_granted_at`.
- Users created **before** this release get no automatic trial. An admin can grant one with an adjustment, or run `manage.py grant_trial_backfill --dry-run` (optional).

### 12.2 What trial credits can buy
Only **demo-mode** messages. Trial users have no sender profile (by design) and can't use `sentdm/messages/send/` (403). When a trial user subscribes, leftover trial credits stay in the wallet (non-expiring, spent before packs).

### 12.3 Demo sender
- A **Chesera-owned Sent.dm sender profile** (`SENTDM_DEMO_PROFILE_ID`), registered with its **own 10DLC campaign** suited to customer-care demo traffic.
- **Do not reuse** the OTP profile (`SENTDM_SYSTEM_PROFILE_ID`). Content that doesn't match the OTP campaign's use case risks carrier filtering.
- **No `SentDMProfile` row** is created for it. It's configuration, not a tenant.

### 12.4 Demo flows
**Start** — `POST /api/v1/billing/demo/start/`:
- **Allowed only when:**
  - `demo_enabled`;
  - the user has **no paid entitlement**;
  - `phone_verification_method == sms` (not the admin fallback);
  - a business profile exists (the demo AI needs the org's context) → else 409 `business_profile_required`;
  - the user's phone is not in `DemoOptOut`;
  - the user is under `demo_daily_message_cap`.
- **Steps:**
  1. Get or create the **demo lead** in the user's organization: `contact_number = user.phone_e164`, `is_demo=True`, `business_phone=None`, `full_name="You (demo)"`. Use a dedicated helper, **not** `get_or_create_lead_and_conversation`: it requires a business phone (`PhoneNumber.phone_number` is globally unique), schedules follow-ups and notifies "new lead".
  2. `metered_send(purpose="demo", key="demo:{account}:{Idempotency-Key}")` from the demo profile **to `user.phone_e164` only**. Text: "Hi {first_name}! This is your Chesera demo. Reply as if you were a customer and watch Chesera answer. Reply STOP to end."
  3. Respond `{sent, to, credits_charged, demo_lead_id, wallet}`.

**Manual reply from the app** — `POST /api/v1/billing/demo/messages/send/ {"text": "..."}`:
- Same checks.
- Always sends to the user's own phone, as a metered `demo` send.
- The message is stored in the demo lead's conversation.

**Inbound** (Phase A branch when `profile_id == SENTDM_DEMO_PROFILE_ID`, checked **before** `get_profile_for_webhook`):
1. Normalize `from_number` → find `User(phone_e164=from)`. **Unknown sender → ignore** (store the event, no charge, no AI).
2. STOP → `DemoOptOut` + free confirmation. HELP → free help text. Both are free.
3. Store the message on the demo lead (no follow-ups, no "new lead" notification). `charge_inbound` on the **trial user's** account.
4. Phase B: AI reply through `metered_send(purpose="demo")`, with the **user's organization passed explicitly** to `AIService.generate_reply_and_stage(..., organization=user.organization)`. Today it uses `profile.organization`, which doesn't exist for the demo profile.
5. At 0 credits: no AI reply. The app shows the upgrade prompt.

### 12.5 After the user subscribes
- Demo endpoints return 403 `demo_unavailable`.
- The demo lead stays in the CRM, marked "Demo". The app can hide it with a filter.

### 12.6 App Review account
- **Env:** `REVIEW_ACCOUNT_EMAILS`, `REVIEW_ACCOUNT_PHONES`, `REVIEW_ACCOUNT_STATIC_OTP`.
- For these identities only, `send-otp` and `verify-otp` accept the static OTP on **both** paths: email login and phone register.
- `phone_verification_method = review`.
- Every use is logged.
- **Pre-provision the account in production** with:
  - an active Sent.dm sender profile and number;
  - a business profile;
  - a few sample leads and conversations;
  - an entry on `sandbox_allowlist_user_ids`.
- **Review notes** explain:
  - the credits and costs;
  - that real numbers take 1–3 business days (10DLC), so the account is pre-provisioned;
  - how to buy a pack and the subscription in the sandbox.

---

## 13. Client API contract (JSON)

All responses use the existing "Style E" envelope `{ "success": true, "message"?: "...", "data": {...} }`. Errors follow §8 and §9.2. All endpoints are `IsAuthenticated` unless noted. The prefix is `/api/v1/`.

### 13.1 `GET billing/catalog/`
```json
{
  "success": true,
  "data": {
    "billing_account_token": "3f1c2a8e-7c1d-4b8e-9a51-0c2f5d7e9b10",
    "plan": {
      "code": "chesera_pro",
      "name": "Chesera Pro",
      "description": "Everything you need to capture and convert leads by text.",
      "monthly_credits": 1000,
      "dedicated_numbers": 1,
      "billing_period": "P1M",
      "features": ["1,000 credits every month", "1 dedicated business number", "AI auto-replies", "Automated follow-ups", "Lead capture & CRM"],
      "product": {
        "code": "chesera_pro_monthly",
        "apple_product_id": "chesera_pro_monthly",
        "google_product_id": "chesera_pro_monthly",
        "google_base_plan_id": "monthly",
        "reference_price_usd": "99.00"
      },
      "setup_fee": { "enabled": false, "product": null },
      "marketing_badge": { "enabled": true, "text": "Free setup" }
    },
    "credit_packs": [
      { "code": "credits_250",  "credits": 250,  "badge": null,         "apple_product_id": "credits_250",  "google_product_id": "credits_250",  "reference_price_usd": "15.00" },
      { "code": "credits_1000", "credits": 1000, "badge": "Popular",    "apple_product_id": "credits_1000", "google_product_id": "credits_1000", "reference_price_usd": "45.00" },
      { "code": "credits_5000", "credits": 5000, "badge": "Best value", "apple_product_id": "credits_5000", "google_product_id": "credits_5000", "reference_price_usd": "175.00" }
    ],
    "credit_costs": {
      "sms_outbound_per_segment": 1,
      "sms_inbound_per_message": 1,
      "sms_inbound_charge_mode": "per_message",
      "sms_segment_mode": "carrier",
      "mms_outbound": 3,
      "mms_inbound": 3,
      "whatsapp_inbound_conversation": 1,
      "whatsapp_outbound_conversation": 1,
      "whatsapp_window_hours": 24,
      "email_outbound": 0,
      "email_inbound": 0
    },
    "rollover": { "enabled": true, "months": 1 },
    "trial": { "enabled": true, "credits": 50 },
    "low_balance_threshold_percent": 20,
    "topups_require_active_subscription": true,
    "number_setup_eta_text": "Usually ready within 1–3 business days",
    "number_retention_days_after_lapse": 30,
    "legal": {
      "terms_url": "https://trychesera.com/legal/terms",
      "privacy_url": "https://trychesera.com/legal/privacy",
      "apple_standard_eula_url": "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/",
      "account_deletion_url": "https://trychesera.com/account/delete"
    }
  }
}
```
When the setup fee is enabled: `"setup_fee": {"enabled": true, "product": {"code": "pro_setup_fee", "apple_product_id": "pro_setup_fee", "google_product_id": "pro_setup_fee", "reference_price_usd": "99.00"}}` and `marketing_badge.enabled = false`. The URLs above are examples; use the real public domain.

### 13.2 `GET billing/wallet/`
```json
{
  "success": true,
  "data": {
    "balance": 742,
    "breakdown": { "current_month": 600, "rollover": 92, "trial": 0, "bonus": 0, "purchased": 50 },
    "next_expiry": { "credits": 92, "expires_at": "2026-12-01T10:00:00Z" },
    "reference_allowance": 1000,
    "low_balance_threshold": 200,
    "low_balance": false,
    "can_send": true,
    "sending_blocked_reason": null,
    "enforcement_mode": "enforce",
    "paused_followups": 0,
    "trial": { "granted": true, "credits_granted": 50, "demo_available": false },
    "setup_fee": { "required": false, "paid": false },
    "subscription": { "status": "active", "is_entitled": true, "platform": "apple", "...": "see 13.6" }
  }
}
```
- `sending_blocked_reason` ∈ `null` | `insufficient_credits` | `subscription_required` | `number_not_ready` | `setup_fee_required`.
- `breakdown` keys are always present (0 when empty). `next_expiry` is `null` when nothing expires.

### 13.3 `GET billing/wallet/transactions/?page=1&page_size=20`
This uses DRF page format (the app's `Paginated` already supports it):
```json
{ "count": 57, "next": "...?page=2", "previous": null,
  "results": [
    { "id": 981, "kind": "debit", "status": "settled", "amount": -2, "waived": 0,
      "usage_type": "sms_outbound", "purpose": "direct", "channel": "sms",
      "units": 2, "unit_rate": 1, "counterparty": "+1555•••0142",
      "lead_id": 44, "balance_after": 742, "created_at": "2026-11-09T14:03:11Z",
      "description": "SMS to Jane Doe · 2 segments" },
    { "id": 975, "kind": "grant", "status": "settled", "amount": 250, "usage_type": null,
      "description": "Top-up · 250 credits (App Store)", "balance_after": 744, "created_at": "…" }
  ] }
```
Counterparty numbers are masked in this list.

### 13.4 `GET billing/usage/?period=current|previous` (or `?from=&to=`)
```json
{ "success": true, "data": {
  "period": { "start": "2026-11-01T10:00:00Z", "end": "2026-12-01T10:00:00Z" },
  "totals": { "credits_used": 258, "credits_waived": 3, "messages_sent": 120, "messages_received": 98 },
  "by_type": [
    { "usage_type": "sms_outbound", "count": 120, "units": 140, "credits": 140 },
    { "usage_type": "sms_inbound", "count": 98, "units": 98, "credits": 95 },
    { "usage_type": "whatsapp_conversation_inbound", "count": 23, "units": 23, "credits": 23 }
  ] } }
```
"current" is the current subscription period, or the calendar month when there is no subscription.

### 13.5 `POST billing/estimate/`
- Request: `{ "text": "...", "channel": "sms", "has_media": false, "to": "+15550100142" }`
- Response: `{ "channel": "sms", "encoding": "GSM-7", "units": 172, "segments": 2, "credits": 2, "whatsapp_window_open": false }`

### 13.6 `GET billing/subscription/`
```json
{ "success": true, "data": {
  "status": "active",
  "is_entitled": true,
  "platform": "apple",
  "product_id": "chesera_pro_monthly",
  "plan_code": "chesera_pro",
  "current_period_start": "2026-11-01T10:00:00Z",
  "current_period_end": "2026-12-01T10:00:00Z",
  "will_renew": true,
  "grace_period_ends_at": null,
  "is_test": false,
  "manage_url": "https://apps.apple.com/account/subscriptions"
} }
```
- `status` ∈ `none`, `pending`, `active`, `grace_period`, `billing_retry`, `on_hold`, `paused`, `canceled`, `expired`, `revoked`.
- `platform` ∈ `apple`, `google`, `null`.
- Google's `manage_url` = `https://play.google.com/store/account/subscriptions?sku=chesera_pro_monthly&package=<package>`.

### 13.7 `POST billing/purchases/verify/` and `POST billing/purchases/sync/`
See §9.1–9.2.

### 13.8 Demo
- `POST billing/demo/start/` → `{ "sent": true, "to": "+1555•••0142", "credits_charged": 1, "demo_lead_id": 812, "wallet": {…} }`
- `POST billing/demo/messages/send/` with `{ "text": "..." }` and an `Idempotency-Key` header → `{ "message": {…SentDMMessage…}, "credits_charged": 1, "wallet": {…} }`
- Errors: 403 `demo_unavailable`, 409 `business_profile_required`, 402 `insufficient_credits`, 429 `rate_limited`.

### 13.9 Additions to existing responses
- `GET me/` and `GET me/plan-and-progress/` add:
  ```json
  "billing": {
    "balance": 742,
    "low_balance": false,
    "can_send": true,
    "sending_blocked_reason": null,
    "subscription": { "status": "active", "platform": "apple", "current_period_end": "…" }
  }
  ```
- `/me/` returns `plan_type` and `expires_at` as plain values (bug fix).
- CRM lead payloads add `"is_demo": false`.

### 13.10 Shared enums (both docs)
- **Error / result codes:**
  - credits and plan: `insufficient_credits`, `subscription_required`, `setup_fee_required`, `number_not_ready`, `number_not_available_for_test_purchase`
  - purchases: `purchase_owned_by_other_account`, `invalid_purchase`, `store_unavailable`, `purchase_pending`, `granted`, `already_granted`, `granted_to_other_account`, `test_purchase_not_entitled`
  - demo: `demo_unavailable`, `business_profile_required`
  - other: `rate_limited`, `endpoint_removed`
- **`usage_type`:** `sms_outbound`, `sms_inbound`, `mms_outbound`, `mms_inbound`, `whatsapp_conversation_inbound`, `whatsapp_conversation_outbound`, `email_outbound`, `email_inbound`
- **`purpose`:** `direct`, `follow_up`, `ai_reply`, `demo`, `control`

---

## 14. Admin API & dashboard

### 14.1 Admin endpoints
All are `IsAdminUser`; the prefix is `/api/v1/admin/billing/`.

| Method | Path | Purpose |
|---|---|---|
| GET/PATCH | `settings/` | `CreditSettings` (§5.1) |
| GET/POST | `plans/` · GET/PATCH `plans/{id}/` | `BillingPlan` |
| GET/POST | `products/` · GET/PATCH `products/{id}/` | `StoreProduct` (soft-deactivate instead of delete) |
| GET | `accounts/{user_id}/` | Wallet, live buckets, last 50 transactions, subscription, store transactions |
| POST | `accounts/{user_id}/adjust/` | `{ "amount": 100, "reason": "Goodwill", "expires_at": null }` (reason required; audited) |
| GET | `transactions/?user=&usage_type=&kind=&from=&to=` | Ledger search; CSV export |
| GET | `usage/summary/?from=&to=` | Credits by usage type, waived totals, top consumers |
| GET | `store-transactions/?platform=&state=&is_test=` | Verified purchases (revenue source) |
| GET | `store-notifications/?status=failed` · POST `store-notifications/{id}/reprocess/` | Webhook log and replay |
| POST | `subscriptions/{id}/resync/` | Run the reconciler now |
| POST | `apple/test-notification/` | Ask Apple to send a TEST notification (checks the endpoint wiring) |

### 14.2 Existing admin analytics
- In `subscription/views.py` (`AdminSubscriptionAnalyticsMixin`), replace `"$79/month"` (L182) and `"14 days free"` (L178), and in `accounts/views.py` (L453) replace `"$84/month"`, with `BillingPlan` values.
- Revenue (`admin/revenue/*`): sum `StoreTransaction.price_amount` where `state=granted` and `is_test=False`, grouped by month. Show **gross** and **estimated net** (`gross × (1 − commission%)`).
- Plan filters `pro/trial/free` in `admin/users/`: `pro` = entitled; `trial` = has a trial bucket and no entitlement; `free` = everyone else.

### 14.3 Dashboard (Next.js, `dashboard/`)
Add pages and components through the existing `/api/backend/[...path]` proxy.

1. **Settings → "Billing & Credits"** (new tab). Sections mirror §5.1:
   - **Plan:** name, monthly credits, numbers, features, setup fee switch, Free-setup badge.
   - **Credit costs:** inbound and outbound **as separate fields** in a two-column table.
   - **Rollover:** switch + months, renewal grace hours.
   - **Low-balance warning:** threshold % and the two email switches.
   - **Trial & demo:** trial on/off, credits, expiry days, demo on/off, daily cap.
   - **Follow-ups:** paused max age.
   - **Subscription:** number retention days, top-ups require a subscription, sandbox policy and allow-list picker, provisioning for test purchases, commission %.
   - **Display & legal:** number ETA text, terms/privacy/deletion URLs.
   - **Enforcement mode** with a red confirmation dialog.
   - A banner explains: "Prices are set in App Store Connect and Google Play Console; changes here never change what customers pay."
2. **Top-up packs & store products**: a table of `StoreProduct` (code, kind, Apple ID, Google ID, base plan, credits, badge, active, order). It warns when IDs are edited.
3. **User detail → Wallet panel**: balance and breakdown, buckets with expiry, recent transactions, subscription (platform, state, period, renew), **"Adjust credits"** modal and a **"Resync with store"** button.
4. **Total Revenue & Subscriptions**: real data from `StoreTransaction`.
   - The unused `plan-modal.tsx` and `pricing-card.tsx` components can be reused for the plan editor.
5. **Store events log**: failed notifications with a "Reprocess" button.

---

## 15. Background jobs (Celery)

Add a `billing` queue. Update the worker in `docker-compose.prod.yml` (L55) to `--queues=sentdm,celery,billing`. The beat entries go in `CELERY_BEAT_SCHEDULE` (`cheshara_config/settings.py:313`):

| Task | Schedule | Purpose |
|---|---|---|
| `credits.tasks.expire_credit_buckets` | every 10 min | §6.3 |
| `credits.tasks.release_stale_reservations` | every 10 min | Reservations older than 15 min with no settled message → release (logged) |
| `credits.tasks.resume_paused_followups` | every 10 min, plus `.delay()` after each grant/activation | §7.7 |
| `subscription.tasks.retry_store_finalization` | every 10 min | Google acknowledge/consume retries; alert admins at 24h |
| `subscription.tasks.process_store_notification` | on demand | Webhook processing |
| `subscription.tasks.reconcile_subscriptions` | daily 03:00 UTC | Subscriptions entitled with `current_period_end` within 48h or in the past → reconciler (a safety net for missed webhooks) |
| `subscription.tasks.poll_google_voided_purchases` | daily 03:30 UTC | Voided Purchases API (`type=1`, last 3 days; the API keeps 30) → refunds not yet seen |
| `subscription.tasks.flag_lapsed_numbers` | daily 04:00 UTC | §11.4 |
| `credits.tasks.send_balance_alerts` | on commit | §6.6 |

The existing every-minute `send_due_automated_follow_ups_task` stays, now with row claiming (§7.7).

---

## 16. Account deletion

- **In-app** (`DELETE me/`):
  1. Wallet and ledger are deleted (cascade). **Credits are forfeited.** The app discloses this.
  2. `UserSubscription` and `StoreTransaction` stay with `user = NULL` (financial records, refund handling).
  3. `TrialClaim` stays (anti-abuse).
  4. The store subscription is **not** cancelled. The app must tell the user to cancel it in App Store or Google Play settings, which the backend can't do for Apple.
  5. A later re-registration can claim the orphaned subscription (§9.5).
- **Public web deletion (required by Google Play):**
  - Add `GET /account/delete`, a server-rendered page: enter email or phone → OTP → confirm.
  - Backed by `POST /api/v1/public/account-deletion/request/` and `/confirm/` (AllowAny, throttled).
  - Put the URL in Play Console's Data safety form and in `CreditSettings.account_deletion_url`.
- **Public legal pages:** `GET /legal/terms` and `GET /legal/privacy`, server-rendered from the existing `supports` singletons, with no login. These URLs go into both stores' metadata and the paywall.

---

## 17. Security checklist
- [ ] Credits and entitlement are granted **only** from data verified with Apple or Google. Client fields are never trusted.
- [ ] Apple JWS is verified through `SignedDataVerifier` (chain to the Apple Root CA, bundle ID, environment, app Apple ID in production).
- [ ] The Google webhook requires a verified Pub/Sub OIDC token. The audience and service-account email are checked.
- [ ] Idempotency keys are unique in the database (§6.5). Webhook dedupe uses `notificationUUID` / `messageId`.
- [ ] Ownership binding through the `billing_account_token` UUID. It contains no PII (Google rejects PII in `obfuscatedAccountId`).
- [ ] Throttles: verify 30/min/user, sync 5/min/user, demo 10/min/user, public deletion 5/hour/IP.
- [ ] Secrets (Apple `.p8`, Google service-account JSON, HMAC key) come from mounted files or env, never the repo. Rotate yearly.
- [ ] `TrialClaim` and `DemoOptOut` use HMAC-SHA256 with `BILLING_HMAC_SECRET`, not raw phone numbers.
- [ ] The review static OTP is limited to allow-listed identities, and every use is logged.
- [ ] Admin billing endpoints and all adjustments are audited (`core.AuditLog`).
- [ ] Logs never contain full purchase tokens or JWS (log the last 8 characters only).

---

## 18. Environment variables & dependencies

### 18.1 New env vars (`.env.example` + `.env.production.example`)
```
# Apple
APPLE_IAP_BUNDLE_ID=com.chesera.app
APPLE_IAP_APP_APPLE_ID=1234567890              # required by SignedDataVerifier in Production
APPLE_IAP_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
APPLE_IAP_KEY_ID=ABCDE12345
APPLE_IAP_PRIVATE_KEY_PATH=/run/secrets/apple_iap_key.p8
APPLE_ROOT_CERTS_DIR=/app/certs/apple          # AppleRootCA-G3.cer (+ G2) from apple.com/certificateauthority
APPLE_IAP_ENABLE_ONLINE_CHECKS=True
# Google
GOOGLE_PLAY_PACKAGE_NAME=com.chesera.app
GOOGLE_PLAY_SERVICE_ACCOUNT_FILE=/run/secrets/google_play_sa.json
GOOGLE_PUBSUB_AUDIENCE=https://api.trychesera.com/api/v1/billing/webhooks/google/
GOOGLE_PUBSUB_PUSH_SERVICE_ACCOUNT=rtdn-push@<project>.iam.gserviceaccount.com
# Billing
BILLING_HMAC_SECRET=<random 32+ bytes>
SENTDM_DEMO_PROFILE_ID=<demo sender profile id>
REVIEW_ACCOUNT_EMAILS=appreview@trychesera.com
REVIEW_ACCOUNT_PHONES=+15550100000
REVIEW_ACCOUNT_STATIC_OTP=<6 digits>
```
`APPLE_IAP_BUNDLE_ID` and `GOOGLE_PLAY_PACKAGE_NAME` must match the final IDs in the app. The app still uses the placeholder `com.example.remyza`; `com.chesera.app` is recommended to match the existing `UserSubscription.app_bundle_id` default.

### 18.2 `requirements.txt` additions
```
app-store-server-library==3.1.2   # Apple JWS verification + App Store Server API
google-auth>=2.30                  # service account + Pub/Sub OIDC verification
phonenumbers>=8.13                 # E.164 normalization
python-dateutil>=2.9               # relativedelta for rollover
```
- Use `google.auth.transport.requests.AuthorizedSession` with the existing `requests` to call the Android Publisher REST API. No need for the heavier `google-api-python-client`.
- `app-store-server-library` brings in `cryptography`/`pyOpenSSL`. Check that it resolves next to `PyJWT==2.13.0`, and run `pip check` in CI.
- Copy the Apple root certificates into the image (`Dockerfile.prod`).

---

## 19. Store console setup (backend-owned parts)
The app doc owns product creation; these steps are the backend team's.

**Apple (App Store Connect)**
1. **Users and Access → Integrations → In-App Purchase** → generate a key (`.p8`). Record the **Issuer ID** and **Key ID**, and store the key as a secret.
2. **App → App Information → App Store Server Notifications**: **Version 2**.
   - Production URL `https://api.trychesera.com/api/v1/billing/webhooks/apple/`
   - Sandbox URL: same path on staging (or prod with the allow-list).
3. Record the app's **Apple ID** (numeric) → `APPLE_IAP_APP_APPLE_ID`.
4. After deploying, call `POST admin/billing/apple/test-notification/` and confirm that a `TEST` row arrives.

**Google (Cloud + Play Console)**
1. **Google Cloud project** → enable the **Google Play Android Developer API** → create service account `play-billing@…`, download the JSON key.
2. **Play Console → Users and permissions** → invite the service account. Grant **View financial data** and **Manage orders and subscriptions** (app-level).
3. **Pub/Sub:**
   - Create topic `play-rtdn`.
   - Grant **Pub/Sub Publisher** to `google-play-developer-notifications@system.gserviceaccount.com`.
   - Create a **push subscription** to `…/billing/webhooks/google/` with **authentication enabled** (service account `rtdn-push@…`, audience = the endpoint URL).
4. **Play Console → Monetize → Monetization setup**:
   - topic `projects/<project>/topics/play-rtdn`;
   - choose **"Get all notifications for subscriptions and one-time products"**;
   - send a test notification and confirm a `testNotification` row.

**Sent.dm**
- Create the **demo sender profile** with its own campaign → `SENTDM_DEMO_PROFILE_ID`.
- Confirm with Sent.dm:
  - (a) whether `send_message` honours an explicit channel and reports the channel it used;
  - (b) media (MMS) fields;
  - (c) an API to release a number or profile.

---

## 20. Testing plan

### 20.1 Unit (pytest / Django TestCase)
- **Segments:** all vectors in §7.2, both modes.
- **Pricing:** every channel × direction; WhatsApp windows (the §7.3 table as a test); per-sender inbound cap; lapsed-number skip; STOP/HELP free.
- **Wallet:**
  - spend order (rollover → current → trial → packs);
  - expiry with rollover ON and OFF plus `renewal_grace_hours`;
  - reserve/settle/release restoring the same buckets;
  - inbound waive;
  - clawback with shortfall;
  - admin adjust;
  - shadow mode never blocks or debits.
- **Alerts:** below-20% fires once, re-arms after a grant, exhausted alert at 0.
- **Follow-ups:**
  - claim with `skip_locked`;
  - pause cascades to later rows;
  - resume keeps the gaps;
  - max-age cancel;
  - opt-out cancels paused rows.

### 20.2 Concurrency (on **Postgres**, not SQLite)
- 20 parallel `reserve` calls against a 10-credit balance → exactly 10 succeed, no negative balance, no deadlock.
- Two identical verifies at once → one grant.
- Two inbound WhatsApp messages at once → one window, one charge.
- Expiry sweep running alongside debits → no deadlock (lock order §6.4).

### 20.3 Store verification and webhooks (mocked)
- **Apple:**
  - valid JWS (use the library's test certs or mock the verifier);
  - wrong bundle → 422;
  - `FAMILY_SHARED` → 422;
  - revoked → 422;
  - sandbox not on the allow-list → `test_purchase_not_entitled`;
  - Apple 5xx → 503 with no grant.
- **Google:**
  - pending → 202;
  - test purchase;
  - acknowledge fails → `store_finalized=false` and the retry job succeeds;
  - `linkedPurchaseToken` supersede.
- **Ownership:** every row of the §9.5 table.
- **Webhooks:**
  - every notification type in §10.1/§10.2 against fixture payloads;
  - duplicate `notificationUUID` / `messageId` → processed once;
  - Pub/Sub request without a valid OIDC token → 401.
- **Inbound webhook:** a repeated delivery → one message, one charge, **one AI reply**.

### 20.4 End-to-end store sandbox matrix (staging backend, `sandbox_purchase_policy=accept_all`)
| Scenario | iOS (Sandbox/TestFlight) | Android (internal track + license tester) | Expect |
|---|---|---|---|
| Buy subscription | ✅ | ✅ | Entitled, +1,000, provisioning allowed by policy |
| Renewal (accelerated: about 5 min = 1 month) | ✅ | ✅ | New bucket per period; rollover expiry correct |
| Cancel auto-renew | ✅ | ✅ | `canceled`, entitled until period end, then `expired` → follow-ups paused |
| Billing failure → grace → recover | ✅ | ✅ (test card "declined" then fix) | `grace_period` → `active`, grant on recovery only |
| Account hold | — | ✅ | `on_hold`, not entitled |
| Buy each pack | ✅ | ✅ | +credits; Android consumed by the server (`store_finalized=true`) |
| Slow / pending payment | Ask to Buy | "Slow test card" | 202 pending → later granted via the stream or RTDN |
| App killed after paying, before verify | ✅ | ✅ | Granted by `ONE_TIME_CHARGE` / RTDN, or on next launch |
| Restore on a new device | ✅ | ✅ | Subscription restored. Packs are **not** re-granted (already granted) |
| Same store account, second Chesera user | ✅ | ✅ | Subscription → 409; pack → credited to the original owner |
| Refund | Sandbox refund / `REFUND` | Play Console refund → voided | Clawback / revoke |
| Out of credits | ✅ | ✅ | 402 on send; inbound stored and waived; follow-ups paused; resume after a top-up |
| Trial demo | ✅ | ✅ | Demo to own phone, AI reply, credits decrease, blocked at 0 |

### 20.5 Shadow-mode verification in production (1 week)
- Compare "would charge" totals per user against Sent.dm usage and invoices.
- Check that no request was blocked.
- Review the waived totals and the per-sender cap hits.
- Only then switch to `enforce`.

---

## 21. Rollout phases & checklists

**P0 — Prerequisites (both teams)**
- [ ] Final bundle ID / package name chosen (recommended `com.chesera.app`).
- [ ] Paid Apps agreement, tax, banking (Apple). Payments profile (Google). Apple Small Business Program enrollment.
- [ ] Products created in both consoles (§2) — the app doc covers this.
- [ ] Apple `.p8` key, Google service account, Pub/Sub topic and push subscription (§19).
- [ ] Sent.dm demo profile and campaign submitted.
- [ ] Public `/legal/terms`, `/legal/privacy` and `/account/delete` pages live.

**P1 — Credits core, shadow mode**
- [ ] `credits` app models + migrations. `CreditSettings`/`BillingPlan`/`StoreProduct` seeded with the defaults.
- [ ] Wallet service (§6), pricing and segments (§7.1–7.3) with tests.
- [ ] Hooks H1–H5 wired through `metered_send`/`charge_inbound`. **`enforcement_mode=shadow`.**
- [ ] Two-phase webhook refactor (§7.5), unique `event_id`, follow-up claiming (§7.7).
- [ ] `phone_e164` backfill. `Lead.is_demo`. Follow-up statuses migration.

**P2 — Store verification and webhooks**
- [ ] `StoreTransaction`, `StoreNotification`, `UserSubscription` changes (SET_NULL, constraints).
- [ ] Verify and sync endpoints, Apple and Google clients, reconciler, webhooks, finalization retry.
- [ ] `SubscriptionValidationService` switched to verified data. `POST user-subscription/` → 410.
- [ ] Client API (§13) complete. Staging sandbox E2E matrix passes.

**P3 — Enforcement**
- [ ] 402/403 handlers. Follow-up pause and resume. Alerts and notifications.
- [ ] One week of shadow data reviewed → `enforcement_mode=enforce`.

**P4 — Trial and demo**
- [ ] Trial grant on register. `TrialClaim`. Demo endpoints and the inbound branch. Review account.

**P5 — Admin dashboard**
- [ ] Billing & Credits settings page, products table, wallet panel, revenue from `StoreTransaction`, store events log. Hardcoded price labels removed.

**P6 — Production**
- [ ] Production App Store and Play notification URLs set. TEST notifications received.
- [ ] Review account pre-provisioned and allow-listed. Review notes written.
- [ ] Monitoring: alerts on `StoreNotification.status=failed`, Google finalization older than 24h, reservations released as `uncertain`, and a daily reconcile diff.

---

## Appendix A — Unrelated issues found while reading the API
These aren't part of IAP, but should be fixed soon:
1. `me/business-settings/` (`UserBusinessSettingAPIView`, `business/views.py:763`) has **no permission class** (AllowAny by default).
2. Blocked users (`status=INACTIVE`) can still authenticate with JWT, because `is_active` is always True.
3. Outbound Sent.dm message status is never updated (non-inbound webhooks are ignored, `sentdm/services.py:1629-1631`).
4. Account deletion doesn't deactivate the Sent.dm sender profile or release its number.
5. `OTPVerification` stores the plain `otp_code` next to the hash.
6. `business/signals.py` is never connected (no `ready()` import).
7. `CurrentUserAPIView.get` trailing commas (L854-855) — fixed in §11.

## Appendix B — References
- Apple App Store Review Guidelines (3.1.1, 3.1.2, 3.1.3, 5.1.1(v)): https://developer.apple.com/app-store/review/guidelines/
- Apple auto-renewable subscriptions: https://developer.apple.com/app-store/subscriptions/
- App Store Server API: https://developer.apple.com/documentation/appstoreserverapi
- App Store Server Notifications V2 types: https://developer.apple.com/documentation/appstoreservernotifications/notificationtype
- Responding to notifications (retries): https://developer.apple.com/documentation/appstoreservernotifications/responding-to-app-store-server-notifications
- Send Consumption Information: https://developer.apple.com/documentation/appstoreserverapi/send-consumption-information
- `app-store-server-library` (Python): https://github.com/apple/app-store-server-library-python
- Apple root certificates: https://www.apple.com/certificateauthority/
- Apple Small Business Program: https://developer.apple.com/app-store/small-business-program/
- Google Play Developer API: https://developers.google.com/android-publisher/api-ref/rest
- `purchases.subscriptionsv2`: https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.subscriptionsv2
- RTDN reference: https://developer.android.com/google/play/billing/rtdn-reference
- Voided Purchases API: https://developers.google.com/android-publisher/voided-purchases
- Play Developer API deprecations: https://developer.android.com/google/play/billing/play-developer-apis-deprecations
- Integrate / acknowledge (3-day rule): https://developer.android.com/google/play/billing/integrate
- Subscription lifecycle (grace, hold): https://developer.android.com/google/play/billing/lifecycle/subscriptions
- Price changes: https://developer.android.com/google/play/billing/price-changes
- Google Play Payments policy: https://support.google.com/googleplay/android-developer/answer/9858738
- Google Play Subscriptions policy: https://support.google.com/googleplay/android-developer/answer/9900533
- Google Play account deletion requirement: https://support.google.com/googleplay/android-developer/answer/13327111
- Google Play service fees: https://support.google.com/googleplay/android-developer/answer/112622
