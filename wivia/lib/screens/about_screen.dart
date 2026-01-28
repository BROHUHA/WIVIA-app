import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/glow_button.dart';
import '../services/history_service.dart';

/// About Screen with app info, stats, and credits
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> with SingleTickerProviderStateMixin {
  late AnimationController _logoController;
  late Animation<double> _logoScale;
  Map<String, dynamic> _stats = {};
  bool _statsLoaded = false;

  @override
  void initState() {
    super.initState();
    _logoController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _logoScale = Tween<double>(begin: 1.0, end: 0.9).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeInOut),
    );
    _loadStats();
  }

  Future<void> _loadStats() async {
    final stats = await HistoryService.getStats();
    setState(() {
      _stats = stats;
      _statsLoaded = true;
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    super.dispose();
  }

  void _onLogoTap() {
    HapticFeedback.lightImpact();
    _logoController.forward().then((_) {
      _logoController.reverse();
    });
  }

  Future<void> _launchPortfolio() async {
    // URL launching disabled due to build environment restrictions
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visit abinbinoy.vercel.app')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 32),
              
              // Interactive Logo
              GestureDetector(
                onTapDown: (_) => _logoController.forward(),
                onTapUp: (_) => _logoController.reverse(),
                onTapCancel: () => _logoController.reverse(),
                onTap: _onLogoTap,
                child: AnimatedBuilder(
                  animation: _logoScale,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _logoScale.value,
                      child: Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: WiviaTheme.surface,
                          boxShadow: [
                            BoxShadow(
                              color: WiviaTheme.primary.withOpacity(0.4),
                              blurRadius: 30,
                              spreadRadius: 5,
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
                                fontSize: 48,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),
              
              // App name
              ShaderMask(
                shaderCallback: (bounds) =>
                    WiviaTheme.primaryGradient.createShader(bounds),
                child: const Text(
                  'WIVIA',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Version 1.0.0',
                style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 24),
              
              // Stats Card
              if (_statsLoaded && _stats['totalCount'] > 0)
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatItem(
                        icon: Icons.upload_rounded,
                        label: 'Sent',
                        value: _stats['sentFormatted'] ?? '0 B',
                        count: _stats['sentCount'] ?? 0,
                        color: WiviaTheme.primary,
                      ),
                      Container(
                        width: 1,
                        height: 50,
                        color: WiviaTheme.glassBorder,
                      ),
                      _buildStatItem(
                        icon: Icons.download_rounded,
                        label: 'Received',
                        value: _stats['receivedFormatted'] ?? '0 B',
                        count: _stats['receivedCount'] ?? 0,
                        color: WiviaTheme.accent,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              
              // Description
              GlassCard(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'A high-performance, offline P2P file transfer app. '
                  'Transfer files instantly between devices on the same WiFi network.',
                  style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14, height: 1.5),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 24),
              
              // Actions
              GlassCard(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    _buildActionItem(
                      icon: Icons.share_rounded,
                      label: 'Share App',
                      onTap: () => Share.share(
                        'Check out WIVIA - the fastest offline file transfer app! '
                        'Download now: https://play.google.com/store/apps/details?id=com.wivia.app',
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 1),
                    _buildActionItem(
                      icon: Icons.star_rounded,
                      label: 'Rate App',
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Opening Play Store...')),
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 1),
                    _buildActionItem(
                      icon: Icons.privacy_tip_rounded,
                      label: 'Privacy Policy',
                      onTap: () => _showPrivacyPolicy(context),
                    ),
                    const Divider(color: Colors.white10, height: 1),
                    _buildActionItem(
                      icon: Icons.description_rounded,
                      label: 'Open Source Licenses',
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'WIVIA',
                        applicationVersion: '1.0.0',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Features
              GlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Text('Features', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),
                    _buildFeatureRow(Icons.wifi_off_rounded, 'Works Offline', 'No internet required'),
                    const SizedBox(height: 12),
                    _buildFeatureRow(Icons.speed_rounded, 'Lightning Fast', 'Up to 50+ MB/s speeds'),
                    const SizedBox(height: 12),
                    _buildFeatureRow(Icons.security_rounded, 'Secure', 'Direct local transfer only'),
                    const SizedBox(height: 12),
                    _buildFeatureRow(Icons.all_inclusive_rounded, 'No Limits', 'Transfer any file size'),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              
              // Credits with clickable portfolio link
              Text('Powered by', style: TextStyle(color: WiviaTheme.textMuted, fontSize: 12)),
              const SizedBox(height: 8),
              InkWell(
                onTap: _launchPortfolio,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: ShaderMask(
                    shaderCallback: (bounds) =>
                        WiviaTheme.primaryGradient.createShader(bounds),
                    child: const Text(
                      'Abin Binoy',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: Color(0xFF00F2FF),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required String label,
    required String value,
    required int count,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 8),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        Text('$count files $label', style: TextStyle(color: WiviaTheme.textMuted, fontSize: 11)),
      ],
    );
  }

  Widget _buildActionItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: WiviaTheme.primary, size: 24),
            const SizedBox(width: 16),
            Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16))),
            Icon(Icons.chevron_right_rounded, color: WiviaTheme.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, String title, String subtitle) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: WiviaTheme.primary.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: WiviaTheme.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
            Text(subtitle, style: TextStyle(color: WiviaTheme.textMuted, fontSize: 12)),
          ],
        ),
      ],
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: WiviaTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Privacy Policy', style: TextStyle(color: Colors.white)),
        content: Text(
          'WIVIA respects your privacy:\n\n'
          '• All transfers are local (WiFi/Hotspot only)\n'
          '• No data is sent to external servers\n'
          '• No personal information is collected\n'
          '• Files are transferred directly between devices\n'
          '• No logs are stored',
          style: TextStyle(color: WiviaTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close', style: TextStyle(color: WiviaTheme.primary)),
          ),
        ],
      ),
    );
  }
}
