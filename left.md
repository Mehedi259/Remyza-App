# Chesera Pro IAP & Credits — verified work remaining

Reviewed: **9 November 2026**.

**The three existing “work left” documents are partly correct, but they are not a complete release checklist. The app has substantial working implementation; “all app code is finished” is too strong. The backend has additional purchase, ownership, metering and concurrency gaps that must be fixed before launch.**

## Review basis and limits

- Requirements: `iap_plan_app.md` and `iap_plan_backend.md`.
- Previous checklists: `app_work_left.md`, `backend_work_left.md`, `my_work_left.md`.
- App: branch `main`, including the IAP/credits implementation.
- Backend: `Remyza-Backend` (post-billing implementation).
- Reviewed billing implementations and their connected authentication, messaging, CRM, notification, admin dashboard, migration, configuration and deployment paths. Repository-wide searches checked missing hooks and consumers. This is an IAP/credits implementation audit, not a claim that every unrelated legacy feature has been exhaustively reviewed.
- **Verified:** `flutter analyze --no-pub` passes; all **105 tests across the 12 nonempty test files** pass. There are **164 empty `*_test.dart` files** among 176 test files, so this is not evidence that plain `flutter test` passes.
- **Verified:** all **316 backend Python files** parse without syntax errors.
- **Not executed:** Django/database tests, Postgres concurrency tests, dashboard builds, fresh native app builds, real store purchases or deployed API checks. The available Python environment has no Django/DRF/Celery/Postgres dependencies. Syntax checks do not establish runtime correctness.
- Store consoles, production/staging settings, secret installation and live legal-page availability are **unverified**, not assumed missing.

Evidence paths beginning with `lib/`, `android/`, `ios/` or `test/` refer to the app. Paths beginning with `subscription/`, `credits/`, `sentdm/`, `accounts/`, `crm/`, `notifications/`, `supports/`, `dashboard/` or `cheshara_config/` refer to the backend.

## 1. Corrections to the previous checklists

| Existing claim/item | Current finding |
|---|---|
| App is finished; only store setup remains | **Incorrect.** See app fixes in section 4 and the restore contract mismatch below. |
| 105 tests pass; analysis is clean | **Confirmed**, for the nonempty test selection. APK/iOS build claims were not re-run. |
| Backend item 1: stringified 402 values | **Still open.** `InsufficientCredits` uses DRF `APIException` detail coercion; the configured exception-handler override remains commented out. |
| Backend item 2: missing `subscription_required` code | **Still open.** `HasActivePaidSubscription` returns a boolean and plain permission message. |
| Backend item 3: setup-fee error might stringify `success` | **Already typed correctly.** `SentDMProfileCreateAPIView` returns `Response({"success": False, ...}, status=403)` directly. Copy differs from the plan; the more important missing-product activation bug remains. |
| Backend items 4–6: demo, `is_demo`, wallet blocked reasons | **Still open**, with additional phone identity and review-login prerequisites. |
| Backend item 7: staging policy and review account | Deployment policy is **unverified**; the requested static-review-OTP implementation is **missing in code**. |
| Backend item 8: nullable transaction ID | **Still open**, but the app already omits null. Batch sync has a separate, more serious required-`platform` mismatch. |
| Backend items 9–12: webhooks, refunds, finalization retry, reconciliation | **Still open.** `StoreNotification` is a model, not a working webhook processor. |
| Backend items 13–14: public pages and production credentials | Public page/deletion implementations are missing in this backend. Existing secret settings and mounts are implemented; live deployment and any separately hosted pages are unverified. |
| Backend item 15: create store product rows | **Seed migration exists** for the plan, three packs and setup product (`subscription/migrations/0019_seed_chesera_billing_catalog.py`). Verify migration execution and console IDs; do not recreate these blindly. |
| Backend items 16–17: usage period and Google manage URL | **Still open.** Usage also counts released/expired ledger amounts incorrectly. |
| Backend item 18: add all notification types | **Partly done.** All eight enum types exist. `credits_low`, `credits_exhausted` and `followups_paused` templates and call sites exist. Remaining templates/events and email delivery are unfinished. |
| Paused follow-ups on lead detail are optional | The original app plan §8 includes this. It is a remaining requirement unless explicitly deferred. |
| User-only work includes all review-account setup | Split ownership: backend must implement the login path; owner supplies the identities and review notes. |

