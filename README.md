# Forgotten Reminders

Forgotten Reminders is a Flutter app that sends location-based reminders when you reach a place.
Create a reminder, attach a location, set a trigger distance, and get notified when you enter that geofence.

This project is focused on a free map stack (OpenStreetMap + OpenLayers) and local on-device notifications.

## What The App Does

- Save reminder text with latitude/longitude and trigger radius.
- Monitor geofences in the background.
- Show a local notification when entering a reminder zone.
- Pick a location from an India-focused map view.
- Auto-fill coordinates using current GPS location.
- Optionally enter latitude/longitude manually.

## Tech Stack

- Flutter (Dart)
- `geofence_service` for geofence monitoring
- `geolocator` for current location
- `flutter_local_notifications` for local notifications
- `shared_preferences` for local persistence
- OpenLayers (inside WebView) + OpenStreetMap tiles for map UI
- `flutter_map` fallback on unsupported platforms

## Platform Notes

- Main target: Android/iOS.
- Geofence behavior is best tested on a real phone.
- Desktop builds can run UI logic, but geofence behavior depends on platform support.

## Run Locally

1. Install Flutter and Android SDK.
2. Install dependencies:

```bash
flutter pub get
```

3. Connect an Android device (USB debugging enabled), then verify:

```bash
adb devices -l
flutter devices
```

4. Run the app:

```bash
flutter run -d <device_id>
```

If no Android device appears, set USB mode to `File Transfer`, re-authorize USB debugging, and run `flutter doctor --android-licenses`.

## Test Notification Quickly

The home screen includes a temporary `Test Notification Now` button in the app bar.
Use it to verify notification delivery instantly without moving location.

## Basic Validation

```bash
flutter analyze
flutter test
```

## Roadmap Ideas

- Edit existing reminders
- Reminder categories/tags
- Better background reliability and diagnostics
- Optional cloud backup/sync

## License

This repository currently has no explicit license file. Add a `LICENSE` file if you want to define reuse terms.
