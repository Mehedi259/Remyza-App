# Remyza app API integration reference

## 1. Overview

Audit date: **19 October 2026**. Flutter source root: `lib`.

This reference traces registered Django URL patterns, inherited router actions, view implementations, serializers, model fields, service logic and Flutter repositories/controllers/screens. **Registration and executable implementation take precedence over comments and OpenAPI annotations.** Examples are illustrative, with synthetic IDs, dates and tokens; they are not captured production responses. No live API calls, account changes, SMS sends or purchase requests were made. Django is not installed in the available Python environment, so runtime schema generation and Django tests were not run. Framework-inherited behavior is identified below; deployment-dependent and opaque provider behavior is **Unconfirmed**.

**Flutter currently makes no backend HTTP requests.** `data/datasources/api_client.dart` is empty; auth/leads/messages repositories simulate results, contacts mutate in-memory lists, business drafts use SharedPreferences, and most settings actions update local state. The `http` package is declared in pubspec but no use was found in `lib`. Therefore every registered backend endpoint is currently unused by Flutter as an HTTP endpoint. “Flutter integration” in each entry identifies a target, not a working call site. Empty placeholder files are distinguished in section 6.

### Base URLs and environments

| Environment | Base URL / origin | Code evidence and confidence |
| --- | --- | --- |
| Versioned API | `{API_ORIGIN}/api/v1/` | All ten app URL modules included by [cheshara_config/urls.py](cheshara_config/urls.py). Trailing slashes are part of registered paths. |
| Production configuration | `https://api.trychesera.com/api/v1/` | [nginx/nginx.conf](nginx/nginx.conf) server_name and TLS configuration. **Actual deployed host/revision/reachability Unconfirmed.** |
| Local Docker | `http://localhost:8005/api/v1/` | [docker-compose.yml](docker-compose.yml) maps and binds port 8005. A physical mobile device cannot use its own localhost to reach this backend; device-reachable host is Unconfirmed. |
| Legacy callback host | `https://api.remyza.com/api/v1/` | Hard-coded Twilio webhook settings in settings.py, but corresponding routes disabled. Do not infer this is the current app base URL. |
| Staging / Flutter environment selection | **Unconfirmed** | No Flutter base URL or environment configuration found. |
| Provider upstream | `https://api.sent.dm/v3` by default | Server-side SENTDM_API_BASE; this is not the mobile app base URL. |

API paths in section 3 are complete relative to `{API_ORIGIN}` and always include `/api/v1/`. Nonversioned routes are inventoried separately in section 3. Unknown route names are not invented for missing functionality.

### Authentication and session lifecycle

| Label used below | Actual requirement |
| --- | --- |
| Public | No permission requires JWT. Most APIViews still run global JWT authentication if an Authorization header is supplied; a bad bearer token can therefore reject an otherwise public request. Token refresh/verify views inherit their own token-view authentication behavior. |
| JWT | `IsAuthenticated`, header `Authorization: Bearer <access-token>`. |
| Client JWT | JWT plus `user.user_type == "CLIENT"`; wrong authenticated type gives 403 with custom permission message. |
| Staff JWT | JWT plus `IsAdminUser` (`is_staff`), not simply user_type=ADMIN. |
| Admin type JWT | Custom `AdminWritePermission`: mutating reference data requires user_type=ADMIN. Public reads. This differs from Staff JWT. |
| Paid JWT | JWT plus `HasActivePaidSubscription`. Actual service checks is_subscription_active=true and expiry_date null or future; it does not independently verify payment or exclude free/trial plans by name. |
| Missing guard | No explicit authentication permission on business-settings; code nevertheless accesses user-bound records. See that endpoint and section 6. |
| Webhook signature | No JWT authentication. Sent.dm HMAC signature, with DEBUG bypass described below. |

Flow supported by the code:

1. Signup posts profile fields to `client/auth/signup/`, or login/resend posts phone_number to `client/auth/send-otp/`.
2. Server generates a six-digit OTP, stores its SHA-256 hash **and plaintext otp_code**, expires it after **5 minutes**, and allows **5 incorrect attempts**. Same-phone/same-purpose unused OTPs are deleted on resend. **No actual SMS delivery is implemented in these routes/manager.**
3. `client/auth/verify-otp/` selects the latest unused OTP for the phone without filtering purpose. Success marks phone verified and returns access, refresh, user and business_profile_exists. An already used latest OTP is excluded by lookup; “OTP already used.” exists in model logic but the ordinary repeat request normally gets “OTP not found.” (or an older unused OTP).
4. Access and refresh lifetimes are both **60 days**, explicitly set in [settings.py](cheshara_config/settings.py). Refresh rotation and blacklist-after-rotation enabled. Retain the returned replacement refresh token. Refresh/verify endpoint overrides bypass the base view's token-error translation; invalid-token HTTP behavior needs runtime confirmation.
5. No logout/blacklist HTTP route, password-reset route, phone-change verification route, device-registration route or token revocation on password change is registered. Flutter logout currently navigates to login; token storage and expiry handling are unimplemented.

### Common headers, formats and conventions

| Header | When / value |
| --- | --- |
| Authorization | `Bearer <access-token>` on JWT routes. Do not send the refresh token here. |
| Accept | `application/json` for REST JSON; export/documentation endpoints have their own media types. No app-specific mandatory Accept header is implemented. |
| Content-Type | `application/json` for JSON bodies; `multipart/form-data; boundary=...` for binary file uploads. Let the HTTP client generate the boundary. |
| Provider signature headers | `x-webhook-id`, `x-webhook-timestamp`, `x-webhook-signature`; optional `x-webhook-event-type`. Webhook routes only. |

No app-specific API key, API version header, device header, or mobile idempotency header is required by registered views. Provider `x-api-key`, `x-profile-id` and Idempotency-Key are constructed on the server and are not mobile headers. No custom throttle is configured. No global pagination is configured; only explicitly paginated views paginate. JSON, form and multipart behavior not overridden by a view uses DRF defaults.

`PATCH` is partial unless an entry says otherwise. Request fields marked read-only are normally ignored by serializers rather than rejected; explicitly declared serializer fields can override Meta read-only intentions (notably Lead.business_name). IDs are integers except FAQ, Feedback and Notification UUIDs; subscription has an integer id **and** a UUID uuid. Datetimes serialize as ISO 8601 strings, nullable only where specified. Serializer DecimalField values are strings; raw Decimal values returned directly by admin view dictionaries normally render as JSON numbers (those response serializers are annotations only).

For files, backend DATA_UPLOAD_MAX_MEMORY_SIZE and FILE_UPLOAD_MAX_MEMORY_SIZE are 200 MiB settings, **not universal per-file validation rules**. Nginx separately configures client_max_body_size 200M. Oversized transport responses and bodies are proxy/framework-dependent (**Unconfirmed**); do not assume a JSON validation response. ImageField expects an actual supported image, not base64 JSON. File URL origin depends on request context and configured local/S3 storage.

## 2. Global error format and error code reference

There is **no single error envelope**. The custom exception handler is commented out in REST_FRAMEWORK. Client code must decode the actual endpoint family instead of assuming `{success:false,message:...}` everywhere. Error-code strings are not uniformly serialized: DRF ErrorDetail codes are generally reduced to message strings. No application-wide numeric error-code registry exists.

Every endpoint inherits the applicable common errors below **in addition to** its endpoint-specific errors. Each common example is part of every entry that references its code. Framework examples illustrate default behavior; exact translated wording and dependency-specific details were not runtime verified. Unexpected infrastructure exceptions are not enumerably finite: the document lists all explicit local status branches, inherited framework categories and upstream passthrough behavior, marking the rest Unconfirmed instead of asserting fabricated 409/422 contracts.

### E400 — serializer and request validation

Standard DRF serializer errors: a map of field name to string array, or `non_field_errors` for object validation. Manually raised ValidationError dictionaries often contain scalar strings instead. Both are used by this project. Malformed JSON is framework 400 detail, with parser-dependent text.

```json
{"phone_number":["This field is required."]}
```

```json
{"non_field_errors":["Invalid OTP."]}
```

```json
{"organization":"Create your business profile before using CRM."}
```

Validation rules include required/nonblank fields, type conversion, max lengths, choices, email/URL/image validation, unique fields, foreign-key existence and serializer-specific rules documented below. Exact standard validator wording/code for every possible malformed value is **Unconfirmed** without running the pinned DRF/Django dependencies. This project does not return 422 for local serializer failures.

### EW400 — custom wrapped validation

Business setup flattens the first serializer message per field. Reference-data OwnModelViewSet also wraps mutation validation/exceptions. The same path family can still return unwrapped authentication/permission errors before view execution.

```json
{"success":false,"detail":{"non_field_errors":"Business profile already exists."}}
```

```json
{"success":false,"detail":"<exception string>"}
```

### E401 — missing or invalid JWT

Applies to JWT/Client JWT/Staff JWT/Admin type JWT/Paid JWT routes. JWT authentication can also reject a bad supplied token on most Public or Missing guard endpoints. Header challenge uses Bearer. Refresh/verify invalid-token exception caveat is documented in their entries; do not treat these examples as a confirmed contract for those overrides.

```json
{"detail":"Authentication credentials were not provided."}
```

```json
{"detail":"Given token not valid for any token type","code":"token_not_valid","messages":[{"token_class":"AccessToken","token_type":"access","message":"Token is invalid or expired"}]}
```

The second object illustrates SimpleJWT's conventional invalid access-token envelope; exact nested messages for the pinned version are **Unconfirmed**. User-not-found/inactive-token authentication failures also belong to this family; project-specific exhaustive code strings are not defined.

### E403 — permission denied

Staff-only framework example:

```json
{"detail":"You do not have permission to perform this action."}
```

Client-user permission message is defined locally:

```json
{"detail":"Only authenticated client users are allowed to access this resource."}
```

Reference-data write permission message:

```json
{"detail":"Only admin users are allowed to perform write operations."}
```

Paid gate message:

```json
{"detail":"Messaging setup is available only after a paid subscription is active. Free users can use the dashboard, but SMS/RCS/WhatsApp activation is disabled until they upgrade."}
```

### E404 — missing object, unavailable route, or invalid page

Scoped detail endpoints return framework 404 when row is missing or outside the user's scope. Active filters may also hide a detail row. Pagination may return 404 for invalid/out-of-range page. Unsupported/disabled paths fall through Django and are not guaranteed JSON. Custom endpoint messages are listed individually.

```json
{"detail":"Not found."}
```

```json
{"detail":"Invalid page."}
```

### E405 / E406 / E415 — framework protocol errors

Only registered methods are business operations. Standard DRF dispatch/content negotiation/parser errors can occur before view code. HEAD normally follows GET and OPTIONS normally returns metadata unless http_method_names excludes them. Token format suffix/Accept mismatches can produce negotiation failures.

405 example:

```json
{"detail":"Method \"PUT\" not allowed."}
```

406 example:

```json
{"detail":"Could not satisfy the request Accept header."}
```

415 example:

```json
{"detail":"Unsupported media type \"text/plain\" in request."}
```

### E500 — unexpected server failures

Uncaught database, provider, model-validation, queue or implementation errors have **Unconfirmed body format**, often Django HTML rather than JSON. Do not assume `{success:false}`. A JSON example cannot truthfully be supplied for an undefined server response. Reference-data list explicitly catches exceptions and returns:

```json
{"success":false,"detail":"<exception string>"}
```

### EP — Sent.dm upstream passthrough

Provider-calling views catch ImproperlyConfigured as 500:

```json
{"success":false,"message":"SENTDM_API_KEY is not configured."}
```

`SENTDM_API_BASE is not configured.` is the other explicit configuration message. SentDMClientError uses provider HTTP status if available, otherwise 400 for network failure, with:

```json
{"success":false,"message":"<upstream message or network exception>","request_id":null,"data":{}}
```

`request_id`: string|null; `data`: upstream JSON|null; message derives from upstream `message`, `error` or response text and is not guaranteed to be a stable string type. Upstream can return any >=400 status, including 401/403/404/409/422/429/5xx; **which statuses/messages actually occur is Unconfirmed**, not a locally defined finite enum. This same body is the example for each passthrough status. Profile create and WhatsApp connect also add `hint:string` describing credential/provider setup checks. Raw provider responses may include `_headers`. Other service ValidationErrors remain unwrapped E400.

### EW401 — webhook authentication

```json
{"success":false,"message":"Invalid webhook signature."}
```

No standalone app 409/422 branch or configured 429 throttle response was found. These must not be hard-coded as local business conflicts merely because a duplicate exists: e.g. duplicate contact and verified signup are 400.

## 3. Endpoints grouped by feature

Every entry includes common-error references from section 2. Request tables refer to the same field definitions as section 4; all fields in referenced schemas are documented there, including nested response objects. None of the Flutter integration targets is currently wired to HTTP.

### Auth

<a id="endpoint-1"></a>

#### POST /api/v1/client/auth/signup/ — Register client and create registration OTP

