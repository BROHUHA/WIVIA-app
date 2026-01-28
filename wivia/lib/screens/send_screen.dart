import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../theme/wivia_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/glow_button.dart';
import '../widgets/speedometer.dart';
import '../services/wivia_network.dart';
import '../services/wivia_discovery.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import '../services/wivia_service.dart';

/// Send Screen - stays open for multiple file transfers
class SendScreen extends StatefulWidget {
  const SendScreen({super.key});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  final _network = WiviaNetwork.instance;
  final _discovery = WiviaDiscovery.instance;
  
  bool _isScanning = true;
  bool _isConnecting = false;
  bool _isTransferring = false;
  bool _isConnected = false;
  String? _connectedDevice;
  String _connectedIp = '';
  int _connectedPort = 0;
  double _progress = 0;
  double _speed = 0;
  String _currentFileName = '';
  int _currentFile = 0;
  int _totalFiles = 0;
  int _filesCompleted = 0;
  List<DiscoveredDevice> _nearbyDevices = [];
  List<File> _pendingFiles = [];
  bool _isRetrying = false;
  bool _isResuming = false;
  
  // Running total stats
  int _bytesTransferred = 0;
  int _totalBytes = 0;

  bool _argsHandled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Check for shared files passed as arguments (only once)
    if (!_argsHandled) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is List<SharedMediaFile> && args.isNotEmpty) {
        setState(() {
          _pendingFiles = args.map((f) => File(f.path)).toList();
        });
        _argsHandled = true;
      }
    }
  }
  void initState() {
    super.initState();
    _setupListeners();
    _startDiscovery();
  }

  void _setupListeners() {
    _network.progressStream.listen((progress) {
      if (mounted) {
        setState(() {
          _progress = progress.percentage;
          _speed = progress.speedMBps;
          _currentFileName = progress.fileName;
          _currentFile = progress.currentFile;
          _totalFiles = progress.totalFiles;
          if (progress.isRetrying) {
            _isRetrying = true;
            WiviaService.updateProgress(progress); // Update notification
          } else {
            _isRetrying = false;
            _progress = progress.percentage;
            _speed = progress.speedMBps;
            _currentFileName = progress.fileName;
            _currentFile = progress.currentFile;
            _totalFiles = progress.totalFiles;
            _bytesTransferred = progress.bytesTransferred;
            _totalBytes = progress.totalBytes;
            _isResuming = progress.isResuming;
            if (progress.isComplete) {
              _filesCompleted++;
              _isResuming = false;
            }
            WiviaService.updateProgress(progress); // Update notification
          }
        });
      }
    });
    
    _discovery.devicesStream.listen((devices) {
      if (mounted) {
        setState(() => _nearbyDevices = devices);
      }
    });
  }

  void _startDiscovery() {
    _discovery.init();
    _discovery.startDiscovery();
  }

  Future<void> _onQRDetected(BarcodeCapture capture) async {
    if (!_isScanning || _isConnecting || _isConnected) return;
    
    final barcode = capture.barcodes.firstOrNull;
    if (barcode?.rawValue == null) return;
    
    try {
      final data = jsonDecode(barcode!.rawValue!);
      if (data['wivia'] != null) {
        HapticFeedback.mediumImpact();
        
        // Pause scanner to save resources
        _scannerController.stop();
        
        setState(() {
          _isScanning = false;
          _isConnecting = true;
        });
        
        final ips = List<String>.from(data['ips'] ?? []);
        final port = data['port'] as int;
        final device = data['device'] as String? ?? 'Unknown Device';
        
        await _connectToDevice(ips, port, device);
      }
    } catch (e) {
      // Not a valid WIVIA QR code
    }
  }

  Future<void> _onDeviceTap(DiscoveredDevice device) async {
    if (_isConnecting || _isConnected) return;
    
    HapticFeedback.lightImpact();
    // Stop scanner when tapping device
    _scannerController.stop();
    
    setState(() {
      _isScanning = false;
      _isConnecting = true;
    });
    
    await _connectToDevice([device.ip], device.port, device.name);
  }

  Future<void> _connectToDevice(List<String> ips, int port, String device) async {
    bool connected = false;
    String connectedIp = '';
    
    for (final ip in ips) {
      connected = await _network.connect(ip, port);
      if (connected) {
        connectedIp = ip;
        break;
      }
    }
    
    if (!connected) {
      // Resume scanner on failure
      _scannerController.start();
      
      setState(() {
        _isScanning = true;
        _isConnecting = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: const Text('Failed to connect'), backgroundColor: WiviaTheme.error),
        );
      }
      return;
    }
    
    setState(() {
      _isConnecting = false;
      _isConnected = true;
      _connectedDevice = device;
      _connectedIp = connectedIp;
      _connectedPort = port;
    });
    
    // Check if we have pending files to send
    await _handlePendingOrPickFiles();
  }

  Future<void> _handlePendingOrPickFiles() async {
    if (_pendingFiles.isNotEmpty) {
      await _startSendingFiles(_pendingFiles);
      // Clear pending after start
      setState(() => _pendingFiles = []);
    } else {
      await _pickAndSendFiles();
    }
  }

  Future<void> _startSendingFiles(List<File> files) async {
    _network.resetCancel();
    
    setState(() {
      _isTransferring = true;
      _progress = 0;
      _filesCompleted = 0;
    });
    
    await WiviaService.start(); // Start Foreground Service
    
    await _network.sendFiles(
      files: files,
      deviceName: _connectedDevice!,
      onError: (error) async {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error), backgroundColor: WiviaTheme.error),
          );
        }
        await WiviaService.stop(); // Stop Service on Error
      },
      onComplete: () async {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Sent $_totalFiles file(s) successfully!'),
              backgroundColor: WiviaTheme.success,
            ),
          );
          setState(() {
            _isTransferring = false;
            // Stay connected for more transfers
          });
        }
        await WiviaService.stop(); // Stop Service on Complete
      },
    );
  }

  Future<void> _pickAndSendFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
    );
    
    if (result == null || result.files.isEmpty) {
      return;
    }
    
    final files = result.paths.map((p) => File(p!)).toList();
    await _startSendingFiles(files);
  }

  void _cancelTransfer() {
    _network.cancelTransfer();
    setState(() {
      _isTransferring = false;
    });
  }

  void _disconnectAndExit() {
    _network.disconnect();
    Navigator.of(context).pop();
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
    _scannerController.dispose();
    _discovery.stopDiscovery();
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
          onPressed: _disconnectAndExit,
        ),
        title: const Text('Send', style: TextStyle(color: Colors.white)),
        centerTitle: true,
      ),
      body: _isConnected ? _buildConnectedUI() : _buildScannerUI(),
    );
  }

  Widget _buildScannerUI() {
    return Column(
      children: [
        if (_pendingFiles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.file_present_rounded, color: WiviaTheme.primary),
                  const SizedBox(width: 12),
                  const Text('Ready to send:', style: TextStyle(color: WiviaTheme.textSecondary)),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: WiviaTheme.primary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_pendingFiles.length} files',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          'Scan QR or tap a nearby device',
          style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 16),
        ),
        const SizedBox(height: 24),
        
        // QR Scanner Frame
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    onDetect: _onQRDetected,
                  ),
                  // Animated Scanner Overlay
                  CustomPaint(
                    painter: ScannerOverlayPainter(color: WiviaTheme.primary),
                    child: Container(),
                  ),
                  if (_isConnecting)
                    Center(
                      child: GlassCard(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: WiviaTheme.accent),
                            const SizedBox(height: 16),
                            const Text('Connecting...', style: TextStyle(color: Colors.white, fontSize: 16)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        
        // Nearby Devices
        if (_nearbyDevices.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Icon(Icons.wifi_find_rounded, color: WiviaTheme.accent, size: 20),
                const SizedBox(width: 8),
                Text('Nearby Devices', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 100, // Increased height for bounce animation
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: _nearbyDevices.length,
              itemBuilder: (context, index) => _buildDeviceBubble(_nearbyDevices[index], index),
            ),
          ),
        ] else
          _buildDiscoveringCard(),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildDeviceBubble(DiscoveredDevice device, int index) {
    // Staggered animation
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 400 + (index * 100)),
      curve: Curves.elasticOut,
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: child,
        );
      },
      child: GestureDetector(
        onTap: () => _onDeviceTap(device),
        child: Container(
          width: 100,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: WiviaTheme.glassTint,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: WiviaTheme.accent.withOpacity(0.3)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.phone_android_rounded, color: WiviaTheme.accent, size: 28),
              const SizedBox(height: 8),
              Text(
                device.name, 
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500), 
                maxLines: 1, 
                overflow: TextOverflow.ellipsis
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoveringCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: WiviaTheme.primary.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.wifi_find_rounded, color: WiviaTheme.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Scanning for devices...', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                  Text('Make sure receiver has WIVIA open', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: WiviaTheme.primary, strokeWidth: 2)),
          ],
        ),
      ),
    );
  }

  Widget _buildConnectedUI() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // Connected device card
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: WiviaTheme.success.withOpacity(0.2), borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.phone_android_rounded, color: WiviaTheme.success),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_connectedDevice ?? 'Device', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                      Text('Connected • Ready to send', style: TextStyle(color: WiviaTheme.success, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          
          if (_isTransferring) ...[
            // Resume indicator
            if (_isResuming)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.green.withOpacity(0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.fast_forward_rounded, color: Colors.green, size: 16),
                    const SizedBox(width: 6),
                    const Text('Resuming...', style: TextStyle(color: Colors.green, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            // Transfer progress
            Column(
              children: [
                Container(
                  decoration: _isResuming ? BoxDecoration(
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: [
                      BoxShadow(color: Colors.green.withOpacity(0.3), blurRadius: 20, spreadRadius: 2),
                    ],
                  ) : null,
                  child: Speedometer(speedMBps: _speed, progress: _progress, size: 180),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: WiviaTheme.glassTint,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _isResuming ? Colors.green.withOpacity(0.5) : WiviaTheme.glassBorder),
                  ),
                  child: Text(
                    '${_formatBytes(_bytesTransferred)} / ${_formatBytes(_totalBytes)}', 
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
            _isRetrying 
                ? const Text('Reconnecting...', style: TextStyle(color: Colors.orange, fontSize: 18, fontWeight: FontWeight.bold))
                : Text(_currentFileName, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Text('File $_currentFile of $_totalFiles • ${(_progress * 100).toInt()}%', style: TextStyle(color: WiviaTheme.textSecondary, fontSize: 14)),
            const SizedBox(height: 32),
            GlowButton(label: 'Cancel', icon: Icons.close_rounded, isPrimary: false, width: 200, onPressed: _cancelTransfer),
          ] else ...[
            // Ready state
            Hero(
              tag: 'send_button',
              child: Icon(Icons.cloud_upload_rounded, color: WiviaTheme.primary, size: 80),
            ),
            const SizedBox(height: 24),
            const Text('Ready to Send', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_filesCompleted > 0)
              Text('$_filesCompleted file(s) sent', style: TextStyle(color: WiviaTheme.success, fontSize: 14)),
            const SizedBox(height: 32),
            GlowButton(label: 'Select Files', icon: Icons.folder_rounded, width: 200, onPressed: _pickAndSendFiles),
            const SizedBox(height: 16),
            GlowButton(label: 'Disconnect', icon: Icons.close_rounded, isPrimary: false, width: 200, onPressed: _disconnectAndExit),
          ],
        ],
      ),
    );
  }
}

/// Custom painter for scanner corners
class ScannerOverlayPainter extends CustomPainter {
  final Color color;

  ScannerOverlayPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
      
    final double cornerSide = 40;
    
    // Top Left
    canvas.drawPath(
      Path()
        ..moveTo(0, cornerSide)
        ..lineTo(0, 0)
        ..lineTo(cornerSide, 0),
      paint,
    );
    
    // Top Right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - cornerSide, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, cornerSide),
      paint,
    );
    
    // Bottom Right
    canvas.drawPath(
      Path()
        ..moveTo(size.width, size.height - cornerSide)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width - cornerSide, size.height),
      paint,
    );
    
    // Bottom Left
    canvas.drawPath(
      Path()
        ..moveTo(cornerSide, size.height)
        ..lineTo(0, size.height)
        ..lineTo(0, size.height - cornerSide),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
