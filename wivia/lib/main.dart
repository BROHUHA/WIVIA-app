import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'theme/wivia_theme.dart';
import 'widgets/glass_nav_bar.dart';
import 'screens/splash_screen.dart';
import 'screens/home_screen.dart';
import 'screens/send_screen.dart';
import 'screens/receive_screen.dart';
import 'screens/history_screen.dart';
import 'screens/guide_screen.dart';
import 'screens/about_screen.dart';
import 'services/wivia_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Foreground Service with WakeLock + WifiLock (crucial for large transfers)
  WiviaService.init();
  
  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: WiviaTheme.background,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  
  // Lock to portrait mode
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  runApp(const WiviaApp());
}

class WiviaApp extends StatelessWidget {
  const WiviaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WIVIA',
      debugShowCheckedModeBanner: false,
      theme: WiviaTheme.darkTheme,
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/main': (context) => const MainNavigator(),
        '/send': (context) => const SendScreen(),
        '/receive': (context) => const ReceiveScreen(),
      },
    );
  }
}

/// Main Navigator with Bottom Navigation Bar
class MainNavigator extends StatefulWidget {
  const MainNavigator({super.key});

  @override
  State<MainNavigator> createState() => _MainNavigatorState();
}

class _MainNavigatorState extends State<MainNavigator> {
  int _currentIndex = 0;
  late StreamSubscription _intentDataStreamSubscription;
  
  late List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    _screens = [
      HomeScreen(
        onTabChange: (index) {
          setState(() => _currentIndex = index);
        },
      ),
      const HistoryScreen(),
      const GuideScreen(),
      const AboutScreen(),
    ];
    
    _setupSharingIntent();
  }

  void _setupSharingIntent() {
    // 1. Listen for sharing intent while app is running
    _intentDataStreamSubscription = ReceiveSharingIntent.instance.getMediaStream().listen((List<SharedMediaFile> value) {
      _handleSharedFiles(value);
    }, onError: (err) {
      // Handle error
      print("getMediaStream error: $err");
    });

    // 2. Handle sharing intent when app is closed/launched
    ReceiveSharingIntent.instance.getInitialMedia().then((List<SharedMediaFile> value) {
      if (value.isNotEmpty) {
        _handleSharedFiles(value);
        
        // Tells the library that we have handled the intent
        ReceiveSharingIntent.instance.reset(); 
      }
    });
  }

  void _handleSharedFiles(List<SharedMediaFile> files) {
    if (files.isNotEmpty) {
      // Small delay to allow UI to settle if just launched
      Future.delayed(const Duration(milliseconds: 300), () {
        Navigator.of(context).pushNamed('/send', arguments: files);
      });
    }
  }

  @override
  void dispose() {
    _intentDataStreamSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WiviaTheme.background,
      extendBody: true,
      body: Stack(
        children: [
          // Background gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  WiviaTheme.background,
                  WiviaTheme.surface.withOpacity(0.5),
                  WiviaTheme.background,
                ],
              ),
            ),
          ),
          // Floating orbs (decorative)
          ..._buildFloatingOrbs(),
          // Screen content
          IndexedStack(
            index: _currentIndex,
            children: _screens,
          ),
        ],
      ),
      bottomNavigationBar: GlassNavBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
      ),
    );
  }

  List<Widget> _buildFloatingOrbs() {
    return [
      Positioned(
        top: 100,
        right: -50,
        child: _buildOrb(120, WiviaTheme.primary.withOpacity(0.1)),
      ),
      Positioned(
        top: 300,
        left: -30,
        child: _buildOrb(80, WiviaTheme.accent.withOpacity(0.1)),
      ),
      Positioned(
        bottom: 200,
        right: 30,
        child: _buildOrb(60, WiviaTheme.primary.withOpacity(0.08)),
      ),
    ];
  }

  Widget _buildOrb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, Colors.transparent],
        ),
      ),
    );
  }
}
