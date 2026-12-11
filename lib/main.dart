import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/image_screen.dart';
import 'screens/text_screen.dart';
import 'settings.dart';

final settings = Settings();
final navigatorKey = GlobalKey<NavigatorState>();
const _share = MethodChannel('printx/share');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await settings.load();
  runApp(const PrintXApp());
}

class PrintXApp extends StatefulWidget {
  const PrintXApp({super.key});
  @override
  State<PrintXApp> createState() => _PrintXAppState();
}

class _PrintXAppState extends State<PrintXApp> {
  @override
  void initState() {
    super.initState();
    // "Share -> Print X" from other apps
    _share.setMethodCallHandler((call) async {
      if (call.method == 'shared') _openShared(call.arguments);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _openShared(await _share.invokeMethod('getInitialShare'));
      } on MissingPluginException {
        // not on Android
      }
    });
  }

  void _openShared(dynamic data) {
    if (data is! Map) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    if (data['type'] == 'image' && data['path'] is String) {
      nav.push(MaterialPageRoute(builder: (_) => ImageScreen(path: data['path'] as String)));
    } else if (data['type'] == 'text' && data['text'] is String) {
      nav.push(MaterialPageRoute(builder: (_) => TextScreen(initialText: data['text'] as String)));
    }
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0B7FAB);
    return MaterialApp(
      title: 'Print X',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      home: const HomeScreen(),
    );
  }
}
