import 'package:flutter/material.dart';
import 'screens/vanet_shell.dart';
import 'state/vanet_controller.dart';
import 'theme/vanet_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VanetApp());
}

class VanetApp extends StatefulWidget {
  const VanetApp({
    super.key,
    this.skipFirebaseInit = false,
  });

  final bool skipFirebaseInit;

  @override
  State<VanetApp> createState() => _VanetAppState();
}

class _VanetAppState extends State<VanetApp> {
  late final VanetController _controller = VanetController(
    skipFirebaseInit: widget.skipFirebaseInit,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrafficSense GPS',
      debugShowCheckedModeBanner: false,
      theme: VanetTheme.lightTheme,
      home: VanetShell(controller: _controller),
    );
  }
}
