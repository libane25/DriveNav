import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'src/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const token = String.fromEnvironment('ACCESS_TOKEN');
  if (token.isNotEmpty) MapboxOptions.setAccessToken(token);
  runApp(const DriveNavApp(tokenConfigured: token != ''));
}

class DriveNavApp extends StatelessWidget {
  const DriveNavApp({super.key, required this.tokenConfigured});
  final bool tokenConfigured;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DriveNav',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF42D6A4),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF101820),
      useMaterial3: true,
    ),
    home: HomeScreen(tokenConfigured: tokenConfigured),
  );
}
