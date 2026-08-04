import 'dart:async';
import 'package:flutter/material.dart';
import 'control_screen.dart';
import 'core/app_theme.dart';

// Tela de abertura simples: mostra o logo da Equipe Phoenix por um tempo
// fixo e vai direto pra tela de controle. Sem dependencia nova - so um
// fade-in e um delay.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const _fadeInDuration = Duration(milliseconds: 400);
  static const _holdDuration = Duration(milliseconds: 1400);

  bool _visible = false;

  @override
  void initState() {
    super.initState();
    // Um frame pra garantir que o AnimatedOpacity anima do 0, em vez de
    // ja nascer visivel.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });

    Timer(_holdDuration, () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const ControlScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: AnimatedOpacity(
          opacity: _visible ? 1 : 0,
          duration: _fadeInDuration,
          child: Image.asset(
            'assets/images/phoenix_logo.jpg',
            width: 220,
            height: 220,
          ),
        ),
      ),
    );
  }
}
