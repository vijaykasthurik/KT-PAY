# KT Pay

Simple, fast UPI QR payment confirmation app built for one shop.

## How it works

1. Type the whole rupee amount (for example `250`) and tap **Show QR**.
2. KT Pay asks your private Google Apps Script backend for the next unique paisa amount (for example `₹250.01`).
3. The customer scans the QR with any UPI app (Google Pay, PhonePe, Paytm, BHIM, etc.) and pays.
4. Your bank (Canara Bank) emails the credit alert to your Gmail account.
5. The Apps Script backend verifies the sender, DKIM signature, credit sentence, exact amount to the paisa, and timestamp.
6. KT Pay shows **Payment received** with a green tick, chime, and vibration, and saves the payment on the phone for 30 days.

## Key safety & privacy guarantees

- **No login or setup needed** on the shop phone — settings are built into the signed APK.
- **No payment gateway, no paid servers, no Firebase, no ads, no analytics.**
- **Minimal Android permissions:** only `INTERNET` and `VIBRATE` (no SMS, notifications, contacts, camera, or storage).
- **Read-only Gmail access:** backend uses Gmail Advanced Service (`gmail.readonly` scope only), never `GmailApp`, never sends/deletes/labels emails, and only searches `from:canarabank@canarabank.com`.
- **Exact amount matching:** a `₹250.00` payment from a friend never confirms a `₹250.01` order.
- **Local history:** automatically deletes records older than 30 days on the phone (your Google Sheet backup is kept).
- **Secrets protected:** `lib/config.dart`, `backend/Secrets.gs`, `.clasp.json`, `android/key.properties`, keystores, and APKs are all excluded by `.gitignore`.

## Documentation

- [SETUP.md](SETUP.md) — Beginner-friendly guide for setup, changing the UPI ID, redeploying, and APK installation.
- [DECISIONS.md](DECISIONS.md) — Engineering decisions and security notes.

## Repository layout

- `lib/` — Flutter Android app (Riverpod, SQLite, `qr_flutter`).
- `backend/` — Google Apps Script V8 backend (`Code.gs`, `CoreLogic.gs`, `appsscript.json`) and Node.js unit tests.
- `test/` — Flutter unit & widget tests (using a test-only fake backend).
- `scripts/` — Asset generator and development autopush helper.
- `assets/` — Bundled fonts (`Bricolage Grotesque`, `Instrument Sans`), vector logo SVG, and confirmation chime WAV.

## Running tests locally

```bash
# Backend parser, DKIM, offset, and matching tests
node backend/test/backend.test.js

# Flutter static analysis and tests
flutter analyze
flutter test
```
