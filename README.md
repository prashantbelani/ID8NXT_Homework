# ID8NXT Field App — Field Log

Field Log is a Flutter app for Android and iOS 15+ that lets field agents record shop visits without a network connection. Visits are saved on the phone first and remain available after a restart.

**[Watch or download the app demo](./ID8NXT_FieldApp.mp4)** · MP4, 34 MB

**[Download the Android APK](./app-release.apk)** · Version 1.0.0 · 21.1 MB

This release build uses a debug signing key for direct installation and testing.

## Using the app

- **Today’s visits** lists visits newest first, using the phone’s local date. Each entry shows the shop name, visit time, outcome, note, photo thumbnail if attached, and sync status.
- **Log a visit** requires a shop name and an outcome. Choose **Order placed**, **Follow up**, **No order**, or **Shop closed**. Add an optional note and one shop-front photo from the camera or gallery. Preview, retake, or remove the photo before saving.

## Run locally

Install Flutter with Dart 3.7 or a compatible later 3.x release. Set up the Android SDK for Android, or Xcode and CocoaPods on macOS for iOS. Start an emulator or simulator, or connect a phone. From the project root, run

```sh
flutter doctor
flutter pub get
flutter run
```

For a physical iPhone, open `ios/Runner.xcworkspace` in Xcode, select your team under **Runner → Signing & Capabilities**, and use a unique bundle identifier. Use a physical phone to test camera capture.

The system handles camera and gallery permissions when you use those features. Android also checks network state. The app does not request location access.

## Test offline sync

1. Turn off Wi-Fi and mobile data.
2. Tap **Log a visit**, enter a shop name, choose an outcome, and attach a photo. Tap **Save visit**.
3. Check that the thumbnail appears beside the shop name and the visit shows **Pending**.
4. Close and reopen the app while still offline. Verify that the visit and photo are still visible.
5. Reconnect and watch the status change to **Synced**. To retry manually, pull down on the list or tap the refresh icon.

## Storage and sync

**Synced means the local demo endpoint accepted the visit.** No data leaves the phone, and there is no remote backup. The demo checks for a network connection, so Wi-Fi without internet access can still trigger a successful sync.

The app copies photos into persistent app storage. SQLite stores each visit with a relative photo reference and a sync flag. Pending rows form the retry queue. The list shows only today’s visits, while **Pending overall** includes earlier days.

The app retries on startup, resume, connectivity changes, new saves, and every 30 seconds while running. If the app is closed, pending visits wait until it reopens. The local endpoint stores JSON and Base64 photo data in a separate SQLite table keyed by visit ID. Retrying the same visit replaces its receipt, preventing duplicates.

## Development

| File | Responsibility |
| --- | --- |
| [lib/main.dart](./lib/main.dart) | Today’s list, thumbnails, app lifecycle, and retry triggers |
| [lib/visit_form.dart](./lib/visit_form.dart) | Form validation, camera, gallery, and photo preview |
| [lib/visits.dart](./lib/visits.dart) | SQLite migrations, photo storage, sync queue, and local endpoint |
| [test/widget_test.dart](./test/widget_test.dart) | Database and widget tests |

Run the checks from the project root.

```sh
flutter analyze
flutter test
```
