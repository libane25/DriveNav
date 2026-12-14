# DriveNav

DriveNav is a Flutter-first Android navigation project using Mapbox for maps and the device's fused/GNSS location provider for live positioning.

## Current implementation

- Flutter application and Android host project.
- Mapbox Standard map style.
- Runtime location permission flow.
- Continuous high-accuracy location updates with a 2 m distance filter.
- Map camera follows current GPS coordinates and heading.
- Recenter control and reported GPS accuracy / speed display.
- GitHub Actions checks for formatting, analysis, tests and a debug APK build.

This is the GPS/map foundation, not a finished turn-by-turn navigation app yet. Road-matched navigation, route selection, route progress, voice instructions, automatic rerouting and the custom animated vehicle marker are next milestones.

## Requirements

- Flutter 3.44.2 or newer and Dart 3.12 or newer.
- Android Studio / Android SDK 36.
- JDK 17.
- Mapbox public access token.

## Run on Android

1. Install Flutter and Android Studio.
2. Create a public Mapbox access token.
3. Run:

       flutter pub get
       flutter run --dart-define=ACCESS_TOKEN=pk.your_public_token

The app deliberately does not include a token in source control. The map displays a setup screen until a token is provided.

## Location accuracy

DriveNav displays the accuracy radius reported by Android rather than pretending GPS is exact. Buildings, tunnels, weather, device antenna quality and satellite visibility can affect the fix. Smooth camera animation improves visual continuity but does not increase GPS accuracy.

## Navigation SDK plan

The official Mapbox Maps Flutter SDK provides the map and live location puck. Turn-by-turn navigation will be integrated through a tested Flutter-to-native Mapbox Navigation SDK bridge. Mapbox's native Navigation SDK downloads require a separate secret token with the Downloads:Read scope; keep it in the developer's user-level Gradle properties or CI secrets, never in this repository.
