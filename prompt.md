CHESERA AUTHENTICATION INTEGRATION HANDOFF
The authentication workflow has been updated to reduce recurring SMS costs.
The final authentication structure is:
Registration verification: SMS OTP through Sent.dm
Future user login: Email OTP
Admin login: Email and password
JWT authentication: Access and refresh tokens
Production API base URL:
https://api.trychesera.com/api/v1/
1. USER REGISTRATION FLOW
Registration remains phone-based because every new user must verify their mobile number once.
STEP 1 — CREATE ACCOUNT AND SEND SMS OTP
POST /api/v1/client/auth/signup/
Content-Type: application/json
Request:
{
  "full_name": "John Smith",
  "email": "john@example.com",
  "phone_number": "+15551234567",
  "city": "Austin",
  "country": "United States",
  "country_code": "+1"
}
Required fields:
full_name
email
phone_number
city
country
Optional field:
country_code
The phone number should be submitted in international/E.164 format:
+15551234567
Backend behavior:
Creates a new unverified client account.
If the same unverified phone number already exists, updates that incomplete registration.
Generates a six-digit registration OTP.
Sends the OTP to the phone number using the Chesera Sent.dm system sender profile.
The OTP expires after five minutes.
Successful response for a new user:
{
  "success": true,
  "message": "Signup OTP sent successfully.",
  "data": {
    "phone_number": "+15551234567",
    "is_new_user": true,
    "user": {
      "id": 25,
      "phone_number": "+15551234567",
      "email": "john@example.com",
      "full_name": "John Smith",
      "city": "Austin",
      "country": "United States",
      "country_code": "+1",
      "timezone": "",
      "profile_picture": null,
      "user_type": "CLIENT",
      "is_phone_verified": false,
      "last_activity_at": null
    }
  }
}
HTTP status:
201 Created for a newly created account
200 OK when resending registration OTP for an existing unverified account
400 Bad Request for invalid data or an already verified phone/email
503 Service Unavailable when Sent.dm OTP delivery is unavailable
STEP 2 — VERIFY REGISTRATION OTP
POST /api/v1/client/auth/verify-otp/
Content-Type: application/json
For registration, send phone_number and otp:
{
  "phone_number": "+15551234567",
  "otp": "123456"
}
Do not send email in this request.
Successful response:
{
  "success": true,
  "message": "Phone verified successfully.",
  "data": {
    "access": "JWT_ACCESS_TOKEN",
    "refresh": "JWT_REFRESH_TOKEN",
    "business_profile_exists": false,
    "user": {
      "id": 25,
      "phone_number": "+15551234567",
      "full_name": "John Smith",
      "email": "john@example.com",
      "city": "Austin",
      "country": "United States",
      "country_code": "+1",
      "user_type": "CLIENT",
      "is_phone_verified": true
    }
  }
}
After successful verification:
The phone number becomes verified.
The account becomes eligible for future email-based login.
JWT access and refresh tokens are returned.
The app should sign the user in immediately.
The app can inspect business_profile_exists to decide whether business onboarding is still required.
2. FUTURE USER LOGIN FLOW
After registration, users no longer receive login OTPs through SMS.
All future login OTPs are sent to the email address registered with their Chesera account.
STEP 1 — REQUEST EMAIL LOGIN OTP
POST /api/v1/client/auth/send-otp/
Content-Type: application/json
Request:
{
  "email": "john@example.com"
}
This endpoint:
Accepts email only.
Does not accept a phone number for login.
Does not create a new account.
Only works for an active, phone-verified client account.
Sends the OTP to the registered email address.
Successful response:
{
  "success": true,
  "message": "Login OTP sent to your registered email address.",
  "data": {
    "email": "jo***@example.com",
    "delivery_channel": "email"
  }
}
The response intentionally returns a masked email address.
Possible errors:
{
  "email": [
    "No active, phone-verified Chesera account was found for this email."
  ]
}
HTTP status:
200 OK when accepted
400 Bad Request when no eligible account exists
429 Too Many Requests when the rate limit is exceeded
503 Service Unavailable when email delivery fails
STEP 2 — VERIFY EMAIL LOGIN OTP
POST /api/v1/client/auth/verify-otp/
Content-Type: application/json
For login, send email and otp:
{
  "email": "john@example.com",
  "otp": "123456"
}
Do not send phone_number for email login.
Successful response:
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "access": "JWT_ACCESS_TOKEN",
    "refresh": "JWT_REFRESH_TOKEN",
    "business_profile_exists": true,
    "user": {
      "id": 25,
      "phone_number": "+15551234567",
      "full_name": "John Smith",
      "email": "john@example.com",
      "city": "Austin",
      "country": "United States",
      "country_code": "+1",
      "user_type": "CLIENT",
      "is_phone_verified": true
    }
  }
}
3. IMPORTANT OTP RULES
The app should account for these backend rules:
OTP length: six digits
Expiration: five minutes
Maximum failed attempts: five
OTPs can only be used once.
Requesting another OTP invalidates the previous pending OTP for the same purpose.
Verification must include exactly one identifier:
phone_number for registration
email for login
Never send both phone_number and email in the verification request.
Possible verification errors include:
{
  "non_field_errors": [
    "OTP not found."
  ]
}
{
  "non_field_errors": [
    "Invalid OTP."
  ]
}
{
  "non_field_errors": [
    "OTP has expired."
  ]
}
{
  "non_field_errors": [
    "OTP already used."
  ]
}
{
  "non_field_errors": [
    "Maximum verification attempts exceeded."
  ]
}
4. REQUIRED MOBILE APP CHANGES
REGISTRATION SCREEN
Keep the existing registration fields:
Full name
Email
Phone number
City
Country
Country code
Submit them to:
POST /api/v1/client/auth/signup/
REGISTRATION OTP SCREEN
The screen should indicate that the code was sent by SMS.
Verify using:
{
  "phone_number": "+15551234567",
  "otp": "123456"
}
LOGIN SCREEN
Replace phone-number login with email login.
The login screen should ask for:
Email address
Submit it to:
POST /api/v1/client/auth/send-otp/
Do not use a phone number on the login screen.
LOGIN OTP SCREEN
The screen should indicate that the code was sent by email.
Keep the original email address in the app state because the masked email returned by the API must not be used for verification.
Verify using:
{
  "email": "john@example.com",
  "otp": "123456"
}
RESEND OTP
For login resend:
POST /api/v1/client/auth/send-otp/
{
  "email": "john@example.com"
}
For registration resend, submit the registration information to the signup endpoint again. The backend updates the incomplete account and generates a fresh SMS OTP.
UI LOADING RULE
Disable the submit/resend button while the request is in progress. This prevents accidental multiple OTP requests and rate-limit errors.
5. ADMIN LOGIN FLOW
Admins do not use an OTP for normal login. They authenticate using email and password.
POST /api/v1/admin/auth/login/
Content-Type: application/json
Request:
{
  "email": "admin@trychesera.com",
  "password": "ADMIN_PASSWORD"
}
Successful response:
{
  "success": true,
  "message": "Login successful.",
  "data": {
    "access": "JWT_ACCESS_TOKEN",
    "refresh": "JWT_REFRESH_TOKEN",
    "user": {
      "id": 1,
      "email": "admin@trychesera.com",
      "phone_number": "+15551234567",
      "full_name": "Chesera Admin",
      "user_type": "ADMIN"
    }
  }
}
Only active staff/admin accounts can use this endpoint. Invalid credentials or non-staff accounts return 400 Bad Request.
6. JWT TOKEN USAGE
Authenticated requests must include:
Authorization: Bearer JWT_ACCESS_TOKEN
REFRESH ACCESS TOKEN
POST /api/v1/auth/token/refresh/
Content-Type: application/json
Request:
{
  "refresh": "JWT_REFRESH_TOKEN"
}
Response:
{
  "success": true,
  "message": "Token refreshed successfully.",
  "data": {
    "access": "NEW_JWT_ACCESS_TOKEN"
  }
}
If token rotation is enabled, data may also include a replacement refresh token. The app should safely store it when present.
7. FINAL FLOW SUMMARY
NEW USER
Registration form
→ SMS OTP through Sent.dm
→ Verify using phone_number + otp
→ Receive JWT tokens
→ User is logged in
RETURNING USER
Enter registered email
→ Email OTP
→ Verify using email + otp
→ Receive JWT tokens
→ User is logged in
ADMIN
Enter email and password
→ Receive JWT tokens
→ Admin is logged in
The key frontend change is that phone numbers are now used only for the initial registration verification. Returning Chesera users must log in using their registered email address.