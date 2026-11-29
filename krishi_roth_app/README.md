# কৃষি রথ — Krishi Roth Android app (Flutter)

The mobile version of Krishi Roth. It uses the same REST API as the website (`backend/`), so accounts, listings, trades and wallets are shared.

## Which server does it use?

| Build | API |
|---|---|
| `flutter run` / debug APK | `http://10.0.2.2:5000` — the backend running on your PC, seen from the Android emulator |
| `flutter build apk --release` | `https://krishi-roth-api.onrender.com` |

For a real phone on the same Wi-Fi as your PC, pass your PC's IP:

```powershell
flutter run --dart-define=API_URL=http://192.168.0.10:5000
```

Plain HTTP is only allowed in debug builds (`android/app/src/debug/AndroidManifest.xml`).

## Run

```powershell
cd backend; npm run dev          # in one window
cd krishi_roth_app
flutter pub get
flutter run                      # emulator or phone connected
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

## What is included

- Login / registration for every role (Bengali-first, one-tap English)
- Role-based home: farmer, buyer, service-provider and admin dashboards
- Marketplace with filters, listing details, offers, messaging the farmer
- Market prices with search, filters and cross-market comparison
- Farmer: my listings (with camera/gallery photos), harvest records, expense notebook
- Offers, Safe Trade workflow (pay from wallet, delivery, receipt, cancel, dispute), reviews
- Wallet: balance, add balance (bKash/Nagad/Rocket TrxID), withdraw, history
- Labour / harvester / tractor / transport search and booking; booking accept/start/complete
- AI assistant, notifications (with unread bell), profile, password change

Not yet in the app (use the website for now): admin panel actions, provider "My Services" editing, ID verification upload, Google/Apple sign-in, forgot password.

## Code layout

```
lib/
  app_config.dart        API URL per build type
  app_theme.dart         colours (same as the website)
  core/                  API client, auth, language, lookups, labels, formatting
  widgets/               shared UI (cards, badges, paged lists, form fields)
  screens/               one folder per area (auth, market, farmer, shared, services)
```