## 2. P0 — purchase correctness and integration blockers

These must be resolved before treating store testing as a release-readiness check. Basic exploratory sandbox testing can proceed while fixes are developed.

### B1. Fix the batch restore/sync request contract

- [ ] Give sync items a serializer that does not require a per-item `platform`; use the top-level platform/source. Alternatively agree on and update both sides of the contract together.
- [ ] Add an integration test using the exact JSON produced by Flutter, including at least two purchases.

**Evidence:** `lib/data/models/billing_models.dart:692` omits `platform` in `toItemJson()`. `lib/data/repositories/billing_repository_impl.dart:109` uses those items. `subscription/serializers.py:99` requires `platform` in `PurchaseVerificationItemSerializer`, reused inside `PurchaseSyncSerializer`. Validation runs before the view injects the top-level platform. Consequently a nonempty batch in the app's format is rejected with 400; the service can keep retrying that incompatible request.

Also accept `transaction_id: null` or formally retain the omit-null contract, and give sync its specified **5/min** throttle instead of sharing verify's 30/min throttle.

### B2. Correct subscription reconciliation and Google renewal identity

- [ ] Separate subscription-state reconciliation from the once-only credit grant. Re-verifying an already-granted charge must still update cancellation, renewal, hold, grace and expiry state.
- [ ] Identify a Google subscription by its purchase token/linked-token chain; identify each paid period separately by its successful order ID. Do not create another subscription row for each renewal order.
- [ ] Validate Google's configured `monthly` base plan, handle `linkedPurchaseToken` ownership/supersession, and determine the actual paid period rather than reusing the original `startTime` for every renewal.
- [ ] Fetch Apple subscription status and renewal information; populate `auto_renew`, entitlement and grace expiry from verified store state.
- [ ] Keep latest subscription state available to `billing/subscription/` even when it is not entitled, so the app can show `on_hold`, `billing_retry`, `expired`, etc.
- [ ] Make entitlement checks use the relevant grace expiry and require verified store data for the IAP plan. Remove the legacy fallback that treats a plain ACTIVE row with no store identifiers as paid access.

**Evidence:** `_grant_verified_purchase()` returns immediately for GRANTED transactions (`subscription/services/verification.py:120`). Google sets `original_transaction_id=order_id` (`subscription/services/google.py:113`), while the upsert uses that ID and `UserSubscription` also has a unique purchase-token constraint (`subscription/models.py:145`). A later order on the same token therefore attempts a new row that conflicts with the existing token. Apple verification never calls the subscription-status endpoint and inherits `active`/`auto_renew=True` defaults. `subscription_data()` uses an active-only lookup. `UserSubscription.is_active` ignores `grace_period_expires_at` and retains a legacy unverified fallback.

Google documents the subscription state, linked purchase token and line-item order fields separately in [SubscriptionPurchaseV2](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.subscriptionsv2). The failure assessment above follows from how this repository maps those fields.

### B3. Preserve ownership and return only the caller's wallet

- [ ] Resolve ownership from existing store transaction/subscription records when a store account token is absent or its original user was deleted. Follow Google's linked-token chain.
- [ ] Reject a subscription claim by another existing user even when the new store payload omits the account token.
- [ ] Support rebinding an orphaned subscription after account deletion without regranting a previously credited pack or subscription period.
- [ ] For `granted_to_other_account`, credit the owner but return the **requesting user's** wallet/subscription, or omit account state and make the app refresh its own wallet.
- [ ] Ensure replayed purchases owned by another user retain the appropriate notice instead of being presented as a purchase on the caller's account.

**Evidence:** `_owner_for_purchase()` (`subscription/services/verification.py:36`) falls back to the caller when the token is absent/unknown without consulting existing ownership. Updating subscription defaults can overwrite `user`. The GRANTED early return also bypasses orphan rebinding. `_purchase_result_payload()` (`subscription/views.py:48`) serializes `wallet_data(owner)` and `subscription_data(owner)`; Flutter `_apply()` applies those responses to the signed-in user's state. A shared-store-account consumable can therefore expose another account's billing state and display it on the wrong account.

### B4. Implement store events, refunds and reliable finalization

