import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/wivia_theme.dart';
import '../services/wivia_network.dart';
import '../services/history_service.dart';

/// Splash Screen with "Logo Entry" animation
/// Features: Neon glow, rotating radar effect, Hero transition
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotationAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    
    // Transparent status bar for full-screen immersion
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    // Bounce/Pop effect
    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );

    // Radar scan rotation
    _rotationAnimation = Tween<double>(begin: 0.0, end: 2 * 3.14159).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.2, 0.8, curve: Curves.easeInOut),
      ),
    );

    // Text fade-in
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.5, 1.0, curve: Curves.easeIn),
      ),
    );

    // 1. Trigger the visual animations
    _controller.forward();

    // 2. Heavy Service Warm-up (Simultaneous with animation)
    _prepareApp();
  }

  /// Initialize heavy services while user watches splash animation
  Future<void> _prepareApp() async {
    try {
      // Initialize DB, Network, and services while user sees the logo
      // Future.wait runs all initializations in PARALLEL
      await Future.wait([
        _warmUpServices(),
        // Minimum 3-second delay so animation completes
        Future.delayed(const Duration(seconds: 3)),
      ]);
      
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/main');
      }
    } catch (e) {
      // Fallback if initialization fails - still navigate
      debugPrint("Splash Init Error: $e");
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/main');
      }
    }
  }

  /// Warm up heavy services in the background
  Future<void> _warmUpServices() async {
    // Pre-fetch local IPs (caches network interfaces)
    await WiviaNetwork.getLocalIPs();
    
    // Touch the history database to initialize it
    await HistoryService.database;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WiviaTheme.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo Stack
            Stack(
              alignment: Alignment.center,
              children: [
                // Rotating "Radar" Ring
                AnimatedBuilder(
                  animation: _rotationAnimation,
                  builder: (context, child) {
                    return Transform.rotate(
                      angle: _rotationAnimation.value,
                      child: Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: SweepGradient(
                            colors: [
                              WiviaTheme.primary.withOpacity(0.0),
                              WiviaTheme.primary.withOpacity(0.5),
                              WiviaTheme.primary,
                            ],
                            stops: const [0.0, 0.5, 1.0],
                          ),
                        ),
                      ),
                    );
                  },
                ),
                // Main Logo with Hero
                ScaleTransition(
                  scale: _scaleAnimation,
                  child: Hero(
                    tag: 'w_logo', // Matches Home Screen Hero
                    child: Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: WiviaTheme.surface,
                        boxShadow: [
                          BoxShadow(
                            color: WiviaTheme.primary.withOpacity(0.6), // Neon Glow
                            blurRadius: 40,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Center(
                        child: ShaderMask(
                          shaderCallback: (bounds) =>
                              WiviaTheme.primaryGradient.createShader(bounds),
                          child: const Text(
                            'W',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 72,
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
            
            // App Name with Fade
            FadeTransition(
              opacity: _opacityAnimation,
              child: Column(
                children: [
                  ShaderMask(
                    shaderCallback: (bounds) =>
                        WiviaTheme.primaryGradient.createShader(bounds),
                    child: const Text(
                      'WIVIA',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Offline High-Speed Transfer',
                    style: TextStyle(
                      color: WiviaTheme.textSecondary,
                      fontSize: 14,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
