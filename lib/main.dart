import 'package:flutter/material.dart';
import 'src/home_screen.dart';
void main(){WidgetsFlutterBinding.ensureInitialized();runApp(const DriveNavApp());}
class DriveNavApp extends StatelessWidget{const DriveNavApp({super.key});
@override Widget build(BuildContext c)=>MaterialApp(title:'DriveNav',debugShowCheckedModeBanner:false,
theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF0A84FF))),
darkTheme:ThemeData(useMaterial3:true,brightness:Brightness.dark,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF0A84FF),brightness:Brightness.dark)),
themeMode:ThemeMode.system,home:const HomeScreen());}
