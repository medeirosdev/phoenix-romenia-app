import 'package:flutter/material.dart';
import 'control_screen.dart';
import 'core/app_theme.dart';

void main() {
  runApp(const PhoenixRomeniaApp());
}

class PhoenixRomeniaApp extends StatelessWidget {
  const PhoenixRomeniaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phoenix RC-ROU',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const ControlScreen(),
    );
  }
}
