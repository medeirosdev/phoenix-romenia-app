import 'package:flutter/material.dart';
import 'core/app_theme.dart';
import 'splash_screen.dart';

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
      home: const SplashScreen(),
    );
  }
}
