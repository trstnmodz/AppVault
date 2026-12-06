# AppVault

Private, local-first Android vault: passwords, app/game library, APKs and files.
Flutter + SQLite locally, optional encrypted cloud backup to Supabase.

## Setup (on your machine; needs Flutter >= 3.27)

```bash
cd appvault
flutter create . --org com.appvault --platforms=android   # generates android/ (keeps lib/, pubspec.yaml)
cp android_overrides/MainActivity.kt android/app/src/main/kotlin/com/appvault/appvault/MainActivity.kt
flutter pub get
```

Then edit the generated Android files:

1. `android/app/build.gradle(.kts)`: set `minSdk = 23`.
2. `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` add:
   ```xml
   <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
   <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
   ```
   and on `<application>` add `android:allowBackup="false"`.

Run (public client settings only; never put a service-role key here):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://bjyjyohidgvukimxkwee.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_yg1jweNSE4L-82uisXSHTw_Ua62AsWX
flutter test
flutter build apk --release --dart-define=... (same two values)
```
Without the two defines the app runs fully offline and cloud backup shows "Not configured".

## Structure
```
lib/core/      theme, motion tokens (timings, curves, Pressable, StaggerIn, Shake), crypto
lib/data/      models, vault (SQLite + keys + backup), sync (Supabase)
lib/ui/        shared widgets
lib/features/  lock, shell (nav), home, apps, passwords, files, settings
supabase/migrations/  SQL already applied to the PassVault project
```

## Security model
- Data key: random 32 bytes. Wrapped (AES-256-GCM) by a key from Argon2id(master password, salt). Stored in Keystore-backed secure storage.
- Logins are encrypted as one AES-256-GCM blob per record. App names/categories/file names are plaintext in the local DB.
- Cloud: opt-in; each record encrypted on-device before upload; RLS limits rows to `auth.uid()`; private `vault-backups` bucket. Files/APKs/images never uploaded.
- Backup file (`.avbackup`): encrypted; contains salt + wrapped key, so the same master password restores it on a new device.
- FLAG_SECURE blocks screenshots and the recent-apps preview.

## Limitations (v1)
- Not compiled or run in the authoring sandbox (no Flutter SDK). Expect to fix small build errors on first `flutter run`.
- No file folders/tags/favorites UI, no external-file references, no APK package/version parsing (size, date, and ZIP-signature check only).
- Images are resized and shown cropped to a square; no interactive crop tool.
- Cloud sync is last-write-wins by record timestamp; file metadata is not synced.
- Argon2id runs on the UI isolate, so unlock may pause the UI briefly on slow devices.
- Clipboard clearing only works while the app process is alive.
- Biometric unlock gates a Keystore-stored key at the app level (not a per-use Keystore biometric binding).