**URL:** `POST {API_ORIGIN}/api/v1/client/auth/signup/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ClientSignupSerializer](#schema-clientsignupserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `full_name` | string | Required | `—` | max_length=100 |
| `email` | string | Required | `—` | email validation |
| `phone_number` | string | Required | `—` | max_length=30 |
| `city` | string | Required | `—` | max_length=100 |
| `country` | string | Required | `—` | max_length=100 |
| `country_code` | string | Optional | `—` | max_length=10; blank string allowed |

**Request example:**

```json
{
  "full_name": "Alex Johnson",
  "email": "alex@example.com",
  "phone_number": "+15551234567",
  "city": "New York",
  "country": "US"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201 new / 200 existing unverified**. Body: [ClientSignupResponseSerializer](#schema-clientsignupresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Signup OTP sent successfully.",
  "data": {
    "phone_number": "+15551234567",
    "is_new_user": true,
    "user": {
      "id": 1,
      "phone_number": "+15551234567",
      "email": "alex@example.com",
      "full_name": "Alex Johnson",
      "city": "New York",
      "country": "US",
      "country_code": "",
      "timezone": "",
      "profile_picture": null,
      "user_type": "CLIENT",
      "is_phone_verified": false,
      "last_activity_at": null
    }
  }
}
```

**Behavior / pagination / filtering / sorting:** Trims strings; lowercases email. Rejects an already verified phone or email with 400. Existing unverified user is updated; omitted country_code is reset to empty. Creates an OTP but no SMS delivery call exists. SMS consent is not a request field.

**Errors:** E400 (validation; schema rules below); E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "phone_number": [
    "A verified user with this phone number already exists. Please login instead."
  ]
}
```

**Flutter integration:** [`data/repositories/auth_repository_impl.dart`](lib/data/repositories/auth_repository_impl.dart), [`modules/auth/controllers/verification_controller.dart`](lib/modules/auth/controllers/verification_controller.dart), [`modules/auth/views/personal_info_view.dart`](lib/modules/auth/views/personal_info_view.dart)

**Source:** [accounts/views.py::ClientSignupAPIView](accounts/views.py#L61).

<a id="endpoint-2"></a>

#### POST /api/v1/client/auth/send-otp/ — Create login OTP / resend

**URL:** `POST {API_ORIGIN}/api/v1/client/auth/send-otp/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ClientSendOTPSerializer](#schema-clientsendotpserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |

**Request example:**

```json
{
  "phone_number": "+15551234567"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ClientSendOTPResponseSerializer](#schema-clientsendotpresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "OTP sent successfully.",
  "data": {
    "phone_number": "+15551234567",
    "is_new_user": false
  }
}
```

**Behavior / pagination / filtering / sorting:** Creates a user if needed. SMS sending is a TODO. Same endpoint is the integration target for resend; no separate resend route. OTP generation is six digits, expires after 5 minutes, maximum 5 wrong attempts. Prior unused OTPs of the same phone and purpose are deleted; verification does not filter purpose.

**Errors:** E400 (validation; schema rules below); E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`data/repositories/auth_repository_impl.dart`](lib/data/repositories/auth_repository_impl.dart), [`modules/auth/controllers/verification_controller.dart`](lib/modules/auth/controllers/verification_controller.dart), [`modules/auth/views/login_view.dart`](lib/modules/auth/views/login_view.dart)

**Source:** [accounts/views.py::ClientSendOTPAPIView](accounts/views.py#L103).

<a id="endpoint-3"></a>

#### POST /api/v1/client/auth/verify-otp/ — Verify latest unused OTP and issue tokens

**URL:** `POST {API_ORIGIN}/api/v1/client/auth/verify-otp/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ClientVerifyOTPSerializer](#schema-clientverifyotpserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |
| `otp` | string | Required | `—` | max_length=10 |

**Request example:**

```json
{
  "phone_number": "+15551234567",
  "otp": "123456"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ClientVerifyOTPResponseSerializer](#schema-clientverifyotpresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "access": "<access-jwt>",
    "refresh": "<refresh-jwt>",
    "business_profile_exists": false,
    "user": {
      "id": 1,
      "phone_number": "+15551234567",
      "full_name": "Alex Johnson",
      "email": null,
      "city": "New York",
      "country": "US",
      "country_code": "+1",
      "user_type": "CLIENT",
      "is_phone_verified": true
    }
  }
}
```

**Behavior / pagination / filtering / sorting:** Marks phone verified and OTP used. Looks up latest unused OTP by phone across purposes. OTP input is max 10 characters, not a six-digit serializer constraint. Response has business_profile_exists; Flutter currently discards everything except a simulated boolean.

**Errors:** E400 (validation; schema rules below); E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "non_field_errors": [
    "OTP not found."
  ]
}
```

HTTP 400 example:

```json
{
  "non_field_errors": [
    "OTP has expired."
  ]
}
```

HTTP 400 example:

```json
{
  "non_field_errors": [
    "Maximum verification attempts exceeded."
  ]
}
```

HTTP 400 example:

```json
{
  "non_field_errors": [
    "Invalid OTP."
  ]
}
```

**Flutter integration:** [`data/repositories/auth_repository_impl.dart`](lib/data/repositories/auth_repository_impl.dart), [`modules/auth/controllers/verification_controller.dart`](lib/modules/auth/controllers/verification_controller.dart)

**Source:** [accounts/views.py::ClientVerifyOTPAPIView](accounts/views.py#L131).

<a id="endpoint-4"></a>

#### POST /api/v1/auth/token/refresh/ — Rotate refresh token and issue access token

**URL:** `POST {API_ORIGIN}/api/v1/auth/token/refresh/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body and example:** fields and requirements described in behavior below.

```json
{
  "refresh": "<refresh-jwt>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:{access:string, refresh:string}.

**Success example:**

```json
{
  "success": true,
  "message": "Token refreshed successfully.",
  "data": {
    "access": "<new-access-jwt>",
    "refresh": "<new-refresh-jwt>"
  }
}
```

**Behavior / pagination / filtering / sorting:** Body refresh:string required. SimpleJWT TokenRefreshSerializer; both lifetimes 60 days, rotation and blacklist enabled. Persist both returned tokens. This overridden post() does not use TokenViewBase.post() token-error translation; exact invalid-token status/body is Unconfirmed and may escape as an unhandled error, despite schema advertising 401.

**Errors:** E400 (validation; schema rules below); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "refresh": [
    "This field is required."
  ]
}
```

**Flutter integration:** [`data/datasources/api_client.dart`](lib/data/datasources/api_client.dart), [`core/router/auth_guard.dart`](lib/core/router/auth_guard.dart)

**Source:** [accounts/views.py::CustomTokenRefreshView](accounts/views.py#L188).

<a id="endpoint-5"></a>

#### POST /api/v1/auth/token/verify/ — Check JWT validity

**URL:** `POST {API_ORIGIN}/api/v1/auth/token/verify/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body and example:** fields and requirements described in behavior below.

```json
{
  "token": "<jwt>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string.

**Success example:**

```json
{
  "success": true,
  "message": "Token is valid."
}
```

**Behavior / pagination / filtering / sorting:** Body token:string required. SimpleJWT TokenVerifySerializer; see refresh endpoint caveat about overridden exception translation. No JWT bearer authentication performed by the inherited token views.

**Errors:** E400 (validation; schema rules below); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "token": [
    "This field is required."
  ]
}
```

**Flutter integration:** [`data/datasources/api_client.dart`](lib/data/datasources/api_client.dart), [`core/router/auth_guard.dart`](lib/core/router/auth_guard.dart)

**Source:** [accounts/views.py::CustomTokenVerifyView](accounts/views.py#L203).

### User

<a id="endpoint-6"></a>

#### GET /api/v1/me/ — Read own profile and subscription

**URL:** `GET {API_ORIGIN}/api/v1/me/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [CurrentUserResponseSerializer](#schema-currentuserresponseserializer) (runtime overrides below).

**Success example:**

```json
{
  "success": true,
  "message": "User data retrieved successfully.",
  "data": {
    "user": {
      "id": 1,
      "phone_number": "+15551234567",
      "email": null,
      "full_name": "Alex Johnson",
      "city": "New York",
      "country": "US",
      "country_code": "+1",
      "timezone": "America/New_York",
      "profile_picture": null,
      "user_type": "CLIENT",
      "is_phone_verified": false,
      "last_activity_at": null
    },
    "has_active_subscription": false,
    "free_trail_claimed": false,
    "free_trial_session": null
  }
}
```

**Behavior / pagination / filtering / sorting:** Without active subscription, plan_type/expires_at/active_subscription keys are omitted. With active subscription, plan_type and expires_at are ONE-ELEMENT ARRAYS due to trailing commas in view assignments, e.g. "plan_type":["pro"], "expires_at":["2026-11-19T06:00:00Z"]. This disagrees with response serializer. free_trail_claimed is spelled exactly this way and always false in current service; free_trial_session is null. Legacy free_trial_number can be present only on active_subscription.is_free_trial.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart), [`modules/settings/views/my_plan_view.dart`](lib/modules/settings/views/my_plan_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart)

**Source:** [accounts/views.py::CurrentUserAPIView](accounts/views.py#L733).

<a id="endpoint-7"></a>

#### PATCH /api/v1/me/ — Update own profile

**URL:** `PATCH {API_ORIGIN}/api/v1/me/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [CurrentUserSerializer](#schema-currentuserserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `email` | string or null | Optional on PATCH | `—` | blank string allowed; email validation |
| `full_name` | string | Optional on PATCH | `—` | max_length=100; blank string allowed |
| `city` | string | Optional on PATCH | `—` | max_length=100; blank string allowed |
| `country` | string | Optional on PATCH | `—` | max_length=100; blank string allowed |
| `country_code` | string | Optional on PATCH | `—` | max_length=10; blank string allowed |
| `timezone` | string | Optional on PATCH | `—` | max_length=64; blank string allowed |
| `profile_picture` | file on write; URL string on read or null | Optional on PATCH | `—` | storage path: users/profile/; image validation; binary multipart, not base64 JSON |

**Request example:**

```json
{
  "full_name": "Alex Johnson",
  "timezone": "America/New_York"
}
```

**File upload:** Optional profile_picture binary image via multipart/form-data; nullable. JSON for text-only edits. No endpoint-specific image size cap.

**Success:** HTTP **200**. Body: [CurrentUserUpdateResponseSerializer](#schema-currentuserupdateresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "User data updated successfully.",
  "data": {
    "id": 1,
    "phone_number": "+15551234567",
    "email": null,
    "full_name": "Alex Johnson",
    "city": "New York",
    "country": "US",
    "country_code": "+1",
    "timezone": "America/New_York",
    "profile_picture": null,
    "user_type": "CLIENT",
    "is_phone_verified": false,
    "last_activity_at": null
  }
}
```

**Behavior / pagination / filtering / sorting:** All writable fields optional. Phone number, user type and verified status are read-only. Timezone may be empty; otherwise must be valid IANA name. Does not update business name/type; use business-profile separately.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "timezone": [
    "Enter a valid IANA timezone name, for example 'America/New_York', 'America/Chicago', 'Asia/Dhaka', or 'UTC'."
  ]
}
```

**Flutter integration:** [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [accounts/views.py::CurrentUserAPIView](accounts/views.py#L733).

<a id="endpoint-8"></a>

#### DELETE /api/v1/me/ — Delete own account

**URL:** `DELETE {API_ORIGIN}/api/v1/me/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string.

**Success example:**

```json
{
  "success": true,
  "message": "User account deleted successfully."
}
```

**Behavior / pagination / filtering / sorting:** Hard delete via user.delete(); no password, OTP or DELETE confirmation field. Related rows follow model cascade rules. Flutter confirmation text is UI-only.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/delete_account_view.dart`](lib/modules/settings/views/delete_account_view.dart)

**Source:** [accounts/views.py::CurrentUserAPIView](accounts/views.py#L733).

<a id="endpoint-9"></a>

#### POST /api/v1/me/password/change/ — Change existing password

**URL:** `POST {API_ORIGIN}/api/v1/me/password/change/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ChangePasswordSerializer](#schema-changepasswordserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `current_password` | string | Required | `—` | write-only |
| `new_password` | string | Required | `—` | write-only |
| `confirm_new_password` | string | Required | `—` | write-only |

**Request example:**

```json
{
  "current_password": "<current-password>",
  "new_password": "<new-strong-password>",
  "confirm_new_password": "<new-strong-password>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ChangePasswordResponseSerializer](#schema-changepasswordresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Password changed successfully."
}
```

**Behavior / pagination / filtering / sorting:** Checks current password, matching confirmation and Django configured password validators. Updates last_password_changed_at. No explicit JWT revocation. Normal signup/login is OTP-based and does not establish a password; a first-password/reset flow is absent.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "current_password": [
    "Current password is incorrect."
  ]
}
```

HTTP 400 example:

```json
{
  "confirm_new_password": [
    "New password and confirmation do not match."
  ]
}
```

**Flutter integration:** [`modules/settings/controllers/password_controller.dart`](lib/modules/settings/controllers/password_controller.dart), [`modules/settings/views/change_password_view.dart`](lib/modules/settings/views/change_password_view.dart)

**Source:** [accounts/views.py::ChangePasswordAPIView](accounts/views.py#L218).

<a id="endpoint-10"></a>

#### GET /api/v1/me/plan-and-progress/ — Get paid subscription and six-step messaging setup

**URL:** `GET {API_ORIGIN}/api/v1/me/plan-and-progress/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [CurrentUserPlanAndProgressResponseSerializer](#schema-currentuserplanandprogressresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "User plan and Sent.dm setup progress retrieved successfully.",
  "data": {
    "has_active_subscription": false,
    "plan_type": null,
    "expires_at": null,
    "active_subscription": null,
    "organization": null,
    "sentdm_compliance": null,
    "sentdm_profile": null,
    "sentdm_campaign": null,
    "number_assignment_status": "pending",
    "sentdm_number": {
      "assigned": false,
      "phone_number": null,
      "status": "pending",
      "number_assignment_status": "pending",
      "message": "Messaging activation is in progress. Number assignment may take additional time if local inventory is unavailable."
    },
    "whatsapp": {
      "status": "not_connected",
      "source": "none",
      "active": false,
      "phone_number": null,
      "error": "",
      "message": "WhatsApp is optional and can be connected after the Sender Profile is created."
    },
    "messaging_activation": {
      "status": "subscription_required",
      "message": "Messaging activates after a paid subscription is active.",
      "sms_rcs": {
        "number_assigned": false,
        "number_assignment_status": "pending",
        "phone_number": null,
        "profile_status": null,
        "campaign_status": null,
        "active": false
      },
      "whatsapp": {
        "status": "not_connected",
        "source": "none",
        "active": false,
        "phone_number": null,
        "error": "",
        "message": "WhatsApp is optional and can be connected after the Sender Profile is created."
      }
    },
    "progress": {
      "total_steps": 6,
      "completed_steps": 0,
      "percentage": 0,
      "steps": [
        {
          "title": "Subscription Active",
          "completed": false,
          "percentage": 16,
          "description": "Paid messaging unlocks after an active Apple/Google subscription record exists.",
          "key": "subscription",
          "status": "inactive"
        },
        {
          "title": "Business Profile Created",
          "completed": false,
          "percentage": 16,
          "description": "Business profile is required before Sent.dm Sender Profile setup.",
          "key": "business_profile",
          "status": "missing"
        },
        {
          "title": "Compliance Details Added",
          "completed": false,
          "percentage": 16,
          "description": "Complete the business profile before adding Sent.dm compliance details.",
          "key": "sentdm_compliance",
          "status": "missing"
        },
        {
          "title": "Sent.dm Sender Profile Created",
          "completed": false,
          "percentage": 16,
          "description": "Sender Profile is created after paid subscription and complete business compliance details.",
          "key": "sentdm_profile",
          "status": "missing"
        },
        {
          "title": "10DLC Campaign Submitted",
          "completed": false,
          "percentage": 16,
          "description": "Campaign submission uses the business compliance details and usually activates within 1-3 business days after real provider approval.",
          "key": "sentdm_campaign",
          "status": "missing"
        },
        {
          "title": "Sent.dm Number Assigned",
          "completed": false,
          "percentage": 16,
          "description": "A dedicated SMS/RCS number is assigned by Sent.dm after Sender Profile processing.",
          "key": "sentdm_number",
          "status": "pending"
        }
      ]
    }
  }
}
```

**Behavior / pagination / filtering / sorting:** Always returns 200 on normal execution, including no subscription; schema annotation claiming 404 for no paid subscription is stale. Six progress steps: subscription, business profile, compliance, sender profile, campaign, number. Each step percentage=16; aggregate is floor(completed*100/6). Optional WhatsApp is outside six steps. No pagination. Full nested schemas in section 4.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/my_plan_view.dart`](lib/modules/settings/views/my_plan_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart), [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [accounts/views.py::CurrentUserPlanAndProgressAPIView](accounts/views.py#L953).

<a id="endpoint-11"></a>

#### GET /api/v1/me/chesera-number/ — Read assigned SMS/RCS number and QR

**URL:** `GET {API_ORIGIN}/api/v1/me/chesera-number/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [CurrentUserCheseraNumberResponseSerializer](#schema-currentusercheseranumberresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "assigned": false,
    "phone_number": null,
    "status": "pending",
    "number_assignment_status": "pending",
    "message": "Messaging activation is in progress. Number assignment may take additional time if local inventory is unavailable.",
    "provider": "sentdm",
    "profile_id": null,
    "profile_status": null,
    "sms_rcs_active": false,
    "qr_payload": null,
    "qr_code_base64": null
  }
}
```

**Behavior / pagination / filtering / sorting:** Returns pending or needs_attention without number, not 404. Assigned number adds Cache-Control: private, max-age=3600. QR payload sms:<number>; QR image is PNG base64 (data URI behavior documented in schema notes). No number-change or purchase action here.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/my_sms_number_view.dart`](lib/modules/settings/views/my_sms_number_view.dart), [`modules/settings/controllers/auto_capture_controller.dart`](lib/modules/settings/controllers/auto_capture_controller.dart)

**Source:** [accounts/views.py::CurrentUserCheseraNumberAPIView](accounts/views.py#L893).

### Business

<a id="endpoint-12"></a>

#### POST /api/v1/business/profile/setup/ — Create business and default reply settings

**URL:** `POST {API_ORIGIN}/api/v1/business/profile/setup/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [OrganizationSetupSerializer](#schema-organizationsetupserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Required | `—` | max_length=255 |
| `logo` | file on write; URL string on read or null | Optional | `—` | storage path: organizations/logo/; image validation; binary multipart, not base64 JSON |
| `country` | string | Optional | `US` | max_length=2; choices: ['US', 'CA', 'GB', 'AU', 'BD'] |
| `business_type` | integer or null | Optional | `—` | — |
| `industry` | integer or null | Optional | `—` | — |
| `description` | string | Optional | `empty string` | blank string allowed |
| `website` | string | Optional | `empty string` | blank string allowed; URL validation |
| `email` | string | Optional | `empty string` | blank string allowed; email validation |
| `business_hours` | JSON value | Optional | `{}` | — |
| `sentdm_legal_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_tax_id` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_tax_id_type` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_ein_issuing_country` | string | Optional | `US` | max_length=2; blank string allowed |
| `sentdm_entity_type` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_street` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_brand_city` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_brand_state` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_postal_code` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_vertical` | string | Optional | `PROFESSIONAL` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_authorized_rep_title` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_authorized_rep_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_support_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_support_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_privacy_policy_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_terms_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_method` | string | Optional | `empty string` | max_length=40; blank string allowed |
| `sentdm_opt_in_starting_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_form_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_screenshot_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_checkbox_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sms_disclaimer_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_privacy_policy_no_mobile_sharing` | boolean | Optional | `False` | — |
| `sentdm_sms_consent_optional` | boolean | Optional | `False` | — |
| `sentdm_sms_checkbox_not_prefilled` | boolean | Optional | `False` | — |
| `sentdm_marketing_messages_disclosed` | boolean | Optional | `False` | — |
| `sentdm_donation_solicitation_disclosed` | boolean | Optional | `False` | — |
| `sentdm_opt_in_description` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case_us` | string | Optional | `CUSTOMER_CARE` | max_length=60; blank string allowed |
| `sentdm_sample_message_1` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_2` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_3` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_in_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_out_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_help_response_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_expected_daily_volume` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `sentdm_whatsapp_waba_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_phone_number_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_access_token` | string | Optional | `empty string` | blank string allowed; write-only |

**Request example:**

```json
{
  "name": "Example Business",
  "country": "US",
  "description": "Customer support",
  "business_hours": {}
}
```

**File upload:** Optional logo binary ImageField in multipart; fields including business_hours JSON must be encoded appropriately. No JSON base64 or SVG decoder. No per-logo 5 MB rule in backend.

**Success:** HTTP **201**. Body: success:boolean, message:string, data:[OrganizationSetupSerializer](#schema-organizationsetupserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Business profile created successfully.",
  "data": {
    "name": "Example Business",
    "logo": null,
    "country": "US",
    "business_type": null,
    "industry": null,
    "description": "",
    "website": "",
    "email": "alex@example.com",
    "business_hours": {},
    "sentdm_legal_name": "",
    "sentdm_tax_id": "",
    "sentdm_tax_id_type": "",
    "sentdm_ein_issuing_country": "US",
    "sentdm_entity_type": "",
    "sentdm_brand_street": "",
    "sentdm_brand_city": "",
    "sentdm_brand_state": "",
    "sentdm_brand_postal_code": "",
    "sentdm_vertical": "PROFESSIONAL",
    "sentdm_authorized_rep_name": "",
    "sentdm_authorized_rep_title": "",
    "sentdm_authorized_rep_email": "",
    "sentdm_authorized_rep_phone": "",
    "sentdm_support_email": "",
    "sentdm_support_phone": "",
    "sentdm_privacy_policy_url": "",
    "sentdm_terms_url": "",
    "sentdm_opt_in_url": "",
    "sentdm_opt_in_method": "",
    "sentdm_opt_in_starting_url": "",
    "sentdm_opt_in_form_url": "",
    "sentdm_opt_in_screenshot_url": "",
    "sentdm_opt_in_checkbox_text": "",
    "sentdm_sms_disclaimer_text": "",
    "sentdm_privacy_policy_no_mobile_sharing": false,
    "sentdm_sms_consent_optional": false,
    "sentdm_sms_checkbox_not_prefilled": false,
    "sentdm_marketing_messages_disclosed": false,
    "sentdm_donation_solicitation_disclosed": false,
    "sentdm_opt_in_description": "",
    "sentdm_messaging_use_case": "",
    "sentdm_messaging_use_case_us": "CUSTOMER_CARE",
    "sentdm_sample_message_1": "",
    "sentdm_sample_message_2": "",
    "sentdm_sample_message_3": "",
    "sentdm_opt_in_confirmation_message": "",
    "sentdm_opt_out_confirmation_message": "",
    "sentdm_help_response_message": "",
    "sentdm_expected_daily_volume": 0,
    "sentdm_whatsapp_waba_id": "",
    "sentdm_whatsapp_phone_number_id": ""
  }
}
```

**Behavior / pagination / filtering / sorting:** At most one organization per owner. Only name is required by model serializer; readiness imposes additional fields later. Sets onboarding_step=ACCOUNT_CREATED, even after saving profile. Setup response has reference IDs, no organization id. All three WhatsApp credentials must be supplied together or all blank. BaseCreateAPIView wraps validation and any save exception in 400.

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": {
    "non_field_errors": "Business profile already exists."
  }
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [business/views.py::BusinessProfileSetupAPIView](business/views.py#L26).

<a id="endpoint-13"></a>

#### GET /api/v1/me/business-profile/ — Read current business profile and legacy provider metadata

**URL:** `GET {API_ORIGIN}/api/v1/me/business-profile/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:{business_profile:[OrganizationSerializer](#schema-organizationserializer), provider_account?:[ProviderAccountSerializer](#schema-provideraccountserializer), phone_number?:[PhoneNumberSerializer](#schema-phonenumberserializer)}.

**Success example:**

```json
{
  "success": true,
  "data": {
    "business_profile": {
      "id": 1,
      "status": "ACTIVE",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "owner": 1,
      "name": "Example Business",
      "logo": "",
      "country": "US",
      "business_type": null,
      "industry": null,
      "business_registration_identifier": null,
      "business_registration_number": null,
      "description": "",
      "website": "",
      "email": "alex@example.com",
      "business_hours": {},
      "sentdm_legal_name": "",
      "sentdm_tax_id": "",
      "sentdm_tax_id_type": "",
      "sentdm_ein_issuing_country": "US",
      "sentdm_entity_type": "",
      "sentdm_brand_street": "",
      "sentdm_brand_city": "",
      "sentdm_brand_state": "",
      "sentdm_brand_postal_code": "",
      "sentdm_vertical": "PROFESSIONAL",
      "sentdm_authorized_rep_name": "",
      "sentdm_authorized_rep_title": "",
      "sentdm_authorized_rep_email": "",
      "sentdm_authorized_rep_phone": "",
      "sentdm_support_email": "",
      "sentdm_support_phone": "",
      "sentdm_privacy_policy_url": "",
      "sentdm_terms_url": "",
      "sentdm_opt_in_url": "",
      "sentdm_opt_in_method": "",
      "sentdm_opt_in_starting_url": "",
      "sentdm_opt_in_form_url": "",
      "sentdm_opt_in_screenshot_url": "",
      "sentdm_opt_in_checkbox_text": "",
      "sentdm_sms_disclaimer_text": "",
      "sentdm_privacy_policy_no_mobile_sharing": false,
      "sentdm_sms_consent_optional": false,
      "sentdm_sms_checkbox_not_prefilled": false,
      "sentdm_marketing_messages_disclosed": false,
      "sentdm_donation_solicitation_disclosed": false,
      "sentdm_opt_in_description": "",
      "sentdm_messaging_use_case": "",
      "sentdm_messaging_use_case_us": "CUSTOMER_CARE",
      "sentdm_sample_message_1": "",
      "sentdm_sample_message_2": "",
      "sentdm_sample_message_3": "",
      "sentdm_opt_in_confirmation_message": "",
      "sentdm_opt_out_confirmation_message": "",
      "sentdm_help_response_message": "",
      "sentdm_expected_daily_volume": 0,
      "sentdm_whatsapp_waba_id": "",
      "sentdm_whatsapp_phone_number_id": "",
      "is_verified": false,
      "is_demo": false,
      "is_onboarding_completed": false,
      "onboarding_step": "ACCOUNT_CREATED",
      "lead_count": 0,
      "has_phone_number": false,
      "has_business_hours": false,
      "has_sentdm_whatsapp_config": false
    }
  }
}
```

**Behavior / pagination / filtering / sorting:** provider_account appears if related object exists. phone_number branch tests related manager, then serializes .first(); missing-number representation is Unconfirmed (serializer defaults, not guaranteed null). GET may contain legacy provider credentials because ProviderAccountSerializer uses all model fields. business_type and industry return names, not IDs. Success example is a PROJECTION containing business_profile only, not a complete data object. Legacy phone_number serialization is Unconfirmed: LocalVerificationSerializer references nonexistent is_verified, and get_or_create(phone_number=...) omits required organization. A stored phone can therefore break GET with 500; do not integrate legacy metadata until fixed.

**Errors:** E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business profile not found."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [business/views.py::UserBusinessProfileAPIView](business/views.py#L695).

<a id="endpoint-14"></a>

#### PATCH /api/v1/me/business-profile/ — Update current business profile

**URL:** `PATCH {API_ORIGIN}/api/v1/me/business-profile/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [OrganizationSerializer](#schema-organizationserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `status` | string | Optional on PATCH | `ACTIVE` | max_length=20; choices: ['ACTIVE', 'INACTIVE', 'SUSPENDED'] |
| `owner` | integer | Optional on PATCH | `—` | — |
| `name` | string | Optional on PATCH | `—` | max_length=255 |
| `country` | string | Optional on PATCH | `US` | max_length=2; choices: ['US', 'CA', 'GB', 'AU', 'BD'] |
| `business_type` | integer or null | Optional on PATCH | `—` | — |
| `industry` | integer or null | Optional on PATCH | `—` | — |
| `business_registration_identifier` | string or null | Optional on PATCH | `—` | max_length=255; blank string allowed |
| `business_registration_number` | string or null | Optional on PATCH | `—` | max_length=255; blank string allowed |
| `description` | string | Optional on PATCH | `empty string` | blank string allowed |
| `website` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `email` | string | Optional on PATCH | `empty string` | blank string allowed; email validation |
| `business_hours` | JSON value | Optional on PATCH | `{}` | — |
| `sentdm_legal_name` | string | Optional on PATCH | `empty string` | max_length=255; blank string allowed |
| `sentdm_tax_id` | string | Optional on PATCH | `empty string` | max_length=50; blank string allowed |
| `sentdm_tax_id_type` | string | Optional on PATCH | `empty string` | max_length=30; blank string allowed |
| `sentdm_ein_issuing_country` | string | Optional on PATCH | `US` | max_length=2; blank string allowed |
| `sentdm_entity_type` | string | Optional on PATCH | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_street` | string | Optional on PATCH | `empty string` | max_length=255; blank string allowed |
| `sentdm_brand_city` | string | Optional on PATCH | `empty string` | max_length=100; blank string allowed |
| `sentdm_brand_state` | string | Optional on PATCH | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_postal_code` | string | Optional on PATCH | `empty string` | max_length=30; blank string allowed |
| `sentdm_vertical` | string | Optional on PATCH | `PROFESSIONAL` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_name` | string | Optional on PATCH | `empty string` | max_length=255; blank string allowed |
| `sentdm_authorized_rep_title` | string | Optional on PATCH | `empty string` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_email` | string | Optional on PATCH | `empty string` | blank string allowed; email validation |
| `sentdm_authorized_rep_phone` | string | Optional on PATCH | `empty string` | max_length=30; blank string allowed |
| `sentdm_support_email` | string | Optional on PATCH | `empty string` | blank string allowed; email validation |
| `sentdm_support_phone` | string | Optional on PATCH | `empty string` | max_length=30; blank string allowed |
| `sentdm_privacy_policy_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_terms_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_method` | string | Optional on PATCH | `empty string` | max_length=40; blank string allowed |
| `sentdm_opt_in_starting_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_form_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_screenshot_url` | string | Optional on PATCH | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_checkbox_text` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_sms_disclaimer_text` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_privacy_policy_no_mobile_sharing` | boolean | Optional on PATCH | `False` | — |
| `sentdm_sms_consent_optional` | boolean | Optional on PATCH | `False` | — |
| `sentdm_sms_checkbox_not_prefilled` | boolean | Optional on PATCH | `False` | — |
| `sentdm_marketing_messages_disclosed` | boolean | Optional on PATCH | `False` | — |
| `sentdm_donation_solicitation_disclosed` | boolean | Optional on PATCH | `False` | — |
| `sentdm_opt_in_description` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_messaging_use_case` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_messaging_use_case_us` | string | Optional on PATCH | `CUSTOMER_CARE` | max_length=60; blank string allowed |
| `sentdm_sample_message_1` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_sample_message_2` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_sample_message_3` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_opt_in_confirmation_message` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_opt_out_confirmation_message` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_help_response_message` | string | Optional on PATCH | `empty string` | blank string allowed |
| `sentdm_expected_daily_volume` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `sentdm_whatsapp_waba_id` | string | Optional on PATCH | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_phone_number_id` | string | Optional on PATCH | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_access_token` | string | Optional on PATCH | `empty string` | blank string allowed; write-only |
| `is_verified` | boolean | Optional on PATCH | `False` | — |
| `is_demo` | boolean | Optional on PATCH | `False` | — |
| `is_onboarding_completed` | boolean | Optional on PATCH | `False` | — |
| `onboarding_step` | string | Optional on PATCH | `ACCOUNT_CREATED` | max_length=50; choices: ['ACCOUNT_CREATED', 'PROFILE_COMPLETED', 'NUMBER_ASSIGNED', 'AI_CONFIGURED', 'COMPLETED'] |

**Request example:**

```json
{
  "name": "Example Business",
  "country": "US",
  "sentdm_legal_name": "Example Business LLC"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:[OrganizationSerializer](#schema-organizationserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Business profile updated successfully.",
  "data": {
    "id": 1,
    "status": "ACTIVE",
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z",
    "owner": 1,
    "name": "Example Business",
    "logo": "",
    "country": "US",
    "business_type": null,
    "industry": null,
    "business_registration_identifier": null,
    "business_registration_number": null,
    "description": "",
    "website": "",
    "email": "alex@example.com",
    "business_hours": {},
    "sentdm_legal_name": "",
    "sentdm_tax_id": "",
    "sentdm_tax_id_type": "",
    "sentdm_ein_issuing_country": "US",
    "sentdm_entity_type": "",
    "sentdm_brand_street": "",
    "sentdm_brand_city": "",
    "sentdm_brand_state": "",
    "sentdm_brand_postal_code": "",
    "sentdm_vertical": "PROFESSIONAL",
    "sentdm_authorized_rep_name": "",
    "sentdm_authorized_rep_title": "",
    "sentdm_authorized_rep_email": "",
    "sentdm_authorized_rep_phone": "",
    "sentdm_support_email": "",
    "sentdm_support_phone": "",
    "sentdm_privacy_policy_url": "",
    "sentdm_terms_url": "",
    "sentdm_opt_in_url": "",
    "sentdm_opt_in_method": "",
    "sentdm_opt_in_starting_url": "",
    "sentdm_opt_in_form_url": "",
    "sentdm_opt_in_screenshot_url": "",
    "sentdm_opt_in_checkbox_text": "",
    "sentdm_sms_disclaimer_text": "",
    "sentdm_privacy_policy_no_mobile_sharing": false,
    "sentdm_sms_consent_optional": false,
    "sentdm_sms_checkbox_not_prefilled": false,
    "sentdm_marketing_messages_disclosed": false,
    "sentdm_donation_solicitation_disclosed": false,
    "sentdm_opt_in_description": "",
    "sentdm_messaging_use_case": "",
    "sentdm_messaging_use_case_us": "CUSTOMER_CARE",
    "sentdm_sample_message_1": "",
    "sentdm_sample_message_2": "",
    "sentdm_sample_message_3": "",
    "sentdm_opt_in_confirmation_message": "",
    "sentdm_opt_out_confirmation_message": "",
    "sentdm_help_response_message": "",
    "sentdm_expected_daily_volume": 0,
    "sentdm_whatsapp_waba_id": "",
    "sentdm_whatsapp_phone_number_id": "",
    "is_verified": false,
    "is_demo": false,
    "is_onboarding_completed": false,
    "onboarding_step": "ACCOUNT_CREATED",
    "lead_count": 0,
    "has_phone_number": false,
    "has_business_hours": false,
    "has_sentdm_whatsapp_config": false
  }
}
```

**Behavior / pagination / filtering / sorting:** Serializer uses all model fields, including owner/status/onboarding flags; no explicit write restriction on those fields. Declared logo is a SerializerMethodField and therefore read-only on this endpoint. Reference inputs business_type/industry are integer IDs despite names on output. Model full_clean() is called during save; unhandled Django ValidationError or provider-sync failures can become 500. If legacy provider exists, PATCH still calls TwilioService.update_subaccount.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business profile not found."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [business/views.py::UserBusinessProfileAPIView](business/views.py#L695).

<a id="endpoint-15"></a>

#### GET /api/v1/me/onboarding-status/ — Read stored business onboarding step

**URL:** `GET {API_ORIGIN}/api/v1/me/onboarding-status/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [BusinessOnboardingStatusResponseSerializer](#schema-businessonboardingstatusresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "onboarding_step": "ACCOUNT_CREATED"
  }
}
```

**Behavior / pagination / filtering / sorting:** No pagination, filtering or sorting applies.

**Errors:** E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business profile not found."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/auth/controllers/verification_controller.dart`](lib/modules/auth/controllers/verification_controller.dart)

**Source:** [business/views.py::UserBusinessOnboardingAPIView](business/views.py#L745).

<a id="endpoint-16"></a>

#### GET /api/v1/me/business-settings/ — Read reply settings

**URL:** `GET {API_ORIGIN}/api/v1/me/business-settings/`. **Authentication:** Missing guard. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[UpdateBusinessSettingSerializer](#schema-updatebusinesssettingserializer); PATCH also message:string.

**Success example:**

```json
{
  "success": true,
  "data": {
    "reply_tone": "professional",
    "auto_reply_enabled": true,
    "reply_speed": 0,
    "auto_follow_up": true,
    "auto_welcome_message_enabled": false
  }
}
```

**Behavior / pagination / filtering / sorting:** No permission_classes and no global DEFAULT_PERMISSION_CLASSES: JWT parsing is configured but authentication is NOT required by permissions. Code needs request.user to be a real user; anonymous execution can fail with an unhandled exception. Integrate with bearer JWT regardless. reply_speed is nonnegative integer; units are Unconfirmed, no active runtime use found. Saving global auto_reply_enabled/auto_follow_up does not demonstrate enforcement by Sent.dm execution. auto_welcome_message_enabled is saved but automatic contact welcome enqueue is disabled.

**Errors:** E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business setting not found."
}
```

**Flutter integration:** [`modules/settings/controllers/settings_controller.dart`](lib/modules/settings/controllers/settings_controller.dart), [`modules/settings/views/ai_settings_view.dart`](lib/modules/settings/views/ai_settings_view.dart)

**Source:** [business/views.py::UserBusinessSettingAPIView](business/views.py#L763).

<a id="endpoint-17"></a>

#### PATCH /api/v1/me/business-settings/ — Update reply settings

**URL:** `PATCH {API_ORIGIN}/api/v1/me/business-settings/`. **Authentication:** Missing guard. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [UpdateBusinessSettingSerializer](#schema-updatebusinesssettingserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `reply_tone` | string | Optional on PATCH | `friendly` | max_length=50; choices: ['professional', 'friendly', 'casual'] |
| `auto_reply_enabled` | boolean | Optional on PATCH | `True` | — |
| `reply_speed` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `auto_follow_up` | boolean | Optional on PATCH | `True` | — |
| `auto_welcome_message_enabled` | boolean | Optional on PATCH | `False` | — |

**Request example:**

```json
{
  "auto_reply_enabled": true,
  "reply_tone": "friendly",
  "reply_speed": 0,
  "auto_follow_up": true
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[UpdateBusinessSettingSerializer](#schema-updatebusinesssettingserializer); PATCH also message:string.

**Success example:**

```json
{
  "success": true,
  "message": "Business settings updated successfully.",
  "data": {
    "reply_tone": "professional",
    "auto_reply_enabled": true,
    "reply_speed": 0,
    "auto_follow_up": true,
    "auto_welcome_message_enabled": false
  }
}
```

**Behavior / pagination / filtering / sorting:** No permission_classes and no global DEFAULT_PERMISSION_CLASSES: JWT parsing is configured but authentication is NOT required by permissions. Code needs request.user to be a real user; anonymous execution can fail with an unhandled exception. Integrate with bearer JWT regardless. reply_speed is nonnegative integer; units are Unconfirmed, no active runtime use found. Saving global auto_reply_enabled/auto_follow_up does not demonstrate enforcement by Sent.dm execution. auto_welcome_message_enabled is saved but automatic contact welcome enqueue is disabled.

**Errors:** E400 (validation; schema rules below); E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business setting not found."
}
```

**Flutter integration:** [`modules/settings/controllers/settings_controller.dart`](lib/modules/settings/controllers/settings_controller.dart), [`modules/settings/views/ai_settings_view.dart`](lib/modules/settings/views/ai_settings_view.dart)

**Source:** [business/views.py::UserBusinessSettingAPIView](business/views.py#L763).

<a id="endpoint-18"></a>

#### GET /api/v1/me/notification-settings/current/ — Read or create own notification preferences

**URL:** `GET {API_ORIGIN}/api/v1/me/notification-settings/current/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[UserNotificationSettingsSerializer](#schema-usernotificationsettingsserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "all_notification": true,
    "push_notification_enabled": true,
    "email_alert_enabled": true,
    "sms_alert_enabled": false,
    "instant_lead_alert": true,
    "weekly_performance_report": true
  }
}
```

**Behavior / pagination / filtering / sorting:** No generic list/detail/CRUD routes: only three custom actions. Accesses request.user.organization directly; no organization can raise unhandled RelatedObjectDoesNotExist (500), before fallback intended in source.

**Errors:** E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/controllers/notifications_pref_controller.dart`](lib/modules/settings/controllers/notifications_pref_controller.dart), [`modules/settings/views/notification_prefs_view.dart`](lib/modules/settings/views/notification_prefs_view.dart)

**Source:** [business/views.py::UserNotificationSettingsViewSet](business/views.py#L796).

<a id="endpoint-19"></a>

#### PATCH /api/v1/me/notification-settings/all-notification/ — Set every notification switch

**URL:** `PATCH {API_ORIGIN}/api/v1/me/notification-settings/all-notification/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [UserNotificationSettingsSerializer](#schema-usernotificationsettingsserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `all_notification` | boolean | Optional | `True` | — |
| `push_notification_enabled` | boolean | Optional | `True` | — |
| `email_alert_enabled` | boolean | Optional | `True` | — |
| `sms_alert_enabled` | boolean | Optional | `False` | — |
| `instant_lead_alert` | boolean | Optional | `True` | — |
| `weekly_performance_report` | boolean | Optional | `True` | — |

**Request example:**

```json
{
  "all_notification": true
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:[UserNotificationSettingsSerializer](#schema-usernotificationsettingsserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Notification settings updated.",
  "data": {
    "id": 1,
    "all_notification": true,
    "push_notification_enabled": true,
    "email_alert_enabled": true,
    "sms_alert_enabled": true,
    "instant_lead_alert": true,
    "weekly_performance_report": true
  }
}
```

**Behavior / pagination / filtering / sorting:** Send all_notification:boolean; it is operationally required even though serializer marks it optional due to model default. All five other switches are overwritten with that value. Missing all_notification resolves to None and can cause database 500. Same missing-organization issue as current.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/controllers/notifications_pref_controller.dart`](lib/modules/settings/controllers/notifications_pref_controller.dart), [`modules/settings/views/notification_prefs_view.dart`](lib/modules/settings/views/notification_prefs_view.dart), [`modules/settings/controllers/settings_controller.dart`](lib/modules/settings/controllers/settings_controller.dart)

**Source:** [business/views.py::UserNotificationSettingsViewSet](business/views.py#L796).

<a id="endpoint-20"></a>

#### PATCH /api/v1/me/notification-settings/toggle/ — Set one notification preference

**URL:** `PATCH {API_ORIGIN}/api/v1/me/notification-settings/toggle/`. **Authentication:** Client JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [NotificationToggleSerializer](#schema-notificationtoggleserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `field` | string | Required | `—` | choices: ('push_notification_enabled', 'email_alert_enabled', 'sms_alert_enabled', 'instant_lead_alert', 'weekly_performance_report') |
| `value` | boolean | Required | `—` | — |

**Request example:**

```json
{
  "field": "push_notification_enabled",
  "value": true
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:[UserNotificationSettingsSerializer](#schema-usernotificationsettingsserializer).

**Success example:**

```json
{
  "success": true,
  "message": "push_notification_enabled updated successfully.",
  "data": {
    "id": 1,
    "all_notification": true,
    "push_notification_enabled": true,
    "email_alert_enabled": true,
    "sms_alert_enabled": false,
    "instant_lead_alert": true,
    "weekly_performance_report": true
  }
}
```

**Behavior / pagination / filtering / sorting:** field must be push_notification_enabled, email_alert_enabled, sms_alert_enabled, instant_lead_alert or weekly_performance_report. Recomputes all_notification as AND of these flags. Same missing-organization issue as current.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Client JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/controllers/notifications_pref_controller.dart`](lib/modules/settings/controllers/notifications_pref_controller.dart), [`modules/settings/views/notification_prefs_view.dart`](lib/modules/settings/views/notification_prefs_view.dart)

**Source:** [business/views.py::UserNotificationSettingsViewSet](business/views.py#L796).

### Contacts

<a id="endpoint-21"></a>

#### GET /api/v1/contacts/ — List saved contacts

**URL:** `GET {API_ORIGIN}/api/v1/contacts/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page. |
| `page_size` | integer | Optional | 50 | Maximum 200. |
| `search` | string | Optional | absent | Case-insensitive full_name, contact_number, phone_number, email or business_name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ContactPaginatedResponseSerializer](#schema-contactpaginatedresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** Own organization only. No organization returns empty list. Ordered full_name ascending then created_at descending. No sort parameter.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/contacts/controllers/contacts_list_controller.dart`](lib/modules/contacts/controllers/contacts_list_controller.dart), [`modules/contacts/controllers/contact_form_controller.dart`](lib/modules/contacts/controllers/contact_form_controller.dart), [`modules/contacts/controllers/edit_contact_controller.dart`](lib/modules/contacts/controllers/edit_contact_controller.dart), [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

<a id="endpoint-22"></a>

#### POST /api/v1/contacts/ — Save address-book contact

**URL:** `POST {API_ORIGIN}/api/v1/contacts/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ContactSerializer](#schema-contactserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `full_name` | string | Optional | `—` | max_length=100; blank string allowed |
| `country_code` | string | Optional | `—` | max_length=10; blank string allowed |
| `phone_number` | string | Required | `—` | max_length=30 |
| `email` | string | Optional | `—` | blank string allowed; email validation |
| `business_name` | string | Optional | `—` | max_length=255; blank string allowed |
| `notes` | string | Optional | `—` | blank string allowed |

**Request example:**

```json
{
  "full_name": "Alex Johnson",
  "country_code": "+1",
  "phone_number": "5551234567",
  "email": "alex@example.com",
  "business_name": "Example LLC",
  "notes": "Requested a callback"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: [ContactSerializer](#schema-contactserializer).

**Success example:**

```json
{
  "id": 1,
  "full_name": "Alex Johnson",
  "country_code": "+1",
  "phone_number": "+15551234567",
  "contact_number": "+15551234567",
  "email": "alex@example.com",
  "business_name": "",
  "notes": "",
  "source": "manual",
  "is_lead": false,
  "lead_id": 0,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Only phone_number required. Normalize spaces/hyphens; prepend country_code and strip leading zeros only if phone lacks +. Unique normalized contact_number per organization. Creates source=manual. Does NOT create a lead or enqueue welcome even when enabled.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "organization": "Create your business profile before using CRM."
}
```

HTTP 400 example:

```json
{
  "phone_number": "This contact already exists."
}
```

**Flutter integration:** [`modules/contacts/controllers/contacts_list_controller.dart`](lib/modules/contacts/controllers/contacts_list_controller.dart), [`modules/contacts/controllers/contact_form_controller.dart`](lib/modules/contacts/controllers/contact_form_controller.dart), [`modules/contacts/controllers/edit_contact_controller.dart`](lib/modules/contacts/controllers/edit_contact_controller.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

<a id="endpoint-23"></a>

#### GET /api/v1/contacts/{pk}/ — Read contact

**URL:** `GET {API_ORIGIN}/api/v1/contacts/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `search` | string | Optional | absent | Optional case-insensitive name, number, email or business-name filter; can make an otherwise existing detail object return 404. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ContactSerializer](#schema-contactserializer).

**Success example:**

```json
{
  "id": 1,
  "full_name": "Alex Johnson",
  "country_code": "+1",
  "phone_number": "+15551234567",
  "contact_number": "+15551234567",
  "email": "alex@example.com",
  "business_name": "",
  "notes": "",
  "source": "manual",
  "is_lead": false,
  "lead_id": 0,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk: integer contact ID, scoped to own organization. Search filtering also affects detail lookup. PUT is not allowed. Deleting contact sets lead.contact to null; it does not delete the linked lead.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/contacts/controllers/contacts_list_controller.dart`](lib/modules/contacts/controllers/contacts_list_controller.dart), [`modules/contacts/controllers/contact_form_controller.dart`](lib/modules/contacts/controllers/contact_form_controller.dart), [`modules/contacts/controllers/edit_contact_controller.dart`](lib/modules/contacts/controllers/edit_contact_controller.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

<a id="endpoint-24"></a>

#### PATCH /api/v1/contacts/{pk}/ — Update contact

**URL:** `PATCH {API_ORIGIN}/api/v1/contacts/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `search` | string | Optional | absent | Optional case-insensitive name, number, email or business-name filter; can make an otherwise existing detail object return 404. |

**Request body:** [ContactSerializer](#schema-contactserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `full_name` | string | Optional on PATCH | `—` | max_length=100; blank string allowed |
| `country_code` | string | Optional on PATCH | `—` | max_length=10; blank string allowed |
| `phone_number` | string | Optional on PATCH | `—` | max_length=30 |
| `email` | string | Optional on PATCH | `—` | blank string allowed; email validation |
| `business_name` | string | Optional on PATCH | `—` | max_length=255; blank string allowed |
| `notes` | string | Optional on PATCH | `—` | blank string allowed |

**Request example:**

```json
{
  "notes": "Call next week"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [ContactSerializer](#schema-contactserializer).

**Success example:**

```json
{
  "id": 1,
  "full_name": "Alex Johnson",
  "country_code": "+1",
  "phone_number": "+15551234567",
  "contact_number": "+15551234567",
  "email": "alex@example.com",
  "business_name": "",
  "notes": "",
  "source": "manual",
  "is_lead": false,
  "lead_id": 0,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk: integer contact ID, scoped to own organization. Search filtering also affects detail lookup. PUT is not allowed. Deleting contact sets lead.contact to null; it does not delete the linked lead.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

HTTP 400 example:

```json
{
  "phone_number": "This contact already exists."
}
```

**Flutter integration:** [`modules/contacts/controllers/contacts_list_controller.dart`](lib/modules/contacts/controllers/contacts_list_controller.dart), [`modules/contacts/controllers/contact_form_controller.dart`](lib/modules/contacts/controllers/contact_form_controller.dart), [`modules/contacts/controllers/edit_contact_controller.dart`](lib/modules/contacts/controllers/edit_contact_controller.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

<a id="endpoint-25"></a>

#### DELETE /api/v1/contacts/{pk}/ — Delete contact

**URL:** `DELETE {API_ORIGIN}/api/v1/contacts/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `search` | string | Optional | absent | Optional case-insensitive name, number, email or business-name filter; can make an otherwise existing detail object return 404. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **204**. Body: No body.

204 has an empty response body; no JSON is returned.

**Behavior / pagination / filtering / sorting:** pk: integer contact ID, scoped to own organization. Search filtering also affects detail lookup. PUT is not allowed. Deleting contact sets lead.contact to null; it does not delete the linked lead.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/contacts/controllers/contacts_list_controller.dart`](lib/modules/contacts/controllers/contacts_list_controller.dart), [`modules/contacts/controllers/contact_form_controller.dart`](lib/modules/contacts/controllers/contact_form_controller.dart), [`modules/contacts/controllers/edit_contact_controller.dart`](lib/modules/contacts/controllers/edit_contact_controller.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

<a id="endpoint-26"></a>

#### POST /api/v1/contacts/upload-csv/ — Bulk import contacts with row-level duplicate report

**URL:** `POST {API_ORIGIN}/api/v1/contacts/upload-csv/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [ContactCSVUploadSerializer](#schema-contactcsvuploadserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `file` | file on write; URL string on read | Required | `—` | — |

**Multipart example (field-value description; file value denotes binary, not a literal JSON upload):**

```json
{
  "file": "<binary-file>"
}
```

**File upload:** Required multipart field file (binary CSV). MultiPartParser/FormParser only. No extension, row count or file-size validator specific to this endpoint. Example file contents: full_name,phone_number,country_code followed by Alex,5551234567,+1.

**Success:** HTTP **200**. Body: [ContactCSVUploadResponseSerializer](#schema-contactcsvuploadresponseserializer).

**Success example:**

```json
{
  "created_count": 1,
  "duplicate_count": 1,
  "error_count": 1,
  "duplicates": [
    {
      "row": 3,
      "full_name": "Alex",
      "country_code": "+1",
      "phone_number": "5551234567",
      "contact_number": "+15551234567",
      "email": "",
      "business_name": "",
      "reason": "Duplicate in uploaded CSV."
    }
  ],
  "errors": [
    {
      "row": 4,
      "reason": "phone_number is required."
    }
  ],
  "created": [
    {
      "id": 1,
      "full_name": "Alex",
      "contact_number": "+15551234567"
    }
  ]
}
```

**Behavior / pagination / filtering / sorting:** UTF-8 or UTF-8 BOM; header required. Case-insensitive stripped column aliases: full_name/name/contact_name; phone_number/contact_number/phone/mobile/number; country_code/country code/dial_code; email/email_address; business_name/company/company_name; notes/note. Rows numbered from 2. Duplicates within file or existing organization are always skipped. No mapping/skipDuplicates/startAiAutoReply request fields. Row writes are not wrapped in one transaction; partial success is 200. Rows use model.create directly rather than ContactSerializer validation.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "organization": "Create your business profile before using CRM."
}
```

HTTP 400 example:

```json
{
  "file": "Upload a valid UTF-8 CSV file."
}
```

HTTP 400 example:

```json
{
  "file": "CSV file must include a header row."
}
```

**Flutter integration:** [`modules/contacts/controllers/import_contacts_controller.dart`](lib/modules/contacts/controllers/import_contacts_controller.dart), [`modules/contacts/views/import_contacts_view.dart`](lib/modules/contacts/views/import_contacts_view.dart)

**Source:** [crm/views.py::ContactViewSet](crm/views.py#L106).

### Leads and inbox

<a id="endpoint-27"></a>

#### GET /api/v1/leads/ — List pipeline leads with stage counts

**URL:** `GET {API_ORIGIN}/api/v1/leads/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadListResponseSerializer](#schema-leadlistresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "hot_count": 0,
  "warm_count": 0,
  "cold_count": 0,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** Own organization only; empty if none. Ordered -last_message_at, -created_at. Counts hot_count/warm_count/cold_count ignore stage filter but honor search/source. No create/delete/PUT routes.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart), [`modules/home/widgets/recent_leads_section.dart`](lib/modules/home/widgets/recent_leads_section.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

<a id="endpoint-28"></a>

#### GET /api/v1/leads/{pk}/ — Read lead details, metrics, activities and complete conversation

**URL:** `GET {API_ORIGIN}/api/v1/leads/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadDetailSerializer](#schema-leaddetailserializer).

**Success example:**

```json
{
  "id": 1,
  "contact": null,
  "full_name": "Alex Johnson",
  "contact_number": "+15551234567",
  "email": "alex@example.com",
  "business_name": "",
  "notes": "",
  "source": "manual",
  "stage": "cold",
  "score": 0,
  "score_percentage": 0,
  "days_in_pipeline": 0,
  "total_messages": 0,
  "inbound_message_count": 0,
  "outbound_message_count": 0,
  "response_rate": 0,
  "ai_enabled": true,
  "is_opted_out": false,
  "last_message_at": null,
  "last_activity_time_ago": "",
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z",
  "summary": "",
  "metadata": {},
  "activities": [],
  "conversation": []
}
```

**Behavior / pagination / filtering / sorting:** pk: integer lead ID. Filter query also restricts object lookup. Despite compact description in another endpoint, detail serializes ALL messages ascending created_at and activities descending created_at, unpaginated. Use conversation endpoint for pagination.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

<a id="endpoint-29"></a>

#### PATCH /api/v1/leads/{pk}/ — Update stage, score and explicitly declared business-name alias

**URL:** `PATCH {API_ORIGIN}/api/v1/leads/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** [LeadSerializer](#schema-leadserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `business_name` | string | Optional on PATCH | `—` | blank string allowed; model source: company |
| `stage` | string | Optional on PATCH | `cold` | max_length=20; choices: ['cold', 'warm', 'hot', 'new', 'contacted', 'qualified', 'converted', 'lost'] |
| `score` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "stage": "warm",
  "score": 75
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadSerializer](#schema-leadserializer).

**Success example:**

```json
{
  "id": 1,
  "contact": null,
  "full_name": "Alex Johnson",
  "contact_number": "+15551234567",
  "email": "alex@example.com",
  "business_name": "",
  "notes": "",
  "source": "manual",
  "stage": "cold",
  "score": 0,
  "score_percentage": 0,
  "days_in_pipeline": 0,
  "total_messages": 0,
  "inbound_message_count": 0,
  "outbound_message_count": 0,
  "response_rate": 0,
  "ai_enabled": true,
  "is_opted_out": false,
  "last_message_at": null,
  "last_activity_time_ago": "",
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk: integer lead ID. Writable stage and score; business_name is explicitly declared CharField(source="company", required=False, allow_blank=True) without read_only=True, so it remains writable despite appearing in Meta.read_only_fields. Other profile fields, notes and ai_enabled are read-only. Stage change appends LeadActivity automatically. score model is PositiveSmallIntegerField, no explicit 0..100 validator; displayed score_percentage clamps to 0..100.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

<a id="endpoint-30"></a>

#### GET /api/v1/leads/inbox/ — List one inbox row per lead having messages

**URL:** `GET {API_ORIGIN}/api/v1/leads/inbox/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadInboxPaginatedResponseSerializer](#schema-leadinboxpaginatedresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** Requires organization (unlike normal list). ID is LEAD ID, not conversation ID. Latest message nested as last_message; unread_messages sums distinct unread counter values across conversations. Ordered -last_message_at, -created_at. No unread/archived filter or mark-read action.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "organization": "Create your business profile before using CRM."
}
```

**Flutter integration:** [`data/repositories/messages_repository_impl.dart`](lib/data/repositories/messages_repository_impl.dart), [`modules/messages/controllers/conversation_list_controller.dart`](lib/modules/messages/controllers/conversation_list_controller.dart), [`modules/messages/controllers/chat_controller.dart`](lib/modules/messages/controllers/chat_controller.dart), [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

<a id="endpoint-31"></a>

#### GET /api/v1/leads/{pk}/conversation/ — Read paginated lead message history

**URL:** `GET {API_ORIGIN}/api/v1/leads/{pk}/conversation/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadMessagePaginatedResponseSerializer](#schema-leadmessagepaginatedresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** pk: LEAD ID, not conversation ID. All communications.Message rows for lead, oldest first. Reading does not reset unread_messages. LF filters affect lead lookup even though schema only advertises pagination.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`data/repositories/messages_repository_impl.dart`](lib/data/repositories/messages_repository_impl.dart), [`modules/messages/controllers/conversation_list_controller.dart`](lib/modules/messages/controllers/conversation_list_controller.dart), [`modules/messages/controllers/chat_controller.dart`](lib/modules/messages/controllers/chat_controller.dart), [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart), [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

<a id="endpoint-32"></a>

#### GET /api/v1/leads/stats/ — Read lead totals

**URL:** `GET {API_ORIGIN}/api/v1/leads/stats/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `stage` | string | Optional | absent | hot; warm includes qualified; cold includes new/contacted; any other value is matched literally. |
| `source` | string | Optional | absent | manual, csv_upload, auto_capture, sentdm; exact match after lowercasing. |
| `search` | string | Optional | absent | Case-insensitive name, phone, email, company or contact business name. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [LeadStatsSerializer](#schema-leadstatsserializer).

**Success example:**

```json
{
  "total": 0,
  "hot": 0,
  "warm": 0,
  "cold": 0,
  "opted_out": 0
}
```

**Behavior / pagination / filtering / sorting:** Honors stage/source/search. Groups same as leads list. converted/lost counted in total but not hot/warm/cold. No organization returns zero counts. No pagination.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/home/widgets/stats_row.dart`](lib/modules/home/widgets/stats_row.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart)

**Source:** [crm/views.py::LeadViewSet](crm/views.py#L251).

### AI and welcome messages

<a id="endpoint-33"></a>

#### POST /api/v1/ai/messages/structure/ — Rewrite a draft with requested tone

**URL:** `POST {API_ORIGIN}/api/v1/ai/messages/structure/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [StructuredMessageRequestSerializer](#schema-structuredmessagerequestserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `tone` | string | Required | `—` | max_length=50 |
| `msg` | string | Required | `—` | — |

**Request example:**

```json
{
  "tone": "friendly",
  "msg": "Please call us"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [StructuredMessageAPIResponseSerializer](#schema-structuredmessageapiresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "tone": "friendly",
    "structured_msg": "Please call us."
  }
}
```

**Behavior / pagination / filtering / sorting:** tone trimmed/lowercased max 50, not restricted to three preset tones. msg nonempty string. Stateless: no database mutation, no message send. Provider errors are swallowed; returns normalized input with punctuation as 200 fallback.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart)

**Source:** [ai/views.py::StructuredMessageAPIView](ai/views.py#L14).

<a id="endpoint-34"></a>

#### GET /api/v1/welcome-message/ — Read backend-owned welcome presets and current selection

**URL:** `GET {API_ORIGIN}/api/v1/welcome-message/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `template` | string | Optional | absent | professional, friendly or casual; case-insensitive GET. Omitted/blank returns all. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [WelcomeMessagePresetResponseSerializer](#schema-welcomemessagepresetresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "templates": [
      {
        "key": "professional",
        "label": "Professional",
        "subject": "Professional Welcome Message",
        "message": "Hello [Name], this is [Business Name]. Thank you for contacting us. Please share what you need help with, and we will guide you from here. Reply STOP to opt out.",
        "tone": "Polished, respectful, and business-focused."
      },
      {
        "key": "friendly",
        "label": "Friendly",
        "subject": "Friendly Welcome Message",
        "message": "Hi [Name], thanks for reaching out to [Business Name]. We are happy to help. Tell us a little more about what you are looking for. Reply STOP to opt out.",
        "tone": "Warm, approachable, and helpful."
      },
      {
        "key": "casual",
        "label": "Casual",
        "subject": "Casual Welcome Message",
        "message": "Hey [Name], you reached [Business Name]. Thanks for the message. What can we help you with today? Reply STOP to opt out.",
        "tone": "Relaxed, direct, and conversational."
      }
    ],
    "selected": null
  }
}
```

**Behavior / pagination / filtering / sorting:** Without organization selected=null. Single-template variant data={template:WelcomeTemplatePresetSerializer, selected:WelcomeMessageTemplateSerializer|null}. Stored legacy templates return template="custom_legacy".

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "template": "Choose one of: professional, friendly, casual."
}
```

**Flutter integration:** [`modules/settings/controllers/auto_capture_controller.dart`](lib/modules/settings/controllers/auto_capture_controller.dart), [`modules/settings/views/welcome_message_edit_view.dart`](lib/modules/settings/views/welcome_message_edit_view.dart)

**Source:** [communications/views.py::WelcomeMessagePresetAPIView](communications/views.py#L34).

<a id="endpoint-35"></a>

#### PUT /api/v1/welcome-message/ — Select welcome-message preset

**URL:** `PUT {API_ORIGIN}/api/v1/welcome-message/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [WelcomeMessageSelectionSerializer](#schema-welcomemessageselectionserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `template` | string | Required | `—` | choices: ['professional', 'friendly', 'casual'] |

**Request example:**

```json
{
  "template": "friendly"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [WelcomeMessageSelectionResponseSerializer](#schema-welcomemessageselectionresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Welcome message template selected successfully.",
  "data": {
    "id": 1,
    "template": "friendly",
    "subject": "Friendly Welcome Message",
    "message": "Hi [Name], thanks for reaching out to [Business Name]. We are happy to help. Tell us a little more about what you are looking for. Reply STOP to opt out.",
    "is_active": true,
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z"
  }
}
```

**Behavior / pagination / filtering / sorting:** template required even on PATCH; exact lowercase choice. No free-form message accepted. No request to send welcome. Auto contact welcome is disabled independently of saved selection.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "organization": "Create your business profile before selecting a welcome message."
}
```

**Flutter integration:** [`modules/settings/controllers/auto_capture_controller.dart`](lib/modules/settings/controllers/auto_capture_controller.dart), [`modules/settings/views/welcome_message_edit_view.dart`](lib/modules/settings/views/welcome_message_edit_view.dart)

**Source:** [communications/views.py::WelcomeMessagePresetAPIView](communications/views.py#L34).

<a id="endpoint-36"></a>

#### PATCH /api/v1/welcome-message/ — Select welcome-message preset

**URL:** `PATCH {API_ORIGIN}/api/v1/welcome-message/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [WelcomeMessageSelectionSerializer](#schema-welcomemessageselectionserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `template` | string | Required | `—` | choices: ['professional', 'friendly', 'casual'] |

**Request example:**

```json
{
  "template": "friendly"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [WelcomeMessageSelectionResponseSerializer](#schema-welcomemessageselectionresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Welcome message template selected successfully.",
  "data": {
    "id": 1,
    "template": "friendly",
    "subject": "Friendly Welcome Message",
    "message": "Hi [Name], thanks for reaching out to [Business Name]. We are happy to help. Tell us a little more about what you are looking for. Reply STOP to opt out.",
    "is_active": true,
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z"
  }
}
```

**Behavior / pagination / filtering / sorting:** template required even on PATCH; exact lowercase choice. No free-form message accepted. No request to send welcome. Auto contact welcome is disabled independently of saved selection.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "organization": "Create your business profile before selecting a welcome message."
}
```

**Flutter integration:** [`modules/settings/controllers/auto_capture_controller.dart`](lib/modules/settings/controllers/auto_capture_controller.dart), [`modules/settings/views/welcome_message_edit_view.dart`](lib/modules/settings/views/welcome_message_edit_view.dart)

**Source:** [communications/views.py::WelcomeMessagePresetAPIView](communications/views.py#L34).

### Subscriptions

<a id="endpoint-37"></a>

#### GET /api/v1/user-subscription/ — List subscription records

**URL:** `GET {API_ORIGIN}/api/v1/user-subscription/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [UserSubscriptionListResponseSerializer](#schema-usersubscriptionlistresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** Client sees own rows; staff, superuser or user_type=ADMIN sees all. pk is integer database ID, not uuid. Ordered -created_at. No update/delete/cancel/restore/plan catalog route. POST fields have defaults and are not universally required: google requires purchase_token; apple requires transaction_id or original_transaction_id. No Apple/Google server verification or deduplication is called; caller-provided active flag/expiry unlocks messaging. app_bundle_id is read-only default com.chesera.app. See open questions before treating stored record as verified entitlement.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/my_plan_view.dart`](lib/modules/settings/views/my_plan_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart)

**Source:** [subscription/views.py::UserSubscriptionViewSet](subscription/views.py#L388).

<a id="endpoint-38"></a>

#### GET /api/v1/user-subscription/{pk}/ — Read subscription record

**URL:** `GET {API_ORIGIN}/api/v1/user-subscription/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [UserSubscriptionSerializer](#schema-usersubscriptionserializer).

**Success example:**

```json
{
  "id": 1,
  "uuid": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "organization": null,
  "product_id": "example.monthly",
  "plan_type": "",
  "medium": "google",
  "purchase_token": "<store-purchase-token>",
  "transaction_id": "",
  "original_transaction_id": "",
  "order_id": "",
  "store_environment": "production",
  "store_status": "",
  "is_subscription_active": false,
  "purchase_date": null,
  "expiry_date": null,
  "amount": null,
  "currency_code": "",
  "verification_payload": {},
  "app_bundle_id": "com.chesera.app",
  "is_active": false,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Client sees own rows; staff, superuser or user_type=ADMIN sees all. pk is integer database ID, not uuid. Ordered -created_at. No update/delete/cancel/restore/plan catalog route. POST fields have defaults and are not universally required: google requires purchase_token; apple requires transaction_id or original_transaction_id. No Apple/Google server verification or deduplication is called; caller-provided active flag/expiry unlocks messaging. app_bundle_id is read-only default com.chesera.app. See open questions before treating stored record as verified entitlement.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/settings/views/my_plan_view.dart`](lib/modules/settings/views/my_plan_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart)

**Source:** [subscription/views.py::UserSubscriptionViewSet](subscription/views.py#L388).

<a id="endpoint-39"></a>

#### POST /api/v1/user-subscription/ — Store mobile purchase record

**URL:** `POST {API_ORIGIN}/api/v1/user-subscription/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [UserSubscriptionSerializer](#schema-usersubscriptionserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `product_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `plan_type` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `medium` | string | Optional | `empty string` | max_length=20; choices: ['apple', 'google']; blank string allowed |
| `purchase_token` | string | Optional | `empty string` | blank string allowed |
| `transaction_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `original_transaction_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `order_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `store_environment` | string | Optional | `empty string` | max_length=20; choices: ['production', 'sandbox']; blank string allowed |
| `store_status` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `is_subscription_active` | boolean | Optional | `False` | — |
| `purchase_date` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `expiry_date` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `amount` | string (decimal) or null | Optional | `—` | max_digits=10; decimal_places=2 |
| `currency_code` | string | Optional | `empty string` | max_length=10; blank string allowed |
| `verification_payload` | JSON value | Optional | `{}` | — |

**Request example:**

```json
{
  "product_id": "example.monthly",
  "plan_type": "pro",
  "medium": "google",
  "purchase_token": "<store-purchase-token>",
  "store_environment": "sandbox",
  "is_subscription_active": true,
  "purchase_date": "2026-10-19T06:00:00Z",
  "expiry_date": "2026-11-19T06:00:00Z",
  "amount": "79.00",
  "currency_code": "USD"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: [UserSubscriptionSerializer](#schema-usersubscriptionserializer).

**Success example:**

```json
{
  "id": 1,
  "uuid": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "organization": null,
  "product_id": "example.monthly",
  "plan_type": "",
  "medium": "google",
  "purchase_token": "<store-purchase-token>",
  "transaction_id": "",
  "original_transaction_id": "",
  "order_id": "",
  "store_environment": "production",
  "store_status": "",
  "is_subscription_active": false,
  "purchase_date": null,
  "expiry_date": null,
  "amount": null,
  "currency_code": "",
  "verification_payload": {},
  "app_bundle_id": "com.chesera.app",
  "is_active": false,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Client sees own rows; staff, superuser or user_type=ADMIN sees all. pk is integer database ID, not uuid. Ordered -created_at. No update/delete/cancel/restore/plan catalog route. POST fields have defaults and are not universally required: google requires purchase_token; apple requires transaction_id or original_transaction_id. No Apple/Google server verification or deduplication is called; caller-provided active flag/expiry unlocks messaging. app_bundle_id is read-only default com.chesera.app. See open questions before treating stored record as verified entitlement.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "purchase_token": [
    "purchase_token is required for Google purchases."
  ]
}
```

HTTP 400 example:

```json
{
  "transaction_id": [
    "transaction_id or original_transaction_id is required for Apple purchases."
  ]
}
```

**Flutter integration:** [`modules/settings/views/my_plan_view.dart`](lib/modules/settings/views/my_plan_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart)

**Source:** [subscription/views.py::UserSubscriptionViewSet](subscription/views.py#L388).

### Sent.dm messaging setup

<a id="endpoint-40"></a>

#### GET /api/v1/sentdm/account/check/ — Check server-configured provider account

**URL:** `GET {API_ORIGIN}/api/v1/sentdm/account/check/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:provider JSON (Unconfirmed internal schema).

**Success example:**

```json
{
  "success": true,
  "data": {}
}
```

**Behavior / pagination / filtering / sorting:** Calls provider GET /me. Empty data in example is a placeholder for opaque upstream content, not a guaranteed payload. No mobile API key header. Provider key remains server configuration. No specific mobile screen needs this diagnostic.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::SentDMAccountCheckAPIView](sentdm/views.py#L306) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-41"></a>

#### GET /api/v1/sentdm/profiles/ — List sender profiles visible to configured provider key

**URL:** `GET {API_ORIGIN}/api/v1/sentdm/profiles/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:provider JSON (Unconfirmed internal schema).

**Success example:**

```json
{
  "success": true,
  "data": {}
}
```

**Behavior / pagination / filtering / sorting:** Provider-wide list, not filtered to authenticated user. Backend does not forward query pagination. No specific mobile UI requires this provider diagnostic; use current profile for own state.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::SentDMProfileListAPIView](sentdm/views.py#L327) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-42"></a>

#### POST /api/v1/sentdm/profiles/create/ — Request sender profile after business compliance completion

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/profiles/create/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMProfileCreateSerializer](#schema-sentdmprofilecreateserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional | `—` | max_length=255; blank string allowed |
| `short_name` | string | Optional | `—` | max_length=20; blank string allowed |
| `description` | string | Optional | `—` | blank string allowed |
| `email` | string | Optional | `—` | blank string allowed; email validation |

**Request example:**

```json
{}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: [SentDMProfileActionResponseSerializer](#schema-sentdmprofileactionresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm Sender Profile request accepted.",
  "sandbox": true,
  "data": {
    "profile": null,
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** Optional name/short_name/description/email overrides; blank falls back to business-derived values. Name derived from legal business name or business name; short name built by service; compliance read from organization. Rejects existing user/business profile and incomplete compliance before provider call. Provider may omit created profile in sandbox so data.profile can be null. Returns sandbox config flag. See readiness rules in section 4.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "profile": "A Sent.dm Sender Profile already exists for this user or business.",
  "profile_id": "profile_example",
  "status": "incomplete"
}
```

HTTP 400 example:

```json
{
  "detail": "Business compliance profile is not ready for Sent.dm Sender Profile creation.",
  "missing_fields": [
    "organization"
  ],
  "messages": {
    "organization": "Business profile is required before creating a Sent.dm Sender Profile."
  }
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [sentdm/views.py::SentDMProfileCreateAPIView](sentdm/views.py#L344) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-43"></a>

#### GET /api/v1/sentdm/profiles/current/ — Read locally stored current sender profile

**URL:** `GET {API_ORIGIN}/api/v1/sentdm/profiles/current/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [SentDMCurrentProfileResponseSerializer](#schema-sentdmcurrentprofileresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "status": "incomplete",
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z",
    "user": null,
    "organization": null,
    "profile_id": "profile_example",
    "name": "Example Business",
    "short_name": "",
    "description": "",
    "email": "alex@example.com",
    "phone_number": "+15551234567",
    "whatsapp_phone_number": "",
    "whatsapp_connection_source": "none",
    "whatsapp_connection_status": "not_connected",
    "whatsapp_connection_error": "",
    "whatsapp_connected_at": null,
    "whatsapp_last_synced_at": null,
    "billing_model": "organization",
    "inherit_contacts": false,
    "inherit_templates": false,
    "inherit_tcr_brand": true,
    "inherit_tcr_campaign": true,
    "sandbox": true,
    "last_synced_at": null,
    "raw_response": {},
    "is_agent_whatsapp_active": false
  }
}
```

**Behavior / pagination / filtering / sorting:** No provider request. Looks up user profile then organization profile.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Sent.dm profile not found for current user."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/views/whatsapp_configuration_view.dart`](lib/modules/settings/views/whatsapp_configuration_view.dart), [`modules/settings/views/my_sms_number_view.dart`](lib/modules/settings/views/my_sms_number_view.dart)

**Source:** [sentdm/views.py::SentDMCurrentProfileAPIView](sentdm/views.py#L418) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-44"></a>

#### POST /api/v1/sentdm/profiles/sync/ — Refresh current sender profile from provider

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/profiles/sync/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [SentDMProfileSyncResponseSerializer](#schema-sentdmprofilesyncresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm Sender Profile synced successfully.",
  "data": {
    "profile": {
      "id": 1,
      "status": "incomplete",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "user": null,
      "organization": null,
      "profile_id": "profile_example",
      "name": "Example Business",
      "short_name": "",
      "description": "",
      "email": "alex@example.com",
      "phone_number": "+15551234567",
      "whatsapp_phone_number": "",
      "whatsapp_connection_source": "none",
      "whatsapp_connection_status": "not_connected",
      "whatsapp_connection_error": "",
      "whatsapp_connected_at": null,
      "whatsapp_last_synced_at": null,
      "billing_model": "organization",
      "inherit_contacts": false,
      "inherit_templates": false,
      "inherit_tcr_brand": true,
      "inherit_tcr_campaign": true,
      "sandbox": true,
      "last_synced_at": null,
      "raw_response": {},
      "is_agent_whatsapp_active": false
    },
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** No request body. Reads provider profile/sender-profile status; updates local number and WhatsApp connection state. No polling interval defined.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Sent.dm profile not found for current user."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/views/whatsapp_configuration_view.dart`](lib/modules/settings/views/whatsapp_configuration_view.dart)

**Source:** [sentdm/views.py::SentDMProfileSyncAPIView](sentdm/views.py#L434) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-45"></a>

#### POST /api/v1/sentdm/profiles/complete/ — Request completion and register profile-ready webhook

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/profiles/complete/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMProfileCompleteSerializer](#schema-sentdmprofilecompleteserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |

**Request example:**

```json
{}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, sandbox:boolean, data:provider JSON.

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm Sender Profile completion request accepted.",
  "sandbox": true,
  "data": {}
}
```

**Behavior / pagination / filtering / sorting:** Optional profile_id is provider string, not local integer ID. Omitted resolves current user profile. Supplied ID is looked up globally without ownership restriction; do not use to select another user profile. Provider payload opaque; webhook URL built from incoming request host.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Sent.dm profile not found for current user."
}
```

HTTP 404 example:

```json
{
  "detail": "Sent.dm profile not found. Use the returned data.profile.profile_id from /api/v1/sentdm/profiles/create/, not the local database id."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [sentdm/views.py::SentDMProfileCompleteAPIView](sentdm/views.py#L534) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-46"></a>

#### GET /api/v1/sentdm/profiles/whatsapp/connect/ — Read saved dedicated WhatsApp credentials

**URL:** `GET {API_ORIGIN}/api/v1/sentdm/profiles/whatsapp/connect/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [SentDMWhatsAppConfigResponseSerializer](#schema-sentdmwhatsappconfigresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "profile_id": "profile_example",
    "waba_id": "123456789",
    "phone_number_id": "987654321",
    "access_token": "<meta-access-token>"
  }
}
```

**Behavior / pagination / filtering / sorting:** Requires organization, but profile may be missing (profile_id empty). Returns the stored Meta access_token in plaintext JSON; it is not the Remyza JWT. Unlike OrganizationSerializer, this view does not redact it.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Business profile not found for current user."
}
```

**Flutter integration:** [`modules/settings/views/whatsapp_configuration_view.dart`](lib/modules/settings/views/whatsapp_configuration_view.dart)

**Source:** [sentdm/views.py::SentDMWhatsAppConnectAPIView](sentdm/views.py#L467) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-47"></a>

#### POST /api/v1/sentdm/profiles/whatsapp/connect/ — Connect agent-owned WhatsApp Business Account

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/profiles/whatsapp/connect/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMWhatsAppConnectSerializer](#schema-sentdmwhatsappconnectserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `waba_id` | string | Required | `—` | max_length=100 |
| `phone_number_id` | string | Required | `—` | max_length=100 |
| `access_token` | string | Required | `—` | write-only |

**Request example:**

```json
{
  "waba_id": "123456789",
  "phone_number_id": "987654321",
  "access_token": "<meta-access-token>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [SentDMProfileActionResponseSerializer](#schema-sentdmprofileactionresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "WhatsApp connection request accepted. WhatsApp becomes available after Sent.dm accepts the agent's WABA configuration.",
  "data": {
    "profile": {
      "id": 1,
      "status": "incomplete",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "user": null,
      "organization": null,
      "profile_id": "profile_example",
      "name": "Example Business",
      "short_name": "",
      "description": "",
      "email": "alex@example.com",
      "phone_number": "+15551234567",
      "whatsapp_phone_number": "",
      "whatsapp_connection_source": "none",
      "whatsapp_connection_status": "not_connected",
      "whatsapp_connection_error": "",
      "whatsapp_connected_at": null,
      "whatsapp_last_synced_at": null,
      "billing_model": "organization",
      "inherit_contacts": false,
      "inherit_templates": false,
      "inherit_tcr_brand": true,
      "inherit_tcr_campaign": true,
      "sandbox": true,
      "last_synced_at": null,
      "raw_response": {},
      "is_agent_whatsapp_active": false
    },
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** Optional profile_id selects provider profile; ownership is not scoped in service lookup. Saves WABA credentials and provider request. WhatsApp active only when source=direct, status=active and whatsapp_phone_number nonempty; do not equate 200 with activation.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "profile": "Create a Sent.dm Sender Profile before connecting WhatsApp."
}
```

HTTP 400 example:

```json
{
  "whatsapp": "waba_id, phone_number_id, and access_token are all required to connect the agent's WhatsApp Business Account."
}
```

**Flutter integration:** [`modules/settings/views/whatsapp_configuration_view.dart`](lib/modules/settings/views/whatsapp_configuration_view.dart)

**Source:** [sentdm/views.py::SentDMWhatsAppConnectAPIView](sentdm/views.py#L467) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-48"></a>

#### GET /api/v1/sentdm/compliance/readiness/ — Check business completeness and profile for campaign submission

**URL:** `GET {API_ORIGIN}/api/v1/sentdm/compliance/readiness/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | absent | Optional provider ID; omitted uses own profile; supplied ID lookup not ownership-scoped. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[SentDMComplianceReadinessSerializer](#schema-sentdmcompliancereadinessserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "ready": false,
    "missing_fields": [
      "organization"
    ],
    "messages": {
      "organization": "Business profile is required before messaging activation."
    },
    "profile_id": "",
    "sample_message_count": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** Incomplete compliance is 200 ready=false, not an error. messaging_use_case_us omitted in missing-organization branch. See readiness field/message reference in section 4.

**Errors:** E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [sentdm/views.py::SentDMComplianceReadinessAPIView](sentdm/views.py#L577) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-49"></a>

#### POST /api/v1/sentdm/campaigns/create/ — Submit 10DLC campaign using stored compliance

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/campaigns/create/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMCampaignCreateSerializer](#schema-sentdmcampaigncreateserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `campaign_name` | string | Optional | `—` | max_length=255; blank string allowed |
| `campaign_type` | string | Optional | `App` | max_length=50; blank string allowed |

**Request example:**

```json
{
  "campaign_name": "Customer care",
  "campaign_type": "App"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: success:boolean, message:string, sandbox:boolean, data:{campaign:[SentDMCampaignSerializer](#schema-sentdmcampaignserializer), sentdm_response:provider JSON}.

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm 10DLC campaign request accepted.",
  "sandbox": true,
  "data": {
    "campaign": {
      "id": 1,
      "status": "SENT_CREATED",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "profile": 1,
      "organization": null,
      "campaign_id": "campaign_example",
      "name": "Example Business",
      "description": "",
      "campaign_type": "App",
      "messaging_use_case_us": "CUSTOMER_CARE",
      "volume": "",
      "submitted_to_tcr": false,
      "tcr_campaign_id": "",
      "sandbox": true,
      "last_synced_at": null,
      "raw_response": {}
    },
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** Optional provider profile_id; optional campaign_name defaults to generated business campaign name. campaign_type defaults App (not an enum). Compliance failure returns 400. Provider response opaque. No client campaign list/detail route.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "detail": "Business compliance profile is not ready for Sent.dm 10DLC campaign submission.",
  "missing_fields": [
    "organization"
  ],
  "messages": {
    "organization": "Business profile is required before messaging activation."
  }
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart)

**Source:** [sentdm/views.py::SentDMCampaignCreateAPIView](sentdm/views.py#L594) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

### Sent.dm message sending

<a id="endpoint-50"></a>

#### POST /api/v1/sentdm/messages/send-sandbox/ — Send sandbox message

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/messages/send-sandbox/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMSendSandboxMessageSerializer](#schema-sentdmsendsandboxmessageserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `to` | string | Required | `—` | max_length=30 |
| `text` | string | Required | `—` | — |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `channel` | string | Optional | `auto` | choices: ['auto', 'sms', 'rcs', 'whatsapp'] |

**Request example:**

```json
{
  "to": "+15551234567",
  "text": "Hello Alex",
  "channel": "sms"
}
```

**File upload:** None for this operation.

**Success:** HTTP **202**. Body: success:boolean, message:string, sandbox:boolean, data:{message:[SentDMMessageSerializer](#schema-sentdmmessageserializer), sentdm_response:provider JSON}.

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm message request accepted.",
  "sandbox": true,
  "data": {
    "message": {
      "id": 1,
      "status": "pending",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "organization": null,
      "profile": null,
      "lead": null,
      "conversation": null,
      "sent_message_id": "",
      "direction": "outbound",
      "channel": "sms",
      "from_number": "+15557654321",
      "to_number": "+15551234567",
      "body": "Hello Alex",
      "sandbox": true,
      "raw_response": {}
    },
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** Requires sandbox mode enabled; profile is optional. to is a string, not array; only starts-with-+ check, max 30, not complete E.164 validation. channel defaults auto; auto becomes sms when profile has no active dedicated WhatsApp. Supplied profile_id is globally looked up, not scoped to user. Direct sends create only SentDMMessage, with no lead/conversation links or communications.Message row; inbox/history will not automatically show them. Request accepted 202 does not mean delivered. No upload/media support or client idempotency header forwarding.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "sandbox": "SENTDM_SANDBOX_MODE must be True for this endpoint."
}
```

HTTP 400 example:

```json
{
  "profile_id": "Sent.dm profile not found."
}
```

HTTP 400 example:

```json
{
  "to": [
    "Phone number must be in E.164 format, for example +15551234567."
  ]
}
```

HTTP 400 example:

```json
{
  "whatsapp": "WhatsApp is not active for this Sender Profile. Connect and verify the agent's own Meta WhatsApp Business Account first, or send with SMS/RCS."
}
```

**Flutter integration:** [`data/repositories/messages_repository_impl.dart`](lib/data/repositories/messages_repository_impl.dart), [`modules/messages/controllers/conversation_list_controller.dart`](lib/modules/messages/controllers/conversation_list_controller.dart), [`modules/messages/controllers/chat_controller.dart`](lib/modules/messages/controllers/chat_controller.dart), [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart), [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart)

**Source:** [sentdm/views.py::SentDMSendSandboxMessageAPIView](sentdm/views.py#L646) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-51"></a>

#### POST /api/v1/sentdm/messages/send/ — Send live message

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/messages/send/`. **Authentication:** Paid JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [SentDMSendSandboxMessageSerializer](#schema-sentdmsendsandboxmessageserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `to` | string | Required | `—` | max_length=30 |
| `text` | string | Required | `—` | — |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `channel` | string | Optional | `auto` | choices: ['auto', 'sms', 'rcs', 'whatsapp'] |

**Request example:**

```json
{
  "to": "+15551234567",
  "text": "Hello Alex",
  "channel": "sms"
}
```

**File upload:** None for this operation.

**Success:** HTTP **202**. Body: success:boolean, message:string, sandbox:boolean, data:{message:[SentDMMessageSerializer](#schema-sentdmmessageserializer), sentdm_response:provider JSON}.

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm live message request accepted.",
  "sandbox": false,
  "data": {
    "message": {
      "id": 1,
      "status": "pending",
      "created_at": "2026-10-19T06:00:00Z",
      "updated_at": "2026-10-19T06:00:00Z",
      "organization": null,
      "profile": null,
      "lead": null,
      "conversation": null,
      "sent_message_id": "",
      "direction": "outbound",
      "channel": "sms",
      "from_number": "+15557654321",
      "to_number": "+15551234567",
      "body": "Hello Alex",
      "sandbox": false,
      "raw_response": {}
    },
    "sentdm_response": {}
  }
}
```

**Behavior / pagination / filtering / sorting:** Live route IS registered despite stale view description saying it is not. Requires sandbox mode disabled and a profile. to is a string, not array; only starts-with-+ check, max 30, not complete E.164 validation. channel defaults auto; auto becomes sms when profile has no active dedicated WhatsApp. Supplied profile_id is globally looked up, not scoped to user. Direct sends create only SentDMMessage, with no lead/conversation links or communications.Message row; inbox/history will not automatically show them. Request accepted 202 does not mean delivered. No upload/media support or client idempotency header forwarding.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Paid JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); EP (configuration 500; network 400; upstream status passthrough with shared EP example). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "sandbox": "Disable SENTDM_SANDBOX_MODE before using the live Sent.dm send endpoint."
}
```

HTTP 400 example:

```json
{
  "profile_id": "Sent.dm profile not found."
}
```

HTTP 400 example:

```json
{
  "to": [
    "Phone number must be in E.164 format, for example +15551234567."
  ]
}
```

HTTP 400 example:

```json
{
  "profile": "A live Sent.dm Sender Profile is required before sending."
}
```

HTTP 400 example:

```json
{
  "whatsapp": "WhatsApp is not active for this Sender Profile. Connect and verify the agent's own Meta WhatsApp Business Account first, or send with SMS/RCS."
}
```

**Flutter integration:** [`data/repositories/messages_repository_impl.dart`](lib/data/repositories/messages_repository_impl.dart), [`modules/messages/controllers/conversation_list_controller.dart`](lib/modules/messages/controllers/conversation_list_controller.dart), [`modules/messages/controllers/chat_controller.dart`](lib/modules/messages/controllers/chat_controller.dart), [`modules/messages/controllers/new_message_controller.dart`](lib/modules/messages/controllers/new_message_controller.dart), [`data/repositories/leads_repository_impl.dart`](lib/data/repositories/leads_repository_impl.dart), [`modules/leads/controllers/leads_list_controller.dart`](lib/modules/leads/controllers/leads_list_controller.dart), [`modules/leads/controllers/lead_detail_controller.dart`](lib/modules/leads/controllers/lead_detail_controller.dart)

**Source:** [sentdm/views.py::SentDMSendMessageAPIView](sentdm/views.py#L692) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

### Provider webhooks

<a id="endpoint-52"></a>

#### POST /api/v1/sentdm/webhooks/inbound/ — Receive inbound message event

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/webhooks/inbound/`. **Authentication:** Webhook signature. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Content-Type: application/json; x-webhook-id:string, x-webhook-timestamp:Unix-seconds string, x-webhook-signature:string required unless DEBUG bypass; x-webhook-event-type optional. No Authorization required.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body and example:** fields and requirements described in behavior below.

```json
{
  "type": "message.received",
  "profile_id": "profile_example",
  "message_id": "message_example",
  "from_number": "+15551234567",
  "to_number": "+15557654321",
  "text": "Hello",
  "direction": "inbound",
  "channel": "sms"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:[SentDMWebhookEventSerializer](#schema-sentdmwebhookeventserializer); processing:object (see below).

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm inbound webhook received.",
  "data": {
    "id": 1,
    "status": "received",
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z",
    "event_id": "",
    "event_type": "",
    "profile_id": "profile_example",
    "signature_verified": false,
    "payload": {},
    "headers": {},
    "processed_at": null,
    "error_message": ""
  },
  "processing": {
    "queued": true,
    "task_id": "<celery-task-id>",
    "processed_inline": false
  }
}
```

**Behavior / pagination / filtering / sorting:** No fixed serializer validation; provider payload contract is Unconfirmed beyond accepted extraction keys in section 4. JWT authentication disabled. Signature mandatory except DEBUG=True permits unsigned events. Stores event then queues it. processing branches: {queued:true,task_id:string,processed_inline:false}; {queued:false,processed_inline:true,result:JSON} when async disabled; {queued:false,processed_inline:false,error:string} when enqueue fails (still HTTP 200). Async handler captures leads, stores CRM messages, handles STOP/HELP, AI replies and automated followups.

**Errors:** E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 401 | Endpoint-specific branch; exact local message shown below. |

HTTP 401 example:

```json
{
  "success": false,
  "message": "Invalid webhook signature."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::SentDMInboundWebhookAPIView](sentdm/views.py#L746) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

<a id="endpoint-53"></a>

#### POST /api/v1/sentdm/webhooks/profile-ready/ — Receive profile-ready event

**URL:** `POST {API_ORIGIN}/api/v1/sentdm/webhooks/profile-ready/`. **Authentication:** Webhook signature. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Content-Type: application/json; x-webhook-id:string, x-webhook-timestamp:Unix-seconds string, x-webhook-signature:string required unless DEBUG bypass; x-webhook-event-type optional. No Authorization required.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body and example:** fields and requirements described in behavior below.

```json
{
  "profileId": "profile_example",
  "status": "approved",
  "sending_phone_number": "+15557654321"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, message:string, data:[SentDMWebhookEventSerializer](#schema-sentdmwebhookeventserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Sent.dm profile-ready webhook received.",
  "data": {
    "id": 1,
    "status": "received",
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z",
    "event_id": "",
    "event_type": "",
    "profile_id": "profile_example",
    "signature_verified": false,
    "payload": {},
    "headers": {},
    "processed_at": null,
    "error_message": ""
  }
}
```

**Behavior / pagination / filtering / sorting:** No fixed serializer validation; provider payload contract is Unconfirmed beyond accepted extraction keys in section 4. JWT authentication disabled. Signature mandatory except DEBUG=True permits unsigned events. Reads top-level profileId/profile_id and status; updates matching profile if found, normalizes status and discovers number recursively. Unknown profile still returns 200. No processing field.

**Errors:** E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 401 | Endpoint-specific branch; exact local message shown below. |

HTTP 401 example:

```json
{
  "success": false,
  "message": "Invalid webhook signature."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::SentDMProfileReadyWebhookAPIView](sentdm/views.py#L779) and [Sent.dm service logic](sentdm/services.py), [provider client/error handling](sentdm/client.py).

### Notifications

<a id="endpoint-54"></a>

#### GET /api/v1/notifications/ — List own notifications

**URL:** `GET {API_ORIGIN}/api/v1/notifications/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |
| `is_read` | boolean-like string | Optional | absent | 1/true/yes (case-insensitive, stripped) means true; ANY other provided string means false. |
| `notification_type` | string | Optional | absent | Exact notification type; choices in NotificationSerializer reference. |
| `priority` | string | Optional | absent | Exact low, normal, high or urgent. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationPaginatedResponseSerializer](#schema-notificationpaginatedresponseserializer).

**Success example:**

```json
{
  "count": 0,
  "next": null,
  "previous": null,
  "results": []
}
```

**Behavior / pagination / filtering / sorting:** Ordered -created_at. User-scoped. Flutter notification controller/view/model files currently empty.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

<a id="endpoint-55"></a>

#### GET /api/v1/notifications/{pk}/ — Read own notification

**URL:** `GET {API_ORIGIN}/api/v1/notifications/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `is_read` | boolean-like string | Optional | absent | 1/true/yes (case-insensitive, stripped) means true; ANY other provided string means false. |
| `notification_type` | string | Optional | absent | Exact notification type; choices in NotificationSerializer reference. |
| `priority` | string | Optional | absent | Exact low, normal, high or urgent. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationSerializer](#schema-notificationserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "notification_type": "system_alert",
  "title": "",
  "body": "",
  "data": {},
  "priority": "low",
  "is_read": false,
  "read_at": null,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID string. Filters also constrain lookup. Reading does not mark read.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

<a id="endpoint-56"></a>

#### POST /api/v1/notifications/{pk}/mark-read/ — Mark one notification read

**URL:** `POST {API_ORIGIN}/api/v1/notifications/{pk}/mark-read/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `is_read` | boolean-like string | Optional | absent | 1/true/yes (case-insensitive, stripped) means true; ANY other provided string means false. |
| `notification_type` | string | Optional | absent | Exact notification type; choices in NotificationSerializer reference. |
| `priority` | string | Optional | absent | Exact low, normal, high or urgent. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationSerializer](#schema-notificationserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "notification_type": "system_alert",
  "title": "",
  "body": "",
  "data": {},
  "priority": "low",
  "is_read": true,
  "read_at": "2026-10-19T12:00:00Z",
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID string; no body. Sets is_read/read_at/updated_at only if previously unread.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

<a id="endpoint-57"></a>

#### POST /api/v1/notifications/mark-all-read/ — Mark every own unread notification read

**URL:** `POST {API_ORIGIN}/api/v1/notifications/mark-all-read/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationMarkAllReadResponseSerializer](#schema-notificationmarkallreadresponseserializer).

**Success example:**

```json
{
  "message": "2 notification(s) marked as read.",
  "updated_count": 2
}
```

**Behavior / pagination / filtering / sorting:** No body; ignores list filters. Bulk update sets is_read and read_at, not updated_at.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

<a id="endpoint-58"></a>

#### GET /api/v1/notifications/unread-count/ — Count own unread notifications

**URL:** `GET {API_ORIGIN}/api/v1/notifications/unread-count/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationUnreadCountSerializer](#schema-notificationunreadcountserializer).

**Success example:**

```json
{
  "unread_count": 2
}
```

**Behavior / pagination / filtering / sorting:** No body/query; ignores list filters.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart), [`modules/home/views/home_view.dart`](lib/modules/home/views/home_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

<a id="endpoint-59"></a>

#### DELETE /api/v1/notifications/clear-read/ — Delete all own read notifications

**URL:** `DELETE {API_ORIGIN}/api/v1/notifications/clear-read/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [NotificationClearReadResponseSerializer](#schema-notificationclearreadresponseserializer).

**Success example:**

```json
{
  "deleted_count": 2
}
```

**Behavior / pagination / filtering / sorting:** No body; ignores list filters. No generic notification DELETE endpoint.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/home/controllers/notifications_controller.dart`](lib/modules/home/controllers/notifications_controller.dart), [`modules/home/views/notifications_view.dart`](lib/modules/home/views/notifications_view.dart)

**Source:** [notifications/views.py::NotificationViewSet](notifications/views.py#L45).

### Reference data

<a id="endpoint-60"></a>

#### GET /api/v1/business-types/ — List active business-types

**URL:** `GET {API_ORIGIN}/api/v1/business-types/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, count:integer, data:[BusinessTypeSerializer](#schema-businesstypeserializer)[].

**Success example:**

```json
{
  "success": true,
  "count": 1,
  "data": [
    {
      "id": 1,
      "name": "Example Business",
      "slug": "professional-services",
      "description": "",
      "is_active": true,
      "sort_order": 0
    }
  ]
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. 

**Errors:** E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 500 | Endpoint-specific branch; exact local message shown below. |

HTTP 500 example:

```json
{
  "success": false,
  "detail": "<exception string>"
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-61"></a>

#### POST /api/v1/business-types/ — Create BusinessType

**URL:** `POST {API_ORIGIN}/api/v1/business-types/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [BusinessTypeSerializer](#schema-businesstypeserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Required | `—` | max_length=100; unique |
| `slug` | string | Required | `—` | max_length=120; unique |
| `description` | string | Optional | `—` | blank string allowed |
| `is_active` | boolean | Optional | `True` | — |
| `sort_order` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "name": "Professional Services",
  "slug": "professional-services"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: success:boolean, data:[BusinessTypeSerializer](#schema-businesstypeserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. 

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-62"></a>

#### GET /api/v1/business-types/{pk}/ — Read BusinessType

**URL:** `GET {API_ORIGIN}/api/v1/business-types/{pk}/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[BusinessTypeSerializer](#schema-businesstypeserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. Retrieve missing row is framework 404.

**Errors:** E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-63"></a>

#### PUT /api/v1/business-types/{pk}/ — Update BusinessType (partial even with PUT)

**URL:** `PUT {API_ORIGIN}/api/v1/business-types/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [BusinessTypeSerializer](#schema-businesstypeserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional on PATCH | `—` | max_length=100; unique |
| `slug` | string | Optional on PATCH | `—` | max_length=120; unique |
| `description` | string | Optional on PATCH | `—` | blank string allowed |
| `is_active` | boolean | Optional on PATCH | `True` | — |
| `sort_order` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "description": "Business category"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[BusinessTypeSerializer](#schema-businesstypeserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Update catches missing row and returns wrapped 400, not 404.

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-64"></a>

#### PATCH /api/v1/business-types/{pk}/ — Partially update BusinessType

**URL:** `PATCH {API_ORIGIN}/api/v1/business-types/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [BusinessTypeSerializer](#schema-businesstypeserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional on PATCH | `—` | max_length=100; unique |
| `slug` | string | Optional on PATCH | `—` | max_length=120; unique |
| `description` | string | Optional on PATCH | `—` | blank string allowed |
| `is_active` | boolean | Optional on PATCH | `True` | — |
| `sort_order` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "description": "Business category"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[BusinessTypeSerializer](#schema-businesstypeserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Update catches missing row and returns wrapped 400, not 404.

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-65"></a>

#### DELETE /api/v1/business-types/{pk}/ — Delete BusinessType

**URL:** `DELETE {API_ORIGIN}/api/v1/business-types/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, detail:string.

**Success example:**

```json
{
  "success": true,
  "detail": "Object Deleted."
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Destroy exception handler references self.model.DoesNotExist but self.model is None, so missing/protected deletion can fail with 500 instead of intended 404/400.

**Errors:** E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::BusinessTypeViewSet](core/views.py#L24).

<a id="endpoint-66"></a>

#### GET /api/v1/industries/ — List active industries

**URL:** `GET {API_ORIGIN}/api/v1/industries/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, count:integer, data:[IndustrySerializer](#schema-industryserializer)[].

**Success example:**

```json
{
  "success": true,
  "count": 1,
  "data": [
    {
      "id": 1,
      "name": "Example Business",
      "slug": "professional-services",
      "description": "",
      "is_active": true,
      "sort_order": 0
    }
  ]
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. 

**Errors:** E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 500 | Endpoint-specific branch; exact local message shown below. |

HTTP 500 example:

```json
{
  "success": false,
  "detail": "<exception string>"
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

<a id="endpoint-67"></a>

#### POST /api/v1/industries/ — Create Industry

**URL:** `POST {API_ORIGIN}/api/v1/industries/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [IndustrySerializer](#schema-industryserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Required | `—` | max_length=150; unique |
| `slug` | string | Required | `—` | max_length=170; unique |
| `description` | string | Optional | `—` | blank string allowed |
| `is_active` | boolean | Optional | `True` | — |
| `sort_order` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "name": "Professional Services",
  "slug": "professional-services"
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: success:boolean, data:[IndustrySerializer](#schema-industryserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. 

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

<a id="endpoint-68"></a>

#### GET /api/v1/industries/{pk}/ — Read Industry

**URL:** `GET {API_ORIGIN}/api/v1/industries/{pk}/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[IndustrySerializer](#schema-industryserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True. Retrieve missing row is framework 404.

**Errors:** E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/business/views/business_setup_view.dart`](lib/modules/business/views/business_setup_view.dart), [`modules/business/controllers/business_setup_controller.dart`](lib/modules/business/controllers/business_setup_controller.dart), [`modules/settings/controllers/profile_controller.dart`](lib/modules/settings/controllers/profile_controller.dart), [`modules/settings/views/profile_view.dart`](lib/modules/settings/views/profile_view.dart)

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

<a id="endpoint-69"></a>

#### PUT /api/v1/industries/{pk}/ — Update Industry (partial even with PUT)

**URL:** `PUT {API_ORIGIN}/api/v1/industries/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [IndustrySerializer](#schema-industryserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional on PATCH | `—` | max_length=150; unique |
| `slug` | string | Optional on PATCH | `—` | max_length=170; unique |
| `description` | string | Optional on PATCH | `—` | blank string allowed |
| `is_active` | boolean | Optional on PATCH | `True` | — |
| `sort_order` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "description": "Business category"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[IndustrySerializer](#schema-industryserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Update catches missing row and returns wrapped 400, not 404.

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

<a id="endpoint-70"></a>

#### PATCH /api/v1/industries/{pk}/ — Partially update Industry

**URL:** `PATCH {API_ORIGIN}/api/v1/industries/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [IndustrySerializer](#schema-industryserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional on PATCH | `—` | max_length=150; unique |
| `slug` | string | Optional on PATCH | `—` | max_length=170; unique |
| `description` | string | Optional on PATCH | `—` | blank string allowed |
| `is_active` | boolean | Optional on PATCH | `True` | — |
| `sort_order` | integer | Optional on PATCH | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

**Request example:**

```json
{
  "description": "Business category"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, data:[IndustrySerializer](#schema-industryserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "name": "Example Business",
    "slug": "professional-services",
    "description": "",
    "is_active": true,
    "sort_order": 0
  }
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Update catches missing row and returns wrapped 400, not 404.

**Errors:** EW400 (validation; schema rules below); E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "success": false,
  "detail": "<validation or exception detail>"
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

<a id="endpoint-71"></a>

#### DELETE /api/v1/industries/{pk}/ — Delete Industry

**URL:** `DELETE {API_ORIGIN}/api/v1/industries/{pk}/`. **Authentication:** Admin type JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: success:boolean, detail:string.

**Success example:**

```json
{
  "success": true,
  "detail": "Object Deleted."
}
```

**Behavior / pagination / filtering / sorting:** pk integer. Only active rows visible, including mutation lookup. No pagination/search/filter/sort parameters. Ordered sort_order then name. Custom OwnModelViewSet envelopes. Writes require user_type=ADMIN, not merely is_staff. PUT deliberately uses partial=True.  Destroy exception handler references self.model.DoesNotExist but self.model is None, so missing/protected deletion can fail with 500 instead of intended 404/400.

**Errors:** E401 (JWT); E403 (Admin type JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::IndustryViewSet](core/views.py#L30).

### Support and legal

<a id="endpoint-72"></a>

#### GET /api/v1/faqs/ — List FAQs

**URL:** `GET {API_ORIGIN}/api/v1/faqs/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQListSerializer](#schema-faqlistserializer)[].

**Success example:**

```json
[
  {
    "id": "11111111-1111-4111-8111-111111111111",
    "question": "How do I update my profile?",
    "answer": "Open Profile in Settings.",
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z"
  }
]
```

**Behavior / pagination / filtering / sorting:** No pagination. Ordered -created_at. search_fields/ordering_fields attributes exist, but SearchFilter/OrderingFilter are not configured: search and ordering queries do not work.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/help_support_view.dart`](lib/modules/settings/views/help_support_view.dart)

**Source:** [supports/views.py::ListFAQViewSet](supports/views.py#L35).

<a id="endpoint-73"></a>

#### GET /api/v1/faqs/{pk}/ — Read FAQ

**URL:** `GET {API_ORIGIN}/api/v1/faqs/{pk}/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQListSerializer](#schema-faqlistserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings.",
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No query/body.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** [`modules/settings/views/help_support_view.dart`](lib/modules/settings/views/help_support_view.dart)

**Source:** [supports/views.py::ListFAQViewSet](supports/views.py#L35).

<a id="endpoint-74"></a>

#### GET /api/v1/terms/ — Read terms content

**URL:** `GET {API_ORIGIN}/api/v1/terms/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [TermsAndConditionsSerializer](#schema-termsandconditionsserializer).

**Success example:**

```json
{
  "content": "<p>Example policy content.</p>",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Requires JWT despite class named PublicView. Returns first singleton row. Missing row is not explicitly 404; serializer default representation is Unconfirmed. content is rich-text HTML stored by CKEditor, not Markdown.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/terms_of_service_view.dart`](lib/modules/settings/views/terms_of_service_view.dart)

**Source:** [supports/views.py::TermsAndConditionsPublicView](supports/views.py#L120).

<a id="endpoint-76"></a>

#### GET /api/v1/privacy/ — Read privacy content

**URL:** `GET {API_ORIGIN}/api/v1/privacy/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [PrivacyPolicySerializer](#schema-privacypolicyserializer).

**Success example:**

```json
{
  "content": "<p>Example policy content.</p>",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Requires JWT despite class named PublicView. Returns first singleton row. Missing row is not explicitly 404; serializer default representation is Unconfirmed. content is rich-text HTML stored by CKEditor, not Markdown.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/privacy_policy_view.dart`](lib/modules/settings/views/privacy_policy_view.dart)

**Source:** [supports/views.py::PrivacyPolicyPublicView](supports/views.py#L152).

<a id="endpoint-78"></a>

#### POST /api/v1/feedback/submit/ — Submit support feedback

**URL:** `POST {API_ORIGIN}/api/v1/feedback/submit/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [FeedbackCreateSerializer](#schema-feedbackcreateserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `subject` | string | Required | `—` | max_length=400 |
| `email` | string | Required | `—` | email validation |
| `message` | string | Required | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional | `—` | storage path: feedback_attachments/ |

**Request example:**

```json
{
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help configure messaging."
}
```

**File upload:** Optional attachment binary file, multipart/form-data with subject/email/message text fields. JSON supported without attachment. No per-file extension/size validator. Multiple attachment array unsupported.

**Success:** HTTP **201**. Body: [FeedbackCreateSerializer](#schema-feedbackcreateserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup.",
  "attachment": null,
  "created_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Links current user. Stores feedback; does not send email or create a threaded support conversation. Single optional attachment only.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/send_email_view.dart`](lib/modules/settings/views/send_email_view.dart)

**Source:** [supports/views.py::FeedbackCreateView](supports/views.py#L183).

<a id="endpoint-79"></a>

#### GET /api/v1/feedback/my-feedbacks/ — Read own feedback submissions

**URL:** `GET {API_ORIGIN}/api/v1/feedback/my-feedbacks/`. **Authentication:** JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FeedbackCreateSerializer](#schema-feedbackcreateserializer)[].

**Success example:**

```json
[
  {
    "id": "11111111-1111-4111-8111-111111111111",
    "subject": "Help with setup",
    "email": "alex@example.com",
    "message": "Please help with setup.",
    "attachment": null,
    "created_at": "2026-10-19T06:00:00Z"
  }
]
```

**Behavior / pagination / filtering / sorting:** Unpaginated, ordered -created_at, no filters. No feedback-history screen found; potential support integration target.

**Errors:** E401 (JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** [`modules/settings/views/help_support_view.dart`](lib/modules/settings/views/help_support_view.dart)

**Source:** [supports/views.py::UserFeedbackListView](supports/views.py#L197).

### Admin support

<a id="endpoint-75"></a>

#### PATCH /api/v1/admin/terms/ — Update terms content

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/terms/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [TermsAndConditionsSerializer](#schema-termsandconditionsserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `content` | string | Optional on PATCH | `—` | — |

**Request example:**

```json
{
  "content": "<p>Updated content.</p>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [TermsAndConditionsSerializer](#schema-termsandconditionsserializer).

**Success example:**

```json
{
  "content": "<p>Example policy content.</p>",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Only PATCH enabled (http_method_names=["patch"] also disables HEAD/OPTIONS). All writable fields optional. Returns first singleton row; if absent, serializer.save may create it. content rich-text HTML.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::TermsAndConditionsAdminUpdateView](supports/views.py#L133).

<a id="endpoint-77"></a>

#### PATCH /api/v1/admin/privacy/ — Update privacy content

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/privacy/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [PrivacyPolicySerializer](#schema-privacypolicyserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `content` | string | Optional on PATCH | `—` | — |

**Request example:**

```json
{
  "content": "<p>Updated content.</p>"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [PrivacyPolicySerializer](#schema-privacypolicyserializer).

**Success example:**

```json
{
  "content": "<p>Example policy content.</p>",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** Only PATCH enabled (http_method_names=["patch"] also disables HEAD/OPTIONS). All writable fields optional. Returns first singleton row; if absent, serializer.save may create it. content rich-text HTML.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::PrivacyPolicyAdminUpdateView](supports/views.py#L165).

<a id="endpoint-80"></a>

#### GET /api/v1/faq/manage/ — Get FAQ management

**URL:** `GET {API_ORIGIN}/api/v1/faq/manage/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQSerializer](#schema-faqserializer)[].

**Success example:**

```json
[]
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-81"></a>

#### POST /api/v1/faq/manage/ — Post FAQ management

**URL:** `POST {API_ORIGIN}/api/v1/faq/manage/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [FAQSerializer](#schema-faqserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `question` | string | Required | `—` | max_length=500 |
| `answer` | string | Required | `—` | max_length=500 |

**Request example:**

```json
{
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**File upload:** None for this operation.

**Success:** HTTP **201**. Body: [FAQSerializer](#schema-faqserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-82"></a>

#### GET /api/v1/faq/manage/{pk}/ — Get FAQ management

**URL:** `GET {API_ORIGIN}/api/v1/faq/manage/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQSerializer](#schema-faqserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-83"></a>

#### PUT /api/v1/faq/manage/{pk}/ — Put FAQ management

**URL:** `PUT {API_ORIGIN}/api/v1/faq/manage/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [FAQSerializer](#schema-faqserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `question` | string | Required | `—` | max_length=500 |
| `answer` | string | Required | `—` | max_length=500 |

**Request example:**

```json
{
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQSerializer](#schema-faqserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-84"></a>

#### PATCH /api/v1/faq/manage/{pk}/ — Patch FAQ management

**URL:** `PATCH {API_ORIGIN}/api/v1/faq/manage/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [FAQSerializer](#schema-faqserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `question` | string | Optional on PATCH | `—` | max_length=500 |
| `answer` | string | Optional on PATCH | `—` | max_length=500 |

**Request example:**

```json
{
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FAQSerializer](#schema-faqserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "question": "How do I update my profile?",
  "answer": "Open Profile in Settings."
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-85"></a>

#### DELETE /api/v1/faq/manage/{pk}/ — Delete FAQ management

**URL:** `DELETE {API_ORIGIN}/api/v1/faq/manage/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **204**. Body: No body.

204 has an empty response body; no JSON is returned.

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Question trimmed, 10..500 characters; answer required max 500. Admin response omits timestamps.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FAQViewSet](supports/views.py#L76).

<a id="endpoint-86"></a>

#### GET /api/v1/admin/feedbacks/ — Get feedback management

**URL:** `GET {API_ORIGIN}/api/v1/admin/feedbacks/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FeedbackAdminSerializer](#schema-feedbackadminserializer)[].

**Success example:**

```json
[]
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

<a id="endpoint-87"></a>

#### POST /api/v1/admin/feedbacks/ — Post feedback management

**URL:** `POST {API_ORIGIN}/api/v1/admin/feedbacks/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [FeedbackAdminSerializer](#schema-feedbackadminserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `user` | integer or null | Optional | `—` | — |
| `subject` | string | Required | `—` | max_length=400 |
| `email` | string | Required | `—` | email validation |
| `message` | string | Required | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional | `—` | storage path: feedback_attachments/ |

**Request example:**

```json
{
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup."
}
```

**File upload:** Optional attachment binary multipart field; one file.

**Success:** HTTP **201**. Body: [FeedbackAdminSerializer](#schema-feedbackadminserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup.",
  "attachment": null,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

<a id="endpoint-88"></a>

#### GET /api/v1/admin/feedbacks/{pk}/ — Get feedback management

**URL:** `GET {API_ORIGIN}/api/v1/admin/feedbacks/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [FeedbackAdminSerializer](#schema-feedbackadminserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup.",
  "attachment": null,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

<a id="endpoint-89"></a>

#### PUT /api/v1/admin/feedbacks/{pk}/ — Put feedback management

**URL:** `PUT {API_ORIGIN}/api/v1/admin/feedbacks/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [FeedbackAdminSerializer](#schema-feedbackadminserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `user` | integer or null | Optional | `—` | — |
| `subject` | string | Required | `—` | max_length=400 |
| `email` | string | Required | `—` | email validation |
| `message` | string | Required | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional | `—` | storage path: feedback_attachments/ |

**Request example:**

```json
{
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup."
}
```

**File upload:** Optional attachment binary multipart field; one file.

**Success:** HTTP **200**. Body: [FeedbackAdminSerializer](#schema-feedbackadminserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup.",
  "attachment": null,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

<a id="endpoint-90"></a>

#### PATCH /api/v1/admin/feedbacks/{pk}/ — Patch feedback management

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/feedbacks/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [FeedbackAdminSerializer](#schema-feedbackadminserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `user` | integer or null | Optional on PATCH | `—` | — |
| `subject` | string | Optional on PATCH | `—` | max_length=400 |
| `email` | string | Optional on PATCH | `—` | email validation |
| `message` | string | Optional on PATCH | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional on PATCH | `—` | storage path: feedback_attachments/ |

**Request example:**

```json
{
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup."
}
```

**File upload:** Optional attachment binary multipart field; one file.

**Success:** HTTP **200**. Body: [FeedbackAdminSerializer](#schema-feedbackadminserializer).

**Success example:**

```json
{
  "id": "11111111-1111-4111-8111-111111111111",
  "user": null,
  "subject": "Help with setup",
  "email": "alex@example.com",
  "message": "Please help with setup.",
  "attachment": null,
  "created_at": "2026-10-19T06:00:00Z",
  "updated_at": "2026-10-19T06:00:00Z"
}
```

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

<a id="endpoint-91"></a>

#### DELETE /api/v1/admin/feedbacks/{pk}/ — Delete feedback management

**URL:** `DELETE {API_ORIGIN}/api/v1/admin/feedbacks/{pk}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `pk` | UUID string | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **204**. Body: No body.

204 has an empty response body; no JSON is returned.

**Behavior / pagination / filtering / sorting:** pk UUID. No pagination, ordered -created_at. No configured search/sort filters. Standard DRF CRUD, PUT requires required fields; PATCH partial. Admin can set user FK (nullable integer) in addition to feedback fields. Does not automatically link admin as author.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [supports/views.py::FeedbackAdminViewSet](supports/views.py#L211).

### Admin accounts

<a id="endpoint-92"></a>

#### POST /api/v1/admin/auth/login/ — Authenticate staff with phone and password

**URL:** `POST {API_ORIGIN}/api/v1/admin/auth/login/`. **Authentication:** Public. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization not required; Content-Type: application/json for body.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [AdminLoginSerializer](#schema-adminloginserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |
| `password` | string | Required | `—` | write-only |

**Request example:**

```json
{
  "phone_number": "+15551234567",
  "password": "example"
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminLoginResponseSerializer](#schema-adminloginresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "access": "<access-jwt>",
    "refresh": "<refresh-jwt>",
    "user": {
      "id": 1,
      "email": null,
      "phone_number": "+15551234567",
      "full_name": "Alex Johnson",
      "user_type": "CLIENT"
    }
  }
}
```

**Behavior / pagination / filtering / sorting:** No client password-login route. authenticate() must succeed and user.is_staff must be true. Wrong credentials and nonstaff are 400 non_field_errors, not 401/403. JWT lifetimes same as client.

**Errors:** E400 (validation; schema rules below); E401 if an invalid bearer token is supplied; E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "non_field_errors": [
    "Invalid credentials."
  ]
}
```

HTTP 400 example:

```json
{
  "non_field_errors": [
    "Permission denied."
  ]
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminLoginAPIView](accounts/views.py#L162).

<a id="endpoint-93"></a>

#### GET /api/v1/admin/profile/ — Read admin profile

**URL:** `GET {API_ORIGIN}/api/v1/admin/profile/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminProfileResponseSerializer](#schema-adminprofileresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Admin profile retrieved successfully.",
  "data": {
    "id": 1,
    "full_name": "Alex Johnson",
    "email": null,
    "phone_number": "+15551234567",
    "profile_picture": null,
    "user_type": "CLIENT",
    "is_staff": false,
    "last_activity_at": null
  }
}
```

**Behavior / pagination / filtering / sorting:** Phone read-only; full_name cannot be empty on update. Email stripped/lowercased, empty normalized to null, case-insensitive duplicate against other users rejected.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminProfileAPIView](accounts/views.py#L245).

<a id="endpoint-94"></a>

#### PATCH /api/v1/admin/profile/ — Update admin profile

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/profile/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [AdminProfileSerializer](#schema-adminprofileserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `full_name` | string | Optional on PATCH | `—` | max_length=100; blank string allowed |
| `email` | string or null | Optional on PATCH | `—` | blank string allowed; email validation |
| `profile_picture` | file on write; URL string on read or null | Optional on PATCH | `—` | storage path: users/profile/; image validation; binary multipart, not base64 JSON |

**Request example:**

```json
{
  "full_name": "Admin User",
  "email": "admin@example.com"
}
```

**File upload:** Optional profile_picture binary image on PATCH.

**Success:** HTTP **200**. Body: [AdminProfileResponseSerializer](#schema-adminprofileresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "Admin profile updated successfully.",
  "data": {
    "id": 1,
    "full_name": "Alex Johnson",
    "email": null,
    "phone_number": "+15551234567",
    "profile_picture": null,
    "user_type": "CLIENT",
    "is_staff": false,
    "last_activity_at": null
  }
}
```

**Behavior / pagination / filtering / sorting:** Phone read-only; full_name cannot be empty on update. Email stripped/lowercased, empty normalized to null, case-insensitive duplicate against other users rejected.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "email": [
    "A user with this email already exists."
  ]
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminProfileAPIView](accounts/views.py#L245).

<a id="endpoint-95"></a>

#### GET /api/v1/admin/users/ — List nonstaff nonsuperusers and filtered totals

**URL:** `GET {API_ORIGIN}/api/v1/admin/users/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |
| `search` | string | Optional | absent | icontains full_name, phone_number, email or organization.name. |
| `plan` | string | Optional | absent | free/trial/pro computed per user; other strings match active subscriptions plan_type case-insensitively. |
| `is_active` | string | Optional | absent | true => status ACTIVE; false => non-ACTIVE; other values ignored. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminUserListResponseSerializer](#schema-adminuserlistresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "summary": {
      "total_users": 0,
      "total_active": 0,
      "total_blocked": 0,
      "total_on_trial": 0
    },
    "count": 0,
    "next": null,
    "previous": null,
    "results": []
  }
}
```

**Behavior / pagination / filtering / sorting:** Ordered -created_at. summary uses filtered users before pagination. user_type alone does not exclude a row.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminUserListAPIView](accounts/views.py#L578).

<a id="endpoint-96"></a>

#### GET /api/v1/admin/users/export/ — Export filtered users as CSV or XLSX

**URL:** `GET {API_ORIGIN}/api/v1/admin/users/export/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `search` | string | Optional | absent | icontains full_name, phone_number, email or organization.name. |
| `plan` | string | Optional | absent | free/trial/pro computed per user; other strings match active subscriptions plan_type case-insensitively. |
| `is_active` | string | Optional | absent | true => status ACTIVE; false => non-ACTIVE; other values ignored. |
| `format` | string | Optional | csv | csv or xlsx; DRF URL_FORMAT_OVERRIDE may intercept format before this view, see note. |
| `delimiter` | string | Optional | comma | comma, semicolon or tab; CSV only. |
| `date_range` | string | Optional | all_time | all_time, last_week (past 7 days), last_month (past 30 days). |
| `columns` | string | Optional | all columns | Comma-separated user_id,full_name,email,phone,business_name,business_type,plan,status,messages_sent_count,leads_count,joined_date,last_active,chesera_number. Invalid names ignored; if none valid, defaults all. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: CSV text or XLSX binary attachment (not JSON).

Success body is non-JSON or provider-defined as described above; exact bytes are Unconfirmed.

**Behavior / pagination / filtering / sorting:** No pagination. Content-Disposition attachment filename chesera-users.csv or chesera-users.xlsx. CSV content-type text/csv; charset=utf-8; XLSX application/vnd.openxmlformats-officedocument.spreadsheetml.sheet. Example CSV: User ID,Full Name followed by 1,Alex Johnson. Critical: DRF default format query override can treat ?format=csv/xlsx as renderer selection and produce framework 404 before export; project does not disable URL_FORMAT_OVERRIDE. Exact behavior Unconfirmed without dependency runtime. Export query serializer validates choices; exact standard invalid-choice wording Unconfirmed.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "delimiter": [
    "Invalid choice."
  ]
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminUserExportCSVAPIView](accounts/views.py#L616).

<a id="endpoint-97"></a>

#### GET /api/v1/admin/users/{user_id}/ — Read user account details

**URL:** `GET {API_ORIGIN}/api/v1/admin/users/{user_id}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `user_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminUserDetailResponseSerializer](#schema-adminuserdetailresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "user_id": 0,
    "full_name": "Alex Johnson",
    "email": null,
    "phone_number": "+15551234567",
    "city": "New York",
    "country": "US",
    "country_code": "+1",
    "timezone": "America/New_York",
    "profile_picture": null,
    "user_type": "CLIENT",
    "is_phone_verified": false,
    "is_active": false,
    "status": "ACTIVE",
    "plan": "pro",
    "messages_sent_count": 0,
    "leads_count": 0,
    "days_active": 0,
    "response_rate": 0.0,
    "business_type": null,
    "chesera_number": null,
    "joined_date": "2026-10-19T06:00:00Z",
    "last_active": "example",
    "last_activity_at": null,
    "organization": {
      "id": null,
      "name": null,
      "email": null,
      "website": "example",
      "country": "US",
      "business_type": "example",
      "is_onboarding_completed": false
    },
    "subscription": {
      "id": null,
      "plan": "pro",
      "price": "example",
      "plan_type": "pro",
      "product_id": "example.monthly",
      "status": "active",
      "is_active": false,
      "medium": "google",
      "start_date": null,
      "next_renewal": null,
      "purchase_date": null,
      "expiry_date": null
    },
    "user_name": "example",
    "business_name": null,
    "profile_pic": null,
    "phone": "example"
  }
}
```

**Behavior / pagination / filtering / sorting:** user_id integer; excludes is_staff/is_superuser users. PATCH maps boolean to status=ACTIVE/INACTIVE but does NOT change a Django is_active field or revoke JWTs. Runtime detail merges list-item keys beyond its response serializer; see schema notes.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "User not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminUserDetailAPIView](accounts/views.py#L675).

<a id="endpoint-98"></a>

#### PATCH /api/v1/admin/users/{user_id}/ — Block or activate user status

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/users/{user_id}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: application/json for body.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `user_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** [AdminUserToggleActiveSerializer](#schema-adminusertoggleactiveserializer). Rules in the table and validation notes apply.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `is_active` | boolean | Required | `—` | — |

**Request example:**

```json
{
  "is_active": false
}
```

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminUserToggleActiveResponseSerializer](#schema-adminusertoggleactiveresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "User active status updated successfully.",
  "data": {
    "id": 1,
    "user_id": 0,
    "full_name": "Alex Johnson",
    "email": null,
    "phone_number": "+15551234567",
    "city": "New York",
    "country": "US",
    "country_code": "+1",
    "timezone": "America/New_York",
    "profile_picture": null,
    "user_type": "CLIENT",
    "is_phone_verified": false,
    "is_active": false,
    "status": "ACTIVE",
    "plan": "pro",
    "messages_sent_count": 0,
    "leads_count": 0,
    "days_active": 0,
    "response_rate": 0.0,
    "business_type": null,
    "chesera_number": null,
    "joined_date": "2026-10-19T06:00:00Z",
    "last_active": "example",
    "last_activity_at": null,
    "organization": {
      "id": null,
      "name": null,
      "email": null,
      "website": "example",
      "country": "US",
      "business_type": "example",
      "is_onboarding_completed": false
    },
    "subscription": {
      "id": null,
      "plan": "pro",
      "price": "example",
      "plan_type": "pro",
      "product_id": "example.monthly",
      "status": "active",
      "is_active": false,
      "medium": "google",
      "start_date": null,
      "next_renewal": null,
      "purchase_date": null,
      "expiry_date": null
    },
    "user_name": "example",
    "business_name": null,
    "profile_pic": null,
    "phone": "example"
  }
}
```

**Behavior / pagination / filtering / sorting:** user_id integer; excludes is_staff/is_superuser users. PATCH maps boolean to status=ACTIVE/INACTIVE but does NOT change a Django is_active field or revoke JWTs. Runtime detail merges list-item keys beyond its response serializer; see schema notes.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "User not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminUserDetailAPIView](accounts/views.py#L675).

<a id="endpoint-99"></a>

#### DELETE /api/v1/admin/users/{user_id}/ — Delete user account

**URL:** `DELETE {API_ORIGIN}/api/v1/admin/users/{user_id}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `user_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminUserDeleteResponseSerializer](#schema-adminuserdeleteresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "User deleted successfully."
}
```

**Behavior / pagination / filtering / sorting:** user_id integer; excludes is_staff/is_superuser users. PATCH maps boolean to status=ACTIVE/INACTIVE but does NOT change a Django is_active field or revoke JWTs. Runtime detail merges list-item keys beyond its response serializer; see schema notes.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "User not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [accounts/views.py::AdminUserDetailAPIView](accounts/views.py#L675).

### Admin settings

<a id="endpoint-100"></a>

#### GET /api/v1/admin/settings/general/ — Read general settings

**URL:** `GET {API_ORIGIN}/api/v1/admin/settings/general/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [GeneralSettingsResponseSerializer](#schema-generalsettingsresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "General settings retrieved successfully.",
  "data": {
    "id": 1,
    "app_name": "Chesera",
    "support_email": "",
    "support_phone": "",
    "default_timezone": "UTC",
    "date_format": "MM/DD/YYYY",
    "currency": "USD",
    "maintenance_mode": false,
    "maintenance_message": "The platform is currently under maintenance. Please check back shortly.",
    "app_logo": null,
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z"
  }
}
```

**Behavior / pagination / filtering / sorting:** Singleton auto-created on read. PATCH default_timezone must be valid nonblank IANA name, currency stripped/uppercase nonblank max 10. Turning maintenance_mode on creates a notification per nonstaff nonsuperuser non-ADMIN user. No global maintenance-request blocker implemented here.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::AdminGeneralSettingsAPIView](core/views.py#L36).

<a id="endpoint-101"></a>

#### PATCH /api/v1/admin/settings/general/ — Update general settings

**URL:** `PATCH {API_ORIGIN}/api/v1/admin/settings/general/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; Content-Type: multipart/form-data for file upload, application/json for JSON-only fields.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** [GeneralSettingsSerializer](#schema-generalsettingsserializer). All writable fields optional on this partial operation except explicitly noted requirements.

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `app_name` | string | Optional on PATCH | `Chesera` | max_length=100 |
| `support_email` | string | Optional on PATCH | `—` | blank string allowed; email validation |
| `support_phone` | string | Optional on PATCH | `—` | max_length=30; blank string allowed |
| `default_timezone` | string | Optional on PATCH | `UTC` | max_length=64 |
| `date_format` | string | Optional on PATCH | `MM/DD/YYYY` | max_length=50 |
| `currency` | string | Optional on PATCH | `USD` | max_length=10 |
| `maintenance_mode` | boolean | Optional on PATCH | `False` | — |
| `maintenance_message` | string | Optional on PATCH | `The platform is currently under maintenance. Please check back shortly.` | blank string allowed |
| `app_logo` | file on write; URL string on read or null | Optional on PATCH | `—` | storage path: settings/app_logo/; image validation; binary multipart, not base64 JSON |

**Request example:**

```json
{
  "app_name": "Remyza",
  "default_timezone": "Asia/Dhaka",
  "currency": "USD"
}
```

**File upload:** Optional app_logo binary image via multipart on PATCH.

**Success:** HTTP **200**. Body: [GeneralSettingsResponseSerializer](#schema-generalsettingsresponseserializer).

**Success example:**

```json
{
  "success": true,
  "message": "General settings updated successfully.",
  "data": {
    "id": 1,
    "app_name": "Chesera",
    "support_email": "",
    "support_phone": "",
    "default_timezone": "UTC",
    "date_format": "MM/DD/YYYY",
    "currency": "USD",
    "maintenance_mode": false,
    "maintenance_message": "The platform is currently under maintenance. Please check back shortly.",
    "app_logo": null,
    "created_at": "2026-10-19T06:00:00Z",
    "updated_at": "2026-10-19T06:00:00Z"
  }
}
```

**Behavior / pagination / filtering / sorting:** Singleton auto-created on read. PATCH default_timezone must be valid nonblank IANA name, currency stripped/uppercase nonblank max 10. Turning maintenance_mode on creates a notification per nonstaff nonsuperuser non-ADMIN user. No global maintenance-request blocker implemented here.

**Errors:** E400 (validation; schema rules below); E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [core/views.py::AdminGeneralSettingsAPIView](core/views.py#L36).

### Admin subscriptions and analytics

<a id="endpoint-102"></a>

#### GET /api/v1/admin/subscriptions/ — List subscribers with revenue/count metrics

**URL:** `GET {API_ORIGIN}/api/v1/admin/subscriptions/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminSubscriberListResponseSerializer](#schema-adminsubscriberlistresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "summary": {
      "total_revenue": {
        "value": 0.0,
        "change_percent": 0.0
      },
      "active_subscribers": {
        "value": 0,
        "change_percent": 0.0
      },
      "trial_users": {
        "value": 0,
        "change_percent": 0.0
      },
      "suspended_users": {
        "value": 0,
        "change_percent": 0.0
      }
    },
    "count": 0,
    "next": null,
    "previous": null,
    "results": []
  }
}
```

**Behavior / pagination / filtering / sorting:** All nonstaff nonsuperusers, newest first, including free users. Summary not limited to page. Decimal values returned by view dictionaries use renderer numeric conversion; declared DecimalField serializer is annotation only. Different active-subscription rules from paid messaging gate.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [subscription/views.py::AdminSubscriberListAPIView](subscription/views.py#L417).

<a id="endpoint-103"></a>

#### GET /api/v1/admin/subscriptions/{user_id}/ — Read subscriber billing details

**URL:** `GET {API_ORIGIN}/api/v1/admin/subscriptions/{user_id}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `user_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminSubscriberDetailResponseSerializer](#schema-adminsubscriberdetailresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "user_id": 0,
    "name": "Example Business",
    "email": null,
    "profile_pic": null,
    "plan": "pro",
    "billing": "example",
    "is_active": false,
    "joined_at": "2026-10-19T06:00:00Z",
    "phone_number": "+15551234567",
    "status": "ACTIVE",
    "next_billing_cycle": null,
    "lifetime_spent": 0.0,
    "currency": "example",
    "subscription_id": null,
    "product_id": "example.monthly",
    "store_status": "example",
    "subscription_started_at": null,
    "subscription_expires_at": null
  }
}
```

**Behavior / pagination / filtering / sorting:** user_id integer, not subscription ID. Lifetime spent sums amount fields without currency conversion. Nullable latest subscription; no payment provider request.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Subscriber not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [subscription/views.py::AdminSubscriberDetailAPIView](subscription/views.py#L446).

<a id="endpoint-104"></a>

#### GET /api/v1/admin/revenue/monthly/ — Read revenue for last six calendar months

**URL:** `GET {API_ORIGIN}/api/v1/admin/revenue/monthly/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminMonthlyRevenueResponseSerializer](#schema-adminmonthlyrevenueresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": [
    {
      "month": "May",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    },
    {
      "month": "Jun",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    },
    {
      "month": "Jul",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    },
    {
      "month": "Aug",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    },
    {
      "month": "Sep",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    },
    {
      "month": "Oct",
      "year": 2026,
      "revenue": 0,
      "currency": "USD"
    }
  ]
}
```

**Behavior / pagination / filtering / sorting:** Always six entries through current month. currency label USD; source amounts are summed without currency conversion. No query/pagination.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [subscription/views.py::AdminMonthlyRevenueAPIView](subscription/views.py#L463).

<a id="endpoint-105"></a>

#### GET /api/v1/admin/revenue/analytics/ — Read period-based revenue, users, messaging and lead analytics

**URL:** `GET {API_ORIGIN}/api/v1/admin/revenue/analytics/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `period` | string | Optional | this_month | this_week, this_month, this_quarter, this_year, custom. |
| `from_date` | date string | Required when period=custom | absent | YYYY-MM-DD, inclusive custom start. |
| `to_date` | date string | Required when period=custom | absent | YYYY-MM-DD, inclusive custom end; >= from_date. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminRevenueAnalyticsResponseSerializer](#schema-adminrevenueanalyticsresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "period": "example",
    "start_date": "2026-10-19",
    "end_date": "2026-10-19",
    "summary": {
      "new_users": {
        "value": 0,
        "change_percent": 0.0
      },
      "revenue": {
        "value": 0.0,
        "change_percent": 0.0
      },
      "messages_sent": {
        "value": 0,
        "change_percent": 0.0
      },
      "lead_conversion_percent": {
        "value": 0.0,
        "change_percent": 0.0
      }
    },
    "message_volume_analytics": [
      {
        "label": "example",
        "message_volume": 0
      }
    ],
    "subscribers": [
      {
        "label": "example",
        "count": 0,
        "percent": 0.0
      }
    ],
    "leads": [
      {
        "label": "example",
        "count": 0,
        "percent": 0.0,
        "change_percent": 0.0
      }
    ]
  }
}
```

**Behavior / pagination / filtering / sorting:** Server timezone UTC. Comparison uses preceding equal-duration period. Message buckets daily for week/month or <=31 days, monthly for year, weekly otherwise. Subscriber breakdown is global, not period-filtered. Revenue includes stored amount records, not independently verified payments.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |
| 400 | Endpoint-specific branch; exact local message shown below. |

HTTP 400 example:

```json
{
  "detail": "from_date and to_date are required for custom range."
}
```

HTTP 400 example:

```json
{
  "detail": "to_date must be after or equal to from_date."
}
```

HTTP 400 example:

```json
{
  "detail": "period must be one of this_week, this_month, this_quarter, this_year, or custom."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [subscription/views.py::AdminRevenueAnalyticsAPIView](subscription/views.py#L504).

<a id="endpoint-106"></a>

#### GET /api/v1/admin/users/analytics/ — Read global user summary and monthly signup counts

**URL:** `GET {API_ORIGIN}/api/v1/admin/users/analytics/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `year` | string | Optional | this_year | this_year, last_year or numeric year. Non-numeric falls back current year. Out-of-datetime-range numeric input can throw unhandled 500. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminUserAnalyticsResponseSerializer](#schema-adminuseranalyticsresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "summary": {
      "total_users": 0,
      "active_subscriptions": 0,
      "monthly_revenue": 0.0,
      "total_leads_captured": 0
    },
    "year": 2026,
    "user_ratio": [
      {
        "month": "Jan",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Feb",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Mar",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Apr",
        "year": 2026,
        "users": 0
      },
      {
        "month": "May",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Jun",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Jul",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Aug",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Sep",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Oct",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Nov",
        "year": 2026,
        "users": 0
      },
      {
        "month": "Dec",
        "year": 2026,
        "users": 0
      }
    ]
  }
}
```

**Behavior / pagination / filtering / sorting:** 12 month entries. Summary monthly_revenue always current month independent of chosen signup year. No pagination.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [subscription/views.py::AdminUserAnalyticsAPIView](subscription/views.py#L574).

### Admin message monitoring

<a id="endpoint-107"></a>

#### GET /api/v1/admin/messages/ — Read provider message summary and paginated records

**URL:** `GET {API_ORIGIN}/api/v1/admin/messages/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters:** none.

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminMessageListResponseSerializer](#schema-adminmessagelistresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "summary": {
      "total_messages": 0,
      "delivered_or_sent_messages": 0,
      "failed_messages": 0
    },
    "count": 0,
    "next": null,
    "previous": null,
    "results": []
  }
}
```

**Behavior / pagination / filtering / sorting:** All organizations, newest first. No search/status/direction filters. direction output mapped to sent/received. Summary global.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

No additional explicit local error response branch beyond these common categories.

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::AdminMessageListAPIView](sentdm/views.py#L201).

<a id="endpoint-108"></a>

#### GET /api/v1/admin/messages/{message_id}/ — Read provider message and raw metadata

**URL:** `GET {API_ORIGIN}/api/v1/admin/messages/{message_id}/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `message_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters:** none consumed by this view.

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminMessageDetailResponseSerializer](#schema-adminmessagedetailresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "id": 1,
    "user": {
      "id": null,
      "name": "Example Business",
      "phone": "example",
      "profile_pic": null,
      "is_chesera_user": false
    },
    "contact": {
      "id": null,
      "name": "Example Business",
      "phone": "example"
    },
    "receiver": {
      "id": null,
      "name": "Example Business",
      "phone": "example"
    },
    "message": "Please help with setup.",
    "status": "sent",
    "direction": "sent",
    "timestamp": "2026-10-19T06:00:00Z",
    "conversation_id": null,
    "from_user": {
      "id": null,
      "name": "Example Business",
      "phone": "example",
      "profile_pic": null,
      "is_chesera_user": false
    },
    "to": {
      "id": null,
      "name": "Example Business",
      "phone": "example"
    },
    "content": "Hello",
    "metadata": {},
    "channel": "example",
    "sent_message_id": "example"
  }
}
```

**Behavior / pagination / filtering / sorting:** message_id integer SentDMMessage ID; NOT communications.Message ID. metadata is raw_response; channel and sent_message_id included.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Message not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::AdminMessageDetailAPIView](sentdm/views.py#L228).

<a id="endpoint-109"></a>

#### GET /api/v1/admin/conversations/{conversation_id}/messages/ — Read admin conversation timeline

**URL:** `GET {API_ORIGIN}/api/v1/admin/conversations/{conversation_id}/messages/`. **Authentication:** Staff JWT. Token lifetime/rotation and permission meanings: section 1.

**Request headers:** Accept: application/json; Authorization: Bearer <access-token>; No Content-Type needed for a bodyless request.

**Path parameters**

| Name | Type | Required | Description |
| --- | --- | --- | --- |
| `conversation_id` | integer | Required | Resource identifier; see lookup/scope notes below. |

**Query parameters**

| Name | Type | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `page` | integer | Optional | 1 | One-based page; invalid/out-of-range page returns framework 404. |
| `page_size` | integer | Optional | 20 | Maximum 100; invalid/nonpositive size falls back to default in standard DRF pagination. |

**Request body:** none required; no body fields consumed.

**File upload:** None for this operation.

**Success:** HTTP **200**. Body: [AdminConversationMessagesResponseSerializer](#schema-adminconversationmessagesresponseserializer).

**Success example:**

```json
{
  "success": true,
  "data": {
    "conversation_id": 0,
    "chesera_user": {
      "id": null,
      "name": "Example Business",
      "phone": "example",
      "profile_pic": null,
      "is_chesera_user": false
    },
    "receiver": {
      "id": null,
      "name": "Example Business",
      "phone": "example"
    },
    "total_messages": 0,
    "count": 0,
    "next": null,
    "previous": null,
    "results": []
  }
}
```

**Behavior / pagination / filtering / sorting:** conversation_id integer communications.Conversation ID. Reads SentDMMessage rows with this FK, oldest first; differs from client lead conversation source table. status nested {value:string,channel:string,sent_message_id:string}.

**Errors:** E401 (JWT); E403 (Staff JWT); E405/E406/E415 (framework protocol handling); E500 (unhandled exceptions; body Unconfirmed); E404 (invalid page). Common response examples and body types are defined in section 2.

| HTTP status | Condition / response |
| --- | --- |
| 404 | Endpoint-specific branch; exact local message shown below. |

HTTP 404 example:

```json
{
  "detail": "Conversation not found."
}
```

**Flutter integration:** No corresponding mobile caller/screen found; backend/admin/provider operation only.

**Source:** [sentdm/views.py::AdminConversationMessagesAPIView](sentdm/views.py#L244).

### Router-generated and nonversioned surfaces

These are registered surfaces, not additional Flutter business APIs. Third-party internal URL names and response bodies cannot be exhaustively recovered from this repository alone; dependencies were not installed. They are explicitly **Unconfirmed**, rather than guessed as mobile endpoints.

| Method / surface | Full path | Auth / purpose | Request, success and error contract | Flutter |
| --- | --- | --- | --- | --- |
| GET (HEAD/OPTIONS inherited) | `{API_ORIGIN}/api/v1/` | DRF DefaultRouter API root | Core router is first matching empty include; normally 200 object with business-types and industries URL strings. Other routers' roots at the same prefix are shadowed. No body, path/query parameters or files. Common negotiation/dispatch errors apply. | None |
| Router format variants | `{API_ORIGIN}/api/v1/<router-resource>.{format}` and detail/action equivalents | Same permission as underlying operation | DefaultRouter creates format-suffix aliases; `format` is renderer suffix, typically json. Not added to manually declared APIView paths by this repository. Exact regex behavior depends on installed DRF. | Use canonical slash paths |
| GET | `{API_ORIGIN}/api/schema/` | drf-spectacular schema; project sets no explicit permission override | OpenAPI document, normally 200; Accept/format/version/language behavior comes from dependency, **Unconfirmed** here. No app body/file upload. Inaccurate annotations listed in section 6. | Developer tooling |
| GET | `{API_ORIGIN}/api/docs/` | Swagger UI | Normally 200 HTML referencing schema; auth/headers/query/error details inherited from drf-spectacular, **Unconfirmed** here. No app JSON contract. | Developer tooling |
| GET | `{API_ORIGIN}/api/redoc/` | ReDoc UI | Normally 200 HTML; same dependency boundary as docs. | Developer tooling |
| Django admin include | `{API_ORIGIN}/admin/` and registered model-admin subroutes | Django staff session login / CSRF; not JWT REST | Admin HTML CRUD/action routes generated by Django/admin registrations. Exact model subroute inventory, redirects, forms and errors are dependency-generated and **Unconfirmed** as API contracts; no Flutter consumer. | None |
| CKEditor include | `{API_ORIGIN}/ckeditor5/…` | Third-party django_ckeditor_5 URLconf | Exact child paths, methods, permissions, multipart names and response codes **Unconfirmed** because package URL source is not in repository. `CKEDITOR_5_UPLOAD_PATH="uploads/"`; storage FileSystemStorage. Also absent from INSTALLED_APPS list despite package include/field imports; verify runtime setup. | None |
| DEBUG media/static helpers | `{API_ORIGIN}/media/<path>`, `{API_ORIGIN}/static/<path>` under applicable local DEBUG settings | File serving, no app JWT contract | Django static helpers enabled only DEBUG; S3 absolute media URLs change behavior. WhiteNoise also handles static deployment. GET/HEAD file responses, missing-file/error body dependency-controlled. | Returned image/file URLs |

Example router root (not an all-endpoint directory):

```json
{"business-types":"https://api.trychesera.com/api/v1/business-types/","industries":"https://api.trychesera.com/api/v1/industries/"}
```

The business router's generated root at `/api/v1/me/` is shadowed by the earlier explicit CurrentUserAPIView path. HEAD/OPTIONS availability follows each underlying view: Contact allows get/post/patch/delete/head/options; Lead allows get/patch/head/options; terms/privacy admin update classes explicitly permit only patch. TRACE and arbitrary methods are not supported business operations.

### Admin notification websocket

**Name/purpose:** push notifications to admins. **URL:** `wss://<API_ORIGIN-host>/ws/admin/notifications/?token=<access-jwt>` (or ws for local HTTP), outside `/api/v1/`. Source: [notifications/routing.py](notifications/routing.py), [notifications/consumers.py](notifications/consumers.py), [cheshara_config/asgi.py](cheshara_config/asgi.py).

**Authentication:** JWT supplied as required `token` query string, not Authorization header. Same token lifetime as REST. User must be staff, superuser or user_type=ADMIN. Missing/invalid token or disallowed user closes with websocket code **4003**. This is not HTTP 4003. No refresh inside websocket; expiry after connection is not rechecked by this consumer. Normal mobile clients are expressly REST-only.

**Path parameters:** none. **Other query parameters / file uploads / pagination / sorting:** none. **Headers:** websocket Upgrade handshake headers managed by client; no custom header authentication. **Success:** websocket accepted, then:

```json
{"type":"connection_established","message":"Connected to admin notification service.","unread_count":2}
```

**Request messages:** JSON objects. `action` string is mark_read or mark_all_read. notification_id is a UUID string required for the mark_read branch; no serializer validation. Missing/unknown action or invalid JSON text is ignored; malformed UUID may cause unhandled failure, **Unconfirmed close code**.

```json
{"action":"mark_read","notification_id":"11111111-1111-4111-8111-111111111111"}
```

```json
{"action":"mark_all_read"}
```

**Acknowledgement:** `{type:"unread_count",count:integer}`. Missing owned notification on mark_read is ignored, then current count returned.

```json
{"type":"unread_count","count":0}
```

**Push event:** type/string identifiers/title/body/priority/created_at; data JSON object; unread_count integer (fields may be null if omitted by producer).

```json
{"type":"notification","notification_id":"11111111-1111-4111-8111-111111111111","notification_type":"system_alert","title":"Maintenance mode enabled","body":"Please check back shortly.","data":{"maintenance_mode":true},"priority":"high","created_at":"2026-10-19T06:00:00Z","unread_count":1}
```

**Error example:** close frame code 4003, with no JSON error body defined. Other connection/infrastructure errors are Unconfirmed. **Flutter:** no websocket client found. WSGI-only Docker command cannot serve this ASGI consumer; actual deployment protocol server must be confirmed.

## 4. Shared data models and schemas

Tables below are the field-level contract derived from serializers and models, with runtime deviations explicitly noted. “Input requirement” describes creation/full update; PATCH relaxes it unless stated. Read-only/write-only flags apply to input/output respectively, not to nullability. Defaults are model/serializer defaults on creation, not values resent by PATCH. The response serializers used only as OpenAPI annotations do not constrain view-built dictionaries. A schema reference in section 3 includes all nested schemas here. JSONField content is unconstrained unless service notes specify otherwise; do not invent keys.

### Runtime schema caveats and derived fields

| Schema / field | Actual behavior |
| --- | --- |
| CurrentUserDataSerializer.plan_type / expires_at | Optional in GET /me; runtime one-element array of string-or-null / datetime-or-null when active subscription exists, not scalar as annotation declares. |
| CurrentUserCheseraNumberSerializer.qr_code_base64 | `data:image/png;base64,<encoded PNG>` string or null; qr_payload is `sms:<number>` or null. |
| OrganizationSerializer.business_type / industry | Integer FK IDs on write; name strings or null on read. Setup serializer returns IDs, not names. |
| OrganizationSerializer.logo | URL string or null, read-only SerializerMethodField; updating logo through PATCH business-profile is not supported by this serializer. Setup accepts logo upload. |
| OrganizationSerializer.has_sentdm_whatsapp_config | Runtime boolean inserted by to_representation; true only when all three stored WhatsApp credentials are nonblank. Access token removed from this representation, but WhatsApp config GET separately returns it. |
| OrganizationSerializer owner/status/is_verified/is_demo/is_onboarding_completed/onboarding_step | Exposed because fields="__all__" and not explicitly read-only; document actual exposure, not intended permissions. owner is user integer FK; normal use should leave it unchanged. |
| Organization.name validation | An earlier clean() method specifies nonempty/minimum 3 characters, but a second clean() later in the same class overrides it. Do not promise a three-character minimum. Model full_clean still enforces ordinary field validation during save. |
| Legacy PhoneNumberSerializer.verification | LocalVerificationSerializer includes nonexistent model field is_verified; get_or_create(phone_number=...) omits required organization. Serializing an existing phone can raise 500. Exact no-phone representation is Unconfirmed. |
| LeadSerializer.business_name | Explicit serializer CharField(source=company) remains writable despite Meta.read_only_fields entry; no serializer max_length explicitly declared on alias. |
| Lead score / score_percentage / response_rate | score is nonnegative PositiveSmallIntegerField with no explicit 100 cap. score_percentage clamps integer score to 0..100. response_rate is integer percent min(round(outbound/inbound*100),100), or 0 if inbound=0. Flutter values are 0..1 doubles. |
| Lead days_in_pipeline / last_activity_time_ago | Date difference since creation, >=0; relative text derived from last_message_at or updated_at/created_at. Not suitable as an authoritative timestamp. |
| LeadDetail.conversation | Array of all communications.Message records for lead, ascending created_at, despite comments referring to compact response. |
| LeadInbox.last_message / unread_messages | Last communications.Message object or null; unread uses Sum(conversations__unread_messages, distinct=True), potentially undercounting equal counter values. |
| ContactSerializer.lead_id | Integer or null despite schema annotation int. is_lead true when linked_lead or reverse lead_record exists. |
| AdminUserDetailSerializer | View merges ALL AdminUserListItemSerializer keys in addition to detail keys: user_name, business_name, profile_pic, phone, is_active, joined_date etc. Response detail annotation omits some of those. Include these extra fields in a tolerant decoder. |
| Admin raw money fields | total_revenue.value, revenue.value, lead_conversion_percent.value, lifetime_spent, monthly revenue totals and monthly_revenue are raw Decimal values in view dictionaries, normally JSON numbers. Their declared DecimalField annotations are not used to serialize those responses. UserSubscriptionSerializer.amount uses a decimal string or null. |
| CurrentUserSubscriptionSummarySerializer | Documentation annotation only; actual active_subscription is UserSubscriptionSerializer, which is authoritative for fields/nulls. |
| SentDMComplianceReadiness*.messaging_use_case_us | Omitted in no-organization response, present otherwise. Missing fields/messages are readiness results; incomplete GET is 200. |
| SentDMProfileActionResponseSerializer | create includes sandbox; WhatsApp connect omits sandbox. sentdm_response/raw_response are opaque provider JSON; exact nested types Unconfirmed. |
| SentDMProfileStatus | Model choices incomplete/processing/submitted/approved/failed; normalization also accepts upstream completed/active as approved. Number view checks approved or literal active. |
| Notification types | welcome, new_user, subscription_created, subscription_active, sentdm_profile_requested, sentdm_profile_completed, sentdm_campaign_requested, whatsapp_connection_requested, new_lead, message_received, follow_up_scheduled, follow_up_sent, follow_up_failed, system_alert. |
| Notification data | Arbitrary JSON object from notification producer; no single enforced client navigation schema. |
| Support content | Terms/privacy rich-text HTML string; missing singleton read representation Unconfirmed. FAQ answer is plain CharField <=500. |
| UserSubscription input defaults | product_id, plan_type, medium and tokens are blank/defaultable; no required paid amount/product enforcement. Conditional google/apple token requirements only run when that medium supplied. JSON `{}` can pass serializer rules. |

### Cross-field validation and messaging readiness

**Business WhatsApp fields:** `sentdm_whatsapp_waba_id`, `sentdm_whatsapp_phone_number_id`, `sentdm_whatsapp_access_token` must be all nonblank or all empty. Setup validates against submitted values; profile PATCH merges missing values from existing instance. Failure dictionary has sentdm_whatsapp and missing_fields. Exact message:

```json
{"sentdm_whatsapp":"To connect a dedicated WhatsApp Business Account, waba_id, phone_number_id, and access_token are all required. Leave all three blank to skip WhatsApp.","missing_fields":["sentdm_whatsapp_phone_number_id","sentdm_whatsapp_access_token"]}
```

Business setup wraps/normalizes that dictionary under success=false/detail; ordinary business PATCH raises it through DRF. Settings current/toggle access a missing organization without a handled 404. The all-notification action can write null if its operationally necessary all_notification value is omitted.

**Sender profile / campaign readiness** is stricter than saving Organization. Source: [sentdm/services.py](sentdm/services.py), SENTDM_10DLC_REQUIRED_FIELDS and validate_sentdm_structured_opt_in. These string fields must be nonblank:

- sentdm_legal_name, sentdm_tax_id, sentdm_tax_id_type, sentdm_entity_type.
- sentdm_brand_street, sentdm_brand_city, sentdm_brand_state, sentdm_brand_postal_code.
- sentdm_authorized_rep_name, sentdm_authorized_rep_email, sentdm_authorized_rep_phone, sentdm_support_email.
- sentdm_privacy_policy_url, sentdm_terms_url, sentdm_opt_in_method, sentdm_sms_disclaimer_text.
- sentdm_messaging_use_case, sentdm_messaging_use_case_us, sentdm_sample_message_1.
- sentdm_opt_in_confirmation_message, sentdm_opt_out_confirmation_message, sentdm_help_response_message.

Each failure appears as its exact field name in missing_fields and a human message in messages. Remaining conditional checks:

| Condition | Additional readiness requirement / explicit message |
| --- | --- |
| Any opt-in flow | sentdm_privacy_policy_no_mobile_sharing=true. “Confirm that the privacy policy says mobile information will not be sold or shared with third parties for promotional or marketing purposes.” |
| Invalid nonempty method | “Opt-in method must be one of: web, spoken, physical, subscriber_initiated.” |
| web or physical | sentdm_sms_consent_optional=true, sentdm_sms_checkbox_not_prefilled=true. “SMS consent must be optional and distinct from general form submission.” / “The SMS consent checkbox must not be prefilled.” |
| web | sentdm_opt_in_starting_url, either sentdm_opt_in_form_url or sentdm_opt_in_url, and sentdm_opt_in_checkbox_text required. |
| spoken | sentdm_opt_in_description required to describe verbal script. |
| physical | sentdm_opt_in_description plus sentdm_opt_in_screenshot_url required. |
| subscriber_initiated | sentdm_opt_in_description required to explain published number/keywords/disclosures. |
| MARKETING use case | sentdm_marketing_messages_disclosed=true. |
| POLITICAL or CHARITY | sentdm_donation_solicitation_disclosed=true. |
| MARKETING, MIXED or LOW_VOLUME | At least two nonblank sample fields among sample_message_1..3 (sample 1 is always required); otherwise missing sentdm_sample_message_2. |
| Campaign readiness only | Sender profile must exist; missing sentdm_profile message is “Create a Sent.dm Sender Profile before submitting a 10DLC campaign.” |

Sample readiness errors are included on create endpoints; the missing_fields/messages structures are not a fixed serializer field-error list. Provider-side allowed enum values for legal entity, vertical and use-case strings beyond local conditions are **Unconfirmed**. Do not treat illustrative Flutter dropdown labels as provider enums. A positive daily volume is not checked by local readiness; campaign volume formatting follows service code.

**Password validators** configured: UserAttributeSimilarityValidator, MinimumLengthValidator, CommonPasswordValidator, NumericPasswordValidator; no options overridden. Effective library defaults and exact messages are **Unconfirmed** in this audit; do not promise arbitrary min length or 422 status. The current-password and mismatch strings are documented at endpoint.

### Webhook payload extraction and signature

These are accepted keys, **not a provider-mandated schema**. Extraction takes the first nonempty scalar among aliases, recursively searching containers payload, data, message, event, contact, sender, recipient. Values cast to strings; channel and direction lowercased.

| Meaning | Accepted aliases / type |
| --- | --- |
| Provider profile ID | profile_id, profileId, sender_profile_id, senderProfileId; scalar converted to string |
| Message ID | message_id, messageId, id, sid; scalar |
| Event type | sub_type, subType, type, event_type, eventType, event; scalar |
| Direction | direction; scalar |
| Channel | channel, preferred_channel; scalar; default auto |
| Body | text, body, message, content; scalar |
| Sender phone | from_number, fromNumber, from, sender, sender_number, senderNumber, contact_number, contactNumber, customer_number, customerNumber, inbound_number, inboundNumber |
| Recipient phone | to_number, toNumber, to, recipient, recipient_number, recipientNumber, business_number, businessNumber, outbound_number, outboundNumber |

No payload field is validated as required at HTTP acceptance; missing routing data can be stored without producing a lead. Non-object JSON can cause unhandled errors because code calls .get; malformed JSON is stored under raw by create_webhook_event. profile-ready specifically reads top-level profileId/profile_id/status. Phone extraction recursively considers `sending_phone_number`, `sendingPhoneNumber`, `phone_number`, `phoneNumber`, `number` (see source for additional aliases).

Signature is exact `v1,<base64 digest>`, HMAC-SHA256 over `<x-webhook-id>.<x-webhook-timestamp>.<raw-request-body>`. Secret strips whsec_ then attempts strict base64 decoding; on failure uses original secret bytes. Timestamp is integer Unix seconds with absolute skew <= SENTDM_WEBHOOK_TOLERANCE_SECONDS (default 300). No secret means verification fails; DEBUG=True explicitly permits unverified events. Neither webhook requires bearer JWT.

### CSV result schema details

| Field | Type / contents |
| --- | --- |
| created_count, duplicate_count, error_count | integer counts |
| created | array of {id:integer, full_name:string, contact_number:string} |
| duplicates | array of {row:integer, full_name:string, country_code:string, phone_number:string, contact_number:string, email:string, business_name:string, reason:string} |
| errors | array of {row:integer, reason:string} |
| Duplicate reason | “Duplicate in uploaded CSV.” or “Contact already exists.” |
| Invalid row reason | “phone_number is required.” |

No business_name/notes are discarded by backend CSV creation, but Flutter ContactModel currently cannot retain those fields. CSV normalization differs from Flutter's last-10-digits deduplication.

<a id="schema-adminlogindataserializer"></a>

### AdminLoginDataSerializer

Source: [accounts/serializers.py:242](accounts/serializers.py#L242).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `access` | string | Required | `—` | — |
| `refresh` | string | Required | `—` | — |
| `user` | [AdminUserDataSerializer](#schema-adminuserdataserializer) | Required | `—` | — |

<a id="schema-adminloginresponseserializer"></a>

### AdminLoginResponseSerializer

Source: [accounts/serializers.py:248](accounts/serializers.py#L248).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [AdminLoginDataSerializer](#schema-adminlogindataserializer) | Required | `—` | — |

<a id="schema-adminloginserializer"></a>

### AdminLoginSerializer

Source: [accounts/serializers.py:114](accounts/serializers.py#L114).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |
| `password` | string | Required | `—` | write-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate` | `Invalid credentials.` |
| `validate` | `Permission denied.` |

<a id="schema-adminprofileresponseserializer"></a>

### AdminProfileResponseSerializer

Source: [accounts/serializers.py:287](accounts/serializers.py#L287).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [AdminProfileSerializer](#schema-adminprofileserializer) | Required | `—` | — |

<a id="schema-adminprofileserializer"></a>

### AdminProfileSerializer

Source: [accounts/serializers.py:254](accounts/serializers.py#L254); model [User](accounts/models.py#L9).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `full_name` | string | Optional | `—` | max_length=100; blank string allowed |
| `email` | string or null | Optional | `—` | blank string allowed; email validation |
| `phone_number` | string | Read-only | `—` | max_length=30; unique; read-only |
| `profile_picture` | file on write; URL string on read or null | Optional | `—` | storage path: users/profile/; image validation; binary multipart, not base64 JSON |
| `user_type` | string | Read-only | `CLIENT` | max_length=20; choices: ['CLIENT', 'ADMIN', 'SUPER_ADMIN']; read-only |
| `is_staff` | boolean | Read-only | `False` | read-only |
| `last_activity_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_email` | `A user with this email already exists.` |
| `validate_full_name` | `Full name cannot be empty.` |

<a id="schema-adminuserdataserializer"></a>

### AdminUserDataSerializer

Source: [accounts/serializers.py:234](accounts/serializers.py#L234).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `phone_number` | string | Required | `—` | — |
| `full_name` | string | Required | `—` | blank string allowed |
| `user_type` | string | Required | `—` | — |

<a id="schema-adminuserdeleteresponseserializer"></a>

### AdminUserDeleteResponseSerializer

Source: [accounts/serializers.py:595](accounts/serializers.py#L595).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |

<a id="schema-adminuserdetailresponseserializer"></a>

### AdminUserDetailResponseSerializer

Source: [accounts/serializers.py:580](accounts/serializers.py#L580).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminUserDetailSerializer](#schema-adminuserdetailserializer) | Required | `—` | — |

<a id="schema-adminuserdetailserializer"></a>

### AdminUserDetailSerializer

Source: [accounts/serializers.py:551](accounts/serializers.py#L551).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user_id` | integer | Required | `—` | — |
| `full_name` | string | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `phone_number` | string | Required | `—` | — |
| `city` | string | Required | `—` | blank string allowed |
| `country` | string | Required | `—` | blank string allowed |
| `country_code` | string | Required | `—` | blank string allowed |
| `timezone` | string | Required | `—` | blank string allowed |
| `profile_picture` | string or null | Required | `—` | blank string allowed |
| `user_type` | string | Required | `—` | — |
| `is_phone_verified` | boolean | Required | `—` | — |
| `is_active` | boolean | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `plan` | string | Required | `—` | — |
| `messages_sent_count` | integer | Required | `—` | — |
| `leads_count` | integer | Required | `—` | — |
| `days_active` | integer | Required | `—` | — |
| `response_rate` | number | Required | `—` | — |
| `business_type` | string or null | Required | `—` | blank string allowed |
| `chesera_number` | string or null | Required | `—` | blank string allowed |
| `joined_date` | string (ISO 8601 datetime) | Required | `—` | — |
| `last_active` | string | Required | `—` | blank string allowed |
| `last_activity_at` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `organization` | AdminUserOrganizationDetailSerializer or null | Required | `—` | — |
| `subscription` | AdminUserSubscriptionDetailSerializer or null | Required | `—` | — |
| `user_name` | string | Required | `—` | blank string allowed |
| `business_name` | string or null | Required | `—` | blank string allowed |
| `profile_pic` | string or null | Required | `—` | blank string allowed |
| `phone` | string | Required | `—` | — |

<a id="schema-adminuserlistitemserializer"></a>

### AdminUserListItemSerializer

Source: [accounts/serializers.py:491](accounts/serializers.py#L491).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user_id` | integer | Required | `—` | — |
| `user_name` | string | Required | `—` | blank string allowed |
| `business_name` | string or null | Required | `—` | blank string allowed |
| `profile_pic` | string or null | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `phone` | string | Required | `—` | — |
| `plan` | string | Required | `—` | — |
| `messages_sent_count` | integer | Required | `—` | — |
| `leads_count` | integer | Required | `—` | — |
| `is_active` | boolean | Required | `—` | — |
| `joined_date` | string (ISO 8601 datetime) | Required | `—` | — |

<a id="schema-adminuserlistresponsedataserializer"></a>

### AdminUserListResponseDataSerializer

Source: [accounts/serializers.py:513](accounts/serializers.py#L513).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `summary` | [AdminUserListSummarySerializer](#schema-adminuserlistsummaryserializer) | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | AdminUserListItemSerializer[] | Required | `—` | — |

<a id="schema-adminuserlistresponseserializer"></a>

### AdminUserListResponseSerializer

Source: [accounts/serializers.py:521](accounts/serializers.py#L521).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminUserListResponseDataSerializer](#schema-adminuserlistresponsedataserializer) | Required | `—` | — |

<a id="schema-adminuserlistsummaryserializer"></a>

### AdminUserListSummarySerializer

Source: [accounts/serializers.py:506](accounts/serializers.py#L506).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total_users` | integer | Required | `—` | — |
| `total_active` | integer | Required | `—` | — |
| `total_blocked` | integer | Required | `—` | — |
| `total_on_trial` | integer | Required | `—` | — |

<a id="schema-adminuserorganizationdetailserializer"></a>

### AdminUserOrganizationDetailSerializer

Source: [accounts/serializers.py:541](accounts/serializers.py#L541).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer or null | Required | `—` | — |
| `name` | string or null | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `website` | string | Required | `—` | blank string allowed |
| `country` | string | Required | `—` | blank string allowed |
| `business_type` | string | Required | `—` | blank string allowed |
| `is_onboarding_completed` | boolean | Required | `—` | — |

<a id="schema-adminusersubscriptiondetailserializer"></a>

### AdminUserSubscriptionDetailSerializer

Source: [accounts/serializers.py:526](accounts/serializers.py#L526).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer or null | Required | `—` | — |
| `plan` | string | Required | `—` | — |
| `price` | string | Required | `—` | blank string allowed |
| `plan_type` | string | Required | `—` | blank string allowed |
| `product_id` | string | Required | `—` | blank string allowed |
| `status` | string | Required | `—` | blank string allowed |
| `is_active` | boolean | Required | `—` | — |
| `medium` | string | Required | `—` | blank string allowed |
| `start_date` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `next_renewal` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `purchase_date` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `expiry_date` | string (ISO 8601 datetime) or null | Required | `—` | — |

<a id="schema-adminusertoggleactiveresponseserializer"></a>

### AdminUserToggleActiveResponseSerializer

Source: [accounts/serializers.py:589](accounts/serializers.py#L589).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [AdminUserDetailSerializer](#schema-adminuserdetailserializer) | Required | `—` | — |

<a id="schema-adminusertoggleactiveserializer"></a>

### AdminUserToggleActiveSerializer

Source: [accounts/serializers.py:585](accounts/serializers.py#L585).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `is_active` | boolean | Required | `—` | — |

<a id="schema-authenticateduserdataserializer"></a>

### AuthenticatedUserDataSerializer

Source: [accounts/serializers.py:209](accounts/serializers.py#L209).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `phone_number` | string | Required | `—` | — |
| `full_name` | string | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `city` | string | Required | `—` | blank string allowed |
| `country` | string | Required | `—` | blank string allowed |
| `country_code` | string | Required | `—` | blank string allowed |
| `user_type` | string | Required | `—` | — |
| `is_phone_verified` | boolean | Required | `—` | — |

<a id="schema-changepasswordresponseserializer"></a>

### ChangePasswordResponseSerializer

Source: [accounts/serializers.py:324](accounts/serializers.py#L324).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |

<a id="schema-changepasswordserializer"></a>

### ChangePasswordSerializer

Source: [accounts/serializers.py:299](accounts/serializers.py#L299).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `current_password` | string | Required | `—` | write-only |
| `new_password` | string | Required | `—` | write-only |
| `confirm_new_password` | string | Required | `—` | write-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_current_password` | `Current password is incorrect.` |
| `validate` | `confirm_new_password`; `New password and confirmation do not match.` |

<a id="schema-clientsendotpdataserializer"></a>

### ClientSendOTPDataSerializer

Source: [accounts/serializers.py:198](accounts/serializers.py#L198).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | — |
| `is_new_user` | boolean | Required | `—` | — |

<a id="schema-clientsendotpresponseserializer"></a>

### ClientSendOTPResponseSerializer

Source: [accounts/serializers.py:203](accounts/serializers.py#L203).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [ClientSendOTPDataSerializer](#schema-clientsendotpdataserializer) | Required | `—` | — |

<a id="schema-clientsendotpserializer"></a>

### ClientSendOTPSerializer

Source: [accounts/serializers.py:59](accounts/serializers.py#L59).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |

<a id="schema-clientsignupdataserializer"></a>

### ClientSignupDataSerializer

Source: [accounts/serializers.py:186](accounts/serializers.py#L186).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | — |
| `is_new_user` | boolean | Required | `—` | — |
| `user` | [CurrentUserSerializer](#schema-currentuserserializer) | Required | `—` | — |

<a id="schema-clientsignupresponseserializer"></a>

### ClientSignupResponseSerializer

Source: [accounts/serializers.py:192](accounts/serializers.py#L192).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [ClientSignupDataSerializer](#schema-clientsignupdataserializer) | Required | `—` | — |

<a id="schema-clientsignupserializer"></a>

### ClientSignupSerializer

Source: [accounts/serializers.py:13](accounts/serializers.py#L13).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `full_name` | string | Required | `—` | max_length=100 |
| `email` | string | Required | `—` | email validation |
| `phone_number` | string | Required | `—` | max_length=30 |
| `city` | string | Required | `—` | max_length=100 |
| `country` | string | Required | `—` | max_length=100 |
| `country_code` | string | Optional | `—` | max_length=10; blank string allowed |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_phone_number` | `Phone number is required.` |
| `validate_email` | `A verified user with this email already exists.` |
| `validate_full_name` | `Full name is required.` |
| `validate_city` | `City is required.` |
| `validate_country` | `Country is required.` |
| `validate` | `phone_number`; `A verified user with this phone number already exists. Please login instead.` |

<a id="schema-clientverifyotpdataserializer"></a>

### ClientVerifyOTPDataSerializer

Source: [accounts/serializers.py:221](accounts/serializers.py#L221).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `access` | string | Required | `—` | — |
| `refresh` | string | Required | `—` | — |
| `business_profile_exists` | boolean | Required | `—` | — |
| `user` | [AuthenticatedUserDataSerializer](#schema-authenticateduserdataserializer) | Required | `—` | — |

<a id="schema-clientverifyotpresponseserializer"></a>

### ClientVerifyOTPResponseSerializer

Source: [accounts/serializers.py:228](accounts/serializers.py#L228).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [ClientVerifyOTPDataSerializer](#schema-clientverifyotpdataserializer) | Required | `—` | — |

<a id="schema-clientverifyotpserializer"></a>

### ClientVerifyOTPSerializer

Source: [accounts/serializers.py:66](accounts/serializers.py#L66).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `phone_number` | string | Required | `—` | max_length=30 |
| `otp` | string | Required | `—` | max_length=10 |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate` | `OTP not found.` |

<a id="schema-currentusercheseranumberresponseserializer"></a>

### CurrentUserCheseraNumberResponseSerializer

Source: [accounts/serializers.py:383](accounts/serializers.py#L383).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [CurrentUserCheseraNumberSerializer](#schema-currentusercheseranumberserializer) | Required | `—` | — |

<a id="schema-currentusercheseranumberserializer"></a>

### CurrentUserCheseraNumberSerializer

Source: [accounts/serializers.py:167](accounts/serializers.py#L167).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `assigned` | boolean | Required | `—` | — |
| `phone_number` | string or null | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `number_assignment_status` | string | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `provider` | string | Required | `—` | — |
| `profile_id` | string or null | Required | `—` | — |
| `profile_status` | string or null | Required | `—` | — |
| `sms_rcs_active` | boolean | Required | `—` | — |
| `qr_payload` | string or null | Required | `—` | — |
| `qr_code_base64` | string or null | Required | `—` | — |

<a id="schema-currentuserdataserializer"></a>

### CurrentUserDataSerializer

Source: [accounts/serializers.py:366](accounts/serializers.py#L366).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `user` | [CurrentUserSerializer](#schema-currentuserserializer) | Required | `—` | — |
| `has_active_subscription` | boolean | Required | `—` | — |
| `free_trail_claimed` | boolean | Required | `—` | — |
| `free_trial_session` | string or null | Required | `—` | — |
| `plan_type` | array<string or null> (one element; runtime) | Optional | `—` | blank string allowed |
| `expires_at` | array<ISO 8601 datetime string or null> (one element; runtime) | Optional | `—` | — |
| `active_subscription` | CurrentUserSubscriptionSummarySerializer or null | Optional | `—` | — |
| `free_trial_number` | CurrentUserFreeTrialNumberSerializer or null | Optional | `—` | — |

<a id="schema-currentuserfreetrialnumberserializer"></a>

### CurrentUserFreeTrialNumberSerializer

Source: [accounts/serializers.py:355](accounts/serializers.py#L355).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Optional | `—` | — |
| `user` | integer | Optional | `—` | — |
| `free_trail` | integer | Optional | `—` | — |
| `trail_number` | string | Optional | `—` | — |
| `usages_count` | integer | Optional | `—` | — |
| `end_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `created_at` | string (ISO 8601 datetime) | Optional | `—` | — |
| `updated_at` | string (ISO 8601 datetime) | Optional | `—` | — |

<a id="schema-currentuserplanandprogressresponseserializer"></a>

### CurrentUserPlanAndProgressResponseSerializer

Source: [accounts/serializers.py:485](accounts/serializers.py#L485).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [UserPlanAndProgressDataSerializer](#schema-userplanandprogressdataserializer) | Required | `—` | — |

<a id="schema-currentuserresponseserializer"></a>

### CurrentUserResponseSerializer

Source: [accounts/serializers.py:377](accounts/serializers.py#L377).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [CurrentUserDataSerializer](#schema-currentuserdataserializer) | Required | `—` | — |

<a id="schema-currentuserserializer"></a>

### CurrentUserSerializer

Source: [accounts/serializers.py:135](accounts/serializers.py#L135); model [User](accounts/models.py#L9).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `phone_number` | string | Read-only | `—` | max_length=30; unique; read-only |
| `email` | string or null | Optional | `—` | blank string allowed; email validation |
| `full_name` | string | Optional | `—` | max_length=100; blank string allowed |
| `city` | string | Optional | `—` | max_length=100; blank string allowed |
| `country` | string | Optional | `—` | max_length=100; blank string allowed |
| `country_code` | string | Optional | `—` | max_length=10; blank string allowed |
| `timezone` | string | Optional | `—` | max_length=64; blank string allowed |
| `profile_picture` | file on write; URL string on read or null | Optional | `—` | storage path: users/profile/; image validation; binary multipart, not base64 JSON |
| `user_type` | string | Read-only | `CLIENT` | max_length=20; choices: ['CLIENT', 'ADMIN', 'SUPER_ADMIN']; read-only |
| `is_phone_verified` | boolean | Read-only | `False` | read-only |
| `last_activity_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_timezone` | `Enter a valid IANA timezone name, for example 'America/New_York', 'America/Chicago', 'Asia/Dhaka', or 'UTC'.` |

<a id="schema-currentusersubscriptionsummaryserializer"></a>

### CurrentUserSubscriptionSummarySerializer

Source: [accounts/serializers.py:329](accounts/serializers.py#L329).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `uuid` | string | Required | `—` | — |
| `user` | integer | Required | `—` | — |
| `organization` | integer or null | Required | `—` | — |
| `product_id` | string | Required | `—` | — |
| `plan_type` | string or null | Required | `—` | blank string allowed |
| `medium` | string | Required | `—` | — |
| `purchase_token` | string or null | Required | `—` | blank string allowed |
| `transaction_id` | string or null | Required | `—` | blank string allowed |
| `original_transaction_id` | string or null | Required | `—` | blank string allowed |
| `order_id` | string or null | Required | `—` | blank string allowed |
| `store_environment` | string or null | Required | `—` | blank string allowed |
| `store_status` | string or null | Required | `—` | blank string allowed |
| `is_subscription_active` | boolean or null | Required | `—` | — |
| `purchase_date` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `expiry_date` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `amount` | string (decimal) or null | Required | `—` | max_digits=10; decimal_places=2 |
| `currency_code` | string or null | Required | `—` | blank string allowed |
| `verification_payload` | JSON value | Required | `—` | — |
| `app_bundle_id` | string | Required | `—` | — |
| `is_active` | boolean | Required | `—` | — |
| `created_at` | string (ISO 8601 datetime) | Required | `—` | — |
| `updated_at` | string (ISO 8601 datetime) | Required | `—` | — |

<a id="schema-currentuserupdateresponseserializer"></a>

### CurrentUserUpdateResponseSerializer

Source: [accounts/serializers.py:293](accounts/serializers.py#L293).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [CurrentUserSerializer](#schema-currentuserserializer) | Required | `—` | — |

<a id="schema-sentdmcompliancereadinessresponseserializer"></a>

### SentDMComplianceReadinessResponseSerializer

Source: [accounts/serializers.py:404](accounts/serializers.py#L404).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `ready` | boolean | Required | `—` | — |
| `missing_fields` | array<string> | Required | `—` | — |
| `messages` | object<string, string> | Required | `—` | — |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `sample_message_count` | integer | Required | `—` | — |
| `messaging_use_case_us` | string | Optional | `—` | blank string allowed |

<a id="schema-usermessagingactivationserializer"></a>

### UserMessagingActivationSerializer

Source: [accounts/serializers.py:462](accounts/serializers.py#L462).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `status` | string | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `sms_rcs` | [UserPlanSMSRCSActivationSerializer](#schema-userplansmsrcsactivationserializer) | Required | `—` | — |
| `whatsapp` | [UserPlanWhatsAppStatusSerializer](#schema-userplanwhatsappstatusserializer) | Required | `—` | — |

<a id="schema-userplanandprogressdataserializer"></a>

### UserPlanAndProgressDataSerializer

Source: [accounts/serializers.py:469](accounts/serializers.py#L469).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `has_active_subscription` | boolean | Required | `—` | — |
| `plan_type` | string or null | Required | `—` | blank string allowed |
| `expires_at` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `active_subscription` | CurrentUserSubscriptionSummarySerializer or null | Required | `—` | — |
| `organization` | OrganizationSerializer or null | Required | `—` | — |
| `sentdm_compliance` | SentDMComplianceReadinessResponseSerializer or null | Required | `—` | — |
| `sentdm_profile` | UserPlanSentDMProfileSerializer or null | Required | `—` | — |
| `sentdm_campaign` | UserPlanSentDMCampaignSerializer or null | Required | `—` | — |
| `number_assignment_status` | string | Required | `—` | — |
| `sentdm_number` | [UserPlanSentDMNumberSerializer](#schema-userplansentdmnumberserializer) | Required | `—` | — |
| `whatsapp` | [UserPlanWhatsAppStatusSerializer](#schema-userplanwhatsappstatusserializer) | Required | `—` | — |
| `messaging_activation` | [UserMessagingActivationSerializer](#schema-usermessagingactivationserializer) | Required | `—` | — |
| `progress` | [UserPlanProgressSummarySerializer](#schema-userplanprogresssummaryserializer) | Required | `—` | — |

<a id="schema-userplanprogressstepserializer"></a>

### UserPlanProgressStepSerializer

Source: [accounts/serializers.py:388](accounts/serializers.py#L388).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `title` | string | Required | `—` | — |
| `completed` | boolean | Required | `—` | — |
| `percentage` | integer | Required | `—` | — |
| `description` | string | Required | `—` | blank string allowed |
| `key` | string | Optional | `—` | blank string allowed |
| `status` | string | Optional | `—` | blank string allowed |

<a id="schema-userplanprogresssummaryserializer"></a>

### UserPlanProgressSummarySerializer

Source: [accounts/serializers.py:397](accounts/serializers.py#L397).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total_steps` | integer | Required | `—` | — |
| `completed_steps` | integer | Required | `—` | — |
| `percentage` | integer | Required | `—` | — |
| `steps` | UserPlanProgressStepSerializer[] | Required | `—` | — |

<a id="schema-userplansmsrcsactivationserializer"></a>

### UserPlanSMSRCSActivationSerializer

Source: [accounts/serializers.py:453](accounts/serializers.py#L453).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `number_assigned` | boolean | Required | `—` | — |
| `number_assignment_status` | string | Required | `—` | — |
| `phone_number` | string or null | Required | `—` | — |
| `profile_status` | string or null | Required | `—` | — |
| `campaign_status` | string or null | Required | `—` | — |
| `active` | boolean | Required | `—` | — |

<a id="schema-userplansentdmcampaignserializer"></a>

### UserPlanSentDMCampaignSerializer

Source: [accounts/serializers.py:427](accounts/serializers.py#L427).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `campaign_id` | string | Required | `—` | blank string allowed |
| `name` | string | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `submitted_to_tcr` | boolean | Required | `—` | — |
| `sandbox` | boolean | Required | `—` | — |

<a id="schema-userplansentdmnumberserializer"></a>

### UserPlanSentDMNumberSerializer

Source: [accounts/serializers.py:436](accounts/serializers.py#L436).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `assigned` | boolean | Required | `—` | — |
| `phone_number` | string or null | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `number_assignment_status` | string | Required | `—` | — |
| `message` | string | Required | `—` | — |

<a id="schema-userplansentdmprofileserializer"></a>

### UserPlanSentDMProfileSerializer

Source: [accounts/serializers.py:413](accounts/serializers.py#L413).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `profile_id` | string | Required | `—` | — |
| `name` | string | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `phone_number` | string or null | Required | `—` | blank string allowed |
| `whatsapp_phone_number` | string or null | Required | `—` | blank string allowed |
| `whatsapp_connection_source` | string | Required | `—` | — |
| `whatsapp_connection_status` | string | Required | `—` | — |
| `whatsapp_connection_error` | string | Required | `—` | blank string allowed |
| `is_agent_whatsapp_active` | boolean | Required | `—` | — |
| `sandbox` | boolean | Required | `—` | — |

<a id="schema-userplanwhatsappstatusserializer"></a>

### UserPlanWhatsAppStatusSerializer

Source: [accounts/serializers.py:444](accounts/serializers.py#L444).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `status` | string | Required | `—` | — |
| `source` | string | Required | `—` | — |
| `active` | boolean | Required | `—` | — |
| `phone_number` | string or null | Required | `—` | — |
| `error` | string | Required | `—` | blank string allowed |
| `message` | string | Required | `—` | — |

<a id="schema-structuredmessageapiresponseserializer"></a>

### StructuredMessageAPIResponseSerializer

Source: [ai/serializers.py:26](ai/serializers.py#L26).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [StructuredMessageResponseSerializer](#schema-structuredmessageresponseserializer) | Required | `—` | — |

<a id="schema-structuredmessagerequestserializer"></a>

### StructuredMessageRequestSerializer

Source: [ai/serializers.py:4](ai/serializers.py#L4).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `tone` | string | Required | `—` | max_length=50 |
| `msg` | string | Required | `—` | — |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_tone` | `Tone is required.` |
| `validate_msg` | `Message is required.` |

<a id="schema-structuredmessageresponseserializer"></a>

### StructuredMessageResponseSerializer

Source: [ai/serializers.py:21](ai/serializers.py#L21).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `tone` | string | Required | `—` | — |
| `structured_msg` | string | Required | `—` | — |

<a id="schema-businessonboardingstatusdataserializer"></a>

### BusinessOnboardingStatusDataSerializer

Source: [business/serializers.py:188](business/serializers.py#L188).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `onboarding_step` | string | Required | `—` | — |

<a id="schema-businessonboardingstatusresponseserializer"></a>

### BusinessOnboardingStatusResponseSerializer

Source: [business/serializers.py:192](business/serializers.py#L192).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [BusinessOnboardingStatusDataSerializer](#schema-businessonboardingstatusdataserializer) | Required | `—` | — |

<a id="schema-localverificationserializer"></a>

### LocalVerificationSerializer

Source: [business/serializers.py:128](business/serializers.py#L128); model [LocalVerification](twilio_app/models.py#L218).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `is_verified` | Unconfirmed (serializer field absent from model) | Read-only | `—` | read-only |
| `complete_progress` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `status` | string or null | Optional | `NOT_STARTED` | max_length=50; choices: ['NOT_STARTED', 'MESSAGING_SERVICE', 'BRAND_SUBMITTED', 'BRAND_APPROVED', 'CAMPAIGN_SUBMITTED', 'VERIFIED', 'FAILED']; blank string allowed |
| `messaging_service` | integer or null | Optional | `—` | — |
| `a2p_brand` | integer or null | Optional | `—` | — |
| `a2p_campaign` | integer or null | Optional | `—` | — |

<a id="schema-notificationtoggleserializer"></a>

### NotificationToggleSerializer

Source: [business/serializers.py:175](business/serializers.py#L175).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `field` | string | Required | `—` | choices: ('push_notification_enabled', 'email_alert_enabled', 'sms_alert_enabled', 'instant_lead_alert', 'weekly_performance_report') |
| `value` | boolean | Required | `—` | — |

<a id="schema-organizationserializer"></a>

### OrganizationSerializer

Source: [business/serializers.py:89](business/serializers.py#L89); model [Organization](business/models.py#L17).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `ACTIVE` | max_length=20; choices: ['ACTIVE', 'INACTIVE', 'SUSPENDED'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `owner` | integer | Required | `—` | — |
| `name` | string | Required | `—` | max_length=255 |
| `logo` | string (URL) or null | Read-only | `—` | read-only |
| `country` | string | Optional | `US` | max_length=2; choices: ['US', 'CA', 'GB', 'AU', 'BD'] |
| `business_type` | string (reference name) or null | Optional | `—` | — |
| `industry` | string (reference name) or null | Optional | `—` | — |
| `business_registration_identifier` | string or null | Optional | `—` | max_length=255; blank string allowed |
| `business_registration_number` | string or null | Optional | `—` | max_length=255; blank string allowed |
| `description` | string | Optional | `empty string` | blank string allowed |
| `website` | string | Optional | `empty string` | blank string allowed; URL validation |
| `email` | string | Optional | `empty string` | blank string allowed; email validation |
| `business_hours` | JSON value | Optional | `{}` | — |
| `sentdm_legal_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_tax_id` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_tax_id_type` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_ein_issuing_country` | string | Optional | `US` | max_length=2; blank string allowed |
| `sentdm_entity_type` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_street` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_brand_city` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_brand_state` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_postal_code` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_vertical` | string | Optional | `PROFESSIONAL` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_authorized_rep_title` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_authorized_rep_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_support_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_support_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_privacy_policy_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_terms_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_method` | string | Optional | `empty string` | max_length=40; blank string allowed |
| `sentdm_opt_in_starting_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_form_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_screenshot_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_checkbox_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sms_disclaimer_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_privacy_policy_no_mobile_sharing` | boolean | Optional | `False` | — |
| `sentdm_sms_consent_optional` | boolean | Optional | `False` | — |
| `sentdm_sms_checkbox_not_prefilled` | boolean | Optional | `False` | — |
| `sentdm_marketing_messages_disclosed` | boolean | Optional | `False` | — |
| `sentdm_donation_solicitation_disclosed` | boolean | Optional | `False` | — |
| `sentdm_opt_in_description` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case_us` | string | Optional | `CUSTOMER_CARE` | max_length=60; blank string allowed |
| `sentdm_sample_message_1` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_2` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_3` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_in_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_out_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_help_response_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_expected_daily_volume` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `sentdm_whatsapp_waba_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_phone_number_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_access_token` | string | Optional | `empty string` | blank string allowed; write-only |
| `is_verified` | boolean | Optional | `False` | — |
| `is_demo` | boolean | Optional | `False` | — |
| `is_onboarding_completed` | boolean | Optional | `False` | — |
| `onboarding_step` | string | Optional | `ACCOUNT_CREATED` | max_length=50; choices: ['ACCOUNT_CREATED', 'PROFILE_COMPLETED', 'NUMBER_ASSIGNED', 'AI_CONFIGURED', 'COMPLETED'] |
| `lead_count` | integer | Read-only | `—` | read-only |
| `has_phone_number` | boolean | Read-only | `—` | read-only |
| `has_business_hours` | boolean | Read-only | `—` | read-only |
| `has_sentdm_whatsapp_config` | boolean | Read-only | `—` | read-only |

<a id="schema-organizationsetupserializer"></a>

### OrganizationSetupSerializer

Source: [business/serializers.py:33](business/serializers.py#L33); model [Organization](business/models.py#L17).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Required | `—` | max_length=255 |
| `logo` | file on write; URL string on read or null | Optional | `—` | storage path: organizations/logo/; image validation; binary multipart, not base64 JSON |
| `country` | string | Optional | `US` | max_length=2; choices: ['US', 'CA', 'GB', 'AU', 'BD'] |
| `business_type` | integer or null | Optional | `—` | — |
| `industry` | integer or null | Optional | `—` | — |
| `description` | string | Optional | `empty string` | blank string allowed |
| `website` | string | Optional | `empty string` | blank string allowed; URL validation |
| `email` | string | Optional | `empty string` | blank string allowed; email validation |
| `business_hours` | JSON value | Optional | `{}` | — |
| `sentdm_legal_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_tax_id` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_tax_id_type` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_ein_issuing_country` | string | Optional | `US` | max_length=2; blank string allowed |
| `sentdm_entity_type` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_street` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_brand_city` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_brand_state` | string | Optional | `empty string` | max_length=50; blank string allowed |
| `sentdm_brand_postal_code` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_vertical` | string | Optional | `PROFESSIONAL` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_name` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `sentdm_authorized_rep_title` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_authorized_rep_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_authorized_rep_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_support_email` | string | Optional | `empty string` | blank string allowed; email validation |
| `sentdm_support_phone` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `sentdm_privacy_policy_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_terms_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_method` | string | Optional | `empty string` | max_length=40; blank string allowed |
| `sentdm_opt_in_starting_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_form_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_screenshot_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `sentdm_opt_in_checkbox_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sms_disclaimer_text` | string | Optional | `empty string` | blank string allowed |
| `sentdm_privacy_policy_no_mobile_sharing` | boolean | Optional | `False` | — |
| `sentdm_sms_consent_optional` | boolean | Optional | `False` | — |
| `sentdm_sms_checkbox_not_prefilled` | boolean | Optional | `False` | — |
| `sentdm_marketing_messages_disclosed` | boolean | Optional | `False` | — |
| `sentdm_donation_solicitation_disclosed` | boolean | Optional | `False` | — |
| `sentdm_opt_in_description` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case` | string | Optional | `empty string` | blank string allowed |
| `sentdm_messaging_use_case_us` | string | Optional | `CUSTOMER_CARE` | max_length=60; blank string allowed |
| `sentdm_sample_message_1` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_2` | string | Optional | `empty string` | blank string allowed |
| `sentdm_sample_message_3` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_in_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_opt_out_confirmation_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_help_response_message` | string | Optional | `empty string` | blank string allowed |
| `sentdm_expected_daily_volume` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `sentdm_whatsapp_waba_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_phone_number_id` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `sentdm_whatsapp_access_token` | string | Optional | `empty string` | blank string allowed; write-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate` | `Business profile already exists.` |

<a id="schema-phonenumberserializer"></a>

### PhoneNumberSerializer

Source: [business/serializers.py:133](business/serializers.py#L133); model [PhoneNumber](business/models.py#L258).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `PENDING` | max_length=30; choices: ['ACTIVE', 'INACTIVE', 'PENDING', 'VERIFICATION REVIEW', 'VERIFICATION PENDING', 'VERIFICATION REJECTED', 'RELEASED', 'FAILED'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `organization` | integer | Required | `—` | — |
| `provider` | integer or null | Optional | `—` | — |
| `phone_number` | string | Required | `—` | max_length=30; unique |
| `provider_phone_sid` | string | Required | `—` | max_length=100; unique |
| `capabilities` | JSON value | Optional | `{}` | — |
| `configuration` | JSON value | Optional | `{}` | — |
| `metadata` | JSON value | Optional | `{}` | — |
| `country` | string or null | Optional | `—` | max_length=2; blank string allowed |
| `region` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `is_primary` | boolean | Optional | `True` | — |
| `purchased_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `released_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `last_synced_at` | string (ISO 8601 datetime) | Optional | `timezone.now` | — |
| `verification` | [LocalVerificationSerializer](#schema-localverificationserializer) | Read-only | `—` | read-only |
| `verification_steps` | array<object> | Read-only | `—` | read-only |

<a id="schema-provideraccountserializer"></a>

### ProviderAccountSerializer

Source: [business/serializers.py:123](business/serializers.py#L123); model [ProviderAccount](business/models.py#L233).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `active` | max_length=20; choices: ['active', 'suspended', 'disabled', 'pending', 'failed'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `user` | integer or null | Optional | `—` | — |
| `organization` | integer | Required | `—` | — |
| `provider` | string | Optional | `TWILIO` | max_length=20; choices: ['TWILIO'] |
| `account_sid` | string | Required | `—` | max_length=64; unique |
| `owner_account_sid` | string or null | Optional | `—` | max_length=64; blank string allowed |
| `friendly_name` | string | Required | `—` | max_length=255 |
| `auth_token` | string or null | Optional | `—` | max_length=255; blank string allowed |
| `webhook_url` | string | Optional | `empty string` | blank string allowed; URL validation |
| `webhook_secret` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `last_synced_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `metadata` | JSON value | Optional | `{}` | — |

<a id="schema-updatebusinesssettingserializer"></a>

### UpdateBusinessSettingSerializer

Source: [business/serializers.py:79](business/serializers.py#L79); model [BusinessSetting](business/models.py#L189).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `reply_tone` | string | Optional | `friendly` | max_length=50; choices: ['professional', 'friendly', 'casual'] |
| `auto_reply_enabled` | boolean | Optional | `True` | — |
| `reply_speed` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `auto_follow_up` | boolean | Optional | `True` | — |
| `auto_welcome_message_enabled` | boolean | Optional | `False` | — |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_reply_speed` | `Reply speed must be greater than or equal to 0.` |

<a id="schema-usernotificationsettingsserializer"></a>

### UserNotificationSettingsSerializer

Source: [business/serializers.py:169](business/serializers.py#L169); model [UserNotificationSettings](business/models.py#L320).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `all_notification` | boolean | Optional | `True` | — |
| `push_notification_enabled` | boolean | Optional | `True` | — |
| `email_alert_enabled` | boolean | Optional | `True` | — |
| `sms_alert_enabled` | boolean | Optional | `False` | — |
| `instant_lead_alert` | boolean | Optional | `True` | — |
| `weekly_performance_report` | boolean | Optional | `True` | — |

<a id="schema-welcomemessagepresetdataserializer"></a>

### WelcomeMessagePresetDataSerializer

Source: [communications/serializers.py:45](communications/serializers.py#L45).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `templates` | WelcomeTemplatePresetSerializer[] | Optional | `—` | — |
| `template` | [WelcomeTemplatePresetSerializer](#schema-welcometemplatepresetserializer) | Optional | `—` | — |
| `selected` | WelcomeMessageTemplateSerializer or null | Required | `—` | — |

<a id="schema-welcomemessagepresetresponseserializer"></a>

### WelcomeMessagePresetResponseSerializer

Source: [communications/serializers.py:51](communications/serializers.py#L51).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [WelcomeMessagePresetDataSerializer](#schema-welcomemessagepresetdataserializer) | Required | `—` | — |

<a id="schema-welcomemessageselectionresponseserializer"></a>

### WelcomeMessageSelectionResponseSerializer

Source: [communications/serializers.py:66](communications/serializers.py#L66).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [WelcomeMessageTemplateSerializer](#schema-welcomemessagetemplateserializer) | Required | `—` | — |

<a id="schema-welcomemessageselectionserializer"></a>

### WelcomeMessageSelectionSerializer

Source: [communications/serializers.py:16](communications/serializers.py#L16).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `template` | string | Required | `—` | choices: ['professional', 'friendly', 'casual'] |

<a id="schema-welcomemessagetemplateserializer"></a>

### WelcomeMessageTemplateSerializer

Source: [communications/serializers.py:20](communications/serializers.py#L20); model [StaticMessageTemplate](communications/models.py#L155).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `template` | string | Read-only | `—` | read-only |
| `subject` | string | Read-only | `—` | max_length=255; blank string allowed; read-only |
| `message` | string | Read-only | `—` | read-only |
| `is_active` | boolean | Read-only | `True` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-welcometemplatepresetserializer"></a>

### WelcomeTemplatePresetSerializer

Source: [communications/serializers.py:8](communications/serializers.py#L8).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `key` | string | Required | `—` | — |
| `label` | string | Required | `—` | — |
| `subject` | string | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `tone` | string | Required | `—` | — |

<a id="schema-businesstypeserializer"></a>

### BusinessTypeSerializer

Source: [core/serializers.py:11](core/serializers.py#L11); model [BusinessType](core/models.py#L84).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `name` | string | Required | `—` | max_length=100; unique |
| `slug` | string | Required | `—` | max_length=120; unique |
| `description` | string | Optional | `—` | blank string allowed |
| `is_active` | boolean | Optional | `True` | — |
| `sort_order` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

<a id="schema-generalsettingsresponseserializer"></a>

### GeneralSettingsResponseSerializer

Source: [core/serializers.py:77](core/serializers.py#L77).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [GeneralSettingsSerializer](#schema-generalsettingsserializer) | Required | `—` | — |

<a id="schema-generalsettingsserializer"></a>

### GeneralSettingsSerializer

Source: [core/serializers.py:37](core/serializers.py#L37); model [GeneralSettings](core/models.py#L46).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `app_name` | string | Optional | `Chesera` | max_length=100 |
| `support_email` | string | Optional | `—` | blank string allowed; email validation |
| `support_phone` | string | Optional | `—` | max_length=30; blank string allowed |
| `default_timezone` | string | Optional | `UTC` | max_length=64 |
| `date_format` | string | Optional | `MM/DD/YYYY` | max_length=50 |
| `currency` | string | Optional | `USD` | max_length=10 |
| `maintenance_mode` | boolean | Optional | `False` | — |
| `maintenance_message` | string | Optional | `The platform is currently under maintenance. Please check back shortly.` | blank string allowed |
| `app_logo` | file on write; URL string on read or null | Optional | `—` | storage path: settings/app_logo/; image validation; binary multipart, not base64 JSON |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_default_timezone` | `Default timezone is required.` |
| `validate_default_timezone` | `Enter a valid IANA timezone name, for example 'America/New_York', 'America/Chicago', 'Asia/Dhaka', or 'UTC'.` |
| `validate_currency` | `Currency is required.` |
| `validate_currency` | `Currency must be 10 characters or fewer.` |

<a id="schema-industryserializer"></a>

### IndustrySerializer

Source: [core/serializers.py:24](core/serializers.py#L24); model [Industry](core/models.py#L100).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `name` | string | Required | `—` | max_length=150; unique |
| `slug` | string | Required | `—` | max_length=170; unique |
| `description` | string | Optional | `—` | blank string allowed |
| `is_active` | boolean | Optional | `True` | — |
| `sort_order` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |

<a id="schema-contactcsvuploadresponseserializer"></a>

### ContactCSVUploadResponseSerializer

Source: [crm/serializers.py:244](crm/serializers.py#L244).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `created_count` | integer | Required | `—` | — |
| `duplicate_count` | integer | Required | `—` | — |
| `error_count` | integer | Required | `—` | — |
| `duplicates` | array<object> | Required | `—` | — |
| `errors` | array<object> | Required | `—` | — |
| `created` | array<object> | Required | `—` | — |

<a id="schema-contactcsvuploadserializer"></a>

### ContactCSVUploadSerializer

Source: [crm/serializers.py:240](crm/serializers.py#L240).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `file` | file on write; URL string on read | Required | `—` | — |

<a id="schema-contactpaginatedresponseserializer"></a>

### ContactPaginatedResponseSerializer

Source: [crm/serializers.py:185](crm/serializers.py#L185).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | ContactSerializer[] | Required | `—` | — |

<a id="schema-contactserializer"></a>

### ContactSerializer

Source: [crm/serializers.py:56](crm/serializers.py#L56); model [Contact](crm/models.py#L8).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `full_name` | string | Optional | `—` | max_length=100; blank string allowed |
| `country_code` | string | Optional | `—` | max_length=10; blank string allowed |
| `phone_number` | string | Required | `—` | max_length=30 |
| `contact_number` | string | Read-only | `—` | max_length=40; read-only |
| `email` | string | Optional | `—` | blank string allowed; email validation |
| `business_name` | string | Optional | `—` | max_length=255; blank string allowed |
| `notes` | string | Optional | `—` | blank string allowed |
| `source` | string | Read-only | `manual` | max_length=50; choices: ['manual', 'csv_upload', 'auto_capture', 'sentdm']; read-only |
| `is_lead` | boolean | Read-only | `—` | read-only |
| `lead_id` | integer or null | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate` | `phone_number`; `Phone number is required.` |

<a id="schema-leadactivityserializer"></a>

### LeadActivitySerializer

Source: [crm/serializers.py:87](crm/serializers.py#L87); model [LeadActivity](crm/models.py#L80).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `activity_type` | string | Read-only | `—` | max_length=50; choices: ['created', 'message_received', 'message_sent', 'ai_replied', 'stage_changed', 'tag_added', 'tag_removed', 'handoff', 'note_added', 'follow_up_scheduled', 'follow_up_sent', 'follow_up_failed']; read-only |
| `title` | string | Read-only | `—` | max_length=255; read-only |
| `description` | string | Read-only | `—` | blank string allowed; read-only |
| `metadata` | JSON value | Read-only | `{}` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `time_ago` | string | Read-only | `—` | read-only |

<a id="schema-leaddetailserializer"></a>

### LeadDetailSerializer

Source: [crm/serializers.py:212](crm/serializers.py#L212); model [Lead](crm/models.py#L36).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `contact` | integer or null | Read-only | `—` | read-only |
| `full_name` | string | Read-only | `—` | max_length=100; blank string allowed; read-only |
| `contact_number` | string | Read-only | `—` | max_length=30; read-only |
| `email` | string | Read-only | `—` | blank string allowed; read-only; email validation |
| `business_name` | string | Optional | `—` | blank string allowed; model source: company |
| `notes` | string | Read-only | `—` | blank string allowed; read-only |
| `source` | string | Read-only | `auto_capture` | max_length=50; choices: ['manual', 'csv_upload', 'auto_capture', 'sentdm']; read-only |
| `stage` | string | Optional | `cold` | max_length=20; choices: ['cold', 'warm', 'hot', 'new', 'contacted', 'qualified', 'converted', 'lost'] |
| `score` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `score_percentage` | integer | Read-only | `—` | read-only |
| `days_in_pipeline` | integer | Read-only | `—` | read-only |
| `total_messages` | integer | Read-only | `—` | read-only |
| `inbound_message_count` | integer | Read-only | `—` | read-only |
| `outbound_message_count` | integer | Read-only | `—` | read-only |
| `response_rate` | integer | Read-only | `—` | read-only |
| `ai_enabled` | boolean | Read-only | `True` | read-only |
| `is_opted_out` | boolean | Read-only | `False` | read-only |
| `last_message_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |
| `last_activity_time_ago` | string | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `summary` | string | Read-only | `—` | blank string allowed; read-only |
| `metadata` | JSON value | Read-only | `{}` | read-only |
| `activities` | LeadActivitySerializer[] | Read-only | `—` | read-only |
| `conversation` | LeadMessageSerializer[] | Read-only | `—` | read-only |

<a id="schema-leadinboxpaginatedresponseserializer"></a>

### LeadInboxPaginatedResponseSerializer

Source: [crm/serializers.py:226](crm/serializers.py#L226).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | LeadInboxSerializer[] | Required | `—` | — |

<a id="schema-leadinboxserializer"></a>

### LeadInboxSerializer

Source: [crm/serializers.py:192](crm/serializers.py#L192); model [Lead](crm/models.py#L36).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `contact` | integer or null | Read-only | `—` | read-only |
| `full_name` | string | Read-only | `—` | max_length=100; blank string allowed; read-only |
| `contact_number` | string | Read-only | `—` | max_length=30; read-only |
| `email` | string | Read-only | `—` | blank string allowed; read-only; email validation |
| `business_name` | string | Optional | `—` | blank string allowed; model source: company |
| `notes` | string | Read-only | `—` | blank string allowed; read-only |
| `source` | string | Read-only | `auto_capture` | max_length=50; choices: ['manual', 'csv_upload', 'auto_capture', 'sentdm']; read-only |
| `stage` | string | Optional | `cold` | max_length=20; choices: ['cold', 'warm', 'hot', 'new', 'contacted', 'qualified', 'converted', 'lost'] |
| `score` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `score_percentage` | integer | Read-only | `—` | read-only |
| `days_in_pipeline` | integer | Read-only | `—` | read-only |
| `total_messages` | integer | Read-only | `—` | read-only |
| `inbound_message_count` | integer | Read-only | `—` | read-only |
| `outbound_message_count` | integer | Read-only | `—` | read-only |
| `response_rate` | integer | Read-only | `—` | read-only |
| `ai_enabled` | boolean | Read-only | `True` | read-only |
| `is_opted_out` | boolean | Read-only | `False` | read-only |
| `last_message_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |
| `last_activity_time_ago` | string | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `last_message` | LeadMessageSerializer or null | Read-only | `—` | read-only |
| `unread_messages` | integer | Read-only | `—` | read-only |

<a id="schema-leadlistresponseserializer"></a>

### LeadListResponseSerializer

Source: [crm/serializers.py:175](crm/serializers.py#L175).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `hot_count` | integer | Required | `—` | — |
| `warm_count` | integer | Required | `—` | — |
| `cold_count` | integer | Required | `—` | — |
| `results` | LeadSerializer[] | Required | `—` | — |

<a id="schema-leadmessagepaginatedresponseserializer"></a>

### LeadMessagePaginatedResponseSerializer

Source: [crm/serializers.py:233](crm/serializers.py#L233).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | LeadMessageSerializer[] | Required | `—` | — |

<a id="schema-leadmessageserializer"></a>

### LeadMessageSerializer

Source: [crm/serializers.py:100](crm/serializers.py#L100); model [Message](communications/models.py#L36).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `conversation` | integer | Read-only | `—` | read-only |
| `direction` | string | Read-only | `—` | max_length=10; choices: ['inbound', 'outbound']; read-only |
| `sender` | string | Read-only | `—` | max_length=20; read-only |
| `recipient` | string | Read-only | `—` | max_length=20; read-only |
| `message_type` | string | Read-only | `text` | max_length=20; choices: ['text', 'system', 'template']; read-only |
| `content` | string | Read-only | `—` | read-only |
| `provider_status` | string | Read-only | `—` | max_length=30; blank string allowed; read-only |
| `status` | string | Read-only | `pending` | max_length=20; choices: ['pending', 'queued', 'sent', 'delivered', 'failed', 'undelivered']; read-only |
| `is_ai_generated` | boolean | Read-only | `False` | read-only |
| `metadata` | JSON value | Read-only | `{}` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `time_ago` | string | Read-only | `—` | read-only |

<a id="schema-leadserializer"></a>

### LeadSerializer

Source: [crm/serializers.py:116](crm/serializers.py#L116); model [Lead](crm/models.py#L36).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `contact` | integer or null | Read-only | `—` | read-only |
| `full_name` | string | Read-only | `—` | max_length=100; blank string allowed; read-only |
| `contact_number` | string | Read-only | `—` | max_length=30; read-only |
| `email` | string | Read-only | `—` | blank string allowed; read-only; email validation |
| `business_name` | string | Optional | `—` | blank string allowed; model source: company |
| `notes` | string | Read-only | `—` | blank string allowed; read-only |
| `source` | string | Read-only | `auto_capture` | max_length=50; choices: ['manual', 'csv_upload', 'auto_capture', 'sentdm']; read-only |
| `stage` | string | Optional | `cold` | max_length=20; choices: ['cold', 'warm', 'hot', 'new', 'contacted', 'qualified', 'converted', 'lost'] |
| `score` | integer | Optional | `0` | nonnegative; implicit database/framework upper bound Unconfirmed |
| `score_percentage` | integer | Read-only | `—` | read-only |
| `days_in_pipeline` | integer | Read-only | `—` | read-only |
| `total_messages` | integer | Read-only | `—` | read-only |
| `inbound_message_count` | integer | Read-only | `—` | read-only |
| `outbound_message_count` | integer | Read-only | `—` | read-only |
| `response_rate` | integer | Read-only | `—` | read-only |
| `ai_enabled` | boolean | Read-only | `True` | read-only |
| `is_opted_out` | boolean | Read-only | `False` | read-only |
| `last_message_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |
| `last_activity_time_ago` | string | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-leadstatsserializer"></a>

### LeadStatsSerializer

Source: [crm/serializers.py:253](crm/serializers.py#L253).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total` | integer | Required | `—` | — |
| `hot` | integer | Required | `—` | — |
| `warm` | integer | Required | `—` | — |
| `cold` | integer | Required | `—` | — |
| `opted_out` | integer | Required | `—` | — |

<a id="schema-notificationclearreadresponseserializer"></a>

### NotificationClearReadResponseSerializer

Source: [notifications/serializers.py:40](notifications/serializers.py#L40).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `deleted_count` | integer | Required | `—` | — |

<a id="schema-notificationmarkallreadresponseserializer"></a>

### NotificationMarkAllReadResponseSerializer

Source: [notifications/serializers.py:35](notifications/serializers.py#L35).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `message` | string | Required | `—` | — |
| `updated_count` | integer | Required | `—` | — |

<a id="schema-notificationpaginatedresponseserializer"></a>

### NotificationPaginatedResponseSerializer

Source: [notifications/serializers.py:28](notifications/serializers.py#L28).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | NotificationSerializer[] | Required | `—` | — |

<a id="schema-notificationserializer"></a>

### NotificationSerializer

Source: [notifications/serializers.py:6](notifications/serializers.py#L6); model [Notification](notifications/models.py#L32).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | Read-only | `uuid.uuid4` | read-only |
| `notification_type` | string | Read-only | `—` | max_length=50; choices: ['welcome', 'new_user', 'subscription_created', 'subscription_active', 'sentdm_profile_requested', 'sentdm_profile_completed', 'sentdm_campaign_requested', 'whatsapp_connection_requested', 'new_lead', 'message_received', 'follow_up_scheduled', 'follow_up_sent', 'follow_up_failed', 'system_alert']; read-only |
| `title` | string | Read-only | `—` | max_length=255; read-only |
| `body` | string | Read-only | `—` | read-only |
| `data` | JSON value | Read-only | `{}` | read-only |
| `priority` | string | Read-only | `normal` | max_length=20; choices: ['low', 'normal', 'high', 'urgent']; read-only |
| `is_read` | boolean | Read-only | `False` | read-only |
| `read_at` | string (ISO 8601 datetime) or null | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-notificationunreadcountserializer"></a>

### NotificationUnreadCountSerializer

Source: [notifications/serializers.py:24](notifications/serializers.py#L24).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `unread_count` | integer | Required | `—` | — |

<a id="schema-adminconversationmessageitemserializer"></a>

### AdminConversationMessageItemSerializer

Source: [sentdm/serializers.py:88](sentdm/serializers.py#L88).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `sender` | [AdminMessageUserSerializer](#schema-adminmessageuserserializer) | Required | `—` | — |
| `receiver` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `message` | string | Required | `—` | blank string allowed |
| `timestamp` | string (ISO 8601 datetime) | Required | `—` | — |
| `status` | JSON value | Required | `—` | — |
| `direction` | string | Required | `—` | — |
| `metadata` | JSON value | Required | `—` | — |

<a id="schema-adminconversationmessagesdataserializer"></a>

### AdminConversationMessagesDataSerializer

Source: [sentdm/serializers.py:99](sentdm/serializers.py#L99).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `conversation_id` | integer | Required | `—` | — |
| `chesera_user` | [AdminMessageUserSerializer](#schema-adminmessageuserserializer) | Required | `—` | — |
| `receiver` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `total_messages` | integer | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | AdminConversationMessageItemSerializer[] | Required | `—` | — |

<a id="schema-adminconversationmessagesresponseserializer"></a>

### AdminConversationMessagesResponseSerializer

Source: [sentdm/serializers.py:110](sentdm/serializers.py#L110).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminConversationMessagesDataSerializer](#schema-adminconversationmessagesdataserializer) | Required | `—` | — |

<a id="schema-adminmessagecontactserializer"></a>

### AdminMessageContactSerializer

Source: [sentdm/serializers.py:37](sentdm/serializers.py#L37).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer or null | Required | `—` | — |
| `name` | string | Required | `—` | blank string allowed |
| `phone` | string | Required | `—` | blank string allowed |

<a id="schema-adminmessagedetailresponseserializer"></a>

### AdminMessageDetailResponseSerializer

Source: [sentdm/serializers.py:83](sentdm/serializers.py#L83).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminMessageDetailSerializer](#schema-adminmessagedetailserializer) | Required | `—` | — |

<a id="schema-adminmessagedetailserializer"></a>

### AdminMessageDetailSerializer

Source: [sentdm/serializers.py:74](sentdm/serializers.py#L74).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user` | [AdminMessageUserSerializer](#schema-adminmessageuserserializer) | Required | `—` | — |
| `contact` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `receiver` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `message` | string | Required | `—` | blank string allowed |
| `status` | string | Required | `—` | — |
| `direction` | string | Required | `—` | — |
| `timestamp` | string (ISO 8601 datetime) | Required | `—` | — |
| `conversation_id` | integer or null | Required | `—` | — |
| `from_user` | [AdminMessageUserSerializer](#schema-adminmessageuserserializer) | Required | `—` | — |
| `to` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `content` | string | Required | `—` | blank string allowed |
| `metadata` | JSON value | Required | `—` | — |
| `channel` | string | Required | `—` | — |
| `sent_message_id` | string | Required | `—` | blank string allowed |

<a id="schema-adminmessagelistdataserializer"></a>

### AdminMessageListDataSerializer

Source: [sentdm/serializers.py:61](sentdm/serializers.py#L61).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `summary` | [AdminMessageSummarySerializer](#schema-adminmessagesummaryserializer) | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | AdminMessageListItemSerializer[] | Required | `—` | — |

<a id="schema-adminmessagelistitemserializer"></a>

### AdminMessageListItemSerializer

Source: [sentdm/serializers.py:49](sentdm/serializers.py#L49).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user` | [AdminMessageUserSerializer](#schema-adminmessageuserserializer) | Required | `—` | — |
| `contact` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `receiver` | [AdminMessageContactSerializer](#schema-adminmessagecontactserializer) | Required | `—` | — |
| `message` | string | Required | `—` | blank string allowed |
| `status` | string | Required | `—` | — |
| `direction` | string | Required | `—` | — |
| `timestamp` | string (ISO 8601 datetime) | Required | `—` | — |
| `conversation_id` | integer or null | Required | `—` | — |

<a id="schema-adminmessagelistresponseserializer"></a>

### AdminMessageListResponseSerializer

Source: [sentdm/serializers.py:69](sentdm/serializers.py#L69).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminMessageListDataSerializer](#schema-adminmessagelistdataserializer) | Required | `—` | — |

<a id="schema-adminmessagesummaryserializer"></a>

### AdminMessageSummarySerializer

Source: [sentdm/serializers.py:43](sentdm/serializers.py#L43).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total_messages` | integer | Required | `—` | — |
| `delivered_or_sent_messages` | integer | Required | `—` | — |
| `failed_messages` | integer | Required | `—` | — |

<a id="schema-adminmessageuserserializer"></a>

### AdminMessageUserSerializer

Source: [sentdm/serializers.py:29](sentdm/serializers.py#L29).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer or null | Required | `—` | — |
| `name` | string | Required | `—` | blank string allowed |
| `phone` | string | Required | `—` | blank string allowed |
| `profile_pic` | string or null | Required | `—` | blank string allowed |
| `is_chesera_user` | boolean | Required | `—` | — |

<a id="schema-sentdmcampaigncreateserializer"></a>

### SentDMCampaignCreateSerializer

Source: [sentdm/serializers.py:196](sentdm/serializers.py#L196).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `campaign_name` | string | Optional | `—` | max_length=255; blank string allowed |
| `campaign_type` | string | Optional | `App` | max_length=50; blank string allowed |

<a id="schema-sentdmcampaignserializer"></a>

### SentDMCampaignSerializer

Source: [sentdm/serializers.py:180](sentdm/serializers.py#L180); model [SentDMCampaign](sentdm/models.py#L136).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `SENT_CREATED` | max_length=30; choices: ['SENT_CREATED', 'ACTIVE', 'EXPIRED', 'FAILED'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `profile` | integer | Required | `—` | — |
| `organization` | integer or null | Optional | `—` | — |
| `campaign_id` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `name` | string | Required | `—` | max_length=255 |
| `description` | string | Optional | `empty string` | blank string allowed |
| `campaign_type` | string | Optional | `App` | max_length=50; blank string allowed |
| `messaging_use_case_us` | string | Optional | `CUSTOMER_CARE` | max_length=60; blank string allowed |
| `volume` | string | Optional | `empty string` | max_length=20; blank string allowed |
| `submitted_to_tcr` | boolean | Optional | `False` | — |
| `tcr_campaign_id` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `sandbox` | boolean | Optional | `True` | — |
| `last_synced_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `raw_response` | JSON value | Optional | `{}` | — |

<a id="schema-sentdmcompliancereadinessserializer"></a>

### SentDMComplianceReadinessSerializer

Source: [sentdm/serializers.py:187](sentdm/serializers.py#L187).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `ready` | boolean | Required | `—` | — |
| `missing_fields` | array<string> | Required | `—` | — |
| `messages` | object<string, string> | Required | `—` | — |
| `profile_id` | string | Required | `—` | blank string allowed |
| `sample_message_count` | integer | Required | `—` | — |
| `messaging_use_case_us` | string | Required | `—` | blank string allowed |

<a id="schema-sentdmcurrentprofileresponseserializer"></a>

### SentDMCurrentProfileResponseSerializer

Source: [sentdm/serializers.py:148](sentdm/serializers.py#L148).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [SentDMProfileSerializer](#schema-sentdmprofileserializer) | Required | `—` | — |

<a id="schema-sentdmmessageserializer"></a>

### SentDMMessageSerializer

Source: [sentdm/serializers.py:22](sentdm/serializers.py#L22); model [SentDMMessage](sentdm/models.py#L79).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `pending` | max_length=30; choices: ['pending', 'queued', 'sent', 'delivered', 'failed'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `organization` | integer or null | Optional | `—` | — |
| `profile` | integer or null | Optional | `—` | — |
| `lead` | integer or null | Optional | `—` | — |
| `conversation` | integer or null | Optional | `—` | — |
| `sent_message_id` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `direction` | string | Required | `—` | max_length=20; choices: ['inbound', 'outbound'] |
| `channel` | string | Optional | `auto` | max_length=20; choices: ['auto', 'sms', 'rcs', 'whatsapp'] |
| `from_number` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `to_number` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `body` | string | Optional | `empty string` | blank string allowed |
| `sandbox` | boolean | Optional | `True` | — |
| `raw_response` | JSON value | Optional | `{}` | — |

<a id="schema-sentdmprofileactiondataserializer"></a>

### SentDMProfileActionDataSerializer

Source: [sentdm/serializers.py:164](sentdm/serializers.py#L164).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile` | SentDMProfileSerializer or null | Required | `—` | — |
| `sentdm_response` | JSON value | Required | `—` | — |

<a id="schema-sentdmprofileactionresponseserializer"></a>

### SentDMProfileActionResponseSerializer

Source: [sentdm/serializers.py:169](sentdm/serializers.py#L169).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `sandbox` | boolean | Optional | `—` | — |
| `data` | [SentDMProfileActionDataSerializer](#schema-sentdmprofileactiondataserializer) | Required | `—` | — |

<a id="schema-sentdmprofilecompleteserializer"></a>

### SentDMProfileCompleteSerializer

Source: [sentdm/serializers.py:176](sentdm/serializers.py#L176).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |

<a id="schema-sentdmprofilecreateserializer"></a>

### SentDMProfileCreateSerializer

Source: [sentdm/serializers.py:122](sentdm/serializers.py#L122).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `name` | string | Optional | `—` | max_length=255; blank string allowed |
| `short_name` | string | Optional | `—` | max_length=20; blank string allowed |
| `description` | string | Optional | `—` | blank string allowed |
| `email` | string | Optional | `—` | blank string allowed; email validation |

<a id="schema-sentdmprofileserializer"></a>

### SentDMProfileSerializer

Source: [sentdm/serializers.py:13](sentdm/serializers.py#L13); model [SentDMProfile](sentdm/models.py#L8).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `incomplete` | max_length=30; choices: ['incomplete', 'processing', 'submitted', 'approved', 'failed'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `user` | integer or null | Optional | `—` | — |
| `organization` | integer or null | Optional | `—` | — |
| `profile_id` | string | Required | `—` | max_length=100; unique |
| `name` | string | Required | `—` | max_length=255 |
| `short_name` | string | Optional | `empty string` | max_length=20; blank string allowed |
| `description` | string | Optional | `empty string` | blank string allowed |
| `email` | string | Optional | `empty string` | blank string allowed; email validation |
| `phone_number` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `whatsapp_phone_number` | string | Optional | `empty string` | max_length=30; blank string allowed |
| `whatsapp_connection_source` | string | Optional | `none` | max_length=30; choices: ['none', 'inherited', 'direct'] |
| `whatsapp_connection_status` | string | Optional | `not_connected` | max_length=30; choices: ['not_connected', 'pending', 'active', 'failed'] |
| `whatsapp_connection_error` | string | Optional | `empty string` | blank string allowed |
| `whatsapp_connected_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `whatsapp_last_synced_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `billing_model` | string | Optional | `organization` | max_length=50; blank string allowed |
| `inherit_contacts` | boolean | Optional | `False` | — |
| `inherit_templates` | boolean | Optional | `False` | — |
| `inherit_tcr_brand` | boolean | Optional | `True` | — |
| `inherit_tcr_campaign` | boolean | Optional | `True` | — |
| `sandbox` | boolean | Optional | `True` | — |
| `last_synced_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `raw_response` | JSON value | Optional | `{}` | — |
| `is_agent_whatsapp_active` | boolean | Read-only | `—` | read-only |

<a id="schema-sentdmprofilesyncdataserializer"></a>

### SentDMProfileSyncDataSerializer

Source: [sentdm/serializers.py:153](sentdm/serializers.py#L153).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile` | [SentDMProfileSerializer](#schema-sentdmprofileserializer) | Required | `—` | — |
| `sentdm_response` | JSON value | Required | `—` | — |

<a id="schema-sentdmprofilesyncresponseserializer"></a>

### SentDMProfileSyncResponseSerializer

Source: [sentdm/serializers.py:158](sentdm/serializers.py#L158).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `message` | string | Required | `—` | — |
| `data` | [SentDMProfileSyncDataSerializer](#schema-sentdmprofilesyncdataserializer) | Required | `—` | — |

<a id="schema-sentdmsendsandboxmessageserializer"></a>

### SentDMSendSandboxMessageSerializer

Source: [sentdm/serializers.py:202](sentdm/serializers.py#L202).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `to` | string | Required | `—` | max_length=30 |
| `text` | string | Required | `—` | — |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `channel` | string | Optional | `auto` | choices: ['auto', 'sms', 'rcs', 'whatsapp'] |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_to` | `Phone number must be in E.164 format, for example +15551234567.` |

<a id="schema-sentdmwebhookeventserializer"></a>

### SentDMWebhookEventSerializer

Source: [sentdm/serializers.py:115](sentdm/serializers.py#L115); model [SentDMWebhookEvent](sentdm/models.py#L178).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `status` | string | Optional | `received` | max_length=30; choices: ['received', 'processed', 'failed'] |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `event_id` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `event_type` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `profile_id` | string | Optional | `empty string` | max_length=120; blank string allowed |
| `signature_verified` | boolean | Optional | `False` | — |
| `payload` | JSON value | Optional | `{}` | — |
| `headers` | JSON value | Optional | `{}` | — |
| `processed_at` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `error_message` | string | Optional | `empty string` | blank string allowed |

<a id="schema-sentdmwhatsappconfigresponseserializer"></a>

### SentDMWhatsAppConfigResponseSerializer

Source: [sentdm/serializers.py:143](sentdm/serializers.py#L143).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [SentDMWhatsAppConfigSerializer](#schema-sentdmwhatsappconfigserializer) | Required | `—` | — |

<a id="schema-sentdmwhatsappconfigserializer"></a>

### SentDMWhatsAppConfigSerializer

Source: [sentdm/serializers.py:136](sentdm/serializers.py#L136).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Required | `—` | blank string allowed |
| `waba_id` | string | Required | `—` | blank string allowed |
| `phone_number_id` | string | Required | `—` | blank string allowed |
| `access_token` | string | Required | `—` | blank string allowed |

<a id="schema-sentdmwhatsappconnectserializer"></a>

### SentDMWhatsAppConnectSerializer

Source: [sentdm/serializers.py:129](sentdm/serializers.py#L129).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `profile_id` | string | Optional | `—` | blank string allowed |
| `waba_id` | string | Required | `—` | max_length=100 |
| `phone_number_id` | string | Required | `—` | max_length=100 |
| `access_token` | string | Required | `—` | write-only |

<a id="schema-admincountmetricserializer"></a>

### AdminCountMetricSerializer

Source: [subscription/serializers.py:100](subscription/serializers.py#L100).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `value` | integer | Required | `—` | — |
| `change_percent` | number | Required | `—` | — |

<a id="schema-adminleadbreakdownitemserializer"></a>

### AdminLeadBreakdownItemSerializer

Source: [subscription/serializers.py:185](subscription/serializers.py#L185).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `label` | string | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `percent` | number | Required | `—` | — |
| `change_percent` | number | Optional | `—` | — |

<a id="schema-adminmessagevolumeitemserializer"></a>

### AdminMessageVolumeItemSerializer

Source: [subscription/serializers.py:174](subscription/serializers.py#L174).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `label` | string | Required | `—` | — |
| `message_volume` | integer | Required | `—` | — |

<a id="schema-adminmetricserializer"></a>

### AdminMetricSerializer

Source: [subscription/serializers.py:95](subscription/serializers.py#L95).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `value` | number (raw Decimal rendered by view; annotation says decimal string) | Required | `—` | max_digits=12; decimal_places=2 |
| `change_percent` | number | Required | `—` | — |

<a id="schema-adminmonthlyrevenueitemserializer"></a>

### AdminMonthlyRevenueItemSerializer

Source: [subscription/serializers.py:155](subscription/serializers.py#L155).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `month` | string | Required | `—` | — |
| `year` | integer | Required | `—` | — |
| `revenue` | number (raw Decimal rendered by view; annotation says decimal string) | Required | `—` | max_digits=12; decimal_places=2 |
| `currency` | string | Required | `—` | — |

<a id="schema-adminmonthlyrevenueresponseserializer"></a>

### AdminMonthlyRevenueResponseSerializer

Source: [subscription/serializers.py:162](subscription/serializers.py#L162).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | AdminMonthlyRevenueItemSerializer[] | Required | `—` | — |

<a id="schema-adminrevenueanalyticsdataserializer"></a>

### AdminRevenueAnalyticsDataSerializer

Source: [subscription/serializers.py:192](subscription/serializers.py#L192).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `period` | string | Required | `—` | — |
| `start_date` | string (YYYY-MM-DD) | Required | `—` | — |
| `end_date` | string (YYYY-MM-DD) | Required | `—` | — |
| `summary` | [AdminRevenueAnalyticsSummarySerializer](#schema-adminrevenueanalyticssummaryserializer) | Required | `—` | — |
| `message_volume_analytics` | AdminMessageVolumeItemSerializer[] | Required | `—` | — |
| `subscribers` | AdminSubscriberBreakdownItemSerializer[] | Required | `—` | — |
| `leads` | AdminLeadBreakdownItemSerializer[] | Required | `—` | — |

<a id="schema-adminrevenueanalyticsresponseserializer"></a>

### AdminRevenueAnalyticsResponseSerializer

Source: [subscription/serializers.py:202](subscription/serializers.py#L202).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminRevenueAnalyticsDataSerializer](#schema-adminrevenueanalyticsdataserializer) | Required | `—` | — |

<a id="schema-adminrevenueanalyticssummaryserializer"></a>

### AdminRevenueAnalyticsSummarySerializer

Source: [subscription/serializers.py:167](subscription/serializers.py#L167).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `new_users` | [AdminCountMetricSerializer](#schema-admincountmetricserializer) | Required | `—` | — |
| `revenue` | [AdminMetricSerializer](#schema-adminmetricserializer) | Required | `—` | — |
| `messages_sent` | [AdminCountMetricSerializer](#schema-admincountmetricserializer) | Required | `—` | — |
| `lead_conversion_percent` | [AdminMetricSerializer](#schema-adminmetricserializer) | Required | `—` | — |

<a id="schema-adminsubscriberbreakdownitemserializer"></a>

### AdminSubscriberBreakdownItemSerializer

Source: [subscription/serializers.py:179](subscription/serializers.py#L179).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `label` | string | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `percent` | number | Required | `—` | — |

<a id="schema-adminsubscriberdetailresponseserializer"></a>

### AdminSubscriberDetailResponseSerializer

Source: [subscription/serializers.py:150](subscription/serializers.py#L150).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminSubscriberDetailSerializer](#schema-adminsubscriberdetailserializer) | Required | `—` | — |

<a id="schema-adminsubscriberdetailserializer"></a>

### AdminSubscriberDetailSerializer

Source: [subscription/serializers.py:137](subscription/serializers.py#L137).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user_id` | integer | Required | `—` | — |
| `name` | string | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `profile_pic` | string or null | Required | `—` | blank string allowed |
| `plan` | string | Required | `—` | — |
| `billing` | string | Required | `—` | blank string allowed |
| `is_active` | boolean | Required | `—` | — |
| `joined_at` | string (ISO 8601 datetime) | Required | `—` | — |
| `phone_number` | string | Required | `—` | — |
| `status` | string | Required | `—` | — |
| `next_billing_cycle` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `lifetime_spent` | number (raw Decimal rendered by view; annotation says decimal string) | Required | `—` | max_digits=12; decimal_places=2 |
| `currency` | string | Required | `—` | — |
| `subscription_id` | integer or null | Required | `—` | — |
| `product_id` | string | Required | `—` | blank string allowed |
| `store_status` | string | Required | `—` | blank string allowed |
| `subscription_started_at` | string (ISO 8601 datetime) or null | Required | `—` | — |
| `subscription_expires_at` | string (ISO 8601 datetime) or null | Required | `—` | — |

<a id="schema-adminsubscriberlistdataserializer"></a>

### AdminSubscriberListDataSerializer

Source: [subscription/serializers.py:124](subscription/serializers.py#L124).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `summary` | [AdminSubscriptionSummarySerializer](#schema-adminsubscriptionsummaryserializer) | Required | `—` | — |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | AdminSubscriberListItemSerializer[] | Required | `—` | — |

<a id="schema-adminsubscriberlistitemserializer"></a>

### AdminSubscriberListItemSerializer

Source: [subscription/serializers.py:112](subscription/serializers.py#L112).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Required | `—` | — |
| `user_id` | integer | Required | `—` | — |
| `name` | string | Required | `—` | blank string allowed |
| `email` | string or null | Required | `—` | blank string allowed; email validation |
| `profile_pic` | string or null | Required | `—` | blank string allowed |
| `plan` | string | Required | `—` | — |
| `billing` | string | Required | `—` | blank string allowed |
| `is_active` | boolean | Required | `—` | — |
| `joined_at` | string (ISO 8601 datetime) | Required | `—` | — |

<a id="schema-adminsubscriberlistresponseserializer"></a>

### AdminSubscriberListResponseSerializer

Source: [subscription/serializers.py:132](subscription/serializers.py#L132).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminSubscriberListDataSerializer](#schema-adminsubscriberlistdataserializer) | Required | `—` | — |

<a id="schema-adminsubscriptionsummaryserializer"></a>

### AdminSubscriptionSummarySerializer

Source: [subscription/serializers.py:105](subscription/serializers.py#L105).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total_revenue` | [AdminMetricSerializer](#schema-adminmetricserializer) | Required | `—` | — |
| `active_subscribers` | [AdminCountMetricSerializer](#schema-admincountmetricserializer) | Required | `—` | — |
| `trial_users` | [AdminCountMetricSerializer](#schema-admincountmetricserializer) | Required | `—` | — |
| `suspended_users` | [AdminCountMetricSerializer](#schema-admincountmetricserializer) | Required | `—` | — |

<a id="schema-adminuseranalyticsdataserializer"></a>

### AdminUserAnalyticsDataSerializer

Source: [subscription/serializers.py:220](subscription/serializers.py#L220).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `summary` | [AdminUserAnalyticsSummarySerializer](#schema-adminuseranalyticssummaryserializer) | Required | `—` | — |
| `year` | integer | Required | `—` | — |
| `user_ratio` | AdminUserRatioItemSerializer[] | Required | `—` | — |

<a id="schema-adminuseranalyticsresponseserializer"></a>

### AdminUserAnalyticsResponseSerializer

Source: [subscription/serializers.py:226](subscription/serializers.py#L226).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `success` | boolean | Required | `—` | — |
| `data` | [AdminUserAnalyticsDataSerializer](#schema-adminuseranalyticsdataserializer) | Required | `—` | — |

<a id="schema-adminuseranalyticssummaryserializer"></a>

### AdminUserAnalyticsSummarySerializer

Source: [subscription/serializers.py:207](subscription/serializers.py#L207).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `total_users` | integer | Required | `—` | — |
| `active_subscriptions` | integer | Required | `—` | — |
| `monthly_revenue` | number (raw Decimal rendered by view; annotation says decimal string) | Required | `—` | max_digits=12; decimal_places=2 |
| `total_leads_captured` | integer | Required | `—` | — |

<a id="schema-adminuserratioitemserializer"></a>

### AdminUserRatioItemSerializer

Source: [subscription/serializers.py:214](subscription/serializers.py#L214).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `month` | string | Required | `—` | — |
| `year` | integer | Required | `—` | — |
| `users` | integer | Required | `—` | — |

<a id="schema-usersubscriptionlistresponseserializer"></a>

### UserSubscriptionListResponseSerializer

Source: [subscription/serializers.py:88](subscription/serializers.py#L88).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `count` | integer | Required | `—` | — |
| `next` | string or null | Required | `—` | — |
| `previous` | string or null | Required | `—` | — |
| `results` | UserSubscriptionSerializer[] | Required | `—` | — |

<a id="schema-usersubscriptionserializer"></a>

### UserSubscriptionSerializer

Source: [subscription/serializers.py:11](subscription/serializers.py#L11); model [UserSubscription](subscription/models.py#L36).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | integer | Read-only | `—` | read-only |
| `uuid` | string (UUID) | Read-only | `uuid.uuid4` | max_length=120; read-only |
| `user` | integer or null | Read-only | `—` | read-only |
| `organization` | integer or null | Read-only | `—` | read-only |
| `product_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `plan_type` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `medium` | string | Optional | `empty string` | max_length=20; choices: ['apple', 'google']; blank string allowed |
| `purchase_token` | string | Optional | `empty string` | blank string allowed |
| `transaction_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `original_transaction_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `order_id` | string | Optional | `empty string` | max_length=255; blank string allowed |
| `store_environment` | string | Optional | `empty string` | max_length=20; choices: ['production', 'sandbox']; blank string allowed |
| `store_status` | string | Optional | `empty string` | max_length=100; blank string allowed |
| `is_subscription_active` | boolean | Optional | `False` | — |
| `purchase_date` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `expiry_date` | string (ISO 8601 datetime) or null | Optional | `—` | — |
| `amount` | string (decimal) or null | Optional | `—` | max_digits=10; decimal_places=2 |
| `currency_code` | string | Optional | `empty string` | max_length=10; blank string allowed |
| `verification_payload` | JSON value | Optional | `{}` | — |
| `app_bundle_id` | string | Read-only | `com.chesera.app` | max_length=100; read-only |
| `is_active` | boolean | Read-only | `—` | read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_medium` | `medium must be either 'apple' or 'google'.` |
| `validate_store_environment` | `store_environment must be either 'production' or 'sandbox'.` |
| `validate` | `purchase_token`; `purchase_token is required for Google purchases.` |
| `validate` | `transaction_id`; `transaction_id or original_transaction_id is required for Apple purchases.` |

<a id="schema-faqlistserializer"></a>

### FAQListSerializer

Source: [supports/serializers.py:7](supports/serializers.py#L7); model [FAQ](supports/models.py#L8).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | Read-only | `uuid.uuid4` | read-only |
| `question` | string | Read-only | `—` | max_length=500; read-only |
| `answer` | string | Read-only | `—` | max_length=500; read-only |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-faqserializer"></a>

### FAQSerializer

Source: [supports/serializers.py:18](supports/serializers.py#L18); model [FAQ](supports/models.py#L8).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | Read-only | `uuid.uuid4` | read-only |
| `question` | string | Required | `—` | max_length=500 |
| `answer` | string | Required | `—` | max_length=500 |

**Locally defined validation error keys/messages** (standard field errors also apply):

| Validation hook | Literal keys / messages |
| --- | --- |
| `validate_question` | `Question must be at least 10 characters` |

<a id="schema-feedbackadminserializer"></a>

### FeedbackAdminSerializer

Source: [supports/serializers.py:68](supports/serializers.py#L68); model [Feedback](supports/models.py#L86).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | Read-only | `uuid.uuid4` | read-only |
| `user` | integer or null | Optional | `—` | — |
| `subject` | string | Required | `—` | max_length=400 |
| `email` | string | Required | `—` | email validation |
| `message` | string | Required | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional | `—` | storage path: feedback_attachments/ |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-feedbackcreateserializer"></a>

### FeedbackCreateSerializer

Source: [supports/serializers.py:58](supports/serializers.py#L58); model [Feedback](supports/models.py#L86).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | Read-only | `uuid.uuid4` | read-only |
| `subject` | string | Required | `—` | max_length=400 |
| `email` | string | Required | `—` | email validation |
| `message` | string | Required | `—` | — |
| `attachment` | file on write; URL string on read or null | Optional | `—` | storage path: feedback_attachments/ |
| `created_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-privacypolicyserializer"></a>

### PrivacyPolicySerializer

Source: [supports/serializers.py:48](supports/serializers.py#L48); model [PrivacyPolicy](supports/models.py#L68).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `content` | string | Required | `—` | — |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

<a id="schema-termsandconditionsserializer"></a>

### TermsAndConditionsSerializer

Source: [supports/serializers.py:38](supports/serializers.py#L38); model [TermsAndConditions](supports/models.py#L50).

| Field | Type | Input requirement | Default on create | Rules / representation |
| --- | --- | --- | --- | --- |
| `content` | string | Required | `—` | — |
| `updated_at` | string (ISO 8601 datetime) | Read-only | `—` | read-only |

## 5. Endpoint summary table

All versioned paths below are relative to `{API_ORIGIN}`. Auth labels refer to section 1. Every row is currently unused by Flutter over HTTP; mobile target mappings are in its detailed entry.


| Method | Full versioned path | Auth required | Description |
| --- | --- | --- | --- |
| POST | [`/api/v1/client/auth/signup/`](#endpoint-1) | Public | Register client and create registration OTP |
| POST | [`/api/v1/client/auth/send-otp/`](#endpoint-2) | Public | Create login OTP / resend |
| POST | [`/api/v1/client/auth/verify-otp/`](#endpoint-3) | Public | Verify latest unused OTP and issue tokens |
| POST | [`/api/v1/auth/token/refresh/`](#endpoint-4) | Public | Rotate refresh token and issue access token |
| POST | [`/api/v1/auth/token/verify/`](#endpoint-5) | Public | Check JWT validity |
| GET | [`/api/v1/me/`](#endpoint-6) | JWT | Read own profile and subscription |
| PATCH | [`/api/v1/me/`](#endpoint-7) | JWT | Update own profile |
| DELETE | [`/api/v1/me/`](#endpoint-8) | JWT | Delete own account |
| POST | [`/api/v1/me/password/change/`](#endpoint-9) | JWT | Change existing password |
| GET | [`/api/v1/me/plan-and-progress/`](#endpoint-10) | JWT | Get paid subscription and six-step messaging setup |
| GET | [`/api/v1/me/chesera-number/`](#endpoint-11) | JWT | Read assigned SMS/RCS number and QR |
| POST | [`/api/v1/business/profile/setup/`](#endpoint-12) | Client JWT | Create business and default reply settings |
| GET | [`/api/v1/me/business-profile/`](#endpoint-13) | Client JWT | Read current business profile and legacy provider metadata |
| PATCH | [`/api/v1/me/business-profile/`](#endpoint-14) | Client JWT | Update current business profile |
| GET | [`/api/v1/me/onboarding-status/`](#endpoint-15) | Client JWT | Read stored business onboarding step |
| GET | [`/api/v1/me/business-settings/`](#endpoint-16) | Missing guard | Read reply settings |
| PATCH | [`/api/v1/me/business-settings/`](#endpoint-17) | Missing guard | Update reply settings |
| GET | [`/api/v1/me/notification-settings/current/`](#endpoint-18) | Client JWT | Read or create own notification preferences |
| PATCH | [`/api/v1/me/notification-settings/all-notification/`](#endpoint-19) | Client JWT | Set every notification switch |
| PATCH | [`/api/v1/me/notification-settings/toggle/`](#endpoint-20) | Client JWT | Set one notification preference |
| GET | [`/api/v1/contacts/`](#endpoint-21) | JWT | List saved contacts |
| POST | [`/api/v1/contacts/`](#endpoint-22) | JWT | Save address-book contact |
| GET | [`/api/v1/contacts/{pk}/`](#endpoint-23) | JWT | Read contact |
| PATCH | [`/api/v1/contacts/{pk}/`](#endpoint-24) | JWT | Update contact |
| DELETE | [`/api/v1/contacts/{pk}/`](#endpoint-25) | JWT | Delete contact |
| POST | [`/api/v1/contacts/upload-csv/`](#endpoint-26) | JWT | Bulk import contacts with row-level duplicate report |
| GET | [`/api/v1/leads/`](#endpoint-27) | JWT | List pipeline leads with stage counts |
| GET | [`/api/v1/leads/{pk}/`](#endpoint-28) | JWT | Read lead details, metrics, activities and complete conversation |
| PATCH | [`/api/v1/leads/{pk}/`](#endpoint-29) | JWT | Update stage, score and explicitly declared business-name alias |
| GET | [`/api/v1/leads/inbox/`](#endpoint-30) | JWT | List one inbox row per lead having messages |
| GET | [`/api/v1/leads/{pk}/conversation/`](#endpoint-31) | JWT | Read paginated lead message history |
| GET | [`/api/v1/leads/stats/`](#endpoint-32) | JWT | Read lead totals |
| POST | [`/api/v1/ai/messages/structure/`](#endpoint-33) | JWT | Rewrite a draft with requested tone |
| GET | [`/api/v1/welcome-message/`](#endpoint-34) | JWT | Read backend-owned welcome presets and current selection |
| PUT | [`/api/v1/welcome-message/`](#endpoint-35) | JWT | Select welcome-message preset |
| PATCH | [`/api/v1/welcome-message/`](#endpoint-36) | JWT | Select welcome-message preset |
| GET | [`/api/v1/user-subscription/`](#endpoint-37) | JWT | List subscription records |
| GET | [`/api/v1/user-subscription/{pk}/`](#endpoint-38) | JWT | Read subscription record |
| POST | [`/api/v1/user-subscription/`](#endpoint-39) | JWT | Store mobile purchase record |
| GET | [`/api/v1/sentdm/account/check/`](#endpoint-40) | Paid JWT | Check server-configured provider account |
| GET | [`/api/v1/sentdm/profiles/`](#endpoint-41) | Paid JWT | List sender profiles visible to configured provider key |
| POST | [`/api/v1/sentdm/profiles/create/`](#endpoint-42) | Paid JWT | Request sender profile after business compliance completion |
| GET | [`/api/v1/sentdm/profiles/current/`](#endpoint-43) | Paid JWT | Read locally stored current sender profile |
| POST | [`/api/v1/sentdm/profiles/sync/`](#endpoint-44) | Paid JWT | Refresh current sender profile from provider |
| POST | [`/api/v1/sentdm/profiles/complete/`](#endpoint-45) | Paid JWT | Request completion and register profile-ready webhook |
| GET | [`/api/v1/sentdm/profiles/whatsapp/connect/`](#endpoint-46) | Paid JWT | Read saved dedicated WhatsApp credentials |
| POST | [`/api/v1/sentdm/profiles/whatsapp/connect/`](#endpoint-47) | Paid JWT | Connect agent-owned WhatsApp Business Account |
| GET | [`/api/v1/sentdm/compliance/readiness/`](#endpoint-48) | Paid JWT | Check business completeness and profile for campaign submission |
| POST | [`/api/v1/sentdm/campaigns/create/`](#endpoint-49) | Paid JWT | Submit 10DLC campaign using stored compliance |
| POST | [`/api/v1/sentdm/messages/send-sandbox/`](#endpoint-50) | Paid JWT | Send sandbox message |
| POST | [`/api/v1/sentdm/messages/send/`](#endpoint-51) | Paid JWT | Send live message |
| POST | [`/api/v1/sentdm/webhooks/inbound/`](#endpoint-52) | Webhook signature | Receive inbound message event |
| POST | [`/api/v1/sentdm/webhooks/profile-ready/`](#endpoint-53) | Webhook signature | Receive profile-ready event |
| GET | [`/api/v1/notifications/`](#endpoint-54) | JWT | List own notifications |
| GET | [`/api/v1/notifications/{pk}/`](#endpoint-55) | JWT | Read own notification |
| POST | [`/api/v1/notifications/{pk}/mark-read/`](#endpoint-56) | JWT | Mark one notification read |
| POST | [`/api/v1/notifications/mark-all-read/`](#endpoint-57) | JWT | Mark every own unread notification read |
| GET | [`/api/v1/notifications/unread-count/`](#endpoint-58) | JWT | Count own unread notifications |
| DELETE | [`/api/v1/notifications/clear-read/`](#endpoint-59) | JWT | Delete all own read notifications |
| GET | [`/api/v1/business-types/`](#endpoint-60) | Public | List active business-types |
| POST | [`/api/v1/business-types/`](#endpoint-61) | Admin type JWT | Create BusinessType |
| GET | [`/api/v1/business-types/{pk}/`](#endpoint-62) | Public | Read BusinessType |
| PUT | [`/api/v1/business-types/{pk}/`](#endpoint-63) | Admin type JWT | Update BusinessType (partial even with PUT) |
| PATCH | [`/api/v1/business-types/{pk}/`](#endpoint-64) | Admin type JWT | Partially update BusinessType |
| DELETE | [`/api/v1/business-types/{pk}/`](#endpoint-65) | Admin type JWT | Delete BusinessType |
| GET | [`/api/v1/industries/`](#endpoint-66) | Public | List active industries |
| POST | [`/api/v1/industries/`](#endpoint-67) | Admin type JWT | Create Industry |
| GET | [`/api/v1/industries/{pk}/`](#endpoint-68) | Public | Read Industry |
| PUT | [`/api/v1/industries/{pk}/`](#endpoint-69) | Admin type JWT | Update Industry (partial even with PUT) |
| PATCH | [`/api/v1/industries/{pk}/`](#endpoint-70) | Admin type JWT | Partially update Industry |
| DELETE | [`/api/v1/industries/{pk}/`](#endpoint-71) | Admin type JWT | Delete Industry |
| GET | [`/api/v1/faqs/`](#endpoint-72) | JWT | List FAQs |
| GET | [`/api/v1/faqs/{pk}/`](#endpoint-73) | JWT | Read FAQ |
| GET | [`/api/v1/terms/`](#endpoint-74) | JWT | Read terms content |
| PATCH | [`/api/v1/admin/terms/`](#endpoint-75) | Staff JWT | Update terms content |
| GET | [`/api/v1/privacy/`](#endpoint-76) | JWT | Read privacy content |
| PATCH | [`/api/v1/admin/privacy/`](#endpoint-77) | Staff JWT | Update privacy content |
| POST | [`/api/v1/feedback/submit/`](#endpoint-78) | JWT | Submit support feedback |
| GET | [`/api/v1/feedback/my-feedbacks/`](#endpoint-79) | JWT | Read own feedback submissions |
| GET | [`/api/v1/faq/manage/`](#endpoint-80) | Staff JWT | Get FAQ management |
| POST | [`/api/v1/faq/manage/`](#endpoint-81) | Staff JWT | Post FAQ management |
| GET | [`/api/v1/faq/manage/{pk}/`](#endpoint-82) | Staff JWT | Get FAQ management |
| PUT | [`/api/v1/faq/manage/{pk}/`](#endpoint-83) | Staff JWT | Put FAQ management |
| PATCH | [`/api/v1/faq/manage/{pk}/`](#endpoint-84) | Staff JWT | Patch FAQ management |
| DELETE | [`/api/v1/faq/manage/{pk}/`](#endpoint-85) | Staff JWT | Delete FAQ management |
| GET | [`/api/v1/admin/feedbacks/`](#endpoint-86) | Staff JWT | Get feedback management |
| POST | [`/api/v1/admin/feedbacks/`](#endpoint-87) | Staff JWT | Post feedback management |
| GET | [`/api/v1/admin/feedbacks/{pk}/`](#endpoint-88) | Staff JWT | Get feedback management |
| PUT | [`/api/v1/admin/feedbacks/{pk}/`](#endpoint-89) | Staff JWT | Put feedback management |
| PATCH | [`/api/v1/admin/feedbacks/{pk}/`](#endpoint-90) | Staff JWT | Patch feedback management |
| DELETE | [`/api/v1/admin/feedbacks/{pk}/`](#endpoint-91) | Staff JWT | Delete feedback management |
| POST | [`/api/v1/admin/auth/login/`](#endpoint-92) | Public | Authenticate staff with phone and password |
| GET | [`/api/v1/admin/profile/`](#endpoint-93) | Staff JWT | Read admin profile |
| PATCH | [`/api/v1/admin/profile/`](#endpoint-94) | Staff JWT | Update admin profile |
| GET | [`/api/v1/admin/users/`](#endpoint-95) | Staff JWT | List nonstaff nonsuperusers and filtered totals |
| GET | [`/api/v1/admin/users/export/`](#endpoint-96) | Staff JWT | Export filtered users as CSV or XLSX |
| GET | [`/api/v1/admin/users/{user_id}/`](#endpoint-97) | Staff JWT | Read user account details |
| PATCH | [`/api/v1/admin/users/{user_id}/`](#endpoint-98) | Staff JWT | Block or activate user status |
| DELETE | [`/api/v1/admin/users/{user_id}/`](#endpoint-99) | Staff JWT | Delete user account |
| GET | [`/api/v1/admin/settings/general/`](#endpoint-100) | Staff JWT | Read general settings |
| PATCH | [`/api/v1/admin/settings/general/`](#endpoint-101) | Staff JWT | Update general settings |
| GET | [`/api/v1/admin/subscriptions/`](#endpoint-102) | Staff JWT | List subscribers with revenue/count metrics |
| GET | [`/api/v1/admin/subscriptions/{user_id}/`](#endpoint-103) | Staff JWT | Read subscriber billing details |
| GET | [`/api/v1/admin/revenue/monthly/`](#endpoint-104) | Staff JWT | Read revenue for last six calendar months |
| GET | [`/api/v1/admin/revenue/analytics/`](#endpoint-105) | Staff JWT | Read period-based revenue, users, messaging and lead analytics |
| GET | [`/api/v1/admin/users/analytics/`](#endpoint-106) | Staff JWT | Read global user summary and monthly signup counts |
| GET | [`/api/v1/admin/messages/`](#endpoint-107) | Staff JWT | Read provider message summary and paginated records |
| GET | [`/api/v1/admin/messages/{message_id}/`](#endpoint-108) | Staff JWT | Read provider message and raw metadata |
| GET | [`/api/v1/admin/conversations/{conversation_id}/messages/`](#endpoint-109) | Staff JWT | Read admin conversation timeline |


Infrastructure and websocket surfaces are listed in section 3; implicit router HEAD/OPTIONS/format variants are not separate business operations.

## 6. Mismatches, missing endpoints and open questions

### Integration coverage: what Flutter actually uses or needs

**No nonexistent HTTP call was found**, because there are currently no HTTP calls in lib. The rows below distinguish existing mock repository operations, local UI behavior, available backend routes and genuinely missing server capability. All paths in this table have `/api/v1/` prefix unless marked missing. A missing capability has no invented method/path/schema.

| Flutter file / operation (relative to lib) | Current implementation | Backend integration target / gap |
| --- | --- | --- |
| data/repositories/auth_repository_impl.dart → verifyOtp | Delay then otp.length==6; accepts any six characters; returns bool | POST client/auth/verify-otp/; return typed token/user/onboarding result, not bool. |
| Same → resendOtp; modules/auth/views/login_view.dart | Delay then true; login uses resend operation for first OTP and routes with setup=true | POST client/auth/send-otp/. Route based on response business_profile_exists / onboarding status after verify, not unconditional setup=true. |
| modules/auth/views/personal_info_view.dart | Sends mock resend, stores first/last/email/phone/city/country/dialCode/smsConsent locally | POST client/auth/signup/ before verify. Join first+last to full_name; phone_number is normalized full number; country_code separate. SMS consent persistence not supported by signup schema. |
| modules/auth/controllers/verification_controller.dart | 60-second UI resend timer; no JWT storage | Actual OTP expiry 5 minutes, wrong-attempt cap 5, no server resend cooldown. Store both JWTs, refresh rotation, inspect business_profile_exists. |
| core/router/auth_guard.dart; data/datasources/api_client.dart | Empty files; no login guard/network client | JWT header, storage, refresh, error decoding, environment selection all missing client implementation. |
| modules/business/views/business_setup_view.dart; controllers/business_setup_controller.dart | Four-step local SharedPreferences draft, excludes taxId/accessToken from persisted fields; logo base64 draft | POST business/profile/setup/, PATCH/GET me/business-profile/, GET reference data, readiness/create/complete/sync/campaign Sent.dm routes. No calls currently made. Required readiness address/entity/tax-type fields are absent from form. |
| modules/settings/views/whatsapp_configuration_view.dart | Saves local draft and explains live connection absent | GET/POST sentdm/profiles/whatsapp/connect/, profile sync and plan-progress to display activation. Optional on backend; UI WhatsAppFields presents all credential fields as required. |
| modules/contacts/controllers/contacts_list_controller.dart | Six hard-coded contacts, local search/update/delete | GET contacts/?search=; fetch all pages; PATCH/DELETE contacts/{pk}/. |
| modules/contacts/controllers/contact_form_controller.dart | Inserts synthetic timestamp ID into Rx list; discards businessName and notes on model creation | POST contacts/. Extend ContactModel for business_name/notes/country_code/source/lead linkage. |
| modules/contacts/controllers/edit_contact_controller.dart | Local edits, status/color/photo; note controller unused in saved model | PATCH contacts/{pk}/ for supported fields. No contact status/photo/color fields in serializer; image picker does not imply upload route. |
| modules/contacts/controllers/import_contacts_controller.dart | Client CSV parse/map/preview; inserts local contacts; skipDuplicates/startAiAutoReply switches | POST contacts/upload-csv/ multipart file. Server has fixed header aliases, always skips duplicates and no auto-reply toggle. Rebuild CSV with supported headers or change backend contract. Backend UTF-8-only vs client permissive decode. |
| data/repositories/leads_repository_impl.dart → getLeads/getLeadById | Static seeded LeadModel list | GET leads/ and leads/{pk}/. Per-page counts must not replace server hot_count/warm_count/cold_count. |
| Same → sendLeadMessage; modules/leads/controllers/lead_detail_controller.dart | Adds local message and simulates incoming reply | POST sentdm/messages/send/ or sandbox variant with lead.contact_number; then history reconciliation is blocked by backend direct-send CRM linkage gap. Remove simulated reply for live integration. |
| Same → addLeadActivity; lead_detail_controller.addNote | Adds activity to local lead; no network | **Missing:** note/activity creation API. Lead notes are read-only in PATCH; no writable LeadActivity route. |
| modules/leads/views/set_reminder_view.dart | Stores only a human-readable ActivityModel description using addLeadActivity; SMS/push choices not sent | **Missing:** user reminder create/list/update/cancel contract. FollowUpReminder/AutomatedFollowUp models and background logic exist, but no REST actions expose them. Date/time needs timezone-aware representation to be designed, not guessed. |
| data/repositories/messages_repository_impl.dart → getConversations | Static list | GET leads/inbox/ uses lead IDs, not conversation IDs. |
| Same → getMessages; modules/messages/controllers/chat_controller.dart | Static map keyed by mock conversation ID; local simulated responses | GET leads/{lead_id}/conversation/. Preserve server message conversation ID separately. No mobile message realtime stream; polling strategy Unconfirmed. |
| Same → sendMessage; new_message_controller.sendMessage | Sends to hard-coded repository conversation '1', regardless of selected contact name | POST sentdm/messages/send/ with phone `to`, `text`, channel; selected contact needs normalized number, not name. Backend direct-send history linkage missing. |
| Same → toggleAiAutoReply | Delay only; updates RxBool locally | **Missing:** per-lead/per-conversation writable ai_enabled API. Business global setting is different scope and not checked by active Sent.dm reply handler. |
| modules/messages/controllers/new_message_controller.dart → generateAiAssistMessage | Hard-coded three-tone text | POST ai/messages/structure/ with tone,msg. It rewrites existing nonempty draft; current client can generate from only recipient name, which is a different interaction. |
| modules/messages/controllers/conversation_list_controller.dart | Hot/unread/archived tabs; archived always empty; search matches lastMessage | Backend inbox supports stage/source/search but search does not include message content, no unread/archived filter, archive action or read receipt/reset action. Client-side filtering only sees fetched pages. |
| modules/leads/controllers/lead_detail_controller.dart; views/lead_detail_view.dart | Mock AI suggestions, tags, insight, best-followup time, owner, metrics | **Missing/partial:** backend summary, score, metrics, activities exist; no dedicated AI suggestions/tags/owner/best-followup fields in exposed serializer. Do not invent response keys. |
| modules/home/views/home_view.dart and widgets/stats_row.dart | Static Alex greeting; Total Leads/Messages Sent/AI Replies/Active Leads | me/ supplies name; leads/stats/ supplies lead counts. **Missing:** client-scoped dashboard aggregate for message count, AI replies and definition of “Active Leads”. Admin analytics are not a mobile substitute. |
| modules/home/widgets/recent_leads_section.dart, activity_feed.dart, follow_up_section.dart | Static names/activity/follow-up cards | leads/ for recent leads; **missing:** cross-lead activity feed and user reminder listing contract. Per-lead activities exist but no consolidated endpoint. |
| modules/settings/controllers/profile_controller.dart | Hard-coded profile; save only success snackbar | GET/PATCH me/ plus GET/PATCH me/business-profile/; multipart profile_picture. Phone is read-only; business name/type not user fields. |
| modules/settings/controllers/settings_controller.dart; views/ai_settings_view.dart | Rx values for tone, auto-reply, reply speed, AI personality, follow-up | GET/PATCH me/business-settings/. Lowercase tone. Reply-speed units not established; no AI personality slider field. Global automation flags are not enforced by active service code. |
| modules/settings/controllers/notifications_pref_controller.dart; views/notification_prefs_view.dart | Five local switches, master toggles them | current/all-notification/toggle actions. UI isWeeklyDigestEnabled maps weekly_performance_report, not weekly_digest. Missing-org server bug must be resolved. |
| modules/settings/controllers/auto_capture_controller.dart; auto_capture_view.dart | Hard-coded number and local autoCreateLead switch | GET me/chesera-number/ for actual number. **Missing:** auto-create-lead setting endpoint; inbound server creates leads independently of this local toggle. |
| welcome_message_edit_view.dart and AutoCaptureController | Arbitrary editable text with simulated AI regeneration | Backend accepts only preset key through welcome-message/. Free-form route deliberately disabled; do not wire this UI by sending message field. |
| auto_capture_simulation_view.dart | Timed simulation only | No test-auto-capture REST route. Keep explicitly simulated or design a separate server test flow; provider webhook is not an ordinary client test endpoint. |
| modules/settings/views/my_sms_number_view.dart | Static number, QR/display/share and change-number UI | GET me/chesera-number/. **Missing:** number change/release/purchase route during Sent.dm migration. Copy/share is local and needs no new endpoint. |
| modules/settings/views/my_plan_view.dart | Static Pro $79/month, renewal date, usage/limits/features | me/ and me/plan-and-progress/ + user-subscription/. **Missing:** mobile plan catalog, usage/limits, verified purchase/restore/cancellation flow; no IAP plugin declared. Product identifiers/store setup Unconfirmed. |
| modules/settings/views/help_support_view.dart | Hard-coded FAQs and support contact/action labels | GET faqs/; no client general support-settings endpoint (admin/settings/general/ is staff-only). App-specific support contact source Unconfirmed. |
| modules/settings/views/send_email_view.dart | Form shows success without network; multiple picked attachments stored as filenames only | POST feedback/submit/ supports one binary attachment. Preserve bytes/path for upload and decide multiple-file UX. Backend stores feedback, does not send mail. |
| modules/settings/views/privacy_policy_view.dart, terms_of_service_view.dart | Static content | GET privacy/ and terms/ require JWT. Pre-login consent/legal display cannot use these routes unauthenticated without backend change or a public content source. |
| modules/settings/views/delete_account_view.dart | DELETE confirmation UI displays “unavailable in this demo” | DELETE me/ exists, returns 200 JSON; integrate token/local-data cleanup after success. |
| modules/settings/views/settings_view.dart logout | Navigation to login only | No logout/revoke endpoint. Local token cleanup required when real auth is added; server revocation requirement is an open question. |

The following apparent features are **empty placeholders**, not working UI or implemented repository contracts: login_controller.dart; contact_detail_controller.dart/contact_detail_view.dart; lead_form_controller.dart/lead_form_view.dart; notifications_controller.dart/notifications_view.dart; password_controller.dart/change_password_view.dart; appearance_controller.dart/appearance_view.dart; about_view.dart/help_center_view.dart; user_model.dart/notification_model.dart/feed_item_model.dart/stat_model.dart; contact_repository_impl.dart/settings_repository_impl.dart and their interfaces. Their filenames suggest future integration, but do not establish new endpoint requirements. In particular **there is no implemented manual lead-creation screen or repository method** in the inspected lib; contacts are the implemented manual-entry flow. Theme/onboarding/device-only preferences do not inherently require a new API.

### Field and type mapping

| Flutter field | Backend field / conversion | Missing or differing behavior |
| --- | --- | --- |
| ContactModel.id / LeadModel.id / MessageModel.id | integer id → String only if retaining current model; no timestamp-generated client ID after create | Notification/FAQ/Feedback IDs already UUID strings. |
| ContactModel.name / phone | full_name / contact_number for display (phone_number + country_code retained for editing) | Do not split all E.164 numbers with current +1/space heuristic. |
| ContactModel.status | No exposed contact status | Active/New/No Reply is presentation-only; do not send as backend status or lead.stage. |
| ContactModel.initials, avatarColor, statusColor, imagePath | No API fields | Derive local appearance; imagePath is a local path, not a server URL; contact photo persistence absent. |
| Contact form businessNameController / notesController | business_name / notes | Current ContactModel cannot store them, though server supports them. |
| LeadModel.name / phone / status | full_name / contact_number / stage | Backend eight stage values; current UI filters only hot/warm/cold. Map qualified→warm and new/contacted→cold only for grouped display, preserve actual stage. |
| LeadModel.score / responseRate | score_percentage / 100 and response_rate / 100 | Both backend percentages are integers 0..100; UI double 0..1. raw score can exceed 100. |
| LeadModel.messageCount / daysInPipeline | total_messages / days_in_pipeline | daysActive is not an equivalent server field; do not silently relabel days_in_pipeline. |
| LeadModel.createdDate / time | created_at / last_activity_time_ago (or formatted last_message_at) | Flutter strings have no JSON deserializer and mix display text with data. |
| LeadModel.lastMessage | inbox last_message.content or derived last conversation message | Base LeadSerializer lacks lastMessage text. |
| LeadModel.messages / activities | detail conversation / activities | Activity type→IconData is local; metadata/created_at should be retained. |
| LeadModel.aiInsight | Possible display of summary, but semantics **Unconfirmed** | aiSuggestions/suggestionTags/owner/bestFollowUpTime have no matching exposed contract. |
| ConversationModel.id | inbox lead.id | Current name “conversationId” must not be passed as actual communications.Conversation id. |
| ConversationModel.lastMessage / time / unreadCount / isAiActive | last_message.content / last_message.created_at or time_ago / unread_messages / ai_enabled | Per-lead ai_enabled is read-only; last_message nullable. |
| MessageModel.text / isMe / isSentByAi | content / direction==outbound / is_ai_generated | Direct send returns SentDMMessage.body instead of content; no is_ai_generated field there. |
| MessageModel.time / senderName | created_at formatted or time_ago / derive contact name | Sender is a phone string, not necessarily person's name. |
| Profile.timeZoneController | timezone:string IANA | Default UI “EST (UTC-5)” fails backend validation; use e.g. America/New_York. |
| Settings selectedTone | reply_tone professional/friendly/casual | UI capitalized labels need mapping. |
| Settings selectedReplySpeed | reply_speed integer | UI Instant/Within 1 min/Within 5 min: units/enforcement **Unconfirmed**, no defensible numeric mapping yet. |
| Notifications isPushEnabled/isEmailEnabled/isSmsEnabled/isLeadAlertsEnabled/isWeeklyDigestEnabled | push_notification_enabled/email_alert_enabled/sms_alert_enabled/instant_lead_alert/weekly_performance_report | all_notification master set via separate action, not generic PATCH settings. |
| Success/error envelope | Several incompatible families in section 2 | Do not unwrap data globally: contacts/leads/notifications/support/subscriptions often return raw models or results pagination. |

### Business form mapping and missing collection fields

The following is an integration mapping derived from existing labels/fields, **not current wire behavior**. BusinessSetupController currently saves fields under local camelCase keys. Use the serializer field tables for exact length/type/default rules.

| Local draft key | Backend field | Conversion / open issue |
| --- | --- | --- |
| businessName | name | string |
| logoData / logoType | logo | Base64 draft → binary multipart at setup. UI allows SVG and 5 MB; ImageField SVG acceptance unsupported/unconfirmed; profile PATCH logo is read-only. |
| country | country | Country name → one of US/CA/GB/AU/BD; full CountryPicker list exceeds backend enum. |
| businessType / industry | business_type / industry | Dropdown label → reference integer ID from business-types/industries. Hard-coded labels have no stable ID mapping; profile read returns names. |
| description / website | description / website | string / validated URL |
| businessEmail | email | validated email |
| businessHours | business_hours | UI free text vs JSONField, described as weekly object. Exact weekly JSON schema **Unconfirmed**; no validation contract defines weekdays/times. |
| legalName / taxId / vertical | sentdm_legal_name / sentdm_tax_id / sentdm_vertical | Provider vertical labels differ from UI descriptive labels; provider enum mapping **Unconfirmed**. |
| representativeName / representativeTitle / representativeEmail / representativePhone | sentdm_authorized_rep_name / sentdm_authorized_rep_title / sentdm_authorized_rep_email / sentdm_authorized_rep_phone | strings, email validation where specified |
| supportEmail / supportPhone | sentdm_support_email / sentdm_support_phone | email / string |
| privacyUrl / termsUrl / optInUrl | sentdm_privacy_policy_url / sentdm_terms_url / sentdm_opt_in_url | URLs |
| optInDescription / checkboxText / smsDisclaimer | sentdm_opt_in_description / sentdm_opt_in_checkbox_text / sentdm_sms_disclaimer_text | strings |
| startingUrl / formUrl / proofUrl | sentdm_opt_in_starting_url / sentdm_opt_in_form_url / sentdm_opt_in_screenshot_url | URLs; conditional readiness requirements |
| optInMethod | sentdm_opt_in_method | web (Web Form)→web; Paper Form→physical; Verbal→spoken; Text Message→subscriber_initiated (confirm intended meaning). |
| useCase / usUseCase | sentdm_messaging_use_case / sentdm_messaging_use_case_us | Descriptive text / provider use-case string. Customer Care→CUSTOMER_CARE, Marketing→MARKETING, Mixed→MIXED correspond to code; other label mapping **Unconfirmed**. |
| sample1 / sample2 / sample3 | sentdm_sample_message_1 / sentdm_sample_message_2 / sentdm_sample_message_3 | strings |
| optInMessage / optOutMessage / helpMessage | sentdm_opt_in_confirmation_message / sentdm_opt_out_confirmation_message / sentdm_help_response_message | strings |
| dailyVolume | sentdm_expected_daily_volume | UI controller text → nonnegative integer; no MPS API field. |
| wabaId / whatsappPhoneId / accessToken | sentdm_whatsapp_waba_id / sentdm_whatsapp_phone_number_id / sentdm_whatsapp_access_token on business profile | Dedicated connect endpoint instead accepts waba_id / phone_number_id / access_token. All or none in business profile. |
| attestations.privacy / optional / unchecked / disclosed / donations | sentdm_privacy_policy_no_mobile_sharing / sentdm_sms_consent_optional / sentdm_sms_checkbox_not_prefilled / sentdm_marketing_messages_disclosed / sentdm_donation_solicitation_disclosed | booleans; Flutter always demands first four, backend requires some conditionally. |
| **No UI key found** | sentdm_tax_id_type, sentdm_entity_type, sentdm_brand_street, sentdm_brand_city, sentdm_brand_state, sentdm_brand_postal_code | Required by readiness; current form cannot complete sender setup using only collected values. Personal city is not silently business city; businessType reference is not automatically legal entity enum. |
| **No UI key found** | sentdm_ein_issuing_country | Backend default US; verify fit for non-US business rather than assume. |

### Backend-only and intentionally disabled surfaces

All section 5 routes are technically unused by Flutter today. Once primary screens are integrated, admin authentication/profile/users/export/settings/revenue/subscriptions/messages/support CRUD and admin websocket remain **backend/admin-only**; provider webhooks remain **provider-only**. Provider account/check and all-profile list are diagnostics, not necessary mobile calls. Reference-data writes are admin operations. Token verify, detailed FAQ, own feedback history, some notification actions and standalone onboarding-status have no current active dedicated UI, although they can support future flows. Do not call an admin route to fill a client dashboard gap.

These source definitions are **not exposed endpoints** in current URL registration:

| Disabled/missing surface | Evidence |
| --- | --- |
| me/claim-free-trail-number/ | Commented accounts URL and import; legacy view/model still present. |
| business/sub-account/setup/, business/sub-account/sync/, business/phone-number/ router actions | Commented business URLs/router registration. |
| free-trail-number/ router and its Twilio search/purchase/release/verification actions | Commented core router registration. |
| twilio/webhook/ | Commented core URL; settings still contains callback URL. |
| twilio/voice/ | Only hard-coded callback setting found; no registered URL. |
| message-templates/welcome/ | Commented communications URL; retained legacy view only returns 404. |
| about-us/, admin/about-us/ | Commented supports URLs despite retained models/views. Flutter about_view is empty. |
| health/ | Production Docker healthcheck requests /api/v1/health/, but no route registered. |
| Model-only resources | Device/FCM token, APIKey, invoices/payments, AIConfiguration, message attachments, lead tags/assignments, handoff, user reminders and automated-followup management have no matching exposed router/view contract. Model existence is not an API. |

### Implementation discrepancies and decisions needed before integration

| Priority / finding | Evidence / consequence | Open question or work needed |
| --- | --- | --- |
| Blocking: OTP not delivered | accounts views and OTPVerificationManager only generate/store OTP | Which delivery provider and send/error/retry behavior should be implemented? Success messages currently overstate delivery. |
| Blocking: no client HTTP/auth layer | Empty api_client/auth_guard, mocks, no token persistence | Confirm production/staging origin; implement shared transport and typed response families, secure session lifecycle. |
| Blocking: purchase trust gap | UserSubscriptionSerializer.create stores supplied flags; paid gate reads them; no store verification | Establish store product IDs, verified receipts/server notifications and entitlement updates. Do not document client flags as verified purchases. |
| Blocking: direct sends not in CRM history | send_sentdm_message creates only SentDMMessage with null lead/conversation; client history reads communications.Message | Decide atomic linking/storage for manual outbound sends, opt-out enforcement and deduplication. Current direct route does not look up/check opted-out recipient lead. |
| High: settings permission omission | UserBusinessSettingAPIView no permission_classes; global permission default not set | Add intended authentication/client checks and missing-record behavior; anonymous responses are not a usable public contract. |
| High: global AI/follow-up flags not enforced | Sent.dm reply path checks lead/conversation ai_enabled; scheduler checks opt-out, not business_settings.auto_follow_up; reply_speed unused | Define global vs per-lead precedence, actual delay units and switch behavior. Saving settings alone does not prove delivery behavior changes. |
| High: profile ownership not scoped for supplied profile_id | get_requested_or_current_profile, get_profile_for_user and completion query global profiles | Restrict selected profile to authenticated organization; mobile should use current profile until resolved. |
| High: raw credential exposure | WhatsApp config GET access_token; Organization GET optional ProviderAccountSerializer all fields including auth_token/webhook_secret; raw_response passthrough | Decide client need for secret reads and redaction policy; documentation records current exposure only. |
| High: broad writable OrganizationSerializer | fields=__all__ includes owner/flags/status; logo ironically read-only | Restrict profile mutation schema and provide explicit supported logo update behavior. |
| High: legacy business-profile phone serialization | LocalVerification serializer references nonexistent is_verified; its creation omits required organization | Fix/remove legacy metadata before relying on business-profile GET with an existing phone. |
| High: GET /me array bug | Trailing commas on plan_type/expires_at assignments | Fix backend to scalar or deliberately version contract; current doc records arrays. |
| High: refresh/verify exception behavior | Custom post calls serializer.is_valid directly, unlike TokenViewBase's try/except conversion | Runtime-test invalid/expired/blacklisted tokens and standardize status/body. |
| High: notification preferences missing organization | Direct reverse one-to-one access before fallback; all_notification missing becomes None | Define lazy default behavior and require operational master flag. |
| High: account block does not equal authentication block | Admin PATCH sets BaseModel.status, but User has no project override of is_active tied to status; verify-OTP doesn't check status | Define blocking/revocation enforcement consistently. |
| Functional gaps | Notes, manual reminders, per-conversation AI/read/archive, contact photo/status, dashboard metrics/feed, plan usage/limits, auto-capture switch, change-number all lack complete contracts | Decide scope; no speculative method/path has been proposed in this document. |
| UI behavior mismatch | Free-form welcome vs preset only; manual contact create/import intentionally does not send welcome | Align product UI with backend-owned presets and disabled enqueue. |
| Reference delete failure | OwnModelViewSet.model=None used in except self.model.DoesNotExist | Fix missing/protected deletion handling before relying on intended error code. |
| FAQ query promises inaccurate | search/ordering attributes without required filter backends | Implement filters or remove unsupported UI/documentation expectations. |
| Export format conflict | ?format=csv/xlsx vs default DRF renderer override | Confirm at runtime; use a distinct export query key or configure URL_FORMAT_OVERRIDE. |
| Stale Swagger | Live send registered despite “not routed” description; progress 404 not implemented; several schemas omit wrappers/runtime keys | Generate/validate schema after fixing runtime contracts; this document follows code. |
| Deployment incomplete | healthcheck missing route; local compose WSGI; periodic followup schedule configured but no beat service in supplied compose files | Verify health endpoint, ASGI server and scheduler deployment; runtime availability Unconfirmed. |
| Backend/Flutter naming drift | Chesera/Remyza names, api.trychesera.com vs legacy api.remyza.com, app_bundle_id=com.chesera.app | Confirm brand, API hostname and actual Apple/Google bundle/product identifiers. |

### Validation performed and audit boundaries

Static verification compared the documented method/path inventory to active URL declarations plus inherited/custom router actions; checked Markdown links/anchors and JSON example syntax; and compared request/response fields against serializers, models and view-built dictionaries. No backend source or Flutter source was changed. The only intended repository artifact is `app_api.md`.

Existing tests were read as supporting evidence (not executed): CRM tests cover contact import, no automatic welcome, lead grouping/history/inbox; Sent.dm tests cover mode guards, paid permissions, compliance, WhatsApp state, signatures and webhook processing; notification tests cover user-scoped lists/read/count/clear behavior. Framework dependencies and deployed services were unavailable in this audit, so actual HTTP execution, third-party URL includes, exact library-generated error wording and provider response schemas remain **Unconfirmed**.
