# AI Eslatma — Installation, Firebase, APNs & App Store Guide

## 1. Prerequisites
- **Flutter SDK** (`3.50+`), **Dart** (`3.14+`)
- **Node.js** (`20+`) and **Firebase CLI** (`npm install -g firebase-tools`)
- **FlutterFire CLI** (`dart pub global activate flutterfire_cli`)
- **For Android release:** Android Studio / Android SDK + Java 17
- **For iOS release & APNs:** macOS + Xcode 15+ + Apple Developer Account (\$99/year) (or GitHub Actions `macos-latest` workflow in `.github/workflows/build_apps.yml`)

---

## 2. Firebase & Gemini Backend Setup
1. Create a Firebase project at https://console.firebase.google.com and upgrade to **Blaze (Pay-as-you-go)** (required for Cloud Functions v2 + Cloud Scheduler).
2. Enable **Authentication**:
   - **Anonymous** (for instant Guest Quick Start)
   - **Email/Password** (optional account upgrade)
3. Enable **Cloud Firestore** (choose `europe-west1` or nearest region).
4. Set your project ID in `backend/.firebaserc` and authenticate:
   ```bash
   firebase login
   cd backend
   firebase secrets:set GEMINI_API_KEY
   ```
   Paste your Google Gemini API key from https://aistudio.google.com/app/apikey.
   **Security Note:** `GEMINI_API_KEY` is stored exclusively in Google Cloud Secret Manager and is never included in the Flutter app.
5. Deploy Firestore rules, indexes, and Cloud Functions:
   ```bash
   cd backend/functions
   npm install
   npm run build
   npm test
   cd ..
   firebase deploy --only firestore,functions
   ```

---

## 3. Connect Flutter App to Firebase
Inside `mobile/`:
```bash
flutterfire configure
```
This automatically generates:
- `mobile/lib/core/config/firebase_options.dart`
- `mobile/ios/Runner/GoogleService-Info.plist`
- `mobile/android/app/google-services.json`

*Note: Even before running `flutterfire configure`, the app runs in full Local/Offline mode with local reminders, finance accounting, memory, and device TTS/STT.*

---

## 4. Apple Push Notification Service (APNs) Setup for 24/7 iOS Reminders
1. In **Apple Developer Portal** → *Certificates, Identifiers & Profiles* → *Keys*:
   - Create a new Key with **Apple Push Notifications service (APNs)** enabled.
   - Download the `.p8` key file, and note your **Key ID** and **Team ID**.
2. In **Firebase Console** → *Project Settings* → *Cloud Messaging* → *Apple app configuration*:
   - Upload the `.p8` APNs Auth Key, Key ID, and Team ID.
3. In Xcode (`mobile/ios/Runner.xcworkspace`):
   - Enable **Push Notifications** capability.
   - Enable **Background Modes** → **Remote notifications**.
4. **Delivery Caveat:** 24/7 cloud push notifications are triggered independently by `scheduledReminderDispatcher` on Firebase Cloud Scheduler even when the phone app is closed, but actual delivery depends on network connectivity, granted iOS/Android notification permissions, and Apple APNs / Google FCM service availability. Local scheduled notifications serve as an automatic on-device backup.

---

## 5. Build & Distribution
### Android APK / AAB
```bash
cd mobile
flutter build apk --release
# or for Google Play Store:
flutter build appbundle --release
```

### iPhone (TestFlight & App Store)
On macOS with Xcode:
```bash
cd mobile
flutter build ipa --release
```
Or push this repository to GitHub to run `.github/workflows/build_apps.yml` automatically on `ubuntu-latest` (Android) and `macos-latest` (iOS).
Upload the signed `.ipa` via **Xcode Organizer** or **Apple Transporter** to **App Store Connect → TestFlight**.

---

## 6. Testing Checklist
- **Backend Unit Tests:** `cd backend/functions && npm test`
- **Flutter Unit & Widget Tests:** `cd mobile && flutter test`
- Verify all 15 scenarios: Uzbek voice/text reminders, closed-app cloud push, recurring daily & monthly 5th reminders, voice expenses & deterministic totals, debts ("Ali menga qancha qarz?"), personal memory consent, Russian & English auto-detection, edit/delete, and offline resilience.
