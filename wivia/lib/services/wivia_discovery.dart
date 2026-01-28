import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';

/// Discovered device model
class DiscoveredDevice {
  final String name;
  final String ip;
  final int port;
  final DateTime discoveredAt;

  DiscoveredDevice({
    required this.name,
    required this.ip,
    required this.port,
    required this.discoveredAt,
  });

  @override
  bool operator ==(Object other) =>
      other is DiscoveredDevice && other.ip == ip && other.port == port;

  @override
  int get hashCode => ip.hashCode ^ port.hashCode;
}

/// Network Service Discovery using UDP Broadcast
/// FIXED: Better socket handling and error recovery
class WiviaDiscovery {
  static const int _broadcastPort = 41041; // Changed to avoid conflicts
  static const String _serviceType = 'WIVIA';
  
  RawDatagramSocket? _socket;
  Timer? _broadcastTimer;
  Timer? _cleanupTimer;
  Timer? _discoveryRequestTimer;
  bool _isAdvertising = false;
  bool _isDiscovering = false;
  
  String _deviceName = 'Device';
  int _servicePort = 0;
  
  // Discovered devices
  final Map<String, DiscoveredDevice> _devices = {};
  final _devicesController = StreamController<List<DiscoveredDevice>>.broadcast();
  Stream<List<DiscoveredDevice>> get devicesStream => _devicesController.stream;
  List<DiscoveredDevice> get devices => _devices.values.toList();
  
  // Singleton
  static WiviaDiscovery? _instance;
  static WiviaDiscovery get instance => _instance ??= WiviaDiscovery._();
  WiviaDiscovery._();
  
