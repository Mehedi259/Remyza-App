# Remyza / Chesera — Mobile App API Reference

> Source of truth: the Django backend in this repository (`cheshara_config/urls.py` and each app's `urls.py`, `views.py`, `serializers.py`, `models.py`) cross-checked against the Flutter app at `remyza/lib`.
> Everything below is derived from code. Anything not provable from code is marked **Unconfirmed**.
> Generated: 2026-10-19 against backend commit `64e627a`.

**Important context for Flutter integration:** the Flutter app currently has **no live networking**. `lib/data/datasources/api_client.dart` is an empty file, `package:http` is declared in `pubspec.yaml` but never imported, and every repository (`AuthRepositoryImpl`, `LeadsRepositoryImpl`, `MessagesRepositoryImpl`) returns hard-coded mock data. Several controllers and repositories are empty files. The "Flutter file(s)" line on each endpoint therefore names **where the call should be integrated**, not an existing call site.

---

## Table of contents

1. [Overview](#1-overview)
2. [Global error format & error reference](#2-global-error-format--error-reference)
3. [Endpoints by feature](#3-endpoints-by-feature)
   - 3.1 [Auth](#31-auth)
   - 3.2 [Current user (Me)](#32-current-user-me)
   - 3.3 [Business profile & onboarding](#33-business-profile--onboarding)
   - 3.4 [Settings: AI reply & notification preferences](#34-settings-ai-reply--notification-preferences)
   - 3.5 [Lookups (business types, industries)](#35-lookups)
   - 3.6 [Welcome message presets](#36-welcome-message-presets)
   - 3.7 [AI helper](#37-ai-helper)
   - 3.8 [CRM — Contacts](#38-crm--contacts)
   - 3.9 [CRM — Leads, inbox & conversation](#39-crm--leads-inbox--conversation)
   - 3.10 [Messaging activation & sending (Sent.dm)](#310-messaging-activation--sending-sentdm)
   - 3.11 [Notifications (in-app)](#311-notifications-in-app)
   - 3.12 [Subscriptions (in-app purchase records)](#312-subscriptions-in-app-purchase-records)
   - 3.13 [Support, FAQ & legal](#313-support-faq--legal)
4. [Shared data models](#4-shared-data-models)
5. [Endpoint summary table](#5-endpoint-summary-table)
6. [Mismatches, missing endpoints & open questions](#6-mismatches-missing-endpoints--open-questions)

---

## 1. Overview

### 1.1 Base URL & environments

All app endpoints are mounted under the version prefix **`/api/v1/`** (`cheshara_config/urls.py`).

| Environment | Base URL | Source |
|---|---|---|
| Production | `https://api.trychesera.com/api/v1` | `nginx/nginx.conf` (`server_name api.trychesera.com`), `.env.production.example` |
| Local (Docker / gunicorn) | `http://127.0.0.1:8005/api/v1` | `docker-compose.yml` (`8005:8005`), `Dockerfile` |
| Local from Android emulator | `http://10.0.2.2:8005/api/v1` | Standard emulator loopback to the host. The backend port comes from the row above. |
| Staging | **Unconfirmed**. No staging host appears in the code. | — |

Other non-app routes: `/api/schema/` (OpenAPI), `/api/docs/` (Swagger UI), `/api/redoc/`, `/admin/` (Django admin), `/ckeditor5/`.

> ⚠️ **Trailing slashes are required.** Every route ends in `/` (Django `path()` and DRF `DefaultRouter` with default `trailing_slash=True`). A request without the slash will 404 or redirect (**Unconfirmed** which, since it depends on `APPEND_SLASH` and the method). Always send the slash.

### 1.2 Authentication flow (client/mobile users)

Clients log in with a phone number and OTP; they have no password. JWTs come from `rest_framework_simplejwt`.

```
New user:       POST /client/auth/signup/      → OTP created (purpose REGISTER)
Existing user:  POST /client/auth/send-otp/    → OTP created (purpose LOGIN)
Both:           POST /client/auth/verify-otp/  → { access, refresh, business_profile_exists, user }
Authenticated:  Authorization: Bearer <access>
Renew:          POST /auth/token/refresh/      → { access, refresh }   (refresh rotates)
```

| Setting (`cheshara_config/settings.py` → `SIMPLE_JWT`) | Value |
|---|---|
| Header | `Authorization: Bearer <access_token>` (`AUTH_HEADER_TYPES = ('Bearer',)`) |
| Access token lifetime | **60 days** |
| Refresh token lifetime | **60 days** |
| `ROTATE_REFRESH_TOKENS` | `True`. Every refresh call returns a **new** refresh token. Store it. |
| `BLACKLIST_AFTER_ROTATION` | `True`. The previous refresh token is blacklisted once it has been used. |
| `UPDATE_LAST_LOGIN` | `True` |

OTP rules (`accounts/managers.py`, `accounts/models.py`):

| Rule | Value |
|---|---|
| Length | 6 digits |
| Lifetime | 5 minutes |
| Max wrong attempts | 5 per OTP |
| Re-request | Creating a new OTP deletes earlier unused OTPs for the same phone and purpose |
| **SMS delivery** | ⚠️ **Not implemented.** `ClientSendOTPAPIView` has `# TODO: Send OTP via Twilio`, and no code path sends the OTP. For now it is only visible in Django admin (`OTPVerification.otp_code`). See §6. |

There is **no logout endpoint**. `token_blacklist` is installed, but no view blacklists a token on demand. To log out, the client deletes its stored tokens.

### 1.3 Common request headers

| Header | When | Value |
|---|---|---|
| `Authorization` | Every endpoint marked "JWT required" | `Bearer <access_token>` |
| `Content-Type` | JSON bodies | `application/json` |
| `Content-Type` | File uploads (contact CSV, profile picture, business logo, feedback attachment) | `multipart/form-data` |
| `Accept` | Optional | `application/json`. Only the JSON renderer is enabled unless `ENABLE_BROWSABLE_API=True`. |

DRF's default parsers accept JSON, form and multipart on every view. CORS is open (`CORS_ORIGIN_ALLOW_ALL = True`).

### 1.4 Response envelopes (two styles in use)

The backend does **not** use one global envelope. Each endpoint below says which style it uses.

**Style E: enveloped.** Used by accounts, business, communications, AI, lookups and Sent.dm.
```json
{ "success": true, "message": "Optional human-readable message.", "data": { } }
```

**Style R: raw DRF.** Used by CRM (contacts/leads), notifications, subscriptions and support. The body is the serializer output, or for lists the DRF page:
```json
{ "count": 42, "next": "https://.../?page=2", "previous": null, "results": [ ] }
```

### 1.5 Pagination

Global pagination is **disabled** (`DEFAULT_PAGINATION_CLASS` is commented out). Some views set their own `PageNumberPagination`:

| Endpoint group | Default `page_size` | Max `page_size` | Query params |
|---|---|---|---|
| `/contacts/` | 50 | 200 | `page`, `page_size` |
| `/leads/`, `/leads/inbox/`, `/leads/{id}/conversation/` | 20 | 100 | `page`, `page_size` |
| `/notifications/` | 20 | 100 | `page`, `page_size` |
| `/user-subscription/` | 20 | 100 | `page`, `page_size` |
| Everything else | not paginated | — | — |

An out-of-range page returns `404 {"detail": "Invalid page."}` (DRF default).

### 1.6 Dates, IDs, files

- Datetimes are ISO-8601 strings with timezone (DRF default), e.g. `"2026-10-19T09:15:22.123456Z"`.
- IDs are **integers** except: `Notification.id`, `FAQ.id` and `Feedback.id` (UUID strings), and `UserSubscription.uuid`.
- File/image fields come back as URLs. Production storage is S3 (`MEDIA_URL = https://<AWS_S3_CUSTOM_DOMAIN>/`). Upload limit is `DATA_UPLOAD_MAX_MEMORY_SIZE = FILE_UPLOAD_MAX_MEMORY_SIZE = 200 MB`.

---

## 2. Global error format & error reference

The custom exception handler `core.exceptions.custom_exception_handler` is **commented out** in settings, so DRF's default formats apply. Six error shapes can occur:

| Shape | Body | Produced by |
|---|---|---|
| **V: validation** | `{"field_name": ["message"], "non_field_errors": ["message"]}` | `serializer.is_valid(raise_exception=True)` and `raise ValidationError({...})` almost everywhere. ⚠️ Errors raised **inside serializer validation** have list values (`["msg"]`). Errors raised **in view or service code** (e.g. `{"organization": "Create your business profile before using CRM."}`) keep **plain string** values. Each endpoint below shows the actual form, so parse both. |
| **D: detail** | `{"detail": "message"}` | 401 (missing/invalid auth), 403 (permission), 404 (`NotFound`, `get_object()`), 405, 415 |
| **J: JWT** | `{"detail": "...", "code": "token_not_valid", "messages": [{"token_class": "AccessToken", "token_type": "access", "message": "..."}]}` | SimpleJWT, for an expired, invalid or blacklisted token |
| **B: base-view wrapper** | `{"success": false, "detail": {"field": "first message"}}` or `{"success": false, "detail": "message"}` | Only `POST /business/profile/setup/` (`core/utils/views.py::BaseCreateAPIView`) |
| **S: Sent.dm** | `{"success": false, "message": "...", "request_id": "...", "data": {...}, "hint": "..."}` | `sentdm/views.py::sentdm_error_response`. `request_id`, `data` and `hint` only appear for provider errors. |
| **500** | Django's default server-error page (HTML, not JSON) | Any unhandled exception |

### 2.1 Status-code reference

| Code | Meaning in this API | Typical body |
|---|---|---|
| 200 | OK | Style E or R |
| 201 | Created | Style E or R |
| 202 | Accepted (Sent.dm message requests) | Style E |
| 204 | Deleted (`DELETE /contacts/{id}/`) | empty |
| 400 | Validation error, business rule, or Sent.dm provider rejection without its own status | V, B or S |
| 401 | Missing `Authorization` header, or token invalid/expired | D: `{"detail": "Authentication credentials were not provided."}` or J |
| 403 | Authenticated but a permission class refused | D, with the permission class message (below) |
| 404 | Object not found / not owned / invalid page | D |
| 405 | Method not allowed | D: `{"detail": "Method \"PUT\" not allowed."}` |
| 422 / other 4xx | **Only** forwarded from Sent.dm (`SentDMClientError.status_code`) | S |
| 500 | Sent.dm not configured (`ImproperlyConfigured`) → S. Anything else unhandled → HTML. | S or HTML |

### 2.2 Permission messages (403)

| Permission | Applies to | `detail` text |
|---|---|---|
| `IsClientUser` (`core/permissions.py`) | Business profile, onboarding status, notification settings | `"Only authenticated client users are allowed to access this resource."` |
| `HasActivePaidSubscription` (`sentdm/permissions.py`) | All `/sentdm/*` app endpoints | `"Messaging setup is available only after a paid subscription is active. Free users can use the dashboard, but SMS/RCS/WhatsApp activation is disabled until they upgrade."` |
| `IsAdminUser` (DRF) | All `/admin/*` endpoints | `"You do not have permission to perform this action."` |

"Paid subscription active" means a `UserSubscription` row exists for the user with `is_subscription_active = true` and an `expiry_date` that is null or in the future (`subscription/services/purchase.py`).

### 2.3 JWT error examples (SimpleJWT 5.5.1)

```json
// 401: no header
{ "detail": "Authentication credentials were not provided." }
```
```json
// 401: bad/expired access token (exact "message" wording comes from SimpleJWT — Unconfirmed per version)
{
  "detail": "Given token not valid for any token type",
  "code": "token_not_valid",
  "messages": [{ "token_class": "AccessToken", "token_type": "access", "message": "Token is invalid or expired" }]
}
```

**Client handling rule:** on any 401 with `code == "token_not_valid"`, call `/auth/token/refresh/` once. If that also returns 401, clear the tokens and send the user to `/login`.

---

## 3. Endpoints by feature

Every endpoint uses this template: **Purpose · Method & path · Auth · Headers · Path params · Query params · Body · Success · Errors · Pagination/filtering · Upload · Flutter**.
"Common headers" means the headers in §1.3.

---

### 3.1 Auth

#### 3.1.1 Sign up (new client) and send OTP

| | |
|---|---|
| **Purpose** | Creates or updates an **unverified** client user and creates a REGISTER OTP. Tokens are issued only by verify-otp. |
| **Method & path** | `POST /api/v1/client/auth/signup/` |
| **Auth** | None (`AllowAny`) |
| **Headers** | `Content-Type: application/json` |
| **Envelope** | Style E (built inline) |
| **Code** | `accounts/views.py::ClientSignupAPIView`, `accounts/serializers.py::ClientSignupSerializer` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `full_name` | string | yes | max 100. Trimmed, must not be blank. |
| `email` | string (email) | yes | Valid email, lower-cased. Rejected if a **verified** user already has it. |
| `phone_number` | string | yes | max 30. Trimmed, must not be blank. **No E.164 enforcement.** Rejected if a verified user already has it. |
| `city` | string | yes | max 100, must not be blank |
| `country` | string | yes | max 100, must not be blank (free text) |
| `country_code` | string | no | max 10, may be blank |

```json
{
  "full_name": "Alex Johnson",
  "email": "alex@example.com",
  "phone_number": "+15550123456",
  "city": "Austin",
  "country": "United States",
  "country_code": "+1"
}
```

**Success:** `201 Created` when the user is new, or `200 OK` when an unverified user with this phone already existed.
```json
{
  "success": true,
  "message": "Signup OTP sent successfully.",
  "data": {
    "phone_number": "+15550123456",
    "is_new_user": true,
    "user": {
      "id": 12, "phone_number": "+15550123456", "email": "alex@example.com",
      "full_name": "Alex Johnson", "city": "Austin", "country": "United States",
      "country_code": "+1", "timezone": "", "profile_picture": null,
      "user_type": "CLIENT", "is_phone_verified": false, "last_activity_at": null
    }
  }
}
```

**Errors**

| Status | Body (shape V) |
|---|---|
| 400 | `{"phone_number": ["A verified user with this phone number already exists. Please login instead."]}` |
| 400 | `{"email": ["A verified user with this email already exists."]}` |
| 400 | `{"full_name": ["Full name is required."]}` / `{"city": ["City is required."]}` / `{"country": ["Country is required."]}` / `{"phone_number": ["Phone number is required."]}` |
| 400 | DRF field errors, e.g. `{"email": ["Enter a valid email address."]}`, `{"full_name": ["This field is required."]}` |

**Flutter:** `lib/modules/auth/views/personal_info_view.dart` (`_next`) via `IAuthRepository` (`lib/core/interfaces/i_auth_repository.dart`, `lib/data/repositories/auth_repository_impl.dart`). ⚠️ Today this screen calls `resendOtp(phone)` and saves the form only to `SharedPreferences`. It should call **this** endpoint. See §6.1.

---

#### 3.1.2 Send login OTP

| | |
|---|---|
| **Purpose** | Finds the client by phone number, creating one if missing, and creates a LOGIN OTP. Also serves as "resend code". |
| **Method & path** | `POST /api/v1/client/auth/send-otp/` |
| **Auth** | None |
| **Headers** | `Content-Type: application/json` |
| **Envelope** | Style E |
| **Code** | `accounts/views.py::ClientSendOTPAPIView` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `phone_number` | string | yes | max 30, trimmed. Matched **exactly** against stored numbers, so `+15550123456` and `5550123456` are two different users. |

```json
{ "phone_number": "+15550123456" }
```

**Success `200`**
```json
{ "success": true, "message": "OTP sent successfully.", "data": { "phone_number": "+15550123456", "is_new_user": false } }
```

**Errors:** `400 {"phone_number": ["This field is required."]}` / `{"phone_number": ["Ensure this field has no more than 30 characters."]}`.

**Flutter:** `lib/modules/auth/views/login_view.dart` (`_send`) and `lib/modules/auth/controllers/verification_controller.dart` (`resendCode`) → `IAuthRepository.resendOtp`.

---

#### 3.1.3 Verify OTP (login) → JWT

| | |
|---|---|
| **Purpose** | Checks the latest unused OTP for the phone, of any purpose, marks the phone verified and returns tokens. |
| **Method & path** | `POST /api/v1/client/auth/verify-otp/` |
| **Auth** | None |
| **Headers** | `Content-Type: application/json` |
| **Envelope** | Style E |
| **Code** | `accounts/views.py::ClientVerifyOTPAPIView`, `accounts/serializers.py::ClientVerifyOTPSerializer` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `phone_number` | string | yes | max 30. Must match the value used in signup/send-otp exactly. |
| `otp` | string | yes | max 10 (codes are 6 digits) |

```json
{ "phone_number": "+15550123456", "otp": "482913" }
```

**Success `200`**
```json
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "access": "eyJhbGciOi...",
    "refresh": "eyJhbGciOi...",
    "business_profile_exists": false,
    "user": {
      "id": 12, "phone_number": "+15550123456", "full_name": "Alex Johnson",
      "email": "alex@example.com", "city": "Austin", "country": "United States",
      "country_code": "+1", "user_type": "CLIENT", "is_phone_verified": true
    }
  }
}
```

Use `business_profile_exists` to route: `false` → `/business-setup`, `true` → `/home`.

**Errors** (all `400`, shape V, under `non_field_errors`)

| Message | Cause |
|---|---|
| `"OTP not found."` | No unused OTP for this phone |
| `"OTP already used."` | — |
| `"OTP has expired."` | Older than 5 minutes |
| `"Maximum verification attempts exceeded."` | 5 wrong attempts |
| `"Invalid OTP."` | Wrong code (increments the attempt count) |

```json
{ "non_field_errors": ["Invalid OTP."] }
```

**Flutter:** `lib/modules/auth/controllers/verification_controller.dart` (`verifyCode`) → `IAuthRepository.verifyOtp`. The interface returns `Future<bool>`. It needs to return the token payload, persist the tokens (`lib/core/constants/storage_keys.dart` and `lib/core/services/shared_prefs_service.dart` are empty today) and route on `business_profile_exists` instead of the `isSetup` flag.

---

#### 3.1.4 Refresh access token

| | |
|---|---|
| **Purpose** | Exchanges a refresh token for a new access token **and** a new refresh token (rotation). |
| **Method & path** | `POST /api/v1/auth/token/refresh/` |
| **Auth** | None (the token goes in the body) |
| **Headers** | `Content-Type: application/json` |
| **Envelope** | Style E |
| **Code** | `accounts/views.py::CustomTokenRefreshView` |

**Body:** `{"refresh": "<refresh_token>"}` (string, required)

**Success `200`**
```json
{ "success": true, "message": "Token refreshed successfully.", "data": { "access": "eyJ...", "refresh": "eyJ..." } }
```

**Errors**

| Status | Body |
|---|---|
| 400 | `{"refresh": ["This field is required."]}` |
| 401 | Shape J. Invalid, expired or **blacklisted** (already-rotated) token, e.g. `{"detail": "Token is blacklisted", "code": "token_not_valid"}` (exact wording: SimpleJWT, **Unconfirmed** per version) |

**Flutter:** should be implemented in `lib/data/datasources/api_client.dart` (empty) as a 401 interceptor.

---

#### 3.1.5 Verify token

| | |
|---|---|
| **Purpose** | Checks whether a token is currently valid, e.g. on app start. |
| **Method & path** | `POST /api/v1/auth/token/verify/` |
| **Auth** | None |
| **Body** | `{"token": "<access_or_refresh_token>"}` |
| **Success `200`** | `{"success": true, "message": "Token is valid."}` |
| **Errors** | `400 {"token": ["This field is required."]}` · `401` shape J |
| **Flutter** | Splash/onboarding: `lib/modules/onboarding/controllers/onboarding_controller.dart` or `lib/core/router/auth_guard.dart` (empty) |

---

### 3.2 Current user (Me)

#### 3.2.1 Get current user

| | |
|---|---|
| **Purpose** | Profile, plus a summary of subscription state |
| **Method & path** | `GET /api/v1/me/` |
| **Auth** | JWT required (`IsAuthenticated`) |
| **Headers** | Common |
| **Envelope** | Style E |
| **Code** | `accounts/views.py::CurrentUserAPIView.get` |

**Success `200`**
```json
{
  "success": true,
  "message": "User data retrieved successfully.",
  "data": {
    "user": {
      "id": 12, "phone_number": "+15550123456", "email": "alex@example.com",
      "full_name": "Alex Johnson", "city": "Austin", "country": "United States",
      "country_code": "+1", "timezone": "America/Chicago",
      "profile_picture": "https://remyza-media-prod.s3.amazonaws.com/users/profile/alex.jpg",
      "user_type": "CLIENT", "is_phone_verified": true, "last_activity_at": null
    },
    "has_active_subscription": true,
    "free_trail_claimed": false,
    "free_trial_session": null,
    "plan_type": ["paid"],
    "expires_at": ["2026-11-19T00:00:00Z"],
    "active_subscription": { "...": "UserSubscription — see §4.9" }
  }
}
```

- `plan_type`, `expires_at` and `active_subscription` appear **only** when a subscription is active.
- ⚠️ **Bug:** `plan_type` and `expires_at` are serialized as **one-element arrays**, because of trailing commas in `accounts/views.py` (`response["plan_type"] = active_subscription.plan_type,`). Parse them defensively, or use `active_subscription.plan_type` / `active_subscription.expiry_date` instead. See §6.4.
- `free_trail_claimed` is always `false` and `free_trial_session` is always `null` (the free-trial service is stubbed).
- `free_trial_number` only appears for a legacy Twilio free trial. With the current code it never appears in practice (**Unconfirmed**).

**Errors:** `401` (shape D/J).

**Flutter:** `lib/modules/settings/controllers/profile_controller.dart` (currently hard-coded "Alex Johnson"), `lib/modules/home/widgets/greeting_banner.dart` (hard-coded "Good Evening, Alex"), and `lib/data/models/user_model.dart` (empty, needs to be created).

---

#### 3.2.2 Update current user (incl. profile picture)

| | |
|---|---|
| **Purpose** | Partial update of the user's own profile |
| **Method & path** | `PATCH /api/v1/me/` |
| **Auth** | JWT required |
| **Headers** | `Content-Type: application/json`, or `multipart/form-data` when uploading `profile_picture` |
| **Envelope** | Style E |
| **Code** | `accounts/serializers.py::CurrentUserSerializer` |

**Body** (all optional, partial update)

| Field | Type | Validation |
|---|---|---|
| `full_name` | string | max 100 |
| `email` | string/null | Valid email. **No uniqueness check** on update. |
| `city` | string | max 100 |
| `country` | string | max 100 (free text) |
| `country_code` | string | max 10 |
| `timezone` | string | Must be a valid **IANA** name (`America/New_York`, `Asia/Dhaka`, `UTC`) or blank |
| `profile_picture` | file (image) | multipart only. Must be a Pillow-readable image. |

Read-only (ignored if sent): `id`, `phone_number`, `user_type`, `is_phone_verified`, `last_activity_at`.

```json
{ "full_name": "Alex J.", "timezone": "America/New_York" }
```

**Success `200`:** `{"success": true, "message": "User data updated successfully.", "data": { <user object §4.1> }}`

**Errors**

| Status | Body |
|---|---|
| 400 | `{"timezone": ["Enter a valid IANA timezone name, for example 'America/New_York', 'America/Chicago', 'Asia/Dhaka', or 'UTC'."]}` |
| 400 | `{"email": ["Enter a valid email address."]}`, `{"profile_picture": ["Upload a valid image. The file you uploaded was either not an image or a corrupted image."]}` |
| 401 | shape D/J |

**Upload (multipart):** field name `profile_picture`.

**Flutter:** `lib/modules/settings/controllers/profile_controller.dart` (`saveProfile`, `pickImage`), `lib/modules/settings/views/profile_view.dart`, `lib/modules/settings/widgets/avatar_picker.dart`. ⚠️ The profile screen shows `timeZone` as `"EST (UTC-5)"`, but the backend requires IANA names. It also edits business name and type, which belong to [3.3.3](#333-update-business-profile).

---

#### 3.2.3 Delete account

| | |
|---|---|
| **Purpose** | Permanently deletes the user. The organization, leads, contacts, etc. go with it via FK cascade. |
| **Method & path** | `DELETE /api/v1/me/` |
| **Auth** | JWT required |
| **Body** | none |
| **Success `200`** | `{"success": true, "message": "User account deleted successfully."}` |
| **Errors** | `401` |
| **Flutter** | `lib/modules/settings/views/delete_account_view.dart` (the "type DELETE" confirmation is UI-only; no confirmation is sent to the backend). Clear the stored tokens after success. |

---

#### 3.2.4 Change password (not applicable to OTP clients)

| | |
|---|---|
| **Purpose** | Changes the password after checking the current one. Meant for admin/staff users. |
| **Method & path** | `POST /api/v1/me/password/change/` |
| **Auth** | JWT required |
| **Body** | `current_password` (string, required), `new_password` (string, required, Django password validators), `confirm_new_password` (string, required) |
| **Success `200`** | `{"success": true, "message": "Password changed successfully."}` |
| **Errors** | `400 {"current_password": ["Current password is incorrect."]}` · `400 {"confirm_new_password": ["New password and confirmation do not match."]}` · `400 {"non_field_errors": [<Django password-validator messages>]}` · `401` |
| **Flutter** | `lib/modules/settings/views/change_password_view.dart` and `lib/modules/settings/controllers/password_controller.dart` are **empty and unrouted**. Client users authenticate by OTP and have no usable password, so `current_password` always fails for them. **Do not integrate** in the mobile app (see §6.1). |

---

#### 3.2.5 Get my Chesera (SMS/RCS) number

| | |
|---|---|
| **Purpose** | Returns the dedicated messaging number assigned through Sent.dm, plus a QR code |
| **Method & path** | `GET /api/v1/me/chesera-number/` |
| **Auth** | JWT required. **No paid-subscription check.** |
| **Envelope** | Style E |
| **Response headers** | `Cache-Control: private, max-age=3600` when a number is assigned |
| **Code** | `accounts/views.py::CurrentUserCheseraNumberAPIView` |

**Success `200`**
```json
{
  "success": true,
  "data": {
    "assigned": true,
    "phone_number": "+15550147382",
    "status": "assigned",
    "number_assignment_status": "assigned",
    "message": "Messaging number assigned.",
    "provider": "sentdm",
    "profile_id": "sp_abc123",
    "profile_status": "approved",
    "sms_rcs_active": true,
    "qr_payload": "sms:+15550147382",
    "qr_code_base64": "data:image/png;base64,iVBORw0KGgo..."
  }
}
```

| Field | Type | Values |
|---|---|---|
| `status` / `number_assignment_status` | string | `assigned` · `pending` · `needs_attention` (profile status `failed`) |
| `message` | string | `"Messaging number assigned."` · `"Messaging activation is in progress. Number assignment may take additional time if local inventory is unavailable."` · `"Messaging activation needs attention. Number assignment could not be completed automatically."` |
| `phone_number`, `profile_id`, `profile_status`, `qr_payload`, `qr_code_base64` | string or null | null when no profile or number |
| `sms_rcs_active` | bool | true only if a number exists **and** the profile status is `approved` or `active` |

**Errors:** `401`.

**Flutter:** `lib/modules/settings/views/my_sms_number_view.dart` (number, copy, QR, download QR) and `lib/modules/settings/controllers/auto_capture_controller.dart` (`cheseraNumber` is hard-coded `'+1 (555) 014-7382'`). Render the QR with `Image.memory(base64Decode(qr_code_base64.split(',').last))`. ⚠️ "Change SMS Number" has **no backend endpoint**.

---

#### 3.2.6 Get plan & setup progress

| | |
|---|---|
| **Purpose** | One call for the "My Plan" screen and the activation checklist: subscription, organization, compliance readiness, Sender Profile, campaign, number, WhatsApp, overall activation status |
| **Method & path** | `GET /api/v1/me/plan-and-progress/` |
| **Auth** | JWT required. No paid-subscription check. |
| **Envelope** | Style E |
| **Code** | `accounts/views.py::CurrentUserPlanAndProgressAPIView` |

**Success `200`** (abridged; the full shape is in `accounts/serializers.py::UserPlanAndProgressDataSerializer`)
```json
{
  "success": true,
  "message": "User plan and Sent.dm setup progress retrieved successfully.",
  "data": {
    "has_active_subscription": true,
    "plan_type": "paid",
    "expires_at": "2026-11-19T00:00:00Z",
    "active_subscription": { "...": "UserSubscription §4.9 or null" },
    "organization": { "...": "Organization §4.3 or null" },
    "sentdm_compliance": { "ready": false, "missing_fields": ["sentdm_tax_id"], "messages": { "sentdm_tax_id": "Business tax ID/EIN is required for 10DLC brand registration." }, "profile_id": "", "sample_message_count": 1, "messaging_use_case_us": "CUSTOMER_CARE" },
    "sentdm_profile": { "id": 3, "profile_id": "sp_abc123", "name": "Apex Growth", "status": "processing", "phone_number": "", "whatsapp_phone_number": "", "whatsapp_connection_source": "none", "whatsapp_connection_status": "not_connected", "whatsapp_connection_error": "", "is_agent_whatsapp_active": false, "sandbox": true },
    "sentdm_campaign": { "id": 1, "campaign_id": "cmp_1", "name": "Apex Growth Customer Care", "status": "SENT_CREATED", "submitted_to_tcr": false, "sandbox": true },
    "number_assignment_status": "pending",
    "sentdm_number": { "assigned": false, "phone_number": null, "status": "pending", "number_assignment_status": "pending", "message": "Messaging activation is in progress. ..." },
    "whatsapp": { "status": "not_connected", "source": "none", "active": false, "phone_number": null, "error": "", "message": "WhatsApp is optional and not connected. SMS/RCS can continue normally." },
    "messaging_activation": {
      "status": "activation_in_progress",
      "message": "Messaging activation in progress, usually 1-3 business days.",
      "sms_rcs": { "number_assigned": false, "number_assignment_status": "pending", "phone_number": null, "profile_status": "processing", "campaign_status": "SENT_CREATED", "active": false },
      "whatsapp": { "...": "same as data.whatsapp" }
    },
    "progress": {
      "total_steps": 6, "completed_steps": 3, "percentage": 50,
      "steps": [
        { "title": "Subscription Active", "completed": true, "percentage": 16, "description": "...", "key": "subscription", "status": "active" },
        { "title": "Business Profile Created", "completed": true, "percentage": 16, "description": "...", "key": "business_profile", "status": "complete" },
        { "title": "Compliance Details Added", "completed": false, "percentage": 16, "description": "...", "key": "sentdm_compliance", "status": "missing" },
        { "title": "Sent.dm Sender Profile Created", "completed": true, "percentage": 16, "description": "...", "key": "sentdm_profile", "status": "processing" },
        { "title": "10DLC Campaign Submitted", "completed": false, "percentage": 16, "description": "...", "key": "sentdm_campaign", "status": "missing" },
        { "title": "Sent.dm Number Assigned", "completed": false, "percentage": 16, "description": "...", "key": "sentdm_number", "status": "pending" }
      ]
    }
  }
}
```

`messaging_activation.status` values, in evaluation order: `subscription_required` → `business_profile_required` → `compliance_required` → `sender_profile_required` → `needs_attention` → `active` → `activation_in_progress` / `campaign_required`.

**Errors:** `401`. (The schema documents a 404, but the code never returns one. See §6.4.)

**Flutter:** `lib/modules/settings/views/my_plan_view.dart` (plan name, "Renews on", "Active" badge, all hard-coded today). Usage stats on this screen ("Messages Sent", "Leads Captured", "AI Replies") are **not** in this response; see §6.2.

---

### 3.3 Business profile & onboarding

#### 3.3.1 Create business profile (onboarding setup)

| | |
|---|---|
| **Purpose** | Creates the user's `Organization` (one per user) together with the 10DLC/Sent.dm compliance fields, and auto-creates `BusinessSetting` |
| **Method & path** | `POST /api/v1/business/profile/setup/` |
| **Auth** | JWT required + `IsClientUser` |
| **Headers** | `application/json`, or `multipart/form-data` when sending `logo` |
| **Envelope** | Style E on success · **shape B** on error |
| **Code** | `business/views.py::BusinessProfileSetupAPIView`, `business/serializers.py::OrganizationSetupSerializer` |

**Body.** Only `name` is strictly required. Everything else is optional for creation, but the `sentdm_*` fields are needed later for messaging activation (see the readiness rules in [3.10.6](#3106-compliance-readiness)).

| Field | Type | Required | Validation / notes |
|---|---|---|---|
| `name` | string | **yes** | max 255 |
| `logo` | file (image) | no | multipart. `ImageField`, so **SVG is rejected**. |
| `country` | string | no | **ISO-2 choice**, one of `US`, `CA`, `GB`, `AU`, `BD`. Default `US`. |
| `business_type` | integer | no | **PK** from `GET /business-types/` |
| `industry` | integer | no | **PK** from `GET /industries/` |
| `description` | string | no | text |
| `website` | string (URL) | no | valid URL |
| `email` | string (email) | no | lower-cased |
| `business_hours` | object (JSON) | no | Free-form JSON, default `{}`. The expected structure is **Unconfirmed**. |
| `sentdm_legal_name` | string | no | max 255 |
| `sentdm_tax_id` | string | no | max 50 |
| `sentdm_tax_id_type` | string | no | max 30. Allowed values **Unconfirmed** (forwarded to Sent.dm). |
| `sentdm_ein_issuing_country` | string | no | max 2, default `US` |
| `sentdm_entity_type` | string | no | max 50. Allowed values **Unconfirmed**. |
| `sentdm_brand_street` / `_city` / `_state` / `_postal_code` | string | no | max 255 / 100 / 50 / 30 |
| `sentdm_vertical` | string | no | max 100, default `PROFESSIONAL`. Allowed values **Unconfirmed**. |
| `sentdm_authorized_rep_name` / `_title` | string | no | max 255 / 100 |
| `sentdm_authorized_rep_email` | email | no | — |
| `sentdm_authorized_rep_phone` | string | no | max 30 |
| `sentdm_support_email` | email | no | — |
| `sentdm_support_phone` | string | no | max 30 |
| `sentdm_privacy_policy_url`, `sentdm_terms_url`, `sentdm_opt_in_url`, `sentdm_opt_in_starting_url`, `sentdm_opt_in_form_url`, `sentdm_opt_in_screenshot_url` | URL | no | valid URL |
| `sentdm_opt_in_method` | string | no | max 40. Readiness accepts `web`, `spoken`, `physical`, `subscriber_initiated`. |
| `sentdm_opt_in_checkbox_text`, `sentdm_sms_disclaimer_text`, `sentdm_opt_in_description`, `sentdm_messaging_use_case` | string | no | text |
| `sentdm_messaging_use_case_us` | string | no | max 60, default `CUSTOMER_CARE`. Codes referenced in code: `MARKETING`, `MIXED`, `LOW_VOLUME`, `POLITICAL`, `CHARITY`, `CUSTOMER_CARE`. Others **Unconfirmed**. |
| `sentdm_privacy_policy_no_mobile_sharing`, `sentdm_sms_consent_optional`, `sentdm_sms_checkbox_not_prefilled`, `sentdm_marketing_messages_disclosed`, `sentdm_donation_solicitation_disclosed` | bool | no | default `false` |
| `sentdm_sample_message_1` / `_2` / `_3` | string | no | text |
| `sentdm_opt_in_confirmation_message`, `sentdm_opt_out_confirmation_message`, `sentdm_help_response_message` | string | no | text |
| `sentdm_expected_daily_volume` | integer | no | ≥ 0 |
| `sentdm_whatsapp_waba_id`, `sentdm_whatsapp_phone_number_id` | string | no | max 100. **All three WhatsApp fields together, or none.** |
| `sentdm_whatsapp_access_token` | string | no | write-only, never returned |

```json
{
  "name": "Apex Growth Studio",
  "country": "US",
  "business_type": 2,
  "industry": 5,
  "description": "Marketing agency",
  "website": "https://www.apexgrowth.io",
  "email": "hello@apexgrowth.io",
  "sentdm_legal_name": "Apex Growth Studio LLC",
  "sentdm_tax_id": "12-3456789",
  "sentdm_opt_in_method": "web",
  "sentdm_privacy_policy_url": "https://apexgrowth.io/privacy",
  "sentdm_terms_url": "https://apexgrowth.io/terms",
  "sentdm_sample_message_1": "Hi John, thanks for contacting Apex. Reply STOP to opt out.",
  "sentdm_privacy_policy_no_mobile_sharing": true,
  "sentdm_sms_consent_optional": true,
  "sentdm_sms_checkbox_not_prefilled": true,
  "sentdm_expected_daily_volume": 50
}
```

**Success `201`**
```json
{ "success": true, "message": "Business profile created successfully.", "data": { "name": "Apex Growth Studio", "logo": null, "country": "US", "business_type": 2, "industry": 5, "...": "all fields above except the access token" } }
```
`onboarding_step` is set to `ACCOUNT_CREATED`.

**Errors**

| Status | Body (shape B unless noted) |
|---|---|
| 400 | `{"success": false, "detail": {"non_field_errors": "Business profile already exists."}}` |
| 400 | `{"success": false, "detail": {"sentdm_whatsapp": "To connect a dedicated WhatsApp Business Account, waba_id, phone_number_id, and access_token are all required. Leave all three blank to skip WhatsApp.", "missing_fields": "sentdm_whatsapp_access_token"}}` (only the first missing field survives the wrapper) |
| 400 | `{"success": false, "detail": {"country": "\"Bangladesh\" is not a valid choice."}}`, plus other field errors (first message per field) |
| 400 | `{"success": false, "detail": "<str(exception)>"}` for any other exception, including model `full_clean()` errors |
| 401 | shape D/J |
| 403 | shape D: `IsClientUser` message |

**Upload (multipart):** field `logo`. Send other fields as form fields; booleans as `true`/`false`.

**Flutter:** `lib/modules/business/views/business_setup_view.dart` and `lib/modules/business/controllers/business_setup_controller.dart`. ⚠️ Today the form is saved **only to SharedPreferences** ("Business setup saved on this device. Live messaging is not connected."). The full field-mapping table and the missing fields are in §6.3.

---

#### 3.3.2 Get business profile

| | |
|---|---|
| **Method & path** | `GET /api/v1/me/business-profile/` |
| **Auth** | JWT required + `IsClientUser` |
| **Envelope** | Style E |
| **Code** | `business/views.py::UserBusinessProfileAPIView.get` |

**Success `200`**
```json
{
  "success": true,
  "data": {
    "business_profile": {
      "id": 4, "owner": 12, "name": "Apex Growth Studio",
      "logo": "https://.../organizations/logo/apex.png",
      "country": "US", "business_type": "Agency", "industry": "Marketing",
      "description": "...", "website": "https://www.apexgrowth.io", "email": "hello@apexgrowth.io",
      "business_hours": {}, "status": "ACTIVE", "is_verified": false, "is_demo": false,
      "is_onboarding_completed": false, "onboarding_step": "ACCOUNT_CREATED",
      "lead_count": 0, "has_phone_number": false, "has_business_hours": false,
      "has_sentdm_whatsapp_config": false,
      "sentdm_legal_name": "...", "...": "all other sentdm_* fields (access token removed)",
      "created_at": "...", "updated_at": "..."
    },
    "phone_number": { "...": "legacy Twilio PhoneNumber — see note" }
  }
}
```

- ⚠️ `business_type` and `industry` come back as **names** (strings), but must be sent as **IDs** (integers). See §6.4.
- `provider_account` (Twilio) only appears when a legacy Twilio account exists.
- `phone_number` is a legacy Twilio key. The view always tries to add it (`getattr(organization, "phone_numbers", None)` is always truthy), so it can be serialized from `None`. Its contents when no number exists are **Unconfirmed**. Use `/me/chesera-number/` for the messaging number.

**Errors:** `404 {"detail": "Business profile not found."}` · `401` · `403` (`IsClientUser`).

**Flutter:** `lib/modules/settings/controllers/profile_controller.dart` (business name and type), `lib/modules/settings/views/profile_view.dart`, and `business_setup_view.dart` (pre-fill when editing).

---

#### 3.3.3 Update business profile

| | |
|---|---|
| **Method & path** | `PATCH /api/v1/me/business-profile/` |
| **Auth** | JWT required + `IsClientUser` |
| **Headers** | `application/json` |
| **Envelope** | Style E (success), shape V/D (errors) |
| **Body** | Any field from [3.3.1](#331-create-business-profile-onboarding-setup) (partial). `business_type` and `industry` are IDs. All three WhatsApp fields together or none. |
| **Success `200`** | `{"success": true, "message": "Business profile updated successfully.", "data": { <Organization §4.3> }}` |
| **Errors** | `400` shape V, e.g. `{"sentdm_whatsapp": ["To connect a dedicated WhatsApp Business Account, ..."], "missing_fields": ["sentdm_whatsapp_access_token"]}`, `{"country": ["\"XX\" is not a valid choice."]}` · `404 {"detail": "Business profile not found."}` · `401` · `403` · `500` if model `full_clean()` fails (not caught here) |
| **Upload** | ⚠️ `logo` is a read-only `SerializerMethodField` in `OrganizationSerializer`, so the **logo cannot be changed** after setup. See §6.4. |
| **Flutter** | `lib/modules/settings/controllers/profile_controller.dart` (`saveProfile`: business name/type), `lib/modules/settings/views/whatsapp_configuration_view.dart` (WhatsApp fields, though [3.10.5](#3105-connect-agent-whatsapp) is the proper flow once a Sender Profile exists) |

---

#### 3.3.4 Get onboarding status

| | |
|---|---|
| **Method & path** | `GET /api/v1/me/onboarding-status/` |
| **Auth** | JWT required + `IsClientUser` |
| **Success `200`** | `{"success": true, "data": {"onboarding_step": "ACCOUNT_CREATED"}}`. Values: `ACCOUNT_CREATED`, `PROFILE_COMPLETED`, `NUMBER_ASSIGNED`, `AI_CONFIGURED`, `COMPLETED`. |
| **Errors** | `404 {"detail": "Business profile not found."}` (no organization yet) · `401` · `403` |
| **Flutter** | Post-login routing in `lib/modules/auth/controllers/verification_controller.dart` and splash in `lib/modules/onboarding/controllers/onboarding_controller.dart`. Note: no app endpoint advances the step beyond `ACCOUNT_CREATED` (**Unconfirmed** whether a background task does). |

---

### 3.4 Settings: AI reply & notification preferences

#### 3.4.1 Get / update AI reply (business) settings

| | |
|---|---|
| **Purpose** | AI auto-reply behaviour for the whole business |
| **Method & path** | `GET /api/v1/me/business-settings/` · `PATCH /api/v1/me/business-settings/` |
| **Auth** | ⚠️ No `permission_classes` are declared, so DRF's default (`AllowAny`) applies. A valid JWT is still **required in practice**: without it `request.user` is anonymous and the lookup fails with a 500. Always send the JWT. |
| **Envelope** | Style E |
| **Code** | `business/views.py::UserBusinessSettingAPIView`, `business/serializers.py::UpdateBusinessSettingSerializer` |

**Body (PATCH, all optional)**

| Field | Type | Validation |
|---|---|---|
| `reply_tone` | string | `professional` · `friendly` · `casual` (lower-case) |
| `auto_reply_enabled` | bool | — |
| `reply_speed` | integer | ≥ 0. The unit (seconds? minutes?) is **Unconfirmed**. |
| `auto_follow_up` | bool | — |
| `auto_welcome_message_enabled` | bool | — |

```json
{ "reply_tone": "friendly", "auto_reply_enabled": true, "reply_speed": 60, "auto_follow_up": true }
```

**Success `200`:** GET `{"success": true, "data": {"reply_tone": "friendly", "auto_reply_enabled": true, "reply_speed": 0, "auto_follow_up": true, "auto_welcome_message_enabled": false}}` · PATCH adds `"message": "Business settings updated successfully."`

**Errors:** `404 {"detail": "Business setting not found."}` (created together with the business profile) · `400 {"reply_speed": ["Reply speed must be greater than or equal to 0."]}`, `{"reply_tone": ["\"formal\" is not a valid choice."]}` · `500` without a JWT.

**Flutter:** `lib/modules/settings/controllers/settings_controller.dart` and `lib/modules/settings/views/ai_settings_view.dart`. Mapping: `selectedTone` (`'Professional'|'Friendly'|'Casual'`) → `reply_tone` (lower-case); `isAutoReplyEnabled` → `auto_reply_enabled`; `isFollowUpAutomationEnabled` → `auto_follow_up`; `selectedReplySpeed` (`'Instant'|'Within 1 min'|'Within 5 min'`) → `reply_speed` integer (conversion **Unconfirmed**); `aiPersonality` slider → **no backend field**. Also `auto_capture_controller.dart` / `welcome_message_edit_view.dart` → `auto_welcome_message_enabled`.

---

#### 3.4.2 Get notification preferences

| | |
|---|---|
| **Method & path** | `GET /api/v1/me/notification-settings/current/` |
| **Auth** | JWT required + `IsClientUser` |
| **Envelope** | Style E |
| **Success `200`** | `{"success": true, "data": {"id": 7, "all_notification": true, "push_notification_enabled": true, "email_alert_enabled": true, "sms_alert_enabled": false, "instant_lead_alert": true, "weekly_performance_report": true}}`. The row is created on first access. |
| **Errors** | `401` · `403` · ⚠️ `500` if the user has **no business profile** yet (`request.user.organization` raises; see §6.4) |
| **Flutter** | `lib/modules/settings/controllers/notifications_pref_controller.dart`, `lib/modules/settings/views/notification_prefs_view.dart` |

#### 3.4.3 Toggle all notifications

| | |
|---|---|
| **Method & path** | `PATCH /api/v1/me/notification-settings/all-notification/` |
| **Auth** | JWT required + `IsClientUser` |
| **Body** | `{"all_notification": true}`. Treat as **required**: when omitted, every flag is set to `null` and the save fails (500; **Unconfirmed** exact error). |
| **Success `200`** | `{"success": true, "message": "Notification settings updated.", "data": { <same object as 3.4.2> }}` |
| **Errors** | `400 {"all_notification": ["Must be a valid boolean."]}` · `401` · `403` · `500` (no organization) |
| **Flutter** | `lib/modules/settings/controllers/settings_controller.dart` (`toggleNotifications`), `lib/modules/settings/views/settings_view.dart` |

#### 3.4.4 Toggle one notification preference

| | |
|---|---|
| **Method & path** | `PATCH /api/v1/me/notification-settings/toggle/` |
| **Auth** | JWT required + `IsClientUser` |
| **Body** | `field` (string, required): one of `push_notification_enabled`, `email_alert_enabled`, `sms_alert_enabled`, `instant_lead_alert`, `weekly_performance_report` · `value` (bool, required) |
| **Example** | `{"field": "sms_alert_enabled", "value": true}` |
| **Success `200`** | `{"success": true, "message": "sms_alert_enabled updated successfully.", "data": { <3.4.2 object> }}`. `all_notification` is recomputed as the AND of the five flags. |
| **Errors** | `400 {"field": ["\"foo\" is not a valid choice."]}` · `400 {"value": ["This field is required."]}` · `401` · `403` · `500` (no organization) |
| **Flutter** | `notifications_pref_controller.dart`: `togglePush` → `push_notification_enabled`, `toggleEmail` → `email_alert_enabled`, `toggleSms` → `sms_alert_enabled`, `toggleLeadAlerts` → `instant_lead_alert`, `toggleWeeklyDigest` → `weekly_performance_report` (1:1 match ✅) |

---

### 3.5 Lookups

#### 3.5.1 Business types · 3.5.2 Industries

| | |
|---|---|
| **Purpose** | Dropdown options for business setup and profile. Only `is_active=true` rows, ordered by `sort_order`, `name`. |
| **Method & path** | `GET /api/v1/business-types/` · `GET /api/v1/business-types/{id}/` · `GET /api/v1/industries/` · `GET /api/v1/industries/{id}/` |
| **Auth** | **None** for GET (`AdminWritePermission` only guards writes). If an `Authorization` header is sent it must be valid, otherwise 401. |
| **Path params** | `id` (integer) |
| **Envelope** | Style E (`core/utils/viewsets.py::OwnModelViewSet`) |
| **Pagination** | none |

**List success `200`**
```json
{ "success": true, "count": 2, "data": [
  { "id": 1, "name": "Agency", "slug": "agency", "description": "", "is_active": true, "sort_order": 0 },
  { "id": 2, "name": "Company", "slug": "company", "description": "", "is_active": true, "sort_order": 1 }
] }
```
**Retrieve success `200`:** `{"success": true, "data": { <item> }}`

**Errors:** `404 {"detail": "No BusinessType matches the given query."}` (or `Industry`) · `401` with a bad token · list errors are wrapped as `500 {"success": false, "detail": "<error>"}`.

Write methods (`POST`/`PATCH`/`PUT`/`DELETE`) are admin-only and not used by the app.

**Flutter:** `lib/modules/business/views/business_setup_view.dart` (the `businessType` and `industry` option lists are hard-coded today) and `lib/modules/settings/controllers/profile_controller.dart` (`businessTypeController`).

---

### 3.6 Welcome message presets

#### 3.6.1 List presets / get one preset

| | |
|---|---|
| **Purpose** | Backend-owned welcome templates (free-form text is deliberately **not** accepted, for compliance) |
| **Method & path** | `GET /api/v1/welcome-message/` |
| **Auth** | JWT required |
| **Query params** | `template` (string, optional): `professional` · `friendly` · `casual`. Without it, all presets are returned. |
| **Envelope** | Style E |
| **Code** | `communications/views.py::WelcomeMessagePresetAPIView`, `communications/welcome_templates.py` |

**Success `200` (no `template`)**
```json
{
  "success": true,
  "data": {
    "templates": [
      { "key": "professional", "label": "Professional", "subject": "Professional Welcome Message", "message": "Hello [Name], this is [Business Name]. Thank you for contacting us. Please share what you need help with, and we will guide you from here. Reply STOP to opt out.", "tone": "Polished, respectful, and business-focused." },
      { "key": "friendly", "label": "Friendly", "subject": "Friendly Welcome Message", "message": "Hi [Name], thanks for reaching out to [Business Name]. We are happy to help. Tell us a little more about what you are looking for. Reply STOP to opt out.", "tone": "Warm, approachable, and helpful." },
      { "key": "casual", "label": "Casual", "subject": "Casual Welcome Message", "message": "Hey [Name], you reached [Business Name]. Thanks for the message. What can we help you with today? Reply STOP to opt out.", "tone": "Relaxed, direct, and conversational." }
    ],
    "selected": { "id": 9, "template": "friendly", "subject": "Friendly Welcome Message", "message": "Hi [Name], ...", "is_active": true, "created_at": "...", "updated_at": "..." }
  }
}
```
With `?template=casual` the response has `data.template` (one preset object) instead of `data.templates`. `selected` is `null` when the user has no organization or has never picked a preset. `selected.template` can be `"custom_legacy"` for old free-form rows.

**Errors:** `400 {"template": "Choose one of: professional, friendly, casual."}` · `401`.

#### 3.6.2 Select preset

| | |
|---|---|
| **Method & path** | `PUT /api/v1/welcome-message/` or `PATCH /api/v1/welcome-message/` (identical behaviour) |
| **Auth** | JWT required |
| **Body** | `{"template": "friendly"}`: choice `professional` · `friendly` · `casual`, required |
| **Success `200`** | `{"success": true, "message": "Welcome message template selected successfully.", "data": { <selected object as above> }}` |
| **Errors** | `400 {"template": ["\"formal\" is not a valid choice."]}` · `400 {"organization": "Create your business profile before selecting a welcome message."}` · `401` |
| **Flutter** | `lib/modules/settings/views/welcome_message_edit_view.dart`, `lib/modules/settings/controllers/auto_capture_controller.dart` (`saveWelcomeMessage`, `setTone`, `regenerateWithAI`), `lib/modules/settings/views/auto_capture_view.dart`. ⚠️ The UI allows **free-text editing** and character counting; the backend accepts only a preset key (§6.2). |

---

### 3.7 AI helper

#### 3.7.1 Rewrite a message in a tone

| | |
|---|---|
| **Purpose** | Stateless AI rewrite (OpenAI) of a message in a tone. Nothing is stored. If the AI call fails, it falls back to the whitespace-normalised input with a final `.` added. |
| **Method & path** | `POST /api/v1/ai/messages/structure/` |
| **Auth** | JWT required |
| **Headers** | `application/json` |
| **Envelope** | Style E |
| **Code** | `ai/views.py::StructuredMessageAPIView`, `ai/ai_service.py::generate_structured_message` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `tone` | string | yes | max 50, trimmed and **lower-cased**, not blank. Free text (any tone is passed to the model). |
| `msg` | string | yes | Trimmed, not blank |

```json
{ "tone": "friendly", "msg": "can we talk tmrw about pricing" }
```

**Success `200`**
```json
{ "success": true, "data": { "structured_msg": "Hi! Could we chat tomorrow about pricing?", "tone": "friendly" } }
```

**Errors:** `400 {"tone": ["Tone is required."]}` / `{"msg": ["Message is required."]}` / `{"tone": ["This field is required."]}` · `401`.

**Flutter:** `lib/modules/messages/controllers/new_message_controller.dart` (`generateAiAssistMessage`; tones `Professional|Friendly|Casual`, mock text today), `lib/modules/settings/controllers/auto_capture_controller.dart` (`regenerateWithAI`), `lib/modules/messages/controllers/chat_controller.dart` (`aiSuggestion`; there is no "suggest a reply" endpoint, see §6.2).

---

### 3.8 CRM — Contacts

Contacts are an address book scoped to the user's organization. A contact becomes a **lead** once it engages through messaging. All contact endpoints use **Style R** (raw DRF).
Code: `crm/views.py::ContactViewSet`, `crm/serializers.py::ContactSerializer`.

#### 3.8.1 List contacts

| | |
|---|---|
| **Method & path** | `GET /api/v1/contacts/` |
| **Auth** | JWT required |
| **Query params** | see table |
| **Pagination** | page size 50, max 200 |

| Param | Type | Required | Default | Description |
|---|---|---|---|---|
| `search` | string | no | — | Case-insensitive match on `full_name`, `contact_number`, `phone_number`, `email`, `business_name` |
| `page` | int | no | 1 | — |
| `page_size` | int | no | 50 | max 200 |

No ordering parameter. Results are ordered by `full_name`, then `-created_at` (`Contact.Meta.ordering`).

**Success `200`**
```json
{
  "count": 1, "next": null, "previous": null,
  "results": [{
    "id": 31, "full_name": "John Doe", "country_code": "+1", "phone_number": "5552345678",
    "contact_number": "+15552345678", "email": "john.doe@example.com", "business_name": "Doe LLC",
    "notes": "", "source": "manual", "is_lead": false, "lead_id": null,
    "created_at": "2026-10-19T09:15:22Z", "updated_at": "2026-10-19T09:15:22Z"
  }]
}
```
A user with no organization gets an empty page.

**Errors:** `401` · `404 {"detail": "Invalid page."}`.

**Flutter:** `lib/modules/contacts/controllers/contacts_list_controller.dart` (`_loadMockContacts`, `filteredContacts`), `lib/modules/contacts/views/contacts_list_view.dart`, `lib/modules/messages/controllers/new_message_controller.dart` (recipient search; `mockContacts` today), `lib/modules/leads/views/set_reminder_view.dart` (contact picker). Repository: `lib/data/repositories/contact_repository_impl.dart` and `lib/core/interfaces/i_contact_repository.dart`, both empty.

#### 3.8.2 Create contact

| | |
|---|---|
| **Method & path** | `POST /api/v1/contacts/` |
| **Auth** | JWT required |
| **Headers** | `application/json` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `phone_number` | string | **yes** | max 30. Combined with `country_code` into `contact_number` (`+<code><number without leading 0>`; spaces and dashes stripped; kept as-is if it starts with `+`) |
| `country_code` | string | no | max 10, e.g. `"+1"` or `"1"` |
| `full_name` | string | no | max 100 |
| `email` | string (email) | no | — |
| `business_name` | string | no | max 255 |
| `notes` | string | no | text |

Read-only: `id`, `contact_number`, `source` (always `manual` here), `is_lead`, `lead_id`, `created_at`, `updated_at`.

```json
{ "full_name": "John Doe", "country_code": "+1", "phone_number": "555 234-5678", "email": "john.doe@example.com", "business_name": "Doe LLC", "notes": "Met at expo" }
```

**Success `201`:** the contact object (as in 3.8.1).

**Errors (shape V, 400)**

| Body | Cause |
|---|---|
| `{"phone_number": ["Phone number is required."]}` | empty phone |
| `{"phone_number": "This contact already exists."}` | same `contact_number` already in this organization (plain string, raised in `perform_create`) |
| `{"organization": "Create your business profile before using CRM."}` | no organization (plain string) |
| `{"email": ["Enter a valid email address."]}` | — |

Also `401`.

**Flutter:** `lib/modules/contacts/controllers/contact_form_controller.dart` (`saveContact`, `addAnotherContact`; fields `fullName`, `phone`, `email`, `businessName`, `notes`, `selectedCountryCode`), `lib/modules/contacts/views/contact_form_view.dart`.

#### 3.8.3 Get contact

| | |
|---|---|
| **Method & path** | `GET /api/v1/contacts/{id}/` |
| **Auth** | JWT required |
| **Path params** | `id` (integer). Contacts of other organizations return 404. |
| **Success `200`** | contact object |
| **Errors** | `404 {"detail": "No Contact matches the given query."}` · `401` |
| **Flutter** | `lib/modules/contacts/controllers/contact_detail_controller.dart` (empty), `lib/modules/contacts/views/contact_detail_view.dart` |

#### 3.8.4 Update contact

| | |
|---|---|
| **Method & path** | `PATCH /api/v1/contacts/{id}/` (`PUT` → 405) |
| **Auth** | JWT required |
| **Body** | Any writable field from 3.8.2. `contact_number` is recomputed from the new or current `phone_number` and `country_code`. |
| **Success `200`** | contact object |
| **Errors** | `400 {"phone_number": "This contact already exists."}` (string) / `{"phone_number": ["Phone number is required."]}` (list) · `404` · `401` · `405 {"detail": "Method \"PUT\" not allowed."}` |
| **Flutter** | `lib/modules/contacts/controllers/edit_contact_controller.dart` (`saveContact`), `lib/modules/contacts/views/edit_contact_view.dart`. ⚠️ The edit screen has `status` (`Active/New/No Reply`) and a contact photo (`imagePath`), and **neither exists in the backend**. It lacks `business_name` (§6.3). |

#### 3.8.5 Delete contact

| | |
|---|---|
| **Method & path** | `DELETE /api/v1/contacts/{id}/` |
| **Auth** | JWT required |
| **Success** | `204 No Content` (empty body) |
| **Errors** | `404` · `401` |
| **Flutter** | `edit_contact_controller.dart` (`deleteContact`), `contacts_list_controller.dart` (`deleteContact`) |

#### 3.8.6 Upload contacts CSV

| | |
|---|---|
| **Purpose** | Bulk-create contacts from a CSV. Duplicates and invalid rows are reported, not fatal. |
| **Method & path** | `POST /api/v1/contacts/upload-csv/` |
| **Auth** | JWT required |
| **Headers** | `Content-Type: multipart/form-data` (only Multipart/Form parsers are enabled on this action) |

**Multipart fields**

| Field | Type | Required | Notes |
|---|---|---|---|
| `file` | file | yes | **UTF-8** CSV (BOM allowed) with a **header row** |

**Recognised headers** (case-insensitive, trimmed):

| Target | Accepted header names |
|---|---|
| phone (**required per row**) | `phone_number`, `contact_number`, `phone`, `mobile`, `number` |
| country code | `country_code`, `country code`, `dial_code` |
| name | `full_name`, `name`, `contact_name` |
| email | `email`, `email_address` |
| business | `business_name`, `company`, `company_name` |
| notes | `notes`, `note` |

**Success `200`** (raw)
```json
{
  "created_count": 2, "duplicate_count": 1, "error_count": 1,
  "duplicates": [{ "row": 4, "full_name": "Amy Lin", "country_code": "+1", "phone_number": "5555678901", "contact_number": "+15555678901", "email": "", "business_name": "", "reason": "Contact already exists." }],
  "errors": [{ "row": 5, "reason": "phone_number is required." }],
  "created": [{ "id": 40, "full_name": "Tom Kim", "contact_number": "+15556789012" }, { "id": 41, "full_name": "Maria Brown", "contact_number": "+15557890123" }]
}
```
Duplicate `reason` values: `"Duplicate in uploaded CSV."` or `"Contact already exists."`. `row` is the 1-based line number including the header (the first data row is 2). Created contacts get `source = "csv_upload"`.

**Errors (400, shape V)**

| Body | Cause |
|---|---|
| `{"file": ["No file was submitted."]}` | missing file |
| `{"file": "Upload a valid UTF-8 CSV file."}` | not UTF-8 (plain string) |
| `{"file": "CSV file must include a header row."}` | empty file (plain string) |
| `{"organization": "Create your business profile before using CRM."}` | no organization (plain string; checked before the file) |

Also `401`, and `415` if sent as JSON.

**Flutter:** `lib/modules/contacts/controllers/import_contacts_controller.dart` (`pickCSVFile`; currently parses locally with `package:csv` and maps headers itself), `lib/modules/contacts/views/import_contacts_view.dart`. ⚠️ Header-name and encoding differences: see §6.3.

---

### 3.9 CRM — Leads, inbox & conversation

Leads are created by the backend (inbound messages / Sent.dm auto-capture). **There is no create or delete endpoint for leads.** All lead endpoints use **Style R**.
Code: `crm/views.py::LeadViewSet`, `crm/serializers.py`.

**Stage groups** used by the `stage` filter and the counts:

| Group | Stored `stage` values |
|---|---|
| `hot` | `hot` |
| `warm` | `warm`, `qualified` |
| `cold` | `cold`, `new`, `contacted` |
| *(no group)* | `converted`, `lost` |

#### 3.9.1 List leads

| | |
|---|---|
| **Method & path** | `GET /api/v1/leads/` |
| **Auth** | JWT required |
| **Pagination** | 20 / max 100 |
| **Ordering** | `-last_message_at`, then `-created_at` (fixed) |

| Query param | Type | Required | Description |
|---|---|---|---|
| `stage` | string | no | `hot`, `warm`, `cold` (group) or any stored stage value (`new`, `contacted`, `qualified`, `converted`, `lost`, …) |
| `source` | string | no | `manual`, `csv_upload`, `auto_capture`, `sentdm` |
| `search` | string | no | Matches `full_name`, `contact_number`, `email`, `company`, `contact.business_name` |
| `page`, `page_size` | int | no | — |

**Success `200`**
```json
{
  "count": 1, "next": null, "previous": null,
  "results": [{
    "id": 7, "contact": 31, "full_name": "John Doe", "contact_number": "+15552345678",
    "email": "john.doe@example.com", "business_name": "Doe LLC", "notes": "",
    "source": "sentdm", "stage": "hot", "score": 92, "score_percentage": 92,
    "days_in_pipeline": 5, "total_messages": 12, "inbound_message_count": 6,
    "outbound_message_count": 6, "response_rate": 100, "ai_enabled": true,
    "is_opted_out": false, "last_message_at": "2026-10-19T09:13:00Z",
    "last_activity_time_ago": "2 minutes ago",
    "created_at": "2026-10-14T10:00:00Z", "updated_at": "2026-10-19T09:13:00Z"
  }],
  "hot_count": 1, "warm_count": 0, "cold_count": 0
}
```
`hot_count`, `warm_count` and `cold_count` respect `source` and `search` but ignore `stage`.

**Errors:** `401` · `404 {"detail": "Invalid page."}`.

**Flutter:** `lib/modules/leads/controllers/leads_list_controller.dart` (`loadLeads`, `hotCount`/`warmCount`/`coldCount`, `changeFilter('all'|'hot'|'warm'|'cold')`), `lib/modules/leads/views/leads_list_view.dart`, `lib/modules/home/widgets/recent_leads_section.dart`, via `ILeadsRepository.getLeads()` (`lib/core/interfaces/i_leads_repository.dart`). Use the server counts and the `stage` query param instead of filtering on the client. Field mapping: §6.3.

#### 3.9.2 Get lead detail

| | |
|---|---|
| **Method & path** | `GET /api/v1/leads/{id}/` |
| **Auth** | JWT required |
| **Path params** | `id` (integer, must belong to your organization) |

**Success `200`:** the lead object (3.9.1) **plus**:
```json
{
  "summary": "Interested in premium plan; asked about pricing twice.",
  "metadata": {},
  "activities": [
    { "id": 101, "activity_type": "stage_changed", "title": "Status changed to Hot", "description": "Lead status changed from warm to hot.", "metadata": { "from": "warm", "to": "hot" }, "created_at": "...", "time_ago": "today" }
  ],
  "conversation": [ { "...": "LeadMessage §4.7, full history ordered by created_at" } ]
}
```
`activity_type` values: `created`, `message_received`, `message_sent`, `ai_replied`, `stage_changed`, `tag_added`, `tag_removed`, `handoff`, `note_added`, `follow_up_scheduled`, `follow_up_sent`, `follow_up_failed`.

**Errors:** `404 {"detail": "No Lead matches the given query."}` · `401`.

**Flutter:** `lib/modules/leads/controllers/lead_detail_controller.dart` (`loadLead`), `lib/modules/leads/views/lead_detail_view.dart` (tabs: Activity, Conversation, Info, AI Suggestions), via `ILeadsRepository.getLeadById`. For long histories use 3.9.5 rather than the embedded `conversation`.

#### 3.9.3 Update lead (stage / score)

| | |
|---|---|
| **Method & path** | `PATCH /api/v1/leads/{id}/` (`PUT` → 405) |
| **Auth** | JWT required |
| **Body** | `stage` (string, optional: `cold`, `warm`, `hot`, `new`, `contacted`, `qualified`, `converted`, `lost`) · `score` (integer, optional, 0–32767; the UI treats 0–100 as a percentage) · `business_name` (string, optional; writes `Lead.company`) |
| **Example** | `{"stage": "hot"}` |
| **Success `200`** | lead object (3.9.1). A `stage_changed` activity is recorded automatically when the stage changes. |
| **Errors** | `400 {"stage": ["\"vip\" is not a valid choice."]}` · `404` · `401` · `405` |
| **Note** | Every other field (`notes`, `ai_enabled`, `full_name`, `email`, …) is read-only. |
| **Flutter** | `lib/modules/leads/views/lead_detail_view.dart` (status badge), kanban drag between columns (`lib/modules/leads/widgets/kanban_column.dart` and `kanban_card.dart`, both empty) |

#### 3.9.4 Lead inbox (conversation list)

| | |
|---|---|
| **Purpose** | One row per lead that has messages, with the latest message and unread count. This is the backend equivalent of the Flutter **conversation list**. |
| **Method & path** | `GET /api/v1/leads/inbox/` |
| **Auth** | JWT required |
| **Query params** | `stage`, `source`, `search`, `page`, `page_size` (same as 3.9.1) |
| **Pagination** | 20 / max 100 |

**Success `200`**
```json
{
  "count": 1, "next": null, "previous": null,
  "results": [{
    "...": "all lead fields from 3.9.1",
    "last_message": { "id": 550, "conversation": 12, "direction": "inbound", "sender": "+15552345678", "recipient": "+15550147382", "message_type": "text", "content": "2pm works great! Looking forward to it.", "provider_status": "delivered", "status": "delivered", "is_ai_generated": false, "metadata": {}, "created_at": "2026-10-19T09:13:00Z", "time_ago": "2 minutes ago" },
    "unread_messages": 2
  }]
}
```

**Errors:** `400 {"organization": "Create your business profile before using CRM."}` · `401`.

**Flutter:** `lib/modules/messages/controllers/conversation_list_controller.dart` (`loadConversations`; tabs All / Hot / Unread / Archived), `lib/modules/messages/views/messages_list_view.dart`, `lib/modules/messages/widgets/conversation_tile.dart`, via `IMessagesRepository.getConversations()`. "Hot" → `?stage=hot`. "Unread" → filter `unread_messages > 0` on the client (no server param). "Archived" → **no backend support** (§6.2).

#### 3.9.5 Lead conversation messages

| | |
|---|---|
| **Method & path** | `GET /api/v1/leads/{id}/conversation/` |
| **Auth** | JWT required |
| **Path params** | `id`: lead id |
| **Query params** | `page`, `page_size` |
| **Pagination** | 20 / max 100. Ordered **oldest first** (`created_at` ascending), so the last page holds the newest messages. |
| **Success `200`** | `{"count": 12, "next": "...?page=2", "previous": null, "results": [ <LeadMessage §4.7> ]}` |
| **Errors** | `404 {"detail": "No Lead matches the given query."}` · `404 {"detail": "Invalid page."}` · `401` |
| **Flutter** | `lib/modules/messages/controllers/chat_controller.dart` (`loadMessages`), `lib/modules/messages/views/chat_view.dart`, `lib/shared/widgets/chat_bubble.dart`, via `IMessagesRepository.getMessages(conversationId)`. Use the **lead id** as the chat route id (`/chat/:id`). Also the Conversation tab in `lead_detail_controller.dart`. |

#### 3.9.6 Lead stats

| | |
|---|---|
| **Method & path** | `GET /api/v1/leads/stats/` |
| **Auth** | JWT required |
| **Success `200`** | `{"total": 42, "hot": 8, "warm": 14, "cold": 20, "opted_out": 3}` |
| **Errors** | `401` |
| **Flutter** | `lib/modules/home/widgets/stats_row.dart` ("Total Leads" → `total`; "Active Leads" → **Unconfirmed** mapping, perhaps `hot + warm`; "Messages Sent" and "AI Replies" have **no endpoint**), `lib/modules/home/widgets/recent_leads_section.dart` ("Lead Summary" HOT/WARM/COLD), `lib/modules/settings/views/my_plan_view.dart` ("Leads Captured" → `total`) |

---

### 3.10 Messaging activation & sending (Sent.dm)

Every endpoint in this section requires **JWT + an active paid subscription** (`HasActivePaidSubscription`). Without one: `403` with the message in §2.2. All use Style E on success and shape S on provider/config errors.

Sandbox vs live is a **server setting** (`SENTDM_SANDBOX_MODE`, default `True`; `.env.production.example` sets `False`). Responses include `"sandbox": true|false`.

Recommended activation order (from `/me/plan-and-progress/`): business profile → compliance fields → **create Sender Profile** → (optional) WhatsApp → **create 10DLC campaign** → number assigned (async) → send.

#### 3.10.1 Create Sender Profile

| | |
|---|---|
| **Method & path** | `POST /api/v1/sentdm/profiles/create/` |
| **Body** | All optional: `name` (string ≤255), `short_name` (string ≤20), `description` (string), `email` (email). Defaults are built from the organization. |
| **Example** | `{"name": "Apex Growth Studio", "short_name": "APEX"}` |
| **Success `201`** | `{"success": true, "message": "Sent.dm Sender Profile request accepted.", "sandbox": true, "data": {"profile": { <SentDMProfile §4.8> }, "sentdm_response": { <raw provider JSON> }}}` |

**Errors**

| Status | Body |
|---|---|
| 400 (V) | `{"profile": "A Sent.dm Sender Profile already exists for this user or business.", "profile_id": "sp_abc123", "status": "processing"}` |
| 400 (V) | `{"detail": "Business compliance profile is not ready for Sent.dm Sender Profile creation.", "missing_fields": ["sentdm_tax_id", "..."], "messages": {"sentdm_tax_id": "Business tax ID/EIN is required for 10DLC brand registration."}}`. ⚠️ The key is literally `detail`, but this is a validation body, not shape D. |
| 400 (V) | `{"name": ["Ensure this field has no more than 255 characters."]}`, `{"email": ["Enter a valid email address."]}` |
| 4xx (S) | `{"success": false, "message": "...", "request_id": "...", "data": {...}, "hint": "Sent.dm rejected the Sender Profile request. ..."}`. The status is forwarded from Sent.dm (e.g. 422). |
| 500 (S) | `{"success": false, "message": "<ImproperlyConfigured text>"}`: API key or base URL not set |
| 401 / 403 | auth / subscription |

**Flutter:** no screen yet. It belongs after `lib/modules/business/views/business_setup_view.dart` step 4 ("Complete your messaging setup to activate…"), and/or `lib/modules/settings/views/my_plan_view.dart`.

#### 3.10.2 Get current Sender Profile

| | |
|---|---|
| **Method & path** | `GET /api/v1/sentdm/profiles/current/` |
| **Success `200`** | `{"success": true, "data": { <SentDMProfile §4.8> }}` |
| **Errors** | `404 {"detail": "Sent.dm profile not found for current user."}` · `401` · `403` |
| **Flutter** | `lib/modules/settings/views/my_sms_number_view.dart`, `lib/modules/settings/views/whatsapp_configuration_view.dart` |

#### 3.10.3 Sync Sender Profile from Sent.dm

| | |
|---|---|
| **Method & path** | `POST /api/v1/sentdm/profiles/sync/` |
| **Body** | none |
| **Success `200`** | `{"success": true, "message": "Sent.dm Sender Profile synced successfully.", "data": {"profile": { ... }, "sentdm_response": { ... }}}` |
| **Errors** | `404 {"detail": "Sent.dm profile not found for current user."}` · 4xx/500 shape S · `401` · `403` |
| **Flutter** | "Refresh" on `my_sms_number_view.dart` / `my_plan_view.dart` (pull-to-refresh while the number is pending) |

#### 3.10.4 Complete Sender Profile onboarding

| | |
|---|---|
| **Method & path** | `POST /api/v1/sentdm/profiles/complete/` |
| **Body** | `profile_id` (string, optional: the **Sent.dm** `profile_id`, not the local `id`). Defaults to the current profile. |
| **Success `200`** | `{"success": true, "message": "Sent.dm Sender Profile completion request accepted.", "sandbox": true, "data": { <provider JSON> }}` |
| **Errors** | `404 {"detail": "Sent.dm profile not found. Use the returned data.profile.profile_id from /api/v1/sentdm/profiles/create/, not the local database id."}` · `404 {"detail": "Sent.dm profile not found for current user."}` · shape S · `401` · `403` |
| **Flutter** | Activation flow (no screen yet) |

#### 3.10.5 Connect agent WhatsApp

| | |
|---|---|
| **Method & path** | `GET /api/v1/sentdm/profiles/whatsapp/connect/` · `POST /api/v1/sentdm/profiles/whatsapp/connect/` |
| **GET success `200`** | `{"success": true, "data": {"profile_id": "sp_abc123", "waba_id": "1234", "phone_number_id": "5678", "access_token": "EAAG..."}}` ⚠️ returns the **access token in plain text** (§6.5) |
| **GET errors** | `404 {"detail": "Business profile not found for current user."}` · `401` · `403` |
| **POST body** | `waba_id` (string ≤100, **required**), `phone_number_id` (string ≤100, **required**), `access_token` (string, **required**, write-only), `profile_id` (string, optional) |
| **POST example** | `{"waba_id": "102938475610", "phone_number_id": "109876543210", "access_token": "EAAG..."}` |
| **POST success `200`** | `{"success": true, "message": "WhatsApp connection request accepted. WhatsApp becomes available after Sent.dm accepts the agent's WABA configuration.", "data": {"profile": { ... }, "sentdm_response": { ... }}}` |
| **POST errors** | `400 {"waba_id": ["This field is required."]}` (and likewise for the other fields) · `400 {"profile": "Create a Sent.dm Sender Profile before connecting WhatsApp."}` · `400 {"whatsapp": "waba_id, phone_number_id, and access_token are all required to connect the agent's WhatsApp Business Account."}` · 4xx shape S with `"hint": "We could not connect this WhatsApp Business account. Confirm the WABA ID, phone number ID, access token, phone-number ownership, and Meta permissions, then try again."` · `500` shape S · `401` · `403` |
| **Flutter** | `lib/modules/settings/views/whatsapp_configuration_view.dart` (`_save`; currently saves locally and drops the token) and `lib/modules/business/views/business_setup_view.dart` (`WhatsAppFields`: `wabaId` → `waba_id`, `whatsappPhoneId` → `phone_number_id`, `accessToken` → `access_token`) |

#### 3.10.6 Compliance readiness

| | |
|---|---|
| **Method & path** | `GET /api/v1/sentdm/compliance/readiness/` |
| **Query params** | `profile_id` (string, optional) |
| **Success `200`** | `{"success": true, "data": {"ready": false, "missing_fields": ["sentdm_tax_id_type", "sentdm_profile"], "messages": {"sentdm_tax_id_type": "Tax ID type is required for 10DLC brand registration.", "sentdm_profile": "Create a Sent.dm Sender Profile before submitting a 10DLC campaign."}, "profile_id": "", "sample_message_count": 1, "messaging_use_case_us": "CUSTOMER_CARE"}}` |
| **Errors** | `401` · `403` |

**Rules** (`sentdm/services.py`). These fields must be non-blank: `sentdm_legal_name`, `sentdm_tax_id`, `sentdm_tax_id_type`, `sentdm_entity_type`, `sentdm_brand_street`, `sentdm_brand_city`, `sentdm_brand_state`, `sentdm_brand_postal_code`, `sentdm_authorized_rep_name`, `sentdm_authorized_rep_email`, `sentdm_authorized_rep_phone`, `sentdm_support_email`, `sentdm_privacy_policy_url`, `sentdm_terms_url`, `sentdm_opt_in_method`, `sentdm_sms_disclaimer_text`, `sentdm_messaging_use_case`, `sentdm_messaging_use_case_us`, `sentdm_sample_message_1`, `sentdm_opt_in_confirmation_message`, `sentdm_opt_out_confirmation_message`, `sentdm_help_response_message`. In addition:

- `sentdm_opt_in_method` ∈ {`web`, `spoken`, `physical`, `subscriber_initiated`}.
- `sentdm_privacy_policy_no_mobile_sharing = true`, always.
- `web` or `physical` → `sentdm_sms_consent_optional` and `sentdm_sms_checkbox_not_prefilled` must be true.
- `web` → `sentdm_opt_in_starting_url`, (`sentdm_opt_in_form_url` or `sentdm_opt_in_url`) and `sentdm_opt_in_checkbox_text` required.
- `spoken`, `physical` or `subscriber_initiated` → `sentdm_opt_in_description` required. `physical` also needs `sentdm_opt_in_screenshot_url`.
- use case `MARKETING` → `sentdm_marketing_messages_disclosed`. `POLITICAL` or `CHARITY` → `sentdm_donation_solicitation_disclosed`.
- use case `MARKETING`, `MIXED` or `LOW_VOLUME` → at least 2 sample messages.
- A Sender Profile must exist (only for campaign readiness).

The same rules (minus the Sender Profile requirement) gate 3.10.1, which also reports partial WhatsApp credentials.

**Flutter:** `lib/modules/business/views/business_setup_view.dart`. Use `missing_fields` and `messages` to highlight fields.

#### 3.10.7 Create 10DLC campaign

| | |
|---|---|
| **Method & path** | `POST /api/v1/sentdm/campaigns/create/` |
| **Body** | All optional: `profile_id` (string), `campaign_name` (string ≤255), `campaign_type` (string ≤50, default `"App"`) |
| **Success `201`** | `{"success": true, "message": "Sent.dm 10DLC campaign request accepted.", "sandbox": true, "data": {"campaign": { <SentDMCampaign §4.8> }, "sentdm_response": { ... }}}` |
| **Errors** | `400` (V) `{"detail": "Business compliance profile is not ready for Sent.dm 10DLC campaign submission.", "missing_fields": [...], "messages": {...}}` · other `ValidationError`s raised by `create_10dlc_campaign_for_user` (**Unconfirmed** texts; the function body was not fully traced) · shape S 4xx/500 · `401` · `403` |
| **Flutter** | Activation flow (no screen yet) |

#### 3.10.8 Send message (live)

| | |
|---|---|
| **Purpose** | Sends an SMS/RCS/WhatsApp message through the user's Sender Profile |
| **Method & path** | `POST /api/v1/sentdm/messages/send/` |
| **Availability** | Works **only when the server has `SENTDM_SANDBOX_MODE=False`**. Otherwise it returns 400 (below). |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `to` | string | yes | max 30, must start with `+` (E.164) |
| `text` | string | yes | — |
| `channel` | string | no | `auto` (default) · `sms` · `rcs` · `whatsapp`. `auto` falls back to `sms` when WhatsApp is inactive. |
| `profile_id` | string | no | Sent.dm profile id. Defaults to the user's profile. |

```json
{ "to": "+15552345678", "text": "Hi John, 2pm tomorrow works. See you then!", "channel": "auto" }
```

**Success `202`**
```json
{
  "success": true, "message": "Sent.dm live message request accepted.", "sandbox": false,
  "data": {
    "message": { "id": 88, "organization": 4, "profile": 3, "lead": null, "conversation": null, "sent_message_id": "msg_123", "direction": "outbound", "channel": "sms", "from_number": "", "to_number": "+15552345678", "body": "Hi John, ...", "status": "queued", "sandbox": false, "raw_response": {}, "created_at": "...", "updated_at": "..." },
    "sentdm_response": { }
  }
}
```
(`data.message` is `SentDMMessageSerializer` with `fields="__all__"`; see §4.8.)

**Errors**

| Status | Body |
|---|---|
| 400 (V) | `{"sandbox": "Disable SENTDM_SANDBOX_MODE before using the live Sent.dm send endpoint."}` |
| 400 (V) | `{"profile": "A live Sent.dm Sender Profile is required before sending."}` |
| 400 (V) | `{"whatsapp": "WhatsApp is not active for this Sender Profile. Connect and verify the agent's Meta WhatsApp Business Account first, or send with auto/SMS/RCS."}` |
| 400 (V) | `{"to": ["Phone number must be in E.164 format, for example +15551234567."]}` · `{"channel": ["\"fax\" is not a valid choice."]}` · `{"text": ["This field is required."]}` |
| 400 (V) | `{"profile_id": "Sent.dm profile not found."}` |
| 4xx / 500 (S) | provider / config error |
| 401 / 403 | auth / subscription |

⚠️ This endpoint stores a `SentDMMessage` **without** linking it to a lead or conversation, so a message sent here does **not** appear in `/leads/{id}/conversation/` (§6.2).

**Flutter:** `lib/modules/messages/controllers/chat_controller.dart` (`sendMessage`), `lib/modules/messages/controllers/new_message_controller.dart` (`sendMessage`; currently sends to hard-coded conversation `'1'`), `lib/modules/leads/controllers/lead_detail_controller.dart` (`sendMessage`), via `IMessagesRepository.sendMessage(conversationId, text)` / `ILeadsRepository.sendLeadMessage(leadId, text)`. Those signatures pass a conversation/lead id, but the backend needs the **E.164 phone** in `to`. Resolve it from the lead's `contact_number`.

#### 3.10.9 Send message (sandbox)

| | |
|---|---|
| **Method & path** | `POST /api/v1/sentdm/messages/send-sandbox/` |
| **Availability** | Only when `SENTDM_SANDBOX_MODE=True` |
| **Body** | Same as 3.10.8 |
| **Success `202`** | Same shape; `"message": "Sent.dm message request accepted."` |
| **Errors** | `400 {"sandbox": "SENTDM_SANDBOX_MODE must be True for this endpoint."}` · `{"profile_id": "Sent.dm profile not found."}` · field errors as in 3.10.8 · `{"whatsapp": "WhatsApp is not active for this Sender Profile. Connect and verify the agent's own Meta WhatsApp Business Account first, or send with SMS/RCS."}` (from `resolve_outbound_channel` when `channel=whatsapp`) · shape S · `401` · `403` |
| **Flutter** | Same call sites as 3.10.8. Choose the path per environment, or ask the backend to expose the mode (§6.6). |

#### 3.10.10 Account check / list provider profiles (diagnostics)

| | |
|---|---|
| **Method & path** | `GET /api/v1/sentdm/account/check/` · `GET /api/v1/sentdm/profiles/` |
| **Purpose** | Calls Sent.dm `/me` and lists **all** Sender Profiles visible to the platform's API key |
| **Success `200`** | `{"success": true, "data": { <raw provider JSON> }}` |
| **Errors** | shape S 4xx/500 · `401` · `403` |
| **Flutter** | **Not for the mobile app.** These expose platform-wide provider data (§6.5). |

---

### 3.11 Notifications (in-app)

Style R. Code: `notifications/views.py::NotificationViewSet`. The WebSocket `ws/admin/notifications/` is **admin-only**, so mobile users poll this REST API.

#### 3.11.1 List notifications

| | |
|---|---|
| **Method & path** | `GET /api/v1/notifications/` |
| **Auth** | JWT required |
| **Pagination** | 20 / max 100. Ordered newest first. |

| Query param | Type | Required | Description |
|---|---|---|---|
| `is_read` | bool-ish | no | `true`/`1`/`yes` → read only; anything else (e.g. `false`) → unread only |
| `notification_type` | string | no | see §4.10 |
| `priority` | string | no | `low` · `normal` · `high` · `urgent` |
| `page`, `page_size` | int | no | — |

**Success `200`**
```json
{ "count": 1, "next": null, "previous": null, "results": [
  { "id": "3f0c2a5e-8f0e-4a4b-9a43-0f8f2e7a9b11", "notification_type": "new_lead", "title": "New lead captured", "body": "John Doe texted your Chesera number.", "data": { "lead_id": 7 }, "priority": "normal", "is_read": false, "read_at": null, "created_at": "...", "updated_at": "..." }
] }
```
The `data` keys per type are **Unconfirmed** (built in `notifications/services.py`).

**Errors:** `401` · `404 {"detail": "Invalid page."}`.
**Flutter:** `lib/modules/home/views/notifications_view.dart`, `lib/modules/home/controllers/notifications_controller.dart` (empty), `lib/modules/home/widgets/notification_item.dart`, `lib/data/models/notification_model.dart` (empty).

#### 3.11.2 Get notification

`GET /api/v1/notifications/{id}/`. `id` is a UUID. Success `200` returns the notification object; `404 {"detail": "No Notification matches the given query."}` (**Unconfirmed** wording for UUID lookups); `401`.

#### 3.11.3 Mark one as read

`POST /api/v1/notifications/{id}/mark-read/`. No body. Success `200` returns the updated notification object (raw). Errors: `404`, `401`.

#### 3.11.4 Mark all as read

`POST /api/v1/notifications/mark-all-read/`. No body. Success `200`: `{"message": "3 notification(s) marked as read.", "updated_count": 3}`. Errors: `401`.

#### 3.11.5 Unread count

`GET /api/v1/notifications/unread-count/`. Success `200`: `{"unread_count": 5}`. Errors: `401`.
**Flutter:** bell badge in `lib/modules/home/views/home_view.dart` / `lib/modules/shell/widgets/bottom_nav_bar.dart`.

#### 3.11.6 Clear read notifications

`DELETE /api/v1/notifications/clear-read/`. Success `200`: `{"deleted_count": 4}`. Errors: `401`.

---

### 3.12 Subscriptions (in-app purchase records)

Style R. Code: `subscription/views.py::UserSubscriptionViewSet`, `subscription/serializers.py::UserSubscriptionSerializer`.

#### 3.12.1 Record a purchase

| | |
|---|---|
| **Purpose** | Stores an Apple/Google in-app subscription record sent by the app. Active, unexpired records unlock paid messaging. |
| **Method & path** | `POST /api/v1/user-subscription/` |
| **Auth** | JWT required |
| **Headers** | `application/json` |

**Body**

| Field | Type | Required | Validation |
|---|---|---|---|
| `medium` | string | no* | `apple` · `google` |
| `product_id` | string | no | max 255 (store product id) |
| `plan_type` | string | no | max 100, free text (e.g. `"paid"`) |
| `purchase_token` | string | **yes if `medium=google`** | — |
| `transaction_id` / `original_transaction_id` | string | **one required if `medium=apple`** | max 255 |
| `order_id` | string | no | max 255 |
| `store_environment` | string | no | `production` · `sandbox` |
| `store_status` | string | no | max 100 |
| `is_subscription_active` | bool | no | default `false`. **This flag, plus `expiry_date`, is what unlocks paid features.** |
| `purchase_date` | datetime | no | ISO-8601 |
| `expiry_date` | datetime | no | ISO-8601. Null means it never expires. |
| `amount` | decimal | no | max 10 digits, 2 decimals (send a string, e.g. `"19.99"`) |
| `currency_code` | string | no | max 10 |
| `verification_payload` | object | no | raw store receipt/JSON |

\*`medium` is not required by the model, but the Apple/Google rules only apply when it is set.

Read-only: `id`, `uuid`, `user`, `organization`, `app_bundle_id` (default `com.chesera.app`), `is_active`, `created_at`, `updated_at`.

```json
{
  "medium": "google", "product_id": "chesera_pro_monthly", "plan_type": "paid",
  "purchase_token": "opaque-google-token", "order_id": "GPA.1234-5678",
  "store_environment": "production", "store_status": "SUBSCRIPTION_STATE_ACTIVE",
  "is_subscription_active": true, "purchase_date": "2026-10-19T09:00:00Z",
  "expiry_date": "2026-11-19T09:00:00Z", "amount": "19.99", "currency_code": "USD",
  "verification_payload": {}
}
```

**Success `201`:** the subscription object (§4.9).

**Errors (400, shape V):** `{"medium": ["\"stripe\" is not a valid choice."]}` (the model-choice check runs before `validate_medium`, so its custom message `"medium must be either 'apple' or 'google'."` is effectively unreachable) · `{"store_environment": [...]}` · `{"purchase_token": ["purchase_token is required for Google purchases."]}` · `{"transaction_id": ["transaction_id or original_transaction_id is required for Apple purchases."]}` · `401`.

**Flutter:** no purchase flow exists yet. It belongs in `lib/modules/settings/views/my_plan_view.dart` (upgrade). An IAP plugin is not in `pubspec.yaml` (§6.2).

#### 3.12.2 List my subscriptions

`GET /api/v1/user-subscription/`. Paginated 20 / max 100, newest first. A client sees only its own records. Success `200`: `{"count", "next", "previous", "results": [ <§4.9> ]}`. Errors: `401`.
**Flutter:** `lib/modules/settings/views/my_plan_view.dart` (billing history; **Unconfirmed** whether the UI wants this).

#### 3.12.3 Get one subscription

`GET /api/v1/user-subscription/{id}/`. Success `200` returns the object; `404 {"detail": "No UserSubscription matches the given query."}`; `401`.

---

### 3.13 Support, FAQ & legal

Style R. Code: `supports/views.py`, `supports/serializers.py`.

#### 3.13.1 List FAQs

| | |
|---|---|
| **Method & path** | `GET /api/v1/faqs/` |
| **Auth** | JWT required |
| **Pagination** | none (plain JSON array). Ordered `-created_at` (model Meta). |
| **Query params** | ⚠️ The view declares `search_fields` and `ordering_fields`, but only `DjangoFilterBackend` is configured, so `?search=` and `?ordering=` **do nothing**. |
| **Success `200`** | `[{"id": "6b7c...-uuid", "question": "How does AI auto-reply work?", "answer": "...", "created_at": "...", "updated_at": "..."}]` |
| **Errors** | `401` |
| **Flutter** | `lib/modules/settings/views/help_support_view.dart` ("Popular Questions", hard-coded today), `lib/modules/settings/views/help_center_view.dart` (empty) |

#### 3.13.2 Get FAQ

`GET /api/v1/faqs/{id}/`. `id` is a UUID. Success `200` returns the FAQ object; `404`; `401`.

#### 3.13.3 Terms & Conditions

| | |
|---|---|
| **Method & path** | `GET /api/v1/terms/` |
| **Auth** | JWT required. ⚠️ The sign-up screen links to Terms **before** login, so this call will fail with 401 there (§6.1). |
| **Success `200`** | `{"content": "<p>HTML from CKEditor…</p>", "updated_at": "2026-09-01T12:00:00Z"}`. `content` is **HTML**. |
| **Empty state** | With no row in the DB the view serializes `None`. The exact output is **Unconfirmed** (likely `{"content": ""}`). |
| **Errors** | `401` |
| **Flutter** | `lib/modules/settings/views/terms_of_service_view.dart` (hard-coded sections today), linked from `lib/modules/auth/widgets/sms_consent.dart`. Needs an HTML renderer (none in `pubspec.yaml`). |

#### 3.13.4 Privacy Policy

`GET /api/v1/privacy/`. Same auth, shape and caveats as 3.13.3.
**Flutter:** `lib/modules/settings/views/privacy_policy_view.dart`, linked from `sms_consent.dart`.

#### 3.13.5 Submit feedback / contact support

| | |
|---|---|
| **Method & path** | `POST /api/v1/feedback/submit/` |
| **Auth** | JWT required. `user` is set from the token. |
| **Headers** | `multipart/form-data` (when attaching) or `application/json` |

| Field | Type | Required | Validation |
|---|---|---|---|
| `subject` | string | yes | max 400 |
| `email` | string (email) | yes | valid email |
| `message` | string | yes | — |
| `attachment` | file | no | **single** file, any type (`FileField`) |

**Success `201`:** `{"id": "c1d2...-uuid", "subject": "Import failed", "email": "alex@example.com", "message": "...", "attachment": "https://.../feedback_attachments/log.txt", "created_at": "..."}`

**Errors:** `400 {"subject": ["This field is required."]}`, `{"email": ["Enter a valid email address."]}`, `{"subject": ["Ensure this field has no more than 400 characters."]}` · `401`.

**Flutter:** `lib/modules/settings/views/send_email_view.dart` (Subject, Email Address, Message, attachments). ⚠️ The UI allows **multiple** attachments; the backend accepts **one** (§6.3).

#### 3.13.6 My feedback

`GET /api/v1/feedback/my-feedbacks/`. Not paginated. Success `200`: an array of the objects from 3.13.5. Errors: `401`.
**Flutter:** no screen yet.

---

## 4. Shared data models

### 4.1 User (`CurrentUserSerializer`)

| Field | Type | Writable | Notes |
|---|---|---|---|
| `id` | int | – | |
| `phone_number` | string | – | Login identity, unique |
| `email` | string\|null | ✓ | |
| `full_name` | string | ✓ | max 100. A **single** field (Flutter collects first and last name separately). |
| `city` | string | ✓ | |
| `country` | string | ✓ | free text |
| `country_code` | string | ✓ | e.g. `+1` |
| `timezone` | string | ✓ | IANA |
| `profile_picture` | string(URL)\|null | ✓ (multipart) | |
| `user_type` | string | – | `CLIENT` · `ADMIN` · `SUPER_ADMIN` |
| `is_phone_verified` | bool | – | |
| `last_activity_at` | datetime\|null | – | |

### 4.2 Auth tokens

`{"access": string, "refresh": string}`. Both are 60-day JWTs, and the refresh token rotates on use.

### 4.3 Organization (`OrganizationSerializer`, `fields="__all__"`)

All the `Organization` model fields in [3.3.1](#331-create-business-profile-onboarding-setup), plus `id`, `owner` (int), `status` (`ACTIVE`/`INACTIVE`/`SUSPENDED`), `business_registration_identifier`, `business_registration_number`, `is_verified`, `is_demo`, `is_onboarding_completed`, `onboarding_step`, `created_at`, `updated_at`. Computed and output-only: `logo` (absolute URL or null), `lead_count` (int), `has_phone_number` (bool), `has_business_hours` (bool), `has_sentdm_whatsapp_config` (bool). **Output:** `business_type` and `industry` are names (string\|null). **Input:** both are IDs. `sentdm_whatsapp_access_token` is never returned.

### 4.4 BusinessSetting (AI reply)

`reply_tone` (`professional`/`friendly`/`casual`), `auto_reply_enabled` (bool), `reply_speed` (int ≥ 0), `auto_follow_up` (bool), `auto_welcome_message_enabled` (bool).

### 4.5 Contact

`id` int · `full_name` string · `country_code` string · `phone_number` string (as entered) · `contact_number` string (normalised, unique per organization) · `email` string · `business_name` string · `notes` string · `source` (`manual`/`csv_upload`/`auto_capture`/`sentdm`) · `is_lead` bool · `lead_id` int\|null · `created_at`, `updated_at`.

### 4.6 Lead

| Field | Type | Notes |
|---|---|---|
| `id` | int | |
| `contact` | int\|null | Contact id |
| `full_name`, `contact_number`, `email` | string | read-only |
| `business_name` | string | maps to `Lead.company` |
| `notes` | string | read-only |
| `source` | string | `manual`/`csv_upload`/`auto_capture`/`sentdm` |
| `stage` | string | `cold`/`warm`/`hot`/`new`/`contacted`/`qualified`/`converted`/`lost` |
| `score` | int | stored 0–32767, used as 0–100 |
| `score_percentage` | int | `score` clamped to 0–100 |
| `days_in_pipeline` | int | days since `created_at` |
| `total_messages`, `inbound_message_count`, `outbound_message_count` | int | |
| `response_rate` | int | `round(outbound/inbound*100)`, capped at 100. 0 if there is no inbound. |
| `ai_enabled`, `is_opted_out` | bool | read-only |
| `last_message_at` | datetime\|null | |
| `last_activity_time_ago` | string | `"today"` (<60 s), `"N minute(s) ago"`, `"N hour(s) ago"`, `"N day(s) ago"`, `"N week(s) ago"`, `"N month(s) ago"`, `"N year(s) ago"` |
| `created_at`, `updated_at` | datetime | |
| *Detail only:* `summary` (string), `metadata` (object), `activities` (LeadActivity[]), `conversation` (LeadMessage[]) | | |
| *Inbox only:* `last_message` (LeadMessage\|null), `unread_messages` (int) | | |

### 4.7 LeadMessage (`communications.Message`)

`id` int · `conversation` int · `direction` (`inbound`/`outbound`) · `sender` string (phone) · `recipient` string (phone) · `message_type` (`text`/`system`/`template`) · `content` string · `provider_status` string (`accepted`/`queued`/`sending`/`sent`/`delivered`/`failed`/`undelivered`/`read` or blank) · `status` (`pending`/`queued`/`sent`/`delivered`/`failed`/`undelivered`) · `is_ai_generated` bool · `metadata` object · `created_at` datetime · `time_ago` string.

LeadActivity: `id`, `activity_type` (see 3.9.2), `title`, `description`, `metadata`, `created_at`, `time_ago`.

### 4.8 Sent.dm objects (`fields="__all__"`)

- **SentDMProfile:** `id`, `user`, `organization`, `profile_id`, `name`, `short_name`, `description`, `email`, `status` (`incomplete`/`processing`/`submitted`/`approved`/`failed`), `phone_number`, `whatsapp_phone_number`, `whatsapp_connection_source` (`none`/`inherited`/`direct`), `whatsapp_connection_status` (`not_connected`/`pending`/`active`/`failed`), `whatsapp_connection_error`, `whatsapp_connected_at`, `whatsapp_last_synced_at`, `billing_model`, `inherit_contacts`, `inherit_templates`, `inherit_tcr_brand`, `inherit_tcr_campaign`, `sandbox`, `last_synced_at`, `raw_response`, `is_agent_whatsapp_active` (bool), `created_at`, `updated_at`. (`status` is the model's own field and overrides the inherited `BaseModel.status`.)
- **SentDMMessage:** `id`, `organization`, `profile`, `lead`, `conversation`, `sent_message_id`, `direction` (`inbound`/`outbound`), `channel` (`auto`/`sms`/`rcs`/`whatsapp`), `from_number`, `to_number`, `body`, `status` (`pending`/`queued`/`sent`/`delivered`/`failed`), `sandbox`, `raw_response`, `created_at`, `updated_at`.
- **SentDMCampaign:** `id`, `profile`, `organization`, `campaign_id`, `name`, `description`, `campaign_type`, `messaging_use_case_us`, `volume`, `status` (`SENT_CREATED`/`ACTIVE`/`EXPIRED`/`FAILED`), `submitted_to_tcr`, `tcr_campaign_id`, `sandbox`, `last_synced_at`, `raw_response`, `created_at`, `updated_at`.

### 4.9 UserSubscription

`id` int · `uuid` string · `user` int · `organization` int\|null · `product_id` · `plan_type` · `medium` (`apple`/`google`/"") · `purchase_token` · `transaction_id` · `original_transaction_id` · `order_id` · `store_environment` (`production`/`sandbox`/"") · `store_status` · `is_subscription_active` bool · `purchase_date` datetime\|null · `expiry_date` datetime\|null · `amount` string-decimal\|null · `currency_code` · `verification_payload` object · `app_bundle_id` · `is_active` bool (computed) · `created_at` · `updated_at`.

### 4.10 Notification

`id` UUID · `notification_type` (`welcome`, `new_user`, `subscription_created`, `subscription_active`, `sentdm_profile_requested`, `sentdm_profile_completed`, `sentdm_campaign_requested`, `whatsapp_connection_requested`, `new_lead`, `message_received`, `follow_up_scheduled`, `follow_up_sent`, `follow_up_failed`, `system_alert`) · `title` · `body` · `data` object · `priority` (`low`/`normal`/`high`/`urgent`) · `is_read` bool · `read_at` datetime\|null · `created_at` · `updated_at`.

### 4.11 Support objects

FAQ `{id: uuid, question, answer, created_at, updated_at}` · Terms/Privacy `{content: html, updated_at}` · Feedback `{id: uuid, subject, email, message, attachment: url|null, created_at}`.

---

## 5. Endpoint summary table

Prefix every path with `/api/v1`. "Paid" means JWT + active paid subscription.

### 5.1 Used by (or needed by) the mobile app

| Method | Path | Auth | Description | Flutter status |
|---|---|---|---|---|
| POST | `/client/auth/signup/` | none | Sign up + send REGISTER OTP | Mocked (calls resend instead) |
| POST | `/client/auth/send-otp/` | none | Send/resend login OTP | Mocked |
| POST | `/client/auth/verify-otp/` | none | Verify OTP → JWT | Mocked |
| POST | `/auth/token/refresh/` | none | Refresh JWT (rotating) | Missing |
| POST | `/auth/token/verify/` | none | Validate a JWT | Missing |
| GET | `/me/` | JWT | Current user + subscription summary | Missing (hard-coded) |
| PATCH | `/me/` | JWT | Update profile / picture | Missing (UI only) |
| DELETE | `/me/` | JWT | Delete account | Missing (UI only) |
| POST | `/me/password/change/` | JWT | Change password (admin-oriented) | Not applicable |
| GET | `/me/chesera-number/` | JWT | Dedicated SMS/RCS number + QR | Missing (hard-coded) |
| GET | `/me/plan-and-progress/` | JWT | Plan + activation progress | Missing (hard-coded) |
| POST | `/business/profile/setup/` | JWT + client | Create business profile | Missing (local draft) |
| GET | `/me/business-profile/` | JWT + client | Get business profile | Missing |
| PATCH | `/me/business-profile/` | JWT + client | Update business profile | Missing |
| GET | `/me/onboarding-status/` | JWT + client | Onboarding step | Missing |
| GET | `/me/business-settings/` | JWT (implicit) | AI reply settings | Missing (local state) |
| PATCH | `/me/business-settings/` | JWT (implicit) | Update AI reply settings | Missing |
| GET | `/me/notification-settings/current/` | JWT + client | Notification prefs | Missing (local state) |
| PATCH | `/me/notification-settings/all-notification/` | JWT + client | Toggle all | Missing |
| PATCH | `/me/notification-settings/toggle/` | JWT + client | Toggle one | Missing |
| GET | `/business-types/` · `/business-types/{id}/` | none | Business type lookup | Missing (hard-coded options) |
| GET | `/industries/` · `/industries/{id}/` | none | Industry lookup | Missing (hard-coded options) |
| GET | `/welcome-message/` | JWT | Welcome presets + selection | Missing |
| PUT / PATCH | `/welcome-message/` | JWT | Select a preset | Missing (free-text UI) |
| POST | `/ai/messages/structure/` | JWT | AI rewrite in a tone | Missing (mock text) |
| GET | `/contacts/` | JWT | List/search contacts (paginated) | Missing (mock) |
| POST | `/contacts/` | JWT | Create contact | Missing (local) |
| GET | `/contacts/{id}/` | JWT | Contact detail | Missing |
| PATCH | `/contacts/{id}/` | JWT | Update contact | Missing (local) |
| DELETE | `/contacts/{id}/` | JWT | Delete contact | Missing (local) |
| POST | `/contacts/upload-csv/` | JWT | Bulk CSV import (multipart) | Missing (local parse) |
| GET | `/leads/` | JWT | List leads + stage counts | Missing (mock) |
| GET | `/leads/{id}/` | JWT | Lead detail + activities + messages | Missing (mock) |
| PATCH | `/leads/{id}/` | JWT | Update stage/score | Missing |
| GET | `/leads/inbox/` | JWT | Conversation list | Missing (mock) |
| GET | `/leads/{id}/conversation/` | JWT | Message history (paginated) | Missing (mock) |
| GET | `/leads/stats/` | JWT | Lead counts | Missing (hard-coded) |
| POST | `/sentdm/profiles/create/` | Paid | Create Sender Profile | Missing (no screen) |
| GET | `/sentdm/profiles/current/` | Paid | Current Sender Profile | Missing |
| POST | `/sentdm/profiles/sync/` | Paid | Sync profile status/number | Missing |
| POST | `/sentdm/profiles/complete/` | Paid | Complete profile onboarding | Missing (no screen) |
| GET | `/sentdm/profiles/whatsapp/connect/` | Paid | Read WhatsApp config | Missing |
| POST | `/sentdm/profiles/whatsapp/connect/` | Paid | Connect agent WhatsApp | Missing (local save) |
| GET | `/sentdm/compliance/readiness/` | Paid | 10DLC readiness check | Missing |
| POST | `/sentdm/campaigns/create/` | Paid | Create 10DLC campaign | Missing (no screen) |
| POST | `/sentdm/messages/send/` | Paid | Send live message | Missing (mock) |
| POST | `/sentdm/messages/send-sandbox/` | Paid | Send sandbox message | Missing (mock) |
| GET | `/notifications/` | JWT | List notifications | Missing |
| GET | `/notifications/{id}/` | JWT | Notification detail | Missing |
| POST | `/notifications/{id}/mark-read/` | JWT | Mark read | Missing |
| POST | `/notifications/mark-all-read/` | JWT | Mark all read | Missing |
| GET | `/notifications/unread-count/` | JWT | Unread badge count | Missing |
| DELETE | `/notifications/clear-read/` | JWT | Delete read notifications | Missing |
| POST | `/user-subscription/` | JWT | Record IAP purchase | Missing (no IAP) |
| GET | `/user-subscription/` · `/user-subscription/{id}/` | JWT | My purchase records | Missing |
| GET | `/faqs/` · `/faqs/{id}/` | JWT | FAQs | Missing (hard-coded) |
| GET | `/terms/` | JWT | Terms (HTML) | Missing (hard-coded) |
| GET | `/privacy/` | JWT | Privacy policy (HTML) | Missing (hard-coded) |
| POST | `/feedback/submit/` | JWT | Contact support / feedback | Missing (UI only) |
| GET | `/feedback/my-feedbacks/` | JWT | My feedback | Missing (no screen) |

### 5.2 Backend endpoints not used by the mobile app

| Method | Path | Auth | Description |
|---|---|---|---|
| GET | `/sentdm/account/check/` | Paid | Provider account diagnostics |
| GET | `/sentdm/profiles/` | Paid | All provider Sender Profiles (platform-wide) |
| POST | `/sentdm/webhooks/inbound/` | none (signature) | Sent.dm inbound-message webhook |
| POST | `/sentdm/webhooks/profile-ready/` | none (signature) | Sent.dm profile-status webhook |
| POST | `/admin/auth/login/` | none | Admin login (phone + password) |
| GET, PATCH | `/admin/profile/` | admin | Admin's own profile |
| GET | `/admin/users/` | admin | User list + summary |
| GET | `/admin/users/export/` | admin | User CSV export |
| GET, PATCH, DELETE | `/admin/users/{user_id}/` | admin | User detail / toggle active / delete |
| GET, PATCH | `/admin/settings/general/` | admin | General/maintenance settings |
| GET | `/admin/subscriptions/` · `/admin/subscriptions/{user_id}/` | admin | Subscriber list/detail |
| GET | `/admin/revenue/monthly/` · `/admin/revenue/analytics/` | admin | Revenue analytics |
| GET | `/admin/users/analytics/` | admin | User analytics |
| GET | `/admin/messages/` · `/admin/messages/{message_id}/` | admin | Message monitoring |
| GET | `/admin/conversations/{conversation_id}/messages/` | admin | Conversation monitoring |
| PATCH | `/admin/terms/` · `/admin/privacy/` | admin | Edit legal content |
| GET, POST, PUT, PATCH, DELETE | `/faq/manage/` · `/faq/manage/{id}/` | admin | FAQ CRUD |
| GET, POST, PUT, PATCH, DELETE | `/admin/feedbacks/` · `/admin/feedbacks/{id}/` | admin | Feedback CRUD |
| POST, PATCH, PUT, DELETE | `/business-types/…` · `/industries/…` | admin | Lookup writes |
| WS | `ws/admin/notifications/` | admin | Live admin notifications (Channels) |

**Disabled (commented out in `urls.py`, not reachable):** `me/claim-free-trail-number/`, `business/sub-account/setup/`, `business/sub-account/sync/`, `business/phone-number/*`, `free-trail-number/*`, `twilio/webhook/`, `message-templates/welcome/`, `about-us/`, `admin/about-us/`. `.codex/DEPLOYMENT.md` mentions `GET /api/v1/health/`, but **no such route exists**.

---

## 6. Mismatches, missing endpoints & open questions

### 6.1 Auth & onboarding flow

1. **The OTP is never delivered.** Neither `send-otp` nor `signup` sends an SMS (`# TODO: Send OTP via Twilio`). Real users cannot log in until this is implemented. *Backend action required.*
2. **Sign-up uses the wrong endpoint.** `personal_info_view.dart` calls `resendOtp` (→ `send-otp`) and stores name, email, city and country in `SharedPreferences` only. It must call `POST /client/auth/signup/`.
3. **Name fields differ.** Flutter collects `first` and `last`; the backend has a single `full_name`. Join them on the client (`"$first $last".trim()`).
4. **Phone format is not normalised.** The login screen hint is `01560*****` (no dial code), while sign-up sends `'$_dialCode$phone'`. The backend matches the string exactly and does not enforce E.164 for auth, so the same person can end up as two users. Send E.164 (`+<code><number>`) everywhere. Sent.dm `to` values **require** E.164.
5. **Post-OTP routing.** Login always pushes `/verification?...&setup=true`, so every login goes to business setup. Route on `business_profile_exists` from verify-otp instead.
6. **`IAuthRepository` signatures.** `verifyOtp` returns `bool`; it must return or persist tokens. Add `signup(...)`, `refresh()`, `logout()` (local only).
7. **No token storage.** `storage_keys.dart`, `shared_prefs_service.dart`, `auth_guard.dart` and `api_client.dart` are empty. The 60-day access token and rotating refresh token need secure storage, and a guard needs to redirect when tokens are missing.
8. **No logout endpoint.** `settings_view.dart` logout only navigates. Clearing tokens locally is the only option. **Open question:** should the backend add refresh-token blacklisting on logout?
9. **SMS consent is not sent.** `smsConsent: true` is stored locally only, and the backend has no field to record user-level consent. **Open question.**
10. **Legal pages need auth.** `/terms/` and `/privacy/` require a JWT, but `sms_consent.dart` links to them **before** login. **Open question:** make them `AllowAny`, or bundle a static copy?
11. **Change password does not apply.** OTP clients have no password. The empty `change_password_view.dart` should be removed, or the backend needs a "set password" flow.

### 6.2 Features with UI but no backend endpoint

| Flutter feature (file) | Backend status |
|---|---|
| Per-conversation **AI auto-reply toggle**: `chat_controller.dart` `toggleAiAutoReply`, `IMessagesRepository.toggleAiAutoReply` | `Lead.ai_enabled` / `Conversation.ai_enabled` exist but are **read-only**; there is no endpoint. Only the business-wide `auto_reply_enabled` can be set (3.4.1). |
| **AI reply suggestion** in chat (`aiSuggestion`) and the lead "AI Suggestions" tab (`aiSuggestions`, `suggestionTags`, `aiInsight`, `bestFollowUpTime`) | No endpoint. `Lead.summary` (detail) is the only AI text. `/ai/messages/structure/` only rewrites text you supply. |
| **Lead notes**: `lead_detail_controller.dart` `addNote`, `ILeadsRepository.addLeadActivity` | No create endpoint. `Lead.notes` is read-only, and the `note_added` activity type exists without an API. |
| **Follow-up reminders**: `set_reminder_view.dart` `_saveReminder`; home "Follow-up Due Today" (`follow_up_section.dart`) | The `crm.FollowUpReminder` model exists (`scheduled_time`, `note`, `is_sent`), but **no endpoint** is exposed. `AutomatedFollowUp` is backend-only. |
| **Home activity feed**: `activity_feed.dart` | No feed endpoint. Per-lead activities only (3.9.2). |
| **Usage stats**: "Messages Sent", "AI Replies" (`stats_row.dart`, `my_plan_view.dart`), "Active Leads" | No endpoint. `/leads/stats/` covers lead counts only. |
| **Archived conversations** tab (`conversation_list_controller.dart`) | `Conversation.status` supports `archived`, but there is no filter or update endpoint. |
| **Unread filter / mark conversation read** | `unread_messages` is exposed, but there is no server filter and no "mark read" endpoint for conversations. |
| **Free-text welcome message editing**: `welcome_message_edit_view.dart`, `auto_capture_controller.dart` | Deliberately **not supported**. Only the preset keys `professional`/`friendly`/`casual` are accepted (3.6.2). The UI must become a preset picker. |
| **"Auto-create lead" toggle**: `auto_capture_controller.dart` `toggleAutoCreateLead` | No backend field. |
| **Test auto-capture / simulation**: `auto_capture_simulation_view.dart` | No endpoint (UI-only demo). |
| **Change SMS number**: `my_sms_number_view.dart` | No endpoint. |
| **Create lead manually**: `lead_form_view.dart` / `lead_form_controller.dart` (empty, unrouted) | `LeadViewSet` allows only GET and PATCH. Leads come from messaging. A contact can be created instead. |
| **Contact status** (`Active`/`New`/`No Reply`) and **contact photo** (`ContactModel.status`, `imagePath`) | No backend fields. |
| **In-app purchase**: `my_plan_view.dart` | The backend accepts records (3.12.1), but there is no IAP plugin in `pubspec.yaml` and no purchase UI. |
| **Messages sent from the app appearing in the chat history** | `/sentdm/messages/send/` stores a `SentDMMessage` with `lead=None`, `conversation=None`. `/leads/{id}/conversation/` reads `communications.Message`, so **app-sent messages will not show in the thread**. *Backend action required:* accept `lead_id` on send and create the `Message` row. |
| **Lead "owner"** (`LeadModel.owner`) | `Lead.assigned_to` is commented out in the model. |

### 6.3 Field-name / type mismatches

**Lead (`lib/data/models/lead_model.dart`) ↔ Lead API (§4.6)**

| Flutter | Type | Backend | Type | Action |
|---|---|---|---|---|
| `id` | String | `id` | int | `id.toString()` / `int.parse` |
| `name` | String | `full_name` | string | rename |
| `phone` | String | `contact_number` | string (E.164) | rename |
| `status` (`hot`/`warm`/`cold`) | String | `stage` (8 values) | string | Map `qualified` → warm and `new`/`contacted` → cold. `converted`/`lost` need a UI decision (**open question**). |
| `score` | double 0–1 | `score` / `score_percentage` | int 0–100 | divide by 100 |
| `responseRate` | double 0–1 | `response_rate` | int 0–100 | divide by 100 |
| `messageCount` | int | `total_messages` | int | rename |
| `daysInPipeline` | int | `days_in_pipeline` | int | rename |
| `daysActive` | int | — | — | **no backend field** |
| `createdDate` | String (`"June 04, 2026"`) | `created_at` | ISO datetime | format on the client (`lib/core/utils/date_formatter.dart`) |
| `time` (`"2m"`) | String | `last_activity_time_ago` (`"2 minutes ago"`) or `last_message_at` | string / datetime | Format from `last_message_at` to get the compact style |
| `lastMessage` | String | `last_message.content` (inbox only) | string | — |
| `source` (`"CSV Import"`) | String | `source` (`csv_upload`…) | enum string | map to labels |
| `aiInsight` | String | `summary` (detail) | string | **Unconfirmed** equivalence |
| `activities` | `List<ActivityModel>` (with `IconData`) | `activities` | LeadActivity[] | Map `activity_type` → icon on the client |
| `messages` | `List<MessageModel>` | `conversation` / 3.9.5 | LeadMessage[] | see below |
| `initials`, `avatarColor` | — | — | — | derive on the client |
| `owner`, `bestFollowUpTime`, `aiSuggestions`, `suggestionTags` | — | — | — | **no backend fields** |
| — | — | `email`, `business_name`, `notes`, `is_opted_out`, `ai_enabled`, `inbound/outbound_message_count` | | add to the model (`is_opted_out` should block sending) |

**Conversation (`conversation_model.dart`) ↔ `/leads/inbox/` row**

| Flutter | Backend |
|---|---|
| `id` (String) | lead `id` (int). The backend has no separate conversation id at this level. |
| `name` | `full_name` |
| `phone` | `contact_number` |
| `lastMessage` | `last_message.content` |
| `time` | `last_message.created_at` / `last_activity_time_ago` |
| `unreadCount` | `unread_messages` |
| `isAiActive` | `ai_enabled` (read-only) |
| `leadStatus` | `stage` (map as above) |
| `score` (0–1) | `score` (0–100) |
| `initials`, `avatarColor` | client-derived |

**Message (`message_model.dart`) ↔ LeadMessage (§4.7)**

| Flutter | Backend |
|---|---|
| `id` (String) | `id` (int) |
| `text` | `content` |
| `time` (`"2:00 PM"`) | `created_at` (format on the client) |
| `isMe` | `direction == "outbound"` |
| `isSentByAi` | `is_ai_generated` |
| `senderName` | — (only `sender` phone; use the lead's `full_name`) |
| — | `status` / `provider_status` (delivery ticks), `message_type` |

**Contact (`contact_model.dart`) ↔ Contact (§4.5)**

| Flutter | Backend |
|---|---|
| `id` (String) | `id` (int) |
| `name` | `full_name` |
| `phone` (`"+1 (555) 234-5678"`, formatted) | `contact_number` (`+15552345678`) + `country_code` + `phone_number` |
| `email` | `email` |
| `status` (`Active`/`New`/`No Reply`) | — (**no field**). `is_lead` / `source` could drive a badge (**open question**). |
| `imagePath` | — (**no field**) |
| `initials`, `avatarColor`, `statusColor` | client-derived |
| — | `business_name`, `notes`, `source`, `is_lead`, `lead_id` (missing from the Flutter model; `edit_contact_controller.dart` lacks `business_name`) |

**Business setup (`business_setup_view.dart` field keys) ↔ `POST /business/profile/setup/`**

| Flutter key | Backend field | Issue |
|---|---|---|
| `businessName` | `name` | — |
| `country` (stores `country.name`, e.g. "United States") | `country` | ⚠️ Backend needs ISO-2 from {`US`,`CA`,`GB`,`AU`,`BD`}. Send `country.countryCode` and restrict the picker. |
| `businessType` (options "Corporation (C-Corp / S-Corp)", "LLC", "Sole Proprietorship", "Partnership", "Nonprofit") | `business_type` (FK id from `/business-types/`) | ⚠️ These options describe the **legal entity type** (→ `sentdm_entity_type`), not the `BusinessType` lookup. Allowed `sentdm_entity_type` codes are **Unconfirmed**. |
| `industry` (hard-coded labels) | `industry` (FK id from `/industries/`) | Load the options from the API and send the id. |
| `description`, `website` | same | — |
| `businessEmail` | `email` | rename |
| `businessHours` (text) | `business_hours` (JSON object) | ⚠️ Format **Unconfirmed** |
| logo (png/jpg/**svg**, ≤5 MB, stored base64 locally) | `logo` (multipart ImageField) | ⚠️ SVG will be rejected. Upload multipart, not base64. The logo cannot be changed later (3.3.3). |
| `legalName` | `sentdm_legal_name` | — |
| `taxId` | `sentdm_tax_id` | — |
| `vertical` (labels) | `sentdm_vertical` (default `PROFESSIONAL`) | ⚠️ Codes **Unconfirmed** |
| `representativeName/Title/Email/Phone` | `sentdm_authorized_rep_name/_title/_email/_phone` | — |
| `supportEmail`, `supportPhone` | `sentdm_support_email`, `sentdm_support_phone` | — |
| `privacyUrl`, `termsUrl`, `optInUrl` | `sentdm_privacy_policy_url`, `sentdm_terms_url`, `sentdm_opt_in_url` | — |
| `startingUrl`, `formUrl`, `proofUrl` | `sentdm_opt_in_starting_url`, `sentdm_opt_in_form_url`, `sentdm_opt_in_screenshot_url` | — |
| `optInMethod` ("web (Web Form)", "Paper Form", "Verbal", "Text Message") | `sentdm_opt_in_method` | Map to `web` / `physical` / `spoken` / `subscriber_initiated` |
| `optInDescription`, `checkboxText`, `smsDisclaimer` | `sentdm_opt_in_description`, `sentdm_opt_in_checkbox_text`, `sentdm_sms_disclaimer_text` | — |
| `useCase` | `sentdm_messaging_use_case` | — |
| `usUseCase` ("Customer Care", "Account Notifications", "Appointment Reminders", "Marketing", "Mixed") | `sentdm_messaging_use_case_us` | Map to upper-case codes. `CUSTOMER_CARE`, `MARKETING` and `MIXED` are referenced in code; the rest are **Unconfirmed**. |
| `sample1/2/3` | `sentdm_sample_message_1/2/3` | — |
| `optInMessage`, `optOutMessage`, `helpMessage` | `sentdm_opt_in_confirmation_message`, `sentdm_opt_out_confirmation_message`, `sentdm_help_response_message` | — |
| `dailyVolume` (text) | `sentdm_expected_daily_volume` (int ≥ 0) | parse int |
| attestations `privacy`, `optional`, `unchecked`, `disclosed`, `donations` | `sentdm_privacy_policy_no_mobile_sharing`, `sentdm_sms_consent_optional`, `sentdm_sms_checkbox_not_prefilled`, `sentdm_marketing_messages_disclosed`, `sentdm_donation_solicitation_disclosed` | Flutter forces `disclosed` for everyone; the backend only requires it for `MARKETING` |
| `wabaId`, `whatsappPhoneId`, `accessToken` | `sentdm_whatsapp_waba_id`, `sentdm_whatsapp_phone_number_id`, `sentdm_whatsapp_access_token` | all three or none |
| — **missing in Flutter** — | `sentdm_tax_id_type`, `sentdm_entity_type`, `sentdm_brand_street`, `sentdm_brand_city`, `sentdm_brand_state`, `sentdm_brand_postal_code`, `sentdm_ein_issuing_country` | ⚠️ All except the last are **required by readiness**. Without them, Sender Profile creation will always be blocked. The UI header "Contact & Address" has no address inputs. |

**Profile (`profile_controller.dart`)**

| Flutter | Backend |
|---|---|
| `fullNameController` | `PATCH /me/` `full_name` |
| `emailController` | `PATCH /me/` `email` |
| `phoneController` | read-only `phone_number` (cannot be changed via API) |
| `businessNameController` | `PATCH /me/business-profile/` `name` |
| `businessTypeController` (free text "Consulting") | `PATCH /me/business-profile/` `business_type` (**id**) |
| `timeZoneController` ("EST (UTC-5)") | `PATCH /me/` `timezone` (**IANA**, e.g. `America/New_York`) |
| `selectedCountry` (`Country`) | `PATCH /me/` `country` (free text) + `country_code` |
| `profileImage` (File) | `PATCH /me/` multipart `profile_picture` |

**Other**

- **AI settings** (`settings_controller.dart`): tone labels are Title Case and the backend wants lower-case; `selectedReplySpeed` is a label and the backend wants an integer (unit **Unconfirmed**); `aiPersonality` has **no backend field**.
- **CSV import** (`import_contacts_controller.dart`): Flutter accepts headers `fullname`, `phone number`, `email address` and falls back to latin-1. The backend does **not** accept `fullname`, `phone number` or `email address`, and rejects non-UTF-8. Either upload the original file and rely on the backend's header list, or rewrite the CSV on the client with `full_name,phone_number,email` headers in UTF-8 before upload. The backend returns per-row duplicates and errors; show those instead of the local `duplicateCount`.
- **Feedback** (`send_email_view.dart`): the UI supports multiple `_attachments`; the backend accepts one `attachment`.
- **IDs:** every Flutter model uses `String id`, while the backend uses ints (UUID strings for notifications, FAQ and feedback).

### 6.4 Backend defects found (affect integration)

1. `GET /me/`: `plan_type` and `expires_at` are serialized as **arrays** because of trailing commas (`accounts/views.py`, `CurrentUserAPIView.get`).
2. `GET/PATCH /me/business-settings/` declares **no permission classes** (effectively `AllowAny`); an anonymous call raises a 500 instead of a 401.
3. `/me/notification-settings/*` returns a **500** when the user has no organization (`self.request.user.organization` raises `RelatedObjectDoesNotExist`).
4. `PATCH /me/notification-settings/all-notification/` without `all_notification` sets every flag to `None` → 500.
5. `OrganizationSerializer` (`PATCH /me/business-profile/`) uses `fields="__all__"`, which makes `owner`, `status`, `is_verified`, `is_demo`, `is_onboarding_completed` and `onboarding_step` **client-writable**, while `logo` is read-only (it cannot be updated). It also returns `business_type`/`industry` as names but accepts IDs.
6. `GET /me/business-profile/` always adds the legacy `phone_number` key, even when none exists.
7. `/me/plan-and-progress/` documents a 404 that is never returned.
8. `/faqs/` declares `search_fields` and `ordering_fields`, but no `SearchFilter`/`OrderingFilter` backend is configured.
9. `Organization.clean()` is defined twice (the second definition overrides the first), so the "name ≥ 3 characters" validation never runs.
10. `.codex/DEPLOYMENT.md` references `/api/v1/health/`, which does not exist.

### 6.5 Security observations (for backend owners)

- `POST /user-subscription/` **trusts the client** (`is_subscription_active`, `expiry_date`). There is no Apple/Google receipt verification in code, so any user can unlock paid features. **Open question:** is server-side receipt validation planned?
- `GET /sentdm/profiles/whatsapp/connect/` returns the WhatsApp `access_token` in plain text.
- `profile_id` parameters (`send`, `send-sandbox`, `profiles/complete`, `compliance/readiness`, `campaigns/create`, `whatsapp/connect`) look up `SentDMProfile` by `profile_id` **without checking ownership**.
- `/sentdm/account/check/` and `/sentdm/profiles/` expose platform-wide provider data to any paid user.
- OTP codes are stored in plain text (`otp_code`) next to the hash.

### 6.6 Open questions

1. When will OTP SMS delivery be implemented, and through which provider (Sent.dm or Twilio)?
2. Production base URL: is `https://api.trychesera.com` live? Is there a staging host?
3. Sandbox vs live sending: should the app call `send-sandbox` or `send`? Could the backend expose `SENTDM_SANDBOX_MODE` (e.g. in `/me/plan-and-progress/`) so the app can choose?
4. Unit for `reply_speed` (seconds or minutes) and the mapping for "Instant / Within 1 min / Within 5 min".
5. Expected JSON shape of `business_hours`.
6. Allowed values for `sentdm_tax_id_type`, `sentdm_entity_type`, `sentdm_vertical` and `sentdm_messaging_use_case_us` beyond those referenced in code.
7. Will endpoints be added for: per-lead AI toggle, lead notes, follow-up reminders, activity feed, usage stats (messages sent, AI replies), archive/mark-read conversations, AI reply suggestions?
8. Should `/terms/` and `/privacy/` be public (they are needed before login)?
9. How should `converted` and `lost` lead stages appear in the Hot/Warm/Cold UI?
10. Should `/sentdm/messages/send/` accept a `lead_id` so app-sent messages appear in the lead conversation?
11. `data` payload keys per `notification_type` (for deep-linking from a notification to a lead or chat).
12. Is a logout/refresh-token-blacklist endpoint wanted?
