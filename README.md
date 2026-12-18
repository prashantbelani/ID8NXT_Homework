# Field Log

A two-screen Flutter app for Android and iOS 15+. Use **Log a visit** to record a shop, choose an outcome and optionally add a note and one shop-front photo from the camera or gallery. You can retake or remove the photo before saving. The list uses the phone’s local calendar day, newest first.

## Run

With Flutter installed (Dart 3.7 or compatible), start a simulator, emulator or connected device.

```sh
flutter pub get
flutter run
```

For a physical iPhone, select your team in Xcode under Runner → Signing & Capabilities and use a unique bundle identifier.

## Try offline sync

1. Turn off Wi-Fi and mobile data. Save a visit. It should show **Pending**.
2. Close and reopen the app offline. The visit and note should still be there.
3. Reconnect. Watch for **Synced** or tap the refresh icon to retry immediately.

The SQLite row is the queue entry. The app confirms a save after the database insert. It retries on startup, resume, connectivity changes, new saves, manual refresh and every 30 seconds while running. Pending totals include previous days. No background service runs after termination.

The simulated endpoint writes JSON to a separate SQLite table on this phone. A network interface gates delivery, even if it has no internet access. Synced means the local stub acknowledged the record. There is no remote backup. Replaying the same ID replaces its stub receipt. For a real service, supply a VisitLog upload callback that throws on failure and use a device-scoped idempotency key.

Android uses network state access. The system handles camera and gallery access on demand. No location data is requested. Photos are copied into app storage before the visit is saved. SQLite stores the relative reference and the local stub receives the image bytes as Base64.

## Verify

```sh
flutter analyze
flutter test
```

The tests use a temporary SQLite file and Flutter widget tests.