  /// Initialize with device name
  Future<void> init() async {
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final android = await deviceInfo.androidInfo;
        _deviceName = android.model;
      } else if (Platform.isIOS) {
        final ios = await deviceInfo.iosInfo;
        _deviceName = ios.name;
      }
    } catch (e) {
      _deviceName = 'Android Device';
    }
  }
  
  /// Start advertising this device (for receivers)
  Future<bool> startAdvertising(int servicePort) async {
    if (_isAdvertising) return true;
    
    _servicePort = servicePort;
    
    final success = await _ensureSocket();
    if (!success) return false;
    
    _isAdvertising = true;
    
    // Broadcast presence every 2 seconds
    _broadcastTimer?.cancel();
    _broadcastTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _broadcast();
    });
    
    // Initial broadcast
    _broadcast();
    return true;
  }
  
  /// Stop advertising
  void stopAdvertising() {
    _isAdvertising = false;
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
  }
  
  /// Start discovering nearby devices (for senders)
  Future<bool> startDiscovery() async {
    if (_isDiscovering) return true;
    
    final success = await _ensureSocket();
    if (!success) return false;
    
    _isDiscovering = true;
    _devices.clear();
    _devicesController.add([]);
    
    // Send discovery requests every 2 seconds
    _discoveryRequestTimer?.cancel();
    _discoveryRequestTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _sendDiscoveryRequest();
    });
    
    // Cleanup stale devices every 5 seconds
    _cleanupTimer?.cancel();
    _cleanupTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _cleanupStaleDevices();
    });
    
    // Initial discovery request
    _sendDiscoveryRequest();
    return true;
  }
  
  /// Stop discovery
  void stopDiscovery() {
    _isDiscovering = false;
    _cleanupTimer?.cancel();
    _cleanupTimer = null;
    _discoveryRequestTimer?.cancel();
    _discoveryRequestTimer = null;
    _devices.clear();
    _devicesController.add([]);
  }
  
  /// Ensure UDP socket is ready - FIXED with better error handling
  Future<bool> _ensureSocket() async {
    if (_socket != null) return true;
    
    try {
      // Try to bind to the broadcast port
      _socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _broadcastPort,
        reuseAddress: true,
        reusePort: true,
      );
      
      _socket!.broadcastEnabled = true;
      _socket!.multicastLoopback = false;
      
      _socket!.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final datagram = _socket?.receive();
            if (datagram != null) {
              _handleDatagram(datagram);
            }
          }
        },
        onError: (e) {
          print('Socket error: $e');
          _closeSocket();
        },
        onDone: () {
          _closeSocket();
        },
      );
      
      return true;
    } catch (e) {
      print('Failed to create discovery socket: $e');
      
      // Try alternative port if main port is in use
      try {
        _socket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0, // Let system assign port
          reuseAddress: true,
        );
        
        _socket!.broadcastEnabled = true;
        
        _socket!.listen((event) {
          if (event == RawSocketEvent.read) {
            final datagram = _socket?.receive();
            if (datagram != null) {
              _handleDatagram(datagram);
            }
          }
        });
        
        return true;
      } catch (e2) {
        print('Alternative socket creation failed: $e2');
        return false;
      }
    }
  }
  
  void _closeSocket() {
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }
  
  /// Broadcast this device's presence
  void _broadcast() {
    if (_socket == null || !_isAdvertising) return;
    
    try {
      final payload = jsonEncode({
        't': _serviceType,
        'a': 'A', // Advertise
        'n': _deviceName,
        'p': _servicePort,
      });
      
      final data = utf8.encode(payload);
      
      // Send to broadcast address
      _socket!.send(data, InternetAddress('255.255.255.255'), _broadcastPort);
      
      // Also try subnet broadcast addresses
      _broadcastToLocalSubnets(data);
    } catch (e) {
      print('Broadcast error: $e');
    }
  }
  
  /// Broadcast to local subnet addresses
  void _broadcastToLocalSubnets(List<int> data) {
    try {
      NetworkInterface.list().then((interfaces) {
        for (final interface in interfaces) {
          for (final addr in interface.addresses) {
            if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
              // Create subnet broadcast (e.g., 192.168.1.255)
              final parts = addr.address.split('.');
              if (parts.length == 4) {
                final broadcastIp = '${parts[0]}.${parts[1]}.${parts[2]}.255';
                try {
                  _socket?.send(data, InternetAddress(broadcastIp), _broadcastPort);
                } catch (_) {}
              }
            }
          }
        }
      });
    } catch (_) {}
  }
  
  /// Send discovery request
  void _sendDiscoveryRequest() {
    if (_socket == null || !_isDiscovering) return;
    
    try {
      final payload = jsonEncode({
        't': _serviceType,
        'a': 'D', // Discover
      });
      
      final data = utf8.encode(payload);
      
      _socket!.send(data, InternetAddress('255.255.255.255'), _broadcastPort);
      _broadcastToLocalSubnets(data);
    } catch (e) {
      print('Discovery request error: $e');
    }
  }
  
  /// Handle incoming datagram
  void _handleDatagram(Datagram datagram) {
    try {
      final data = utf8.decode(datagram.data, allowMalformed: true);
      final json = jsonDecode(data);
      
      if (json['t'] != _serviceType) return;
      
      final action = json['a'] as String;
      
      if (action == 'A' && _isDiscovering) {
        // Found a device advertising
        final ip = datagram.address.address;
        final name = json['n'] as String? ?? 'Unknown';
        final port = json['p'] as int? ?? 0;
        
        if (port == 0) return;
        
        final device = DiscoveredDevice(
          name: name,
          ip: ip,
          port: port,
          discoveredAt: DateTime.now(),
        );
        
        final key = '$ip:$port';
        final isNew = !_devices.containsKey(key);
        _devices[key] = device;
        
        if (isNew) {
          _devicesController.add(_devices.values.toList());
        }
      } else if (action == 'D' && _isAdvertising) {
        // Someone is looking for devices, respond
        _broadcast();
      }
    } catch (e) {
      // Ignore invalid datagrams
    }
  }
  
  /// Remove devices not seen in 10 seconds
  void _cleanupStaleDevices() {
    final now = DateTime.now();
    final staleKeys = <String>[];
    
    _devices.forEach((key, device) {
      if (now.difference(device.discoveredAt).inSeconds > 10) {
        staleKeys.add(key);
      }
    });
    
    if (staleKeys.isNotEmpty) {
      for (final key in staleKeys) {
        _devices.remove(key);
      }
      _devicesController.add(_devices.values.toList());
    }
  }
  
  /// Dispose resources
  void dispose() {
    stopAdvertising();
    stopDiscovery();
    _closeSocket();
    _devicesController.close();
    _instance = null;
  }
}
