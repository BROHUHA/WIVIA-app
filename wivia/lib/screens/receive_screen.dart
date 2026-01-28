import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:device_info_plus/device_info_plus.dart';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/glow_button.dart';
import '../widgets/speedometer.dart';
import '../services/wivia_network.dart';
import '../services/wivia_discovery.dart';
import '../services/wivia_service.dart';

/// Receive Screen - stays open for multiple file transfers
/// Enhanced with breathing glow, haptics, and detailed progress
class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key});

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> with SingleTickerProviderStateMixin {
  final _network = WiviaNetwork.instance;
  final _discovery = WiviaDiscovery.instance;
  
  // Animation controller for "Breathing" glow
  late AnimationController _glowController;
  late Animation<double> _glowAnimation;
  
  bool _isLoading = true;
  bool _isReceiving = false;
  bool _isRetrying = false;
  String _qrData = '';
  String _deviceName = 'Device';
  int _port = 0;
  double _progress = 0;
  double _speed = 0;
  String _currentFileName = '';
  int _currentFile = 0;
  int _totalFiles = 0;
  int _filesReceived = 0;
  String _lastReceivedFile = '';
  
  // Running total stats
  int _bytesTransferred = 0;
  int _totalBytes = 0;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _initializeServer();
    _setupProgressListener();
  }
  
  void _setupAnimations() {
    _glowController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);
    
    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );
  }

  Future<void> _initializeServer() async {
    // Get device name
    final deviceInfo = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final android = await deviceInfo.androidInfo;
      _deviceName = android.model;
    } else if (Platform.isIOS) {
      final ios = await deviceInfo.iosInfo;
      _deviceName = ios.name;
    }
    
    // Initialize discovery
    await _discovery.init();
    
    // Start server
    _port = await _network.startServer(
      onFileStart: (fileName, fileSize, current, total) {
        if (mounted) {
          WiviaService.start(); // Start Foreground Service
          setState(() {
            _isReceiving = true;
            _currentFileName = fileName;
            _currentFile = current;
            _totalFiles = total;
            // Stop breathing animation when busy
            _glowController.stop(); 
          });
        }
      },
      onFileComplete: (file, avgSpeed) {
        if (mounted) {
          // Success Haptic Feedback
          HapticFeedback.vibrate();
          
          setState(() {
            _filesReceived++;
            _lastReceivedFile = file.path.split('/').last;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Saved: $_lastReceivedFile'),
              backgroundColor: WiviaTheme.success,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      },
      onError: (error) {
        if (mounted) {
          HapticFeedback.heavyImpact(); // Error haptic
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error), backgroundColor: WiviaTheme.error),
          );
        }
      },
      onAllFilesComplete: () {
        if (mounted) {
          setState(() {
            _isReceiving = false;
            _progress = 0;
            _speed = 0;
            // Resume breathing animation
            _glowController.repeat(reverse: true);
          });
          WiviaService.stop(); // Stop Foreground Service
        }
      },
    );
    
    // Start advertising
    _discovery.startAdvertising(_port);
    
    // Generate QR data
    final ips = await WiviaNetwork.getLocalIPs();
    final qrPayload = jsonEncode({
      'wivia': '1.0',
      'ips': ips,
      'port': _port,
      'device': _deviceName,
    });
    
    setState(() {
      _qrData = qrPayload;
      _isLoading = false;
    });
  }

  void _setupProgressListener() {
    _network.progressStream.listen((progress) {
      if (mounted) {
        setState(() {
          if (progress.isRetrying) {
            _isRetrying = true;
          } else {
            _isRetrying = false;
            _progress = progress.percentage;
            _speed = progress.speedMBps;
            _currentFileName = progress.fileName;
            _currentFile = progress.currentFile;
            _totalFiles = progress.totalFiles;
            _bytesTransferred = progress.bytesTransferred;
            _totalBytes = progress.totalBytes;
          }
        });
        WiviaService.updateProgress(progress); // Update notification
      }
    });
  }

  void _cancelTransfer() {
    _network.cancelTransfer();
    setState(() {
      _isReceiving = false;
      _progress = 0;
      _speed = 0;
      _glowController.repeat(reverse: true);
    });
  }
  
  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
  }

  @override
  void dispose() {
    _discovery.stopAdvertising();
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WiviaTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text('Receive', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: _isReceiving ? _buildReceivingUI() : _buildQRUI(),
    );
  }

  Widget _buildQRUI() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Status
            ShaderMask(
              shaderCallback: (bounds) => WiviaTheme.primaryGradient.createShader(bounds),
              child: const Text('Ready to Receive', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 8),
            Text('Scan QR or wait for nearby discovery', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14)),
            
            // Files received counter
            if (_filesReceived > 0) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: WiviaTheme.success.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_rounded, color: WiviaTheme.success, size: 18),
                    const SizedBox(width: 8),
                    Text('$_filesReceived file(s) received', style: TextStyle(color: WiviaTheme.success, fontSize: 14)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 32),
            
            // QR Code with Breathing Animation
            AnimatedBuilder(
              animation: _glowAnimation,
              builder: (context, child) {
                return Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: WiviaTheme.primary.withOpacity(0.3 * _glowAnimation.value + 0.1),
                        blurRadius: 30 + (10 * _glowAnimation.value),
                        spreadRadius: 2 + (5 * _glowAnimation.value),
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: Hero(
                tag: 'receive_button',
                child: GlassCard(
                  padding: const EdgeInsets.all(24),
                  child: _isLoading
                    ? const SizedBox(
                        width: 200,
                        height: 200,
                        child: Center(child: CircularProgressIndicator(color: WiviaTheme.primary)),
                      )
                    : Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                            child: RepaintBoundary(
                              child: QrImageView(data: _qrData, version: QrVersions.auto, size: 200, backgroundColor: Colors.white),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.phone_android_rounded, color: WiviaTheme.textSecondary, size: 16),
                              const SizedBox(width: 8),
                              Text(_deviceName, style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(color: WiviaTheme.success.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 8, height: 8, decoration: const BoxDecoration(color: WiviaTheme.success, shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Text('Broadcasting on network', style: TextStyle(color: WiviaTheme.success, fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
            const SizedBox(height: 32),
            
            // Instructions
            GlassCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildInstructionRow('1', 'Open WIVIA on sender', Icons.phone_android_rounded),
                  const SizedBox(height: 12),
                  _buildInstructionRow('2', 'Tap "Send" and scan QR or tap your device', Icons.qr_code_scanner_rounded),
                  const SizedBox(height: 12),
                  _buildInstructionRow('3', 'Files will transfer automatically', Icons.check_circle_rounded),
                ],
              ),
            ),
            const SizedBox(height: 32),
            
            GlowButton(label: 'Done', icon: Icons.check_rounded, isPrimary: false, width: 200, onPressed: () => Navigator.of(context).pop()),
            const SizedBox(height: 24),
            Text('Powered by Abin Binoy', style: TextStyle(color: WiviaTheme.textMuted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionRow(String number, String text, IconData icon) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(gradient: WiviaTheme.primaryGradient, borderRadius: BorderRadius.circular(8)),
          child: Center(child: Text(number, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14))),
        Icon(icon, color: WiviaTheme.textMuted, size: 20),
      ],
    );
  }

  Widget _buildReceivingUI() {
    final bytesText = '${_formatBytes(_bytesTransferred)} / ${_formatBytes(_totalBytes)}';
    
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Receiving indicator
            ShaderMask(
              shaderCallback: (bounds) => WiviaTheme.primaryGradient.createShader(bounds),
              child: Text(
                _isRetrying ? 'Reconnecting...' : 'Receiving Files', 
                style: TextStyle(
                  color: _isRetrying ? Colors.orange : Colors.white, 
                  fontSize: 24, 
                  fontWeight: FontWeight.bold
                )
              ),
            ),
            const SizedBox(height: 8),
            Text('File $_currentFile of $_totalFiles', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14)),
            
            if (_filesReceived > 0) ...[
              const SizedBox(height: 8),
              Text('$_filesReceived completed', style: TextStyle(color: WiviaTheme.success, fontSize: 12)),
            ],
            const SizedBox(height: 48),
            
            // Speed indicator with Running Total
            Column(
              children: [
                Speedometer(speedMBps: _speed, progress: _progress, size: 180),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: WiviaTheme.glassTint,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: WiviaTheme.glassBorder),
                  ),
                  child: Text(
                    bytesText, 
                    style: const TextStyle(
                      color: Colors.white, 
                      fontSize: 14, 
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace'
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            // Current file
            Text(_currentFileName, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('${(_progress * 100).toInt()}% complete', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14)),
            const SizedBox(height: 48),
            
            // Cancel button
            GlowButton(label: 'Cancel', icon: Icons.close_rounded, isPrimary: false, width: 200, onPressed: _cancelTransfer),
          ],
        ),
      ),
    );
  }
}
