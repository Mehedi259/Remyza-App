# Backend Work Left — Chesera Pro IAP & Credits

**For:** backend developer (`Remyza-Backend`)
**Reviewed against:** billing implementation, 9 Nov 2026
**Spec:** `iap_plan_backend.md` (section numbers below refer to it)

The Flutter app is finished and built against the §13 contract. It is already wired to everything below. Most of the billing work is good: catalog, wallet, transactions, usage, estimate, subscription, verify/sync, Apple/Google verification, metering, idempotent sends, the `billing` block in `/me/` and plan-progress, and the 410 on the legacy subscription endpoint.

This file lists only what is **missing or different from the contract**, by priority.

- **P0**: blocks store testing or review, or the app shows wrong UI.
- **P1**: needed before production launch.
- **P2**: needed soon after launch / nice to have.

---

## P0 — Fix before device testing

### 1. 402 `insufficient_credits` body gets stringified
**Where:** `credits/services/wallet.py:22`. `class InsufficientCredits(APIException)` with a dict `detail`.

DRF's `APIException` turns every value in a dict detail into a string. So today the client gets:
```json
{ "success": "False", "code": "insufficient_credits", "data": { "required": "2", "available": "1", ... } }
```
**Expected (§8):** real JSON types.
```json
{
  "success": false,
  "code": "insufficient_credits",
  "message": "You're out of credits. Top up to keep sending — incoming messages still arrive.",
  "data": { "required": 2, "available": 1, "subscription_active": true, "can_buy_topups": true }
}
```
**Fix:** add a small custom exception handler (`EXCEPTION_HANDLER`). It should handle only billing errors (e.g. a `BillingAPIError` base class) and return `Response(body, status)`. Delegate everything else to DRF's default handler so other endpoints don't change. Use the same base class for items 2 and 3.

> The app currently accepts `"False"` as a workaround. Please fix it anyway; we'll remove the workaround after.

### 2. 403 from `HasActivePaidSubscription` has no `code`
**Where:** `sentdm/permissions.py:6`.

When a user without an active plan calls `sentdm/messages/send/` (and other paid endpoints), the 403 has no `code`. The app has to guess.

**Expected (§8):**
```json
{ "success": false, "code": "subscription_required",
  "message": "Messaging needs an active Chesera Pro plan." }
```
**Fix:** raise a `SubscriptionRequired(BillingAPIError)` with status 403 from the permission. A permission's `message` alone can't carry `code`, so use the exception handler from item 1.

### 3. 403 `setup_fee_required`: make sure it uses the same shape
**Where:** `SentDMProfileCreateAPIView`.

The check exists. Confirm the body is exactly:
```json
{ "success": false, "code": "setup_fee_required",
  "message": "Complete the one-time setup to activate your dedicated number." }
```
`success` must be a real `false`, not `"False"`.

### 4. Demo is advertised but the endpoints don't exist
**Where:** `credits/views.py:124` sends `"demo_available": settings_obj.demo_enabled and not sub["is_entitled"]`. `CreditSettings.demo_enabled` defaults to **True** (`credits/models.py:45`).

Right now, the app shows a "Try Chesera on your own phone" card to every unsubscribed user, and tapping it gets a 404.

**Immediate fix (today):** set `demo_enabled=False` in admin, or change the default, until the endpoints below ship.

**Then implement (§12.3–12.4, §13.8):**
- `POST /api/v1/billing/demo/start/`
  - Header: `Idempotency-Key`.
  - Checks:
    - `demo_enabled`;
    - the user has a verified phone;
    - a business profile exists, else **409 `business_profile_required`**;
    - the user is under `demo_daily_message_cap`.
  - Get or create the demo lead with a dedicated helper, **not** `get_or_create_lead_and_conversation`:
    - `contact_number = user.phone_e164`, `is_demo=True`, `business_phone=None`, `full_name="You (demo)"`.
    - No follow-ups and no "new lead" notification.
  - `metered_send(purpose="demo", key="demo:{account}:{Idempotency-Key}")` from `SENTDM_DEMO_PROFILE_ID`, to `user.phone_e164` only.
  - **200:**
    ```json
    { "success": true, "data": { "sent": true, "to": "+1555…", "credits_charged": 1, "demo_lead_id": 123, "wallet": { /* same shape as GET billing/wallet/ */ } } }
    ```
  - Out of credits → the 402 body from item 1.
- `POST /api/v1/billing/demo/messages/send/`
  - Body: `{"text": "..."}`. Header: `Idempotency-Key`.
  - Always sends to the user's own phone as a metered `demo` send, and stores the message in the demo lead's conversation.
  - **200:** `{ "success": true, "data": { "message": { /* same shape as a sent message */ }, "credits_charged": 1, "wallet": { ... } } }`
