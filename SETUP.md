# KT Pay Setup Guide (Beginner Friendly)

This guide explains how to deploy, update, or rebuild KT Pay if you ever change your phone, computer, or UPI ID.

## 1. Make this GitHub repository private (recommended)

Go to **GitHub → KT-PAY → Settings → General → Danger Zone → Change repository visibility → Private**.

Even though no secret keys, passwords, or APKs are committed to Git, keeping your shop repository private is good security hygiene.

## 2. First-time backend setup (Google Apps Script)

1. Turn on the Google Apps Script API:
   - Open https://script.google.com/home/usersettings
   - Switch **Google Apps Script API** to **ON**.
2. Sign in to `clasp` with the Gmail account that receives Canara Bank credit alerts:
   ```bash
   cd backend
   clasp login
   ```
3. Copy `backend/Secrets.example.gs` to `backend/Secrets.gs` and put a 64-character random hex key:
   ```bash
   node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
   ```
4. Create and push the script (if setting up fresh):
   ```bash
   clasp create-script --type standalone --title "KT Pay Backend"
   clasp push
   ```
5. Open the script link in your browser (`clasp open-script`):
   - Select the function **`setup`** from the top dropdown.
   - Click **Run**.
   - Click **Review permissions** → choose your Gmail account.
   - If Google says *"Google hasn't verified this app"*, click **Advanced → Go to KT Pay Backend (unsafe)**. This is your own script.
   - Verify it asks ONLY for:
     - Read your Gmail emails (`gmail.readonly`)
     - Google Sheets (`spreadsheets`)
   - Click **Allow**.
   - `setup()` creates a Google Sheet named **KT Pay Records** with three tabs: `Orders`, `Processed`, and `Log`. Running it again reuses the same Sheet.
6. Deploy as a web app:
   ```bash
   clasp create-deployment --description "KT Pay production"
   clasp list-deployments
   ```
   Copy the deployment ID (starting with `AKfycb...`). Your backend URL is:
   `https://script.google.com/macros/s/<DEPLOYMENT_ID>/exec`

## 3. Configure and build the Android APK

1. Copy `lib/config.example.dart` to `lib/config.dart` and fill in:
   - `upiId`: your UPI ID (e.g. `yourname@okaxis`)
   - `payeeName`: your name as registered with UPI
   - `backendUrl`: your `https://script.google.com/macros/s/.../exec` URL
   - `appKey`: the EXACT same 64-hex key from `backend/Secrets.gs`
2. Ensure your release keystore is backed up safely outside this repo and configured in `android/key.properties`.
   > **Important:** Back up your `.jks` keystore and passwords somewhere safe (for example, an encrypted drive or password manager). Android requires the **same key** to install future app updates over the existing app.
3. Build the signed release APK:
   ```bash
   flutter analyze
   flutter test
   flutter build apk --release
   ```
   Output APK: `build/app/outputs/flutter-apk/app-release.apk`
4. Install on your father's Android phone:
   - **Via USB:** enable USB debugging and run `adb install -r build/app/outputs/flutter-apk/app-release.apk`
   - **Without USB:** send the APK file (e.g. via WhatsApp/USB/Google Drive private link), tap it on the phone, allow "Install unknown apps" once if asked, and install.
   - **Never upload the APK to GitHub Releases or public links**, because it contains your `appKey`.

## 4. How to change your UPI ID later

1. Open `lib/config.dart` and update `upiId` (and `payeeName` if needed).
2. You do **not** need to touch the backend unless your bank or Gmail account changed.
3. Increase the version in `pubspec.yaml` (for example `1.0.0+1` → `1.0.1+2`).
4. Run `flutter build apk --release` (using the **same** keystore!).
5. Install the new APK over the existing app on the shop phone.

## 5. How to update the backend without changing the URL

After editing any file in `backend/`:

```bash
node backend/test/backend.test.js
cd backend
clasp push
clasp update-deployment <EXISTING_DEPLOYMENT_ID> --description "Update"
```

Always use `update-deployment` with the **existing** deployment ID so the `/exec` URL built into the APK stays the same.

## 6. Troubleshooting a missing payment confirmation

Open your **KT Pay Records** Google Sheet and check the **`Log`** tab:
- `dkim_rejected`: Email DKIM header failed or was missing (check reason column).
- `sender_rejected`: From address did not exactly match `canarabank@canarabank.com`.
- `format not recognised`: Bank email text changed format.
- `ambiguous_match`: Two active orders matched the same amount and time window.
- `order_confirmed`: Payment matched and recorded successfully.

The `Log` tab never records email bodies, balances, or unmatched payments.
