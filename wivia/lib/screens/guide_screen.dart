import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/glow_button.dart';

/// User Guide Screen with step-by-step tutorial
/// Enhanced with 3D parallax effects and haptic feedback
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.85);
  int _currentPage = 0;
  double _pageValue = 0.0;

  final List<_GuideStep> _steps = [
    _GuideStep(
      title: 'Connect to WiFi',
      description: 'Both devices must be on the same WiFi network or Hotspot for file transfer to work.',
      icon: Icons.wifi_rounded,
      color: WiviaTheme.accent,
    ),
    _GuideStep(
      title: 'To Send Files',
      description: 'Tap "Send" on the home screen, then scan the QR code shown on the receiver\'s device.',
      icon: Icons.upload_rounded,
      color: WiviaTheme.primary,
    ),
    _GuideStep(
      title: 'To Receive Files',
      description: 'Tap "Receive" on the home screen. A QR code will appear for the sender to scan.',
      icon: Icons.download_rounded,
      color: WiviaTheme.accent,
    ),
    _GuideStep(
      title: 'Pick Your Files',
      description: 'After scanning, select the files you want to send. You can choose multiple files at once.',
      icon: Icons.folder_rounded,
      color: WiviaTheme.primary,
    ),
    _GuideStep(
      title: 'Watch the Transfer',
      description: 'Monitor real-time speed and progress. You can cancel anytime if needed.',
      icon: Icons.speed_rounded,
      color: WiviaTheme.accent,
    ),
    _GuideStep(
      title: 'Find Your Files',
      description: 'Received files are saved in your Downloads/WIVIA folder. Check the History tab to view all transfers.',
      icon: Icons.check_circle_rounded,
      color: WiviaTheme.success,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      setState(() {
        _pageValue = _pageController.page ?? 0.0;
      });
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),
            // Title
            const Text(
              'How to Use',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Swipe to learn',
              style: TextStyle(
                color: WiviaTheme.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 32),
            
            // 3D PageView
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                  HapticFeedback.lightImpact(); // Haptic feedback on swipe
                },
                itemCount: _steps.length,
                itemBuilder: (context, index) {
                  final double relativePosition = index - _pageValue;
                  
                  // 3D Transform Logic
                  final Matrix4 transform = Matrix4.identity()
                    ..setEntry(3, 2, 0.002) // Perspective
                    ..rotateY(relativePosition * 0.4); // Rotation
                  
                  // Fade effect based on distance from center
                  final double scale = (1 - relativePosition.abs() * 0.15).clamp(0.8, 1.0);
                  final double opacity = (1 - relativePosition.abs() * 0.5).clamp(0.3, 1.0);
                  
                  return Transform(
                    transform: transform,
                    alignment: Alignment.center,
                    child: Transform.scale(
                      scale: scale,
                      child: Opacity(
                        opacity: opacity,
                        child: _buildStepCard(_steps[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
            
            // Dot indicators
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _steps.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _currentPage == index ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? WiviaTheme.primary
                        : WiviaTheme.glassTint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Navigation buttons
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Previous
                  if (_currentPage > 0)
                    TextButton(
                      onPressed: () => _pageController.previousPage(
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                      ),
                      child: Text(
                        'Previous',
                        style: TextStyle(
                          color: WiviaTheme.textSecondary,
                          fontSize: 16,
                        ),
                      ),
                    )
                  else
                    const SizedBox(width: 80),
                  
                  // Next / Got it
                  GlowButton(
                    label: _currentPage == _steps.length - 1 ? 'Got it!' : 'Next',
                    icon: _currentPage == _steps.length - 1
                        ? Icons.check_rounded
                        : Icons.arrow_forward_rounded,
                    width: 120,
                    height: 48,
                    onPressed: () {
                      if (_currentPage < _steps.length - 1) {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOutCubic,
                        );
                      } else {
                        // Show completion message
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text('You\'re all set! Start transferring files now.'),
                            backgroundColor: WiviaTheme.success,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 100), // Space for nav bar
          ],
        ),
      ),
    );
  }

  Widget _buildStepCard(_GuideStep step) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Icon with Neon Glow
        Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            color: step.color.withOpacity(0.1),
            shape: BoxShape.circle,
            border: Border.all(color: step.color.withOpacity(0.3), width: 2),
            boxShadow: [
              BoxShadow(
                color: step.color.withOpacity(0.2),
                blurRadius: 30,
                spreadRadius: 5,
              ),
            ],
          ),
          child: Icon(
            step.icon,
            color: step.color,
            size: 64,
          ),
        ),
        const SizedBox(height: 40),
        
        // Title
        Text(
          step.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        
        // Description in Glass Card
        GlassCard(
          padding: const EdgeInsets.all(24),
          child: Text(
            step.description,
            style: TextStyle(
              color: WiviaTheme.textSecondary,
              fontSize: 16,
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

class _GuideStep {
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  _GuideStep({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}
