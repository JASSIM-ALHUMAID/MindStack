# Android release build (P4-14)

## What the release APK is

| Setting | Value | Where |
|---|---|---|
| Application id | `com.example.mindstack`, kept on purpose: changing it would orphan the database on phones that already have the app (report, limitation L7) | `android/app/build.gradle.kts` (also `lib/data/platform_app_settings.dart`, which opens this app's settings page) |
| Name on the home screen | MindStack | `android:label` in `AndroidManifest.xml` |
| Icon | A stack of three study cards on the app's brown; adaptive icon with a themed (monochrome) version for Android 13, and PNGs for Android 7.x | `res/mipmap-anydpi-v26`, `res/drawable/ic_launcher_*.xml`, `res/mipmap-*/ic_launcher.png` |
| Notification icon | White two-card silhouette, as Android requires for the status bar | `res/drawable/ic_stat_reminder.xml` |
| `minSdk` | 24 (Android 7.0). ML Kit text recognition needs 21; 24 is Flutter's own default, fixed so an upgrade cannot change it | `build.gradle.kts` |
| Version | From `pubspec.yaml` (`version: 0.1.0+1` → name 0.1.0, code 1) | `pubspec.yaml` |
| Shrinking | **R8 off.** With shrinking on, ML Kit's recogniser registrars were removed and image OCR failed on the release APK; the APK is larger (about 116 MB) but OCR works | `build.gradle.kts` |

### R8 rules (for when shrinking is turned on again)

Shrinking is off (see above). `android/app/proguard-rules.pro` and `res/raw/keep.xml` hold the rules worked out so far; before turning it on, check screenshot OCR on a release build, because these rules have not yet been shown to fix the registrar problem.

- **ML Kit:** the plugin is compiled against the Chinese, Devanagari, Japanese and Korean models but MindStack bundles only Latin, so R8 is told not to expect them (`-dontwarn`). Without this the release build stops with "Missing class …chinese…".
- **Notifications:** scheduled reminders are stored with Gson, which needs generic type information; the rules keep it. `res/raw/keep.xml` keeps the reminder icon, which the plugin looks up by name.
- **drift (SQLite) and pdfrx (PDFium):** both use Dart FFI, not Java, so they need no rules.

### Permissions

The app asks only for what it uses:

| Permission | Why |
|---|---|
| `CAMERA` | Take a picture in the Inbox |
| `POST_NOTIFICATIONS` | The daily study reminder (asked only when the user turns it on) |
| `RECEIVE_BOOT_COMPLETED` | Re-schedule the reminder after the phone restarts |

The app's own manifest has no `INTERNET` permission (the debug and profile ones add it for hot reload only), and `test/offline_test.dart` fails if it is added. The built APK still lists `INTERNET`, `ACCESS_NETWORK_STATE` and `VIBRATE`: Android merges them in from the plugins' libraries (ML Kit's Google Play services dependencies and the notifications plugin). MindStack's code makes no network calls. They were not removed with `tools:node="remove"`, because that changes ML Kit's behaviour and OCR was tested on a phone as it is. CI prints the APK's permissions on every run.

## Signing

Release builds are signed with a key that is never committed:

1. Create a keystore once (keep it and its passwords somewhere safe; losing it means you cannot update the app):

   ```bash
   keytool -genkeypair -v -keystore ~/mindstack-release.jks -alias mindstack \
     -keyalg RSA -keysize 2048 -validity 10000
   ```

2. Copy `android/key.properties.example` to `android/key.properties` and fill in the passwords, the alias and the keystore path. Both files are in `.gitignore`.
3. Build:

   ```bash
   flutter build apk --release
   ```

   The APK is `build/app/outputs/flutter-apk/app-release.apk`.

Without `android/key.properties`, the release build is signed with the debug key and Gradle prints a warning. That APK installs and runs normally and is what CI builds; it is fine for the demo and for testing, but not for a store.

## Checking that it installs and starts

CI (`.github/workflows/ci.yml`, job "Main flow on an Android emulator") builds the release APK, prints its permissions, installs it on an Android 14 emulator, launches it and checks the app is still running a few seconds later. The APK is uploaded as the `release-apk` artifact.

On a phone (USB debugging on):

```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell monkey -p com.example.mindstack 1
```

| Device | Android | Installs | Starts | Checked by | Date |
|---|---|---|---|---|---|
| Emulator (CI) | 14 (API 34) | | | CI | |
| Physical phone | | | | | |