- **Inbound on the demo profile** (§7.5 step 2, §12.4):
  - Route to the demo branch by the sender's phone.
  - Store the message on the demo lead and run `charge_inbound` on the trial user's account.
  - Generate the AI reply with `organization=user.organization` passed explicitly.
  - STOP → `DemoOptOut`.

### 5. `is_demo` missing on CRM lead payloads
**Where:** the `crm` lead serializers (list + detail), and the conversation/lead object in message threads.

Add `"is_demo": true|false` (§4.3: `crm.Lead.is_demo`, Bool, default False, indexed). The app uses it to show a DEMO chip and to route sends on that lead to `billing/demo/messages/send/` instead of `sentdm/messages/send/`. Needed together with item 4.

### 6. `sending_blocked_reason` only ever returns `insufficient_credits`
**Where:** `credits/views.py:118`.
```python
"sending_blocked_reason": None if account.balance > 0 or ... else "insufficient_credits",
```
**Expected (§13.2 / §13.10).** Evaluate in this order, first match wins (or `null`):
1. `subscription_required`: user isn't entitled and isn't in trial/demo.
2. `setup_fee_required`: setup fee ON and unpaid.
3. `number_not_ready`: entitled but the sender profile/number isn't active yet.
4. `insufficient_credits`: balance is 0 (unless `enforcement_mode == "shadow"`).

The app disables the send button and shows a matching note from this field. Today a user with no plan sees "out of credits" instead of "subscribe".

### 7. Sandbox purchases on staging + the review account
`sandbox_purchase_policy` defaults to `"allowlist"` (`credits/models.py:51`).
- **Staging:** set `accept_all` so TestFlight and Play license-tester purchases grant credits.
- **Production:** keep `allowlist` and add the **App Review account** (§12.6). Apple reviews production builds with **sandbox** purchases, so if the reviewer's account isn't allow-listed, the purchase "succeeds" but nothing is granted. That means rejection.
- Review account (§12.6):
  - static OTP;
  - pre-provisioned with an active number and sender profile (real provisioning takes 1–3 business days);
  - not subscribed, so the reviewer can test the paywall.

### 8. Accept `transaction_id: null` in verify/sync
**Where:** `subscription/serializers.py:103`. `transaction_id = serializers.CharField(required=False, allow_blank=True, max_length=255)`.

Google purchases can arrive without a transaction ID. The app now omits the key, but add `allow_null=True` so a null never causes a 400.

---

## P1 — Before production launch

### 9. Store server notifications (webhooks) — §10
Without these, renewals, cancellations, billing failures and refunds only show up when the app happens to call verify/sync. Monthly credits won't arrive on renewal unless the user opens the app.
- `POST /api/v1/billing/webhooks/apple/`: App Store Server Notifications **V2**.
  - Verify the signed payload against Apple's root certificate.
  - Dedupe on `notificationUUID` and store it in `StoreNotification`.
  - Return 200 fast and do the work in Celery.
- `POST /api/v1/billing/webhooks/google/`: Pub/Sub push (RTDN).
  - Verify the push JWT (audience and service account).
  - Dedupe on `messageId`.
  - RTDN only says "something changed", so **always fetch the purchase** from the Play Developer API before acting.
  - In Play Console, turn on **"Get all notifications for subscriptions and one-time products"**.
- Reconciler `sync_subscription_from_store(platform, *, original_transaction_id=None, purchase_token=None, source)` (§10.3). Both webhooks, verify/sync and the daily job should go through it, so state transitions live in one place.
- Handle at least these events:
  - SUBSCRIBED / RENEWED → grant monthly credits, idempotent per period.
  - DID_FAIL_TO_RENEW / GRACE / ON_HOLD → `billing_issue`.
  - EXPIRED → lapse.
  - DID_CHANGE_RENEWAL_STATUS → `will_renew`.
  - REFUND / REVOKE → item 10.

### 10. Refund / revocation clawback
On an Apple `REFUND`/`REVOKE` or a Google voided purchase (Voided Purchases API or RTDN):
- reverse the grant: debit the bucket's remaining credits;
- write a `refund` ledger entry;
- the balance may go negative only if the plan allows it, otherwise floor it at 0 and log it;
- for a subscription, end the entitlement.

### 11. Google acknowledgement retry job
A Google purchase that isn't acknowledged within **3 days** is automatically refunded. If acknowledging or consuming fails during verify, store it as `ack_pending` and retry with backoff in Celery until it succeeds. Alert on anything older than 24h.

