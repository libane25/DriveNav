import 'package:flutter/material.dart';

import 'src/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DriveNavApp());
}

class DriveNavApp extends StatelessWidget {
  const DriveNavApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'DriveNav',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF35D6A0),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF101820),
          useMaterial3: true,
        ),
        home: const HomeScreen(),
      );
}
