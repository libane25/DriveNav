# DriveNav

DriveNav is a free, OpenStreetMap-based Android navigation app built with Flutter and MapLibre.

## Map and routing

- Map rendering: MapLibre Native through the Flutter `maplibre_gl` package.
- Map style and map tiles: OpenFreeMap Liberty style, based on OpenStreetMap data.
- Route calculation: OSRM driving profile, returning road geometry and maneuver steps.
- GPS: Android location updates through Geolocator.
- No Mapbox account, access token, or paid SDK is required.

## Run

```sh
flutter pub get
flutter run
```

## Build

```sh
flutter build apk --release
```

## Important service notes

OpenStreetMap is map data, not a hosted navigation API. OpenFreeMap supplies the map style/tiles. The current development routing endpoint is the community OSRM demo server. It is best-effort, rate-limited, and not a production SLA. Before a public or commercial launch, use a properly provisioned routing service or self-host OSRM/Valhalla, and follow the tile provider's usage policy and attribution requirements.

GPS accuracy depends on the device, sky visibility, and environment. DriveNav displays measured accuracy rather than claiming perfect positioning.

## Current development scope

- MapLibre map with OpenFreeMap style.
- Live GPS position and accuracy display.
- Long-press destination selection.
- OSRM route geometry and maneuver-step retrieval.
- Route line and destination marker.
- Recenter control and basic route summary.

Next: voice prompts, automatic off-route detection and rerouting, route search/geocoding, offline maps, and physical-device road testing.
