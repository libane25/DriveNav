# DriveNav

Native Android navigation app built with Kotlin, Jetpack Compose and Mapbox.

**Status: foundation scaffold.** The first milestone is a reliable live map and device-location puck. Turn-by-turn routing, road matching, voice guidance and rerouting are planned next and must be verified on a real device.

## Stack
- Kotlin + Jetpack Compose
- Mapbox Maps SDK for Android 11.35.3
- Android location permissions

## Requirements
- Android Studio, JDK 17, Android SDK 36
- Mapbox account and public access token

## Configure
Add to untracked `local.properties`:
```properties
MAPBOX_ACCESS_TOKEN=pk.your_public_token
```
For Mapbox Navigation SDK artifacts, configure the separate secret downloads token with downloads:read scope in user-level Gradle properties or CI secrets. Never commit secret tokens.

## Milestones
1. Project foundation, permissions and live map.
2. Location puck, heading, camera follow and smooth camera transitions.
3. Navigation routes, route line and road-snapped navigation location.
4. Maneuver banner, distance/ETA, voice guidance and rerouting.
5. Vehicle marker styling, night mode, offline strategy and Android Auto evaluation.

## Accuracy
No phone navigation app can guarantee exact GPS positioning. Tunnels, urban canyons, device sensors and satellite reception affect accuracy. DriveNav must surface poor-accuracy states and must not present interpolated or road-snapped positions as raw GPS measurements.

Mapbox usage is subject to its account terms, pricing and attribution requirements. Check current terms before distribution.
