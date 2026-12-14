import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mapbox/flutter_mapbox.dart';
import 'package:geolocator/geolocator.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  MapBoxNavigationViewController? _controller;
  StreamSubscription<Position>? _gpsSubscription;
  Position? _gpsPosition;
  String _status = 'Starting GPS…';
  String _instruction = 'Long-press the map to choose a destination';
  double? _distanceRemaining;
  double? _durationRemaining;
  bool _navigationRunning = false;
  String? _gpsWarning;

  late final MapBoxOptions _options = MapBoxOptions(
        initialLatitude: 59.3293,
        initialLongitude: 18.0686,
        zoom: 15.5,
        tilt: 52,
        bearing: 0,
        language: 'sv',
        mode: MapBoxNavigationMode.drivingWithTraffic,
        units: VoiceUnits.metric,
        alternatives: true,
        voiceInstructionsEnabled: true,
        bannerInstructionsEnabled: true,
        longPressDestinationEnabled: true,
        enableFreeDriveMode: true,
        simulateRoute: false,
        mapStyleUrlDay: 'mapbox://styles/mapbox/navigation-day-v1',
        mapStyleUrlNight: 'mapbox://styles/mapbox/navigation-night-v1',
      );

  @override
  void initState() {
    super.initState();
    _startGpsQualityMonitor();
  }

  @override
  void dispose() {
    _gpsSubscription?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _startGpsQualityMonitor() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _gpsWarning = 'Location services are turned off.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() => _gpsWarning = 'Allow precise location for navigation.');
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
            _gpsPosition = position;
            _gpsWarning = null;
          });
        },
        onError: (Object error) {
          if (mounted) setState(() => _gpsWarning = error.toString());
        },
      );
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) setState(() => _gpsPosition = last);
    } catch (error) {
      if (mounted) setState(() => _gpsWarning = error.toString());
    }
  }

  Future<void> _onNavigationViewCreated(
    MapBoxNavigationViewController controller,
  ) async {
    _controller = controller;
    await controller.initialize();
    if (!mounted) return;
    setState(() => _status = 'GPS navigation ready');
  }

  Future<void> _onRouteEvent(RouteEvent event) async {
    if (!mounted) return;
    switch (event.eventType) {
      case MapBoxEvent.route_building:
        setState(() => _status = 'Finding the best route…');
        break;
      case MapBoxEvent.route_built:
        setState(() => _status = 'Route ready');
        await _refreshRouteMetrics();
        break;
      case MapBoxEvent.route_build_failed:
        setState(() => _status = 'Could not build route');
        break;
      case MapBoxEvent.navigation_running:
        setState(() {
          _navigationRunning = true;
          _status = 'Navigating';
        });
        break;
      case MapBoxEvent.progress_change:
        final progress = event.data as RouteProgressEvent;
        setState(() {
          _instruction = progress.currentStepInstruction ??
              'Continue following the route';
          _distanceRemaining = progress.distance;
          _durationRemaining = progress.duration;
        });
        break;
      case MapBoxEvent.on_arrival:
        setState(() {
          _navigationRunning = false;
          _status = 'You have arrived';
          _instruction = 'Destination reached';
        });
        break;
      case MapBoxEvent.navigation_finished:
      case MapBoxEvent.navigation_cancelled:
        setState(() {
          _navigationRunning = false;
          _status = 'Navigation ended';
        });
        break;
      default:
        break;
    }
  }

  Future<void> _refreshRouteMetrics() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      final distance = await controller.distanceRemaining;
      final duration = await controller.durationRemaining;
      if (!mounted) return;
      setState(() {
        _distanceRemaining = distance;
        _durationRemaining = duration;
      });
    } catch (_) {
      // Route progress events will supply metrics once navigation starts.
    }
  }

  Future<void> _recenter() async {
    await _controller?.reCenterCamera();
  }

  Future<void> _finishNavigation() async {
    await _controller?.finishNavigation();
    if (mounted) {
      setState(() {
        _navigationRunning = false;
        _status = 'GPS navigation ready';
        _instruction = 'Long-press the map to choose a destination';
        _distanceRemaining = null;
        _durationRemaining = null;
      });
    }
  }

  String _formatDistance(double? metres) {
    if (metres == null) return '—';
    if (metres >= 1000) return '${(metres / 1000).toStringAsFixed(1)} km';
    return '${metres.round()} m';
  }

  String _formatDuration(double? seconds) {
    if (seconds == null) return '—';
    final minutes = (seconds / 60).ceil();
    if (minutes >= 60) {
      return '${minutes ~/ 60} h ${minutes % 60} min';
    }
    return '$minutes min';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: MapBoxNavigationView(
                options: _options,
                onCreated: _onNavigationViewCreated,
                onRouteEvent: _onRouteEvent,
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _header(),
                    const Spacer(),
                    if (_navigationRunning) _guidanceCard(),
                    if (_gpsWarning != null) _warningCard(_gpsWarning!),
                    if (_gpsPosition != null) _gpsCard(_gpsPosition!),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FloatingActionButton.small(
                          heroTag: 'recenter',
                          onPressed: _recenter,
                          child: const Icon(Icons.my_location_rounded),
                        ),
                        if (_navigationRunning) ...[
                          const SizedBox(width: 10),
                          FloatingActionButton.small(
                            heroTag: 'end-navigation',
                            backgroundColor: Colors.red.shade700,
                            onPressed: _finishNavigation,
                            child: const Icon(Icons.close_rounded),
                          ),
                        ],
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
            Text(_status,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      );

  Widget _guidanceCard() => Container(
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
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(
              children: [
                _metric('Remaining', _formatDistance(_distanceRemaining)),
                const Spacer(),
                _metric('ETA', _formatDuration(_durationRemaining)),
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
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ],
      );

  Widget _gpsCard(Position position) => Container(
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
              child: Text(
                'GPS accuracy ±${position.accuracy.toStringAsFixed(0)} m',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
            Text(
              '${(position.speed * 3.6).clamp(0, 300).toStringAsFixed(0)} km/h',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );

  Widget _warningCard(String message) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xE63A2020),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(message, style: const TextStyle(color: Colors.white)),
      );
}
