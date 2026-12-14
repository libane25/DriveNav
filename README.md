# DriveNav

Flutter-based Android navigation app with Mapbox maps and a native Mapbox Navigation SDK bridge.

## Current status

Flutter app foundation and Mapbox map screen are committed. This is not yet a complete navigation app: route building, road-snapped navigation progress, turn instructions, voice guidance, rerouting and car-marker animation remain implementation milestones.

## Stack
- Flutter / Dart
- Official Mapbox Maps Flutter SDK
- Community Flutter bridge for Mapbox Navigation SDK v3 (flutter_mapbox)

Mapbox officially supports its native Android/iOS SDKs. Flutter navigation integration is provided by third-party packages, so pin and test plugin/SDK versions carefully. See [Mapbox hybrid-framework support](https://docs.mapbox.com/help/dive-deeper/mobile-apps/) and [flutter_mapbox](https://pub.dev/packages/flutter_mapbox).

## Run
Install Flutter 3.44.2+ and Android Studio/JDK 17. Configure Mapbox's secret downloads token outside the repository in your user-level Gradle properties:

    MAPBOX_DOWNLOADS_TOKEN=sk.your_secret_downloads_token

Run the app with a public token:

    flutter pub get
    flutter run --dart-define=ACCESS_TOKEN=pk.your_public_access_token

Never commit secret tokens. Mapbox use may incur charges and is subject to account terms.

## Milestones
1. Flutter map foundation and live location puck.
2. Follow camera, heading and smooth position transitions.
3. Native navigation bridge, route matching, route line and rerouting.
4. Maneuver UI, voice guidance, speed and ETA.
5. Animated vehicle marker, day/night styling, offline maps and Android Auto evaluation.

## GPS accuracy
Actual GPS precision depends on the device, satellite reception, sensor fusion and environment. The UI should show accuracy/uncertainty and never imply that visual interpolation improves the underlying measurement.
