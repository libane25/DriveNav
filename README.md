# DriveNav

DriveNav is a Flutter-first Android navigation app powered by Mapbox Navigation SDK v3.

## Current implementation

- Flutter Android host project.
- Embedded Mapbox Navigation map view.
- Live GPS tracking through the native navigation engine, including its road-aware navigation progress.
- Long-press the map to choose a destination.
- Driving with traffic, alternative routes, Swedish turn instructions and metric units.
- Voice and banner instructions.
- Day/night navigation map styles.
- Route progress UI with next instruction, remaining distance and ETA.
- GPS accuracy and speed monitor.
- Recenter and end-navigation controls.

## Requirements

- Flutter 3.44.2+ and Dart 3.12+.
- Android SDK 36 and JDK 17.
- Mapbox public access token.
- Mapbox secret downloads token with the Downloads:Read scope.

## Mapbox credentials

Keep both tokens outside the repository. Add them to your user-level Gradle properties file at ~/.gradle/gradle.properties:

    MAPBOX_DOWNLOADS_TOKEN=sk.your_secret_downloads_token
    MAPBOX_PUBLIC_TOKEN=pk.your_public_access_token

The secret token is used only to download the native SDK from Mapbox Maven. The public token is injected into the Android app resource during the build. Never commit either token.

## Run

    flutter pub get
    flutter run

The first Android build needs the Gradle wrapper. If your checkout does not contain it yet, generate it once:

    cd android
    gradle wrapper --gradle-version 8.12.1
    cd ..

## Build

    flutter build apk --release

## Accuracy notes

The Navigation SDK uses native location and road-aware route progress during navigation. Raw GPS quality is shown separately. Buildings, tunnels, satellite visibility and device hardware can still reduce position accuracy; visual smoothing cannot improve the underlying GPS measurement.

## Next engineering tasks

- Test route building and long-press destination selection on a physical Android phone.
- Tune vehicle puck, camera follow and animation behaviour while driving.
- Add a destination search/geocoding UI and recent destinations.
- Validate rerouting, voice prompts and background navigation.
- Add offline map and route download flows after the core navigation path is stable.
