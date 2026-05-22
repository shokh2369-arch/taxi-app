# YettiQanot Rider App (Flutter)

YettiQanot Rider is a Flutter mobile app. This repository contains the Flutter source code and platform projects (Android/iOS).

## What this app does (high level)

- Rider-side map screen (pickup selection + destination picker)
- Settings (language, theme, about, contact admin, invite friends)
- Deep links to Telegram (support/admin + share app link + driver registration bot)

## Native rider API (backend)

Ride ordering talks to the **YettiQanot Go HTTP API** (same base URL as auth). The authoritative contract and error codes are documented in the backend repo README (*Native rider app / Flutter*).

| Step | Method | Path | JSON body (summary) |
|------|--------|------|---------------------|
| Pickup | POST | `/v1/rider/requests` | `pickup_lat`, `pickup_lng`; optional `client_request_id` |
| Destination | POST | `/v1/rider/requests/:id/destination` | `drop_lat`, `drop_lng`, optional `drop_name` |
| Confirm | POST | `/v1/rider/requests/:id/confirm` | `{}` |
| Trip history | GET | `/v1/rider/trips` | Query: `limit` (default 20, **max 50**), optional `cursor` from prior `next_cursor` / `nextCursor`. Response: `trips` (terminal only: `FINISHED`, `CANCELLED`, `CANCELLED_BY_DRIVER`, `CANCELLED_BY_RIDER`), optional `next_cursor` / `nextCursor`. Rows: `id` / `trip_id` / `tripId`, `status`, `request_id` / `requestId`, `fare_amount` / `fareAmount`, `distance_m` / `distanceM`, `finished_at` / `finishedAt`, `cancelled_at` / `cancelledAt`, `pickup` / `drop` as `{ lat, lng }` when present. **Auth:** `Authorization: Bearer`. |
| News (Yangiliklar) | GET | `/v1/rider/notifications` | Query: `limit` (1–100, app default 50). **Auth:** `Authorization: Bearer`. Response: JSON with a **list** under `notifications` (preferred), or `items` / `messages` / `data` (array). Each object needs a non-empty **`body`** (or `message` / `text` / `content`); optional **`title`**, **`id`**, **`created_at`**. |

- **Auth:** `Authorization: Bearer <access_token>` from `POST /v1/rider/auth/request-code` and `POST /v1/rider/auth/verify-code`.
- **Destination response:** server fare as `estimated_price` (e.g. `{ "ok": true, "estimated_price": 12345 }`, or under `data`).
- **Errors:** envelope `error.code` / `error.message`; typical `401`, `403` (e.g. legal), `409` (duplicate `PENDING`, wrong step).

**Configure API base** (default in code is production Render):

```bash
flutter run --dart-define=YETTIQANOT_API_BASE=https://your-api.example.com
```

