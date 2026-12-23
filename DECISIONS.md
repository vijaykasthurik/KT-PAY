# KT Pay — Engineering Decisions

1. **Android-only Flutter project with Riverpod + sqflite + qr_flutter**
   - Strictly follows the requested stack with no Firebase, analytics, ads, or paid services.
   - Only `INTERNET` and `VIBRATE` permissions are declared in `AndroidManifest.xml`.

2. **Sound and screen wake/brightness without extra risky permissions**
   - Use `wakelock_plus` for keeping the screen awake while the QR is displayed.
   - Use `screen_brightness` to raise brightness during QR display and restore it afterwards.
   - Play a crisp synthesized confirmation chime (bundled local WAV asset via `audioplayers`) or platform-safe tone with `HapticFeedback` / `vibration` (only `VIBRATE` permission) so confirmation works 100% offline.

3. **Release build validation for `lib/config.dart`**
   - A Gradle task (`validateKtPayConfig`) runs before release builds (`preReleaseBuild` / `assembleRelease` / `bundleRelease`) and fails the build if `lib/config.dart` is missing or contains empty/placeholder values for `upiId`, `payeeName`, `backendUrl`, or `appKey`.
   - In addition, Dart code checks `AppConfig.isValid` at runtime and refuses to run with invalid config.

4. **Apps Script architecture & Gmail privacy**
   - Backend uses Gmail Advanced Service (`Gmail.Users.Messages.list` / `Gmail.Users.Messages.get`) with read-only scope `https://www.googleapis.com/auth/gmail.readonly` and `https://www.googleapis.com/auth/spreadsheets`. Never uses `GmailApp`.
   - `CoreLogic.gs` holds pure JS functions (`parseBankEmail`, `verifySender`, `verifyDkim`, `allocateOffset`, `findBestMatch`, `normalizeEmailBody`, etc.) with zero Apps Script globals so the exact same code runs in both Apps Script (V8) and Node.js unit tests.
   - `Code.gs` handles `setup()`, `doPost()`, `LockService`, `CacheService`, Sheet I/O, and Gmail Advanced Service calls.
   - All timestamps are stored as epoch milliseconds (UTC) and integer paise for money. No floats are ever used for money.

5. **Order offset & matching rules**
   - Unique offset allocates the smallest free paisa offset from `.01` to `.99` for the same base rupee amount created in the last 60 minutes. Never `.00`.
   - Same `orderId` sent twice to `createOrder` returns the existing order idempotently.
   - Matching requires exact paise equality AND email `internalDate` between `createdAt` (with 5-second clock-skew tolerance on the lower side? No — strictly `createdAt <= emailTime <= createdAt + 30 min`, wait: let's keep strict `emailTime >= createdAt && emailTime <= createdAt + 30 * 60 * 1000` so an older email before order creation can never match) — we follow the spec strictly: between order creation and 30 minutes after it.
   - Actually, to protect against sub-second truncation of Gmail `internalDate` (which is epoch ms, though SMTP clocks can vary), we strictly enforce `emailTime >= order.createdAt && emailTime <= order.createdAt + 30 * 60 * 1000` and document this exact rule.
   - A bank reference number (12-digit UPI Ref No) — or Gmail message ID if absent — can confirm at most one order ever, persisted in the `Processed` tab.
   - If two orders could match the same email, neither is confirmed and an entry is logged in `Log`.
   - Cancelled orders can still transition to `PAID` if a matching payment email later arrives, so no received money is hidden.

6. **DKIM & Sender verification**
   - Exact From email match against `BANK_SENDERS` (`canarabank@canarabank.com`) after extracting the address from `"Name <email>"` format.
   - Inspects ALL `Authentication-Results` headers (case-insensitive) for `dkim=pass` with `header.d=` or `header.i=` domain matching `BANK_DKIM_DOMAINS` (`canarabank.com`, or subdomain such as `*.canarabank.com` — strict dot-boundary check). If missing or failing, reject and log the reason (never log email body).

7. **302 redirect handling in Flutter**
   - Apps Script `/exec` replies to POST with HTTP 302 redirecting to `script.googleusercontent.com`.
   - Using `dart:io` `HttpClient` with `followRedirects = false`, we manually inspect the `Location` header and issue a `GET` ONLY if the host is `script.google.com` or ends with `.googleusercontent.com` and scheme is `https`.

8. **Fonts & `₹` glyph**
   - Bundle **Bricolage Grotesque** and **Instrument Sans** TTF files under `assets/fonts/` for offline use.
   - Verify the `₹` (U+20B9) glyph in both font files using a Python/Node font check during build; if either font lacks U+20B9, bundle **Noto Sans** (or a subset) as a `fontFamilyFallback` for the rupee symbol.

9. **Local SQLite backup exclusion**
   - Android backup disabled via `android:allowBackup="false"` and explicit `fullBackupContent` / `dataExtractionRules` excluding the SQLite database.

10. **GitHub repository visibility**
    - Checked at start: `https://github.com/vijaykasthurik/KT-PAY.git` is currently **PUBLIC** and empty. Recommendation logged for the user to make it private. No secrets, keys, APKs, or `.clasp.json` are ever committed.
