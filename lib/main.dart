import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services.dart';
import 'screens/home_screen.dart';
import 'ui/sync_intro.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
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
      home: const _Boot(),
    );
  }
}

/// Plays the sync animation once, then hands over to the app.
class _Boot extends StatefulWidget {
  const _Boot();

  @override
  State<_Boot> createState() => _BootState();
}

class _BootState extends State<_Boot> {
  bool _ready = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      child: _ready
          ? const HomeScreen()
          : SyncIntro(onDone: () => setState(() => _ready = true)),
    );
  }
}
