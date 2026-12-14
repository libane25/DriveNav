import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.tokenConfigured});
  final bool tokenConfigured;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  MapboxMap? _map;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        if (widget.tokenConfigured)
          MapWidget(
            key: const ValueKey('drivenav-map'),
            cameraOptions: CameraOptions(
              center: Point(coordinates: Position(18.0686, 59.3293)),
              zoom: 12.5,
              pitch: 45,
              bearing: 0,
            ),
            styleUri: MapboxStyles.STANDARD,
            onMapCreated: (map) async {
              _map = map;
              await map.location.updateSettings(
                LocationComponentSettings(enabled: true, pulsingEnabled: true),
              );
            },
          )
        else
          const _MapSetupMessage(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xE6101820),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.navigation_rounded, color: Color(0xFF42D6A4)),
                      SizedBox(width: 10),
                      Text('DriveNav', style: TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
                const Spacer(),
                if (widget.tokenConfigured)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: FloatingActionButton(
                      heroTag: 'recenter',
                      onPressed: () async {
                        await _map?.location.updateSettings(
                          LocationComponentSettings(enabled: true, pulsingEnabled: true),
                        );
                      },
                      child: const Icon(Icons.my_location_rounded),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _MapSetupMessage extends StatelessWidget {
  const _MapSetupMessage();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF101820),
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.map_outlined, size: 56, color: Color(0xFF42D6A4)),
          SizedBox(height: 16),
          Text('Connect your Mapbox token', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text(
            'Run with --dart-define=ACCESS_TOKEN=pk.your_token to load the live map.',
            textAlign: TextAlign.center,
          ),
        ]),
      ),
    ),
  );
}