- [ ] Add Apple V2 and authenticated Google Pub/Sub webhook routes, signature/JWT validation, durable deduplication and asynchronous processing.
- [ ] Use one reconciler from verify/sync, webhooks, admin resync and scheduled jobs.
- [ ] Add Google acknowledge/consume retry with backoff and monitoring, daily subscription reconciliation, and voided-purchase polling.
- [ ] Implement refund/revocation/reversal ledger operations, entitlement changes and setup-fee refund handling. Follow the original requirement: recover remaining grant and any recoverable shortfall from other buckets, floor at zero, record/alert on unrecovered shortfall. Use the ledger's `revoke`/reversal semantics consistently; the older checklist's generic `refund` kind does not exist in the current enum.
- [ ] Handle unclaimed purchases delivered by webhooks before app verification, and finalize sandbox purchases excluded from entitlement policy appropriately.
- [ ] Test app-killed purchases, duplicate events, refunds, renewals, finalization outages and delayed processing.

**Evidence:** billing URLs expose verify/sync and wallet/catalog endpoints only. There is no `subscription/tasks.py`, webhook handler or store reconciler. `verify_purchase()` catches a finalization outage and returns `store_finalized=false`, but there is no durable retry job; the non-entitled-test branch exits before finalization. Production workers already listen on `billing`, so adding the queue itself is not remaining work.