If `POST /v1/rider/requests` (or related steps) returns **404**, the app stops calling those URLs and prompts to open **[@YettiQanot_taxibot](https://t.me/YettiQanot_taxibot)** until you clear that state or the backend is deployed.

### Admin posts → Yangiliklar + rider Telegram (backend / bots)

The in-app **Yangiliklar** screen only **pulls** `GET /v1/rider/notifications` (Bearer). There is no separate Flutter work for “publish”; implement this on the **backend** together with your **admin Telegram bot** and **rider bot**:

1. **Persist** each published post (title, body, `created_at`, optional `id`) and associate it with **riders** who should see it (e.g. all riders with accounts, or a segment).
2. **`GET /v1/rider/notifications`** returns rows for the **authenticated** rider (newest first), using the JSON shape above so the app can parse `title` + `body`.
3. **Rider Telegram bot:** when a post is published, use the **Telegram Bot API** (`sendMessage` or `copyMessage`) to deliver the same text (or a short teaser + link) to subscribers (e.g. users who `/start`ed the rider bot or linked phone). Reuse the same “who receives this” logic as step 2 where possible.
4. **Optional:** store **FCM** device tokens later if you want a push banner before the user opens Yangiliklar; the list still comes from `GET /v1/rider/notifications`.

## Tech stack

- Flutter (Dart)
- `flutter_map` + OpenStreetMap tiles
- `geolocator` for device location
- Reverse geocoding: OpenStreetMap Nominatim (HTTP)
- `url_launcher`, `shared_preferences`, `package_info_plus`

## Key features implemented in this repo

- **High refresh rate**: requests the highest supported Android refresh rate (when available)
- **OpenStreetMap attribution**: displayed on the map screens
- **Robust place-name resolution**:
  - Reverse geocoding via Nominatim with required headers
  - Rate limiting + retry/backoff to reduce `429` responses
  - SharedPreferences caching (distance + time based)

## Project structure

Common folders:

- `lib/` – main Dart source code
- `assets/` – images and other static assets
- `android/` – Android project
- `ios/` – iOS project
- `test/` – unit/widget tests

Useful files:

- `lib/main.dart` – currently contains the main UI/screens (single-file app style)
- `lib/services/location_service.dart` – permission/service checks + GPS with timeout + last-known fallback
- `lib/services/reverse_geocoding_service.dart` – Nominatim reverse geocoding + caching + rate limiting
- `lib/l10n/app_localizations.dart` – simple in-repo localization strings

## Prerequisites

Install:

- Flutter SDK (stable)
- Android Studio (recommended) with:
  - Android SDK
  - Android SDK Platform-Tools
  - Android SDK Command-line Tools (latest)
  - Android Emulator (optional, if you want an emulator)

Verify:

```bash
flutter doctor -v
```

If licenses are missing:

```bash
flutter doctor --android-licenses
```

## Android / iOS permissions

This app requires location permission.

- **Android**: `android/app/src/main/AndroidManifest.xml`
  - `android.permission.ACCESS_FINE_LOCATION`
  - `android.permission.ACCESS_COARSE_LOCATION`
- **iOS**: `ios/Runner/Info.plist`
  - `NSLocationWhenInUseUsageDescription`

## Setup

From the project root:

```bash
flutter pub get
```

## Run on Android

### Run on an emulator

1. Open Android Studio → Device Manager → start an emulator
2. Run:

```bash
flutter run
```

### Run on a real device

1. Enable Developer Options + USB debugging on the phone
2. Connect USB cable
3. Check device:

```bash
flutter devices
```

4. Run:

```bash
flutter run -d <deviceId>
```

## Run on iOS (macOS only)

```bash
flutter run
```

## Build APK / App Bundle (Android)

Release APK:

```bash
flutter build apk --release
```

App Bundle (Play Store):

```bash
flutter build appbundle --release
```

## Formatting / linting

This project uses `flutter_lints`. For quick checks:

```bash
dart format .
dart analyze
```

## Performance notes (high refresh rate)

- The app requests the highest available refresh rate on supported Android devices.
- A phone with a 60Hz screen cannot display 90 FPS; max FPS equals screen refresh rate.
- For realistic performance checks, run **profile** or **release** (debug is slower).

Release run:

```bash
flutter run --release
```

Profile run:

```bash
flutter run --profile
```

## Testing

Run tests:

```bash
flutter test
```

## Troubleshooting

### “No pubspec.yaml file found”

You are running commands in the wrong folder. Make sure you are inside the Flutter project root (the folder that contains `pubspec.yaml`).

### Android toolchain issues in `flutter doctor`

Install missing Android SDK components via Android Studio:

- Settings → Android SDK → SDK Tools → enable:
  - Android SDK Command-line Tools (latest)
  - Platform-Tools

Then:

```bash
flutter doctor --android-licenses
flutter doctor
```

### Reverse geocoding shows “Unknown area”

- Nominatim may return **HTTP 429** (rate-limited) if requests are too frequent.
- This repo includes throttling + caching, but for production you should consider:
  - hosting your own Nominatim instance, or
  - using a paid geocoding API with an SLA.

### OpenStreetMap usage

This app uses OpenStreetMap tiles. Please keep attribution enabled in the UI where required.

## Google Play release

**Application ID:** `uz.yettiqanot.rider` (set in `android/app/build.gradle.kts`). Choose this ID carefully before the first Play upload — it cannot be changed later.

### 1. One-time: upload keystore

From the project root (`pubspec.yaml`):

```powershell
.\scripts\create_upload_keystore.ps1
copy android\key.properties.example android\key.properties
# Edit key.properties with your passwords; storeFile=upload-keystore.jks
```

Back up `android/upload-keystore.jks` and the passwords. Google Play requires the same signing key for all future updates.

### 2. Build the App Bundle

```powershell
.\scripts\build_play_release.ps1
```

Output: `build/app/outputs/bundle/release/app-release.aab`

Optional production API override:

```powershell
$env:YETTIQANOT_API_BASE = "https://your-api.example.com"
.\scripts\build_play_release.ps1
```

### 3. Play Console checklist

| Item | Notes |
|------|--------|
| App bundle | Upload `app-release.aab` |
| Store listing | Title **YettiQanot Rider**, short/long description, screenshots (phone), feature graphic 1024×500 |
| App icon | 512×512 PNG (high-res icon); launcher icons are generated from `assets/images/yettiqanot_logo.png` |
| Privacy policy | Public HTTPS URL (in-app legal is loaded from your API; Play still needs a store URL) |
| Data safety | Declare **location** (approximate/precise while using the app), **phone** (login), network |
| Content rating | Complete the questionnaire (maps + location → typical taxi app answers) |
| Target audience | Set age group; declare if app is not for children |
| Permissions | Location + notifications — justify in the declaration |

### 4. Pre-upload smoke test

- Run `flutter test` and `dart analyze`
- Install a release build on a device (`flutter install --release` or internal testing track)
- Verify: location permission, map tiles + geocoding, login/OTP, trip flow, Telegram links, notifications

## Release checklist (quick)

- Run `flutter test`
- Run `dart analyze`
- Run `.\scripts\build_play_release.ps1` (or `flutter build appbundle --release`)
- Verify:
  - location permission prompt works
  - map + place names resolve
  - Telegram buttons open correctly (admin + invite + driver bot)

## Assets

Declared in `pubspec.yaml` under `flutter/assets`.

Common assets:

- `assets/images/yettiqanot_logo.png`
- `assets/images/markers/`

