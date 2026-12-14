import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  MapboxMap? _map;
  StreamSubscription<Position>? _positionSubscription;
  Position? _position;
  String? _locationError;
  bool _following = true;

  @override
  void initState() {
    super.initState();
    _startLocation();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _startLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Turn on Location services to use DriveNav.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is required for live navigation.');
      }
      const settings = LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
      );
      _positionSubscription =
          Geolocator.getPositionStream(locationSettings: settings).listen(
        _onPosition,
        onError: (Object error) {
          if (mounted) setState(() => _locationError = error.toString());
        },
      );
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) _onPosition(last);
      final current = await Geolocator.getCurrentPosition(
        locationSettings: settings,
      );
      _onPosition(current);
    } catch (error) {
      if (mounted) {
        setState(() => _locationError =
            error.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _onPosition(Position position) {
    if (!mounted) return;
    setState(() => _position = position);
    if (!_following || _map == null) return;
    final bearing = position.heading.isFinite && position.heading >= 0
        ? position.heading
        : 0.0;
    _map!.easeTo(
      CameraOptions(
        center: Point(
          coordinates: Position(position.longitude, position.latitude),
        ),
        zoom: 17.2,
        pitch: 52,
        bearing: bearing,
      ),
      MapAnimationOptions(duration: 650),
    );
  }

  void _recenter() {
    setState(() => _following = true);
    final position = _position;
    if (position != null) _onPosition(position);
  }

  @override
  Widget build(BuildContext context) {
    const token = String.fromEnvironment('ACCESS_TOKEN');
    return Scaffold(
      body: Stack(
        children: [
          if (token.isNotEmpty)
            MapWidget(
              key: const ValueKey('drivenav-map'),
              cameraOptions: CameraOptions(
                center: Point(coordinates: Position(18.0686, 59.3293)),
                zoom: 11,
                pitch: 45,
              ),
              styleUri: MapboxStyles.STANDARD,
              onMapCreated: (map) async {
                _map = map;
                await map.location.updateSettings(
                  LocationComponentSettings(
                    enabled: true,
                    pulsingEnabled: true,
                    showAccuracyRing: true,
                  ),
                );
                final current = _position;
                if (current != null) _onPosition(current);
              },
              onScrollListener: (_) {
                if (_following && mounted) {
                  setState(() => _following = false);
                }
              },
            )
          else
            const _TokenRequired(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _topBar(),
                  const Spacer(),
                  if (_locationError != null) _errorPanel(_locationError!),
                  if (_position != null) _accuracyPanel(_position!),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FloatingActionButton(
                      heroTag: 'recenter',
                      onPressed: _recenter,
                      child: Icon(_following
                          ? Icons.navigation_rounded
                          : Icons.my_location_rounded),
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

  Widget _topBar() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    decoration: BoxDecoration(
      color: const Color(0xE6101820),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white12),
    ),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.navigation_rounded, color: Color(0xFF35D6A0)),
      SizedBox(width: 10),
      Text('DriveNav', style: TextStyle(fontWeight: FontWeight.w700)),
      SizedBox(width: 10),
      Text('GPS', style: TextStyle(color: Colors.white54, fontSize: 11)),
    ]),
  );

  Widget _accuracyPanel(Position position) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xE6101820),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white12),
    ),
    child: Row(children: [
      const Icon(Icons.gps_fixed, color: Color(0xFF35D6A0)),
      const SizedBox(width: 10),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Live GPS', style: TextStyle(fontWeight: FontWeight.w700)),
          Text(
            'Reported accuracy ±${position.accuracy.toStringAsFixed(0)} m',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      )),
      Text(
        '${(position.speed * 3.6).clamp(0, 300).toStringAsFixed(0)} km/h',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ]),
  );

  Widget _errorPanel(String message) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xE63A2020),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(message, style: const TextStyle(color: Colors.white)),
  );
}

class _TokenRequired extends StatelessWidget {
  const _TokenRequired();
  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF101820),
    child: Center(child: Padding(
      padding: EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.map_outlined, size: 56, color: Color(0xFF35D6A0)),
        SizedBox(height: 16),
        Text('Mapbox token required',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        Text(
          'Run with --dart-define=ACCESS_TOKEN=pk.your_token to display the live map.',
          textAlign: TextAlign.center),
      ]),
    )),
  );
}