Google consumables need **consumption** to become purchasable again; client acknowledgement alone is insufficient. See [Google's purchase processing guide](https://developer.android.com/google/play/billing/integrate). Test the server-consume failure path with Flutter's `autoConsume:false`.

### B5. Finish the immediate API/UI contract

- [ ] Return correctly typed 402 data and a stable 403 `subscription_required` code through a narrow billing exception handler.
- [ ] Compute `can_send` and `sending_blocked_reason` from subscription/demo eligibility, setup payment, number readiness and credits. Current balance-only checks are insufficient.
- [ ] Until demo ships, disable `demo_enabled` in the relevant environments; it currently defaults to true and can advertise nonexistent routes to users with starter credits.
- [ ] Align setup-fee availability handling: enabling the fee while its product is inactive/missing must not create an impossible activation step. Preserve a clear recovery path if the store query temporarily fails.

**Evidence:** `credits/services/wallet.py:22`, `sentdm/permissions.py:6`, `credits/views.py:118`, `credits/models.py:45`, `sentdm/views.py:409`. The provisioning check does not inspect setup-product availability, while the seed leaves that product inactive and Flutter hides an unavailable setup purchase.

## 3. P1 — backend work required before production enforcement

### B6. Make send retries, locking and WhatsApp charges safe

- [ ] Fix retry after provider rejection: a RELEASED reservation must not be reused to send again without reserving credits.
- [ ] Handle concurrent duplicate grants/reservations/inbound charges with an under-lock recheck or unique-conflict recovery. A unique database constraint alone is not a successful idempotent response.
- [ ] Use the same lock order for debits, expiry and release. Expiry currently locks bucket then account, opposite to debit's account then bucket.
- [ ] Perform WhatsApp window check/open and its charge under the account lock. Concurrent messages must open/charge one window, and a failed outbound opening must undo that opening safely.
- [ ] Distinguish uncertain read timeouts from definitive provider rejection; retry with the same provider key and record uncertainty as specified.
- [ ] Make stale-reservation cleanup check provider/message outcome before releasing; make settlement/release transitions safe against races.

**Evidence:** `reserve_credits()` (`credits/services/wallet.py:189`) returns any existing transaction, including RELEASED. `send_sentdm_message()` (`sentdm/services.py:968`) then calls the provider again, while `settle_reservation()` will not debit that released transaction. Idempotency lookups occur before the account lock without conflict recovery. `credits/tasks.py:13` locks a bucket first. WhatsApp quoting and window creation are separated around the provider call. The stale job releases every reservation older than 15 minutes.

### B7. Complete inbound processing and subscription gates

- [ ] Refactor inbound into a short storage/charge phase followed by provider/AI work outside the transaction.
- [ ] Return a `created` flag from inbound-message storage; only a newly stored inbound message may trigger AI work. Handle simultaneous event deliveries and repeated message IDs under different event IDs.
- [ ] Keep inbound messages free for lapsed subscriptions, and enforce the per-sender daily charge cap with waived accounting.
- [ ] Respect `sms_inbound_charge_mode=per_segment`; it is currently ignored by the inbound path.
- [ ] Gate AI replies, follow-ups and welcome sends on entitlement in shared service code, not just the interactive-send permission class.
- [ ] Keep STOP/HELP free and add the specified zero-cost control ledger entries.
- [ ] Resolve the recipient lead and conversation for direct sends, link both provider and conversation history records, and check lead opt-out in that path.

**Evidence:** `process_sentdm_webhook_event()` (`sentdm/services.py:1737`) still wraps the AI/provider calls in `transaction.atomic()`. `store_inbound_sentdm_message()` returns only a message. `charge_inbound_message()` has no subscription/cap check and charges a fixed inbound SMS rate. Automated send services do not check entitlement. Direct views (`sentdm/views.py:726`, `:773`) do not resolve/pass a lead; the wrapper creates an unthreaded message. Flutter explicitly keeps app-sent messages in memory as a workaround, so reopening the thread loses that local history.

### B8. Complete follow-up pause/resume behavior

- [ ] Claim due rows atomically with `select_for_update(skip_locked=True)` before dispatch, with recovery for abandoned SENDING rows.
- [ ] Pause for both `no_credits` and `subscription_inactive`, including later scheduled rows for the same lead.
- [ ] Add the pause activity and rate-limit pause notifications.
- [ ] Resume only when the pause reason is satisfied; preserve spacing and the planned restart delay; cancel rows older than `paused_followup_max_age_days`.
- [ ] Cancel PAUSED and SENDING rows on opt-out as well as SCHEDULED rows.
- [ ] Trigger resumption on entitlement activation and grants, with the periodic safety job retained.

**Evidence:** `send_due_automated_follow_ups()` (`sentdm/services.py:1237`) selects rows without claiming locks. The insufficient-credit handler pauses only its current row. `resume_paused_followups()` (`credits/services/wallet.py:102`) considers only `no_credits`, starts the first row immediately and ignores max age/entitlement. `apply_opt_out()` cancels only SCHEDULED rows.

### B9. Implement the complete starter-credit/demo and review-login paths

- [ ] Add canonical `phone_e164`, verification method and the normalization/backfill migration. Use canonical phone identity for trial HMACs and demo routing.
- [ ] Add `Lead.is_demo` and serialize it in list, detail and thread payloads.
- [ ] Add demo start/send endpoints and a dedicated demo-lead helper with no follow-ups/new-lead notification.
- [ ] Enforce own verified phone only, no paid entitlement, business profile, demo flag, daily cap, STOP opt-out, idempotency and balance checks.
- [ ] Route inbound demo-profile messages before tenant profile lookup; pass the user's organization to AI and meter the correct user's account.
- [ ] Wire `SENTDM_DEMO_PROFILE_ID` and the review identity/static-OTP settings. Implement the review OTP on both requested login paths, scoped to allow-listed identities and logged.
- [ ] Keep trial anti-abuse records across deletion and test re-registration with equivalent phone formats.

**Already implemented:** starter grants on registration, `TrialClaim`, `DemoOptOut`, HMAC helper and trial buckets. **Missing:** the fields/routing/flows above. `accounts/models.py` contains only `phone_number` and `is_phone_verified`; no review-setting consumers were found. The existing admin OTP delivery fallback is not the planned review login.

### B10. Correct rollover, usage and remaining wallet details

- [ ] Apply `renewal_grace_hours` when rollover is off, and expire the previous allowance when the next paid grant arrives.
- [ ] Reconcile the requirement that credit allowance edits apply from the next grant with the implementation that permanently preserves nonzero `locked_monthly_credits`. Store prices must remain store-authoritative. The existing backend test explicitly expects a permanent credit lock, so requirement and test currently disagree.
- [ ] Honor `period=current|previous` and explicit date ranges, using subscription periods where available.
- [ ] Count actual usage only: exclude RELEASED reservations, expiry and unrelated admin/revocation amounts from “credits used”; distinguish accepted sends from failed attempts. Current usage sums all negative amounts and counts all outbound rows.
- [ ] Include the specified masked counterparty/context in transaction history; current serializer omits counterparty.
- [ ] Match the shared segmentation result label (`FIXED` in the plan/app versus backend `fixed-160`).
- [ ] Implement the specified negative-admin-adjustment behavior and explicit audit trail; current adjustment calls reserve and raises 402 when the requested reduction exceeds balance.

**Evidence:** `subscription/services/verification.py:136`, `:171`; `credits/views.py:229`; `credits/serializers.py:46`; `credits/services/pricing.py:15`; `credits/services/wallet.py:356`; `credits/tests.py` `SubscriptionPriceLockTests`.

### B11. Finish notifications and number retention

- [ ] Add purchase-completed, renewed, billing-issue, expired and AI-skipped templates/call sites as their corresponding flows ship.
- [ ] Implement balance-alert email delivery and honor both email switches. Existing notifications are database notifications; those templates explicitly disable websocket delivery and do not send email.
- [ ] Re-arm alerts only when the relevant balance threshold is recovered, and use the specified rounding rule. Any positive grant currently resets both flags; threshold uses truncation instead of ceiling.
- [ ] Limit AI-skipped and follow-up-pause alerts as required.
- [ ] Add lapse tracking and the scheduled number-release flag/admin notification after the configured retention period. Confirm provider release procedures separately.

**Evidence:** `notifications/services.py:115`, `credits/services/wallet.py:81`, `cheshara_config/settings.py:332`. Retention/email/max-age settings exist but are not consumed by the required operational paths.

### B12. Finish public pages, administration and operational tooling

- [ ] Implement public terms/privacy pages, or verify equivalent external hosting and set the catalog URLs accordingly.
- [ ] Implement the public account-deletion request/OTP/confirmation flow and throttles; a URL setting alone does not implement deletion.
- [ ] Add billing settings/product/adjustment `AuditLog` entries and the planned settings cache with invalidation.
- [ ] Add admin ledger search/export, usage summary, store transactions, store event replay, subscription resync and Apple test-notification endpoints.
- [ ] Finish user wallet/adjustment/resync and store-event dashboard screens. The billing settings/products page already exists.
- [ ] Expose missing dashboard controls: sandbox policy/allow-list/provisioning, inbound cap and SMS modes, trial expiry, commissions, base-plan ID and the product-ID edit warning.
- [ ] Complete gross/net analytics with defined currency handling; update trial classification to starter-credit eligibility rather than old trial subscriptions.
- [ ] Add monitoring for failed store events, aging finalization, uncertain reservations and reconciliation differences.

**Evidence:** `supports/views.py:121` and `:154` still require authentication; no public-deletion routes exist. `credits/urls.py` exposes only part of the planned admin API. `credits/views.py:285` saves settings without audit/cache hooks. `dashboard/src/app/components/pages/Settings/SettingTab/BillingCreditsSettings.tsx` implements the partial settings/products UI. Revenue already reads non-test GRANTED `StoreTransaction` rows (`subscription/views.py:186`), but estimated net and the new trial classification remain unfinished.

## 4. App work still required

| Priority | Remaining task | Evidence / completion condition |
|---|---|---|
| P0 | Protect billing state against account changes during requests | `CreditsService.refreshCatalog/_loadWallet` and `IapService._verifyAndFinish/_syncBatch/_apply` can apply a late response after logout or a different login. `clear()` does not invalidate in-flight work. Use a session/user generation check, preserve unfinished purchases for ownership verification, and test logout/login during catalog, wallet, verify and sync requests. |
| P0 | Validate real sync/restore contract | Fix B1 on the agreed side and test the exact Flutter payload against Django, not only a mocked HTTP response. |
| P1 | Add demo-start idempotency | `BillingRepositoryImpl.startDemo()` (`lib/data/repositories/billing_repository_impl.dart:146`) sends no `Idempotency-Key`. Add an attempt key and reuse it on uncertain retries; retain the existing key handling on demo chat sends. |
| P1 | Finish new-message blocked state | `new_message_view.dart:263` always exposes Send; it has no wallet-aware composer note/disabled state. Existing chat already has those. Handle the API error as a fallback in both. |
| P1 | Fix setup-product-unavailable recovery | `setup_fee_step.dart` hides the whole step when price is absent, while `PlanController.nextAction` can select `paySetupFee` and tell the user to use the hidden step. Coordinate with B5, show loading/error/retry, and avoid an undisclosed required setup cost before subscription. |
| P1 | Redact purchase proof in debug logs | `lib/core/utils/api_logger.dart:25` does not redact `verification_data` or `purchase_token`. JWS-like strings are partly masked by regex, but Google tokens can be printed. Add explicit recursive key redaction for verify/sync bodies. |
| P1 | Complete required remaining UI | Add paused-follow-up information on lead detail with a suitable backend contract; disclose configured number-retention days on the paywall as backend plan §11.4 requires. The retention value is parsed but unused in UI. |
| P1 | Verify purchase completion and restore recovery | Test completion failures, server consume failures, pending approval, account changes and restore while verification is delayed. `_complete()` catches/logs errors without a dedicated completion retry; `restore()` can announce no subscription after its fixed wait while verification is still retrying. Keep results accurate until processing finishes. |
| P1 | Make release signing explicit | `android/app/build.gradle.kts:59` silently falls back to the debug key when `key.properties` is missing. Require a valid release configuration for distributable builds, or enforce an equivalent release pipeline check. |
| P1 | Restore ordinary test-suite health | Fill in or remove the 164 empty test files; make plain `flutter test` pass. Add meaningful contract/session-switch/retry regression tests for the issues above and run real store integration tests. |
| P1 | Recheck chat history after backend linking | `ChatController` keeps local sends and merges without deduplication. When B7 makes the server return those messages, deduplicate by stable message identity and remove the workaround only after verifying reload/polling behavior. |
| P2 | Optional enhancements | Composer credit estimate; usage-period selector after B10; notification deep links once delivery exists. These are separate from the required fixes above. |

Keep the stringified-402 and code-less-403 compatibility handling until corrected backend responses are deployed and verified. Omitting an unknown `transaction_id` is valid and does not need removal just because the backend later accepts null.

## 5. Owner / deployment work to complete or verify

These items require account/device/deployment evidence. Their absence cannot be concluded solely from source.

- [ ] **iOS:** select the signing team, enable/verify IAP capability and App ID, configure provisioning. The checked-in project has the final `com.chesera.app` identifier and iOS 15 target, but no `DEVELOPMENT_TEAM` or IAP capability entry was found.
- [ ] **Android:** create/install the upload key and `android/key.properties`, back them up, enable Play App Signing and produce a correctly signed AAB. `key.properties` is absent locally; `android/.gitignore` already ignores it and keystore files.
- [ ] **Store products/accounts:** confirm agreements, payment setup, app records, subscription/base plan, three consumable packs, localizations, screenshots and test accounts. Keep setup fee off/inactive until deliberately launching it. Product business values are specified in the two plans; console state is unverified.
- [ ] **Store integration:** install Apple key/IDs/root certificates and Google credentials; configure and test notification delivery after B4. Use implemented env names **`APPLE_IAP_APP_ID`** and **`APPLE_ROOT_CA_PATHS`**; the original plan also uses different names that this settings file does not read.
- [ ] **Staging:** migrate/seed, deploy the matching app/backend contract and enable the intended sandbox entitlement policy. Explicitly decide test number-provisioning policy; `accept_all` alone does not override `sandbox_allows_number_provisioning=false`.
- [ ] **Production:** verify sandbox allow-list, review identity, pre-provisioned number/business/sample data, and working reviewer login after B9. Supply store review notes.
- [ ] **Demo provider:** provision the separate shared demo sender/campaign if demo is part of launch. Keep it separate from OTP delivery.
- [ ] **Public URLs:** open Terms, Privacy and web account deletion without login; complete the actual deletion journey. Configure the resulting URLs in both catalog and store metadata.
- [ ] **Release:** review and commit the current app changes, bump the app version, verify the production API target, build signed IPA/AAB and confirm no local StoreKit configuration is attached to the release run configuration. The checked-in API default is already `https://api.trychesera.com/api/v1`; check build overrides.
- [ ] **Devices:** run the full scenario matrix from both plans on iOS and Android, adding refund/revoke, account hold, server-consume outage, multi-item restore and logout/login races. Check small screens and large text.
- [ ] **Rollout:** compare shadow metering with provider usage before enabling enforcement; monitor the operational jobs and rollback switch.

## 6. Recommended completion order

1. Fix B1–B3 and the app's session-isolation issue; add regression coverage for the actual cross-project payloads and ownership cases.
2. Implement B4–B5; deploy a coherent staging contract and disable any advertised unfinished demo.
3. Finish metering, inbound processing and follow-up safety (B6–B8) before charging/blocking production sends.
4. Finish demo/review login, wallet reporting, notifications and public/admin workflows (B9–B12), or explicitly defer the optional demo feature and keep it hidden.
5. Complete the remaining app fixes, signing and console setup; run Postgres concurrency tests and both-store device matrices.
6. Review shadow data, complete release evidence and then enable production enforcement.

This file records remaining work; it does not mark untested behavior, console configuration or deployment as complete.