### 12. Daily reconciliation job (§15)
Once a day:
- re-fetch every subscription that is active, in grace or on hold;
- re-fetch any whose `expires_at` has passed;
- run each through the reconciler.

This catches missed webhooks.

### 13. Public legal pages
The defaults in `credits/models.py:60–62` point to:
- `https://trychesera.com/legal/terms`
- `https://trychesera.com/legal/privacy`
- `https://trychesera.com/account/delete`

They must be **real, public, no-login pages** before submission. Apple and Google both check them. The app opens these links from the paywall and Settings.

### 14. Production credentials (env, §18)
The app owner will send these. Put them in production and staging env, not in git:
- **Apple:**
  - In-App Purchase key `.p8`;
  - Key ID;
  - Issuer ID;
  - App Apple ID;
  - bundle ID `com.chesera.app`;
  - Apple root CA (G3) for JWS verification.
- **Google:**
  - service-account JSON (Play Console: view financial data + manage orders and subscriptions);
  - package `com.chesera.app`;
  - Pub/Sub topic and subscription for RTDN.
- `SENTDM_DEMO_PROFILE_ID`: a Chesera-owned demo sender profile with its own 10DLC campaign (needed for item 4).

### 15. Store product rows
Make sure the `StoreProduct` / `BillingPlan` rows match the stores exactly:

| code | Apple product ID | Google product ID | Type |
|---|---|---|---|
| `chesera_pro_monthly` | `chesera_pro_monthly` | `chesera_pro_monthly`, base plan `monthly` | subscription |
| `credits_250` | `credits_250` | `credits_250` | consumable, 250 credits |
| `credits_1000` | `credits_1000` | `credits_1000` | consumable, 1,000 credits |
| `credits_5000` | `credits_5000` | `credits_5000` | consumable, 5,000 credits |
| `pro_setup_fee` | `pro_setup_fee` | `pro_setup_fee` | consumable; `setup_fee.enabled=false` for now |

The app gets its product IDs **only** from `GET billing/catalog/`. An empty or wrong ID means the product doesn't appear.

---

## P2 — Soon after launch

### 16. `billing/usage/` ignores `period`
**Where:** `credits/views.py:229` (`BillingUsageAPIView`). It always returns the current calendar month.

**Expected (§13.4):**
- `?period=current|previous`, where the period is the **subscription billing period** (from `current_period_start`/`end`), falling back to the calendar month only when the user has no subscription;
- also support `?from=&to=` (ISO dates).

My Plan shows "Used this period" from this endpoint, so it currently shows the wrong number in the middle of a billing cycle.

### 17. Google `manage_url` should point to the specific subscription
**Where:** `credits/views.py:61`.

Use `https://play.google.com/store/account/subscriptions?sku=chesera_pro_monthly&package=com.chesera.app`, so the button opens straight to the Chesera subscription instead of the list.

### 18. Notifications (§4.3)
Add notification types and templates (via `safe_notify`):
- `credits_low`
- `credits_exhausted`
- `followups_paused`
- `purchase_completed`
- `subscription_renewed`
- `subscription_billing_issue`
- `subscription_expired`
- `ai_reply_skipped` (at most once a day)

The app already refreshes the wallet when it comes back to the foreground. Push notifications are what tell the user to come back.

---

## Contract quick reference (what the app relies on)

- **Envelope:** `{ "success": bool, "code"?: str, "message"?: str, "data": ... }`. `success` must be a real boolean.
- **Verify** `POST billing/purchases/verify/`:
  - `200` = done; the app calls `completePurchase`;
  - `202` with state `purchase_pending` = pending;
  - `409` / `422` = final, no retry;
  - `5xx` / `429` = the app retries and does **not** complete the purchase.
  - On Google, when the server already acknowledged or consumed the purchase, return `store_finalized: true`.
- **Sync** `POST billing/purchases/sync/`: per-item `{success, code, data}` envelopes, in request order.
- **Account token:** `applicationUserName` from the app = `billing_account_token` (UUID from `/me/` billing block). It arrives as Apple `appAccountToken` and Google `obfuscatedExternalAccountId`. Use it for the ownership rules (§9.5).
- **Sends:** `sentdm/messages/send/` and the demo endpoints receive an `Idempotency-Key` header (32-char hex). The same key must never charge twice.
- **Shared enum strings** (§13.10), spelled exactly:
  - `insufficient_credits`, `subscription_required`, `setup_fee_required`, `number_not_ready`, `business_profile_required`, `purchase_pending`.

## Done checklist
- [ ] P0 1–8
- [ ] P1 9–15
- [ ] P2 16–18
- [ ] Staging deployed with `sandbox_purchase_policy=accept_all`, so the app owner can run the device test matrix (§20.4)
