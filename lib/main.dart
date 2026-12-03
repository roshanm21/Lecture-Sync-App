import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services.dart';
import 'screens/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Services.init();
  runApp(const LectureSyncApp());
}

class LectureSyncApp extends StatelessWidget {
  const LectureSyncApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lecture Sync',
      debugShowCheckedModeBanner: false,
      theme: Retro.theme(),
      home: const HomeScreen(),
    );
  }
}
