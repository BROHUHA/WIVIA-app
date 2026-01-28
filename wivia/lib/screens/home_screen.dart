import 'package:flutter/material.dart';
import '../theme/wivia_theme.dart';
import '../widgets/glow_button.dart';
import '../widgets/glass_card.dart';
import '../services/history_service.dart';

/// Home Screen with Send/Receive buttons and dynamic Recent Activity
/// Added: Stats Dashboard, Refresh Logic, Tab Switching Callback
class HomeScreen extends StatefulWidget {
  final Function(int)? onTabChange;
  
  const HomeScreen({
    super.key, 
    this.onTabChange,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<TransferRecord> _recentActivity = [];
  Map<String, dynamic> _stats = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final history = await HistoryService.getHistory();
    final stats = await HistoryService.getStats();
    
    if (mounted) {
      setState(() {
        _recentActivity = history.take(5).toList();
        _stats = stats;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: WiviaTheme.primary,
          backgroundColor: WiviaTheme.surface,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 32),
                // WIVIA Title
                ShaderMask(
                  shaderCallback: (bounds) =>
                      WiviaTheme.primaryGradient.createShader(bounds),
                  child: const Text(
                    'WIVIA',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 6,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Transfer files instantly',
                  style: TextStyle(
                    color: WiviaTheme.textSecondary,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 32),
                
                // Stats Dashboard (New Polish)
                if (!_isLoading && _stats['totalCount'] > 0)
                  GlassCard(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildMiniStat(
                          'Total Shared',
                          _stats['totalFormatted'] ?? '0 B',
                          Icons.data_usage_rounded,
                          WiviaTheme.primary,
                        ),
                        Container(width: 1, height: 30, color: WiviaTheme.glassBorder),
                        _buildMiniStat(
                          'Files',
                          _stats['totalCount'].toString(),
                          Icons.folder_open_rounded,
                          WiviaTheme.accent,
                        ),
                      ],
                    ),
                  ),
                
                const SizedBox(height: 32),
                
                // Send & Receive Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ActionButton(
                      label: 'Send',
                      icon: Icons.upload_rounded,
                      color: WiviaTheme.primary,
                      heroTag: 'send_button',
                      onPressed: () async {
                        await Navigator.of(context).pushNamed('/send');
                        _loadData(); // Refresh on return
                      },
                    ),
                    const SizedBox(width: 24),
                    ActionButton(
                      label: 'Receive',
                      icon: Icons.download_rounded,
                      color: WiviaTheme.accent,
                      heroTag: 'receive_button',
                      onPressed: () async {
                        await Navigator.of(context).pushNamed('/receive');
                        _loadData(); // Refresh on return
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 48),
                
                // Recent Activity Section
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Recent Activity',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_recentActivity.isNotEmpty && widget.onTabChange != null)
                      TextButton(
                        onPressed: () => widget.onTabChange!(1), // Switch to History tab
                        child: Text(
                          'See All',
                          style: TextStyle(
                            color: WiviaTheme.primary,
                            fontSize: 14,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                
                // Activity List
                if (_isLoading)
                  const Center(
                    child: CircularProgressIndicator(color: WiviaTheme.primary),
                  )
                else if (_recentActivity.isEmpty)
                  GlassCard(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          color: WiviaTheme.textMuted,
                          size: 48,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No transfers yet',
                          style: TextStyle(
                            color: WiviaTheme.textSecondary,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap Send or Receive to get started',
                          style: TextStyle(
                            color: WiviaTheme.textMuted,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ..._recentActivity.asMap().entries.map((entry) {
                    final index = entry.key;
                    final transfer = entry.value;
                    return _buildActivityItem(
                      icon: transfer.isSent
                          ? Icons.upload_rounded
                          : Icons.download_rounded,
                      iconColor: transfer.isSent
                          ? WiviaTheme.primary
                          : WiviaTheme.accent,
                      fileName: transfer.fileName,
                      size: transfer.sizeFormatted,
                      speed: '${transfer.speedMBps.toStringAsFixed(1)} MB/s',
                      time: transfer.timeAgo,
                      delay: Duration(milliseconds: 100 * index),
                    );
                  }).toList(),
                
                const SizedBox(height: 100), // Space for nav bar
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniStat(String label, String value, IconData icon, Color color) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: WiviaTheme.textMuted, fontSize: 12)),
      ],
    );
  }

  Widget _buildActivityItem({
    required IconData icon,
    required Color iconColor,
    required String fileName,
    required String size,
    required String speed,
    required String time,
    required Duration delay,
  }) {
    return AnimatedGlassCard(
      delay: delay,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    fontFamily: 'monospace', // Monospace for consistency
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$size • $speed',
                  style: TextStyle(
                    color: WiviaTheme.textSecondary,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          Text(
            time,
            style: TextStyle(
              color: WiviaTheme.textMuted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Animated Glass Card for staggered animation
class AnimatedGlassCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final Duration delay;

  const AnimatedGlassCard({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.delay = Duration.zero,
  });

  @override
  State<AnimatedGlassCard> createState() => _AnimatedGlassCardState();
}

class _AnimatedGlassCardState extends State<AnimatedGlassCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 600), // Slightly longer for spring
      vsync: this,
    );
    
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    
    // Springy easeOutBack curve
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: GlassCard(
          margin: widget.margin,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    );
  }
}
