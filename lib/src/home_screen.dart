import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _mapStyle = 'https://tiles.openfreemap.org/styles/liberty';

  MapLibreMapController? _map;
  StreamSubscription<Position>? _gpsSubscription;
  Position? _position;
  LatLng? _destination;
  bool _styleLoaded = false;
  bool _requestInProgress = false;
  String _status = 'Waiting for GPS…';
  String _instruction = 'Long-press the map to choose a destination';
  double? _distance;
  double? _duration;
  double? _accuracy;
  List<LatLng> _routePoints = [];

  @override
  void initState() {
    super.initState();
    _startGps();
  }

  @override
  void dispose() {
    _gpsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _startGps() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) setState(() => _status = 'Turn on location services');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _status = 'Location permission required');
        return;
      }

      const settings = LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 3,
      );
      _gpsSubscription =
          Geolocator.getPositionStream(locationSettings: settings).listen(
        (position) {
          if (!mounted) return;
          setState(() {
            _position = position;
            _accuracy = position.accuracy;
            if (_status == 'Waiting for GPS…') _status = 'GPS ready';
          });
        },
        onError: (Object error) {
          if (mounted) setState(() => _status = 'GPS error: $error');
        },
      );
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() {
          _position = last;
          _accuracy = last.accuracy;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _status = 'GPS error: $error');
    }
  }

  void _onMapCreated(MapLibreMapController controller) {
    _map = controller;
  }

  void _onStyleLoaded() {
    _styleLoaded = true;
    _showCurrentLocation();
  }

  Future<void> _showCurrentLocation() async {
    final map = _map;
    final position = _position;
    if (!_styleLoaded || map == null || position == null) return;
    await map.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(position.latitude, position.longitude),
        15.5,
      ),
      duration: const Duration(milliseconds: 700),
    );
  }

  Future<void> _chooseDestination(Point<double> _, LatLng coordinate) async {
    final origin = _position;
    final map = _map;
    if (origin == null || map == null || !_styleLoaded) {
      setState(() => _status = 'Waiting for a GPS fix before routing');
      return;
    }
    if (_requestInProgress) return;

    setState(() {
      _requestInProgress = true;
      _destination = coordinate;
      _status = 'Finding a road route…';
      _instruction = 'Calculating route';
    });

    try {
      final uri = Uri.https(
        'router.project-osrm.org',
        '/route/v1/driving/'
            '${origin.longitude},${origin.latitude};'
            '${coordinate.longitude},${coordinate.latitude}',
        {
          'alternatives': 'true',
          'steps': 'true',
          'geometries': 'geojson',
          'overview': 'full',
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('Routing server returned ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['code'] != 'Ok' || (data['routes'] as List).isEmpty) {
        throw Exception('No drivable route found');
      }

      final route = (data['routes'] as List).first as Map<String, dynamic>;
      final geometry = route['geometry']['coordinates'] as List;
      final points = geometry
          .map((point) => LatLng(
                (point[1] as num).toDouble(),
                (point[0] as num).toDouble(),
              ))
          .toList();
      final legs = route['legs'] as List;
      final steps = (legs.first['steps'] as List);
      final nextInstruction = steps.isEmpty
          ? 'Follow the highlighted route'
          : _describeStep(steps.first as Map<String, dynamic>);

      await map.clearLines();
      await map.clearCircles();
      if (points.length >= 2) {
        await map.addLine(LineOptions(
          geometry: points,
          lineColor: '#1687FF',
          lineWidth: 6,
          lineOpacity: 0.92,
        ));
      }
      await map.addCircle(CircleOptions(
        geometry: coordinate,
        circleRadius: 9,
        circleColor: '#E53935',
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      ));
      if (!mounted) return;
      setState(() {
        _routePoints = points;
        _distance = (route['distance'] as num).toDouble();
        _duration = (route['duration'] as num).toDouble();
        _instruction = nextInstruction;
        _status = 'Route ready';
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _status = 'Could not calculate route';
          _instruction = error.toString().replaceFirst('Exception: ', '');
          _distance = null;
          _duration = null;
        });
      }
    } finally {
      if (mounted) setState(() => _requestInProgress = false);
    }
  }

  String _describeStep(Map<String, dynamic> step) {
    final maneuver = step['maneuver'] as Map<String, dynamic>? ?? {};
    final type = (maneuver['type'] ?? 'continue').toString();
    final modifier = (maneuver['modifier'] ?? '').toString();
    final road = (step['name'] ?? '').toString();
    final action = switch (type) {
      'turn' => 'Turn',
      'new name' => 'Continue',
      'depart' => 'Start',
      'arrive' => 'Arrive at your destination',
      'roundabout' || 'rotary' => 'Enter the roundabout',
      'merge' => 'Merge',
      'fork' => 'At the fork',
      'on ramp' => 'Take the ramp',
      'off ramp' => 'Take the exit',
      'end of road' => 'At the end of the road, turn',
      _ => 'Continue',
    };
    final direction = modifier.isEmpty ? '' : ' $modifier';
    final street = road.isEmpty ? '' : ' onto $road';
    return type == 'arrive' ? action : '$action$direction$street';
  }

  Future<void> _recenter() async {
    await _showCurrentLocation();
  }

  String _formatDistance(double? metres) {
    if (metres == null) return '—';
    if (metres >= 1000) return '${(metres / 1000).toStringAsFixed(1)} km';
    return '${metres.round()} m';
  }

  String _formatDuration(double? seconds) {
    if (seconds == null) return '—';
    final minutes = (seconds / 60).ceil();
    if (minutes >= 60) return '${minutes ~/ 60} h ${minutes % 60} min';
    return '$minutes min';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: MapLibreMap(
                styleString: _mapStyle,
                initialCameraPosition: const CameraPosition(
                  target: LatLng(59.3293, 18.0686),
                  zoom: 11,
                ),
                myLocationEnabled: true,
                myLocationTrackingMode: MyLocationTrackingMode.none,
                onMapCreated: _onMapCreated,
                onStyleLoadedCallback: _onStyleLoaded,
                onMapLongClick: _chooseDestination,
                compassEnabled: true,
                attributionEnabled: true,
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _header(),
                    const Spacer(),
                    if (_distance != null) _routeCard(),
                    if (_accuracy != null) _gpsCard(),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FloatingActionButton.small(
                          heroTag: 'recenter',
                          onPressed: _recenter,
                          child: const Icon(Icons.my_location_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _header() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0xE6101820),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            const Icon(Icons.navigation_rounded, color: Color(0xFF35D6A0)),
            const SizedBox(width: 10),
            const Text('DriveNav',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            const Spacer(),
            Flexible(
              child: Text(_status,
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ),
          ],
        ),
      );

  Widget _routeCard() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xF0101820),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x5535D6A0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_instruction,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(
              children: [
                _metric('Distance', _formatDistance(_distance)),
                const Spacer(),
                _metric('Estimated time', _formatDuration(_duration)),
              ],
            ),
          ],
        ),
      );

  Widget _metric(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 3),
          Text(value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ],
      );

  Widget _gpsCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xE6101820),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(
          children: [
            const Icon(Icons.gps_fixed, color: Color(0xFF35D6A0), size: 19),
            const SizedBox(width: 9),
            Expanded(
              child: Text('GPS accuracy ±${_accuracy!.toStringAsFixed(0)} m',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ),
            Text(
              '${((_position?.speed ?? 0) * 3.6).clamp(0, 300).toStringAsFixed(0)} km/h',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
}
