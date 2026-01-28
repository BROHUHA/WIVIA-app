import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'history_service.dart';

/// Transfer progress data
class TransferProgressData {
  final int bytesTransferred;
  final int totalBytes;
  final double speedMBps;
  final Duration elapsed;
  final Duration estimatedRemaining;
  final String fileName;
  final int currentFile;
  final int totalFiles;
  final bool isComplete;
  final bool isRetrying;
  final bool isResuming;  // NEW: True if this is a resumed transfer
  final int resumeOffset; // NEW: Starting offset for resumed transfers
  
  TransferProgressData({
    required this.bytesTransferred,
    required this.totalBytes,
    required this.speedMBps,
    required this.elapsed,
    required this.estimatedRemaining,
    required this.fileName,
    this.currentFile = 1,
    this.totalFiles = 1,
    this.isComplete = false,
    this.isRetrying = false,
    this.isResuming = false,
    this.resumeOffset = 0,
  });
  
  double get percentage => totalBytes > 0 ? bytesTransferred / totalBytes : 0;
}

/// Protocol bytes
class WiviaProtocol {
  static const int FILE_HEADER = 0x01;
  static const int FILE_DATA = 0x02;
  static const int FILE_END = 0x03;
  static const int FILE_ACK = 0x04;
  static const int CANCEL = 0xFF;
  static const int HEARTBEAT = 0x00;
  // Resume transfer support
  static const int RESUME_QUERY = 0x05;    // Sender asks: "How much of this file do you have?"
  static const int RESUME_RESPONSE = 0x06; // Receiver responds: "I have X bytes"
}

/// WIVIA Network Service - FIXED blocking ACK wait
class WiviaNetwork {
  ServerSocket? _serverSocket;
  Socket? _clientSocket;
  StreamSubscription? _socketSubscription;
  bool _isCancelled = false;
  int _assignedPort = 0;
  bool _isServerRunning = false;
  bool _isReceiving = false;
  Timer? _heartbeatTimer;
  String _connectedDeviceName = '';
  
  // Pending ACK completer
  Completer<bool>? _ackCompleter;
  
  // Resume transfer support
  Completer<int>? _resumeOffsetCompleter;
  static const String _downloadPath = '/storage/emulated/0/Download/WIVIA';
  
  // Singleton
  static WiviaNetwork? _instance;
  static WiviaNetwork get instance => _instance ??= WiviaNetwork._();
  WiviaNetwork._();
  
  // Progress stream
  final _progressController = StreamController<TransferProgressData>.broadcast();
  Stream<TransferProgressData> get progressStream => _progressController.stream;
  
  // Connection status
  final _connectionController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionController.stream;
  bool get isConnected => _clientSocket != null;
  bool get isServerRunning => _isServerRunning;
  bool get isReceiving => _isReceiving;
  int get port => _assignedPort;
  String get connectedDevice => _connectedDeviceName;
  
  // Buffer size - 128KB balanced for mobile TCP
  static const int bufferSize = 128 * 1024;
  
  // Callbacks
  Function(String fileName, int fileSize, int current, int total)? onFileStart;
  Function(File file, double avgSpeed)? onFileComplete;
  Function(String error)? onError;
  Function()? onAllFilesComplete;
  
  /// Get local IPs
  static Future<List<String>> getLocalIPs() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list();
      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            ips.add(addr.address);
          }
        }
      }
    } catch (e) {
      print('Error getting IPs: $e');
    }
    return ips;
  }
  
  /// Start server - stays running for multiple transfers
  Future<int> startServer({
    required Function(String fileName, int fileSize, int current, int total) onFileStart,
    required Function(File file, double avgSpeed) onFileComplete,
    required Function(String error) onError,
    Function()? onAllFilesComplete,
  }) async {
    if (_isServerRunning && _serverSocket != null) {
      this.onFileStart = onFileStart;
      this.onFileComplete = onFileComplete;
      this.onError = onError;
      this.onAllFilesComplete = onAllFilesComplete;
      return _assignedPort;
    }
    
    try {
      this.onFileStart = onFileStart;
      this.onFileComplete = onFileComplete;
      this.onError = onError;
      this.onAllFilesComplete = onAllFilesComplete;
      
      _serverSocket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      _assignedPort = _serverSocket!.port;
      _isServerRunning = true;
      
      _serverSocket!.listen((socket) {
        _clientSocket = socket;
        _connectionController.add(true);
        socket.setOption(SocketOption.tcpNoDelay, true);
        _startHeartbeat();
        _startReceiveLoop(socket);
      });
      
      return _assignedPort;
    } catch (e) {
      onError('Failed to start server: $e');
      return -1;
    }
  }
  
  /// Receive loop - continuously receives files
  void _startReceiveLoop(Socket socket) {
    final buffer = <int>[];
    String? fileName;
    int fileSize = 0;
    int bytesReceived = 0;
    IOSink? fileSink;
    File? outputFile;
    Stopwatch? stopwatch;
    int lastBytes = 0;
    DateTime lastUpdate = DateTime.now();
    double smoothedSpeed = 0;
    int currentFile = 1;
    int totalFiles = 1;
    int expectedDataLength = 0;
    bool waitingForDataLength = false;
    
    _socketSubscription = socket.listen(
      (chunk) async {
        buffer.addAll(chunk);
        
        // Safety: Prevent buffer overflow
        if (buffer.length > 5 * 1024 * 1024) { // 5MB limit
           print("RECEIVER: Buffer overflow protection. Clearing bad data.");
           buffer.clear();
           _isReceiving = false;
           onError?.call("Transfer error: Buffer overflow");
           return;
        }
        
        // Process buffer
        while (buffer.isNotEmpty) {
          // If we're waiting for data chunk content
          if (waitingForDataLength && expectedDataLength > 0) {
            if (buffer.length >= expectedDataLength) {
              // Write data to file
              final data = buffer.sublist(0, expectedDataLength);
              fileSink!.add(Uint8List.fromList(data));
              bytesReceived += expectedDataLength;
              buffer.removeRange(0, expectedDataLength);
              waitingForDataLength = false;
              expectedDataLength = 0;
              
              // Update progress
              final now = DateTime.now();
              if (now.difference(lastUpdate).inMilliseconds >= 100) {
                final timeDelta = now.difference(lastUpdate).inMilliseconds / 1000;
                if (timeDelta > 0) {
                  final instantSpeed = (bytesReceived - lastBytes) / timeDelta;
                  smoothedSpeed = (0.2 * instantSpeed) + (0.8 * smoothedSpeed);
                  
                  final remaining = fileSize - bytesReceived;
                  final eta = smoothedSpeed > 0 
                      ? Duration(seconds: (remaining / smoothedSpeed).round())
                      : Duration.zero;
                  
                  _progressController.add(TransferProgressData(
                    bytesTransferred: bytesReceived,
                    totalBytes: fileSize,
                    speedMBps: smoothedSpeed / (1024 * 1024),
                    elapsed: stopwatch!.elapsed,
                    estimatedRemaining: eta,
                    fileName: fileName!,
                    currentFile: currentFile,
                    totalFiles: totalFiles,
                  ));
                }
                lastBytes = bytesReceived;
                lastUpdate = now;
              }
              continue;
            } else {
              break; // Wait for more data
            }
          }
          
          final typeByte = buffer[0];
          
          // Heartbeat
          if (typeByte == WiviaProtocol.HEARTBEAT) {
            buffer.removeAt(0);
            continue;
          }
          
          // Cancel
          if (typeByte == WiviaProtocol.CANCEL) {
            buffer.removeAt(0);
            await fileSink?.close();
            await outputFile?.delete();
            fileName = null;
            _isReceiving = false;
            continue;
          }
          
          // RESUME_QUERY: Sender asks how much of a file we already have
          // Format: [0x05][4B nameLen][name]
          if (typeByte == WiviaProtocol.RESUME_QUERY) {
            if (buffer.length < 5) break; // Wait for name length
            
            final queryNameLen = _bytesToInt(buffer.sublist(1, 5));
            final queryLen = 1 + 4 + queryNameLen;
            
            if (buffer.length < queryLen) break; // Wait for full query
            
            String queryFileName;
            try {
              queryFileName = utf8.decode(buffer.sublist(5, 5 + queryNameLen), allowMalformed: true);
            } catch (e) {
              queryFileName = String.fromCharCodes(buffer.sublist(5, 5 + queryNameLen));
            }
            queryFileName = _sanitizeFileName(queryFileName);
            
            // Check if partial file exists
            int existingBytes = 0;
            try {
              final partialFile = File('$_downloadPath/$queryFileName');
              if (await partialFile.exists()) {
                existingBytes = await partialFile.length();
                print("RECEIVER: Found partial file '$queryFileName' with $existingBytes bytes");
              }
            } catch (e) {
              existingBytes = 0;
            }
            
            // Send RESUME_RESPONSE: [0x06][8B offset]
            final response = BytesBuilder(copy: false);
            response.addByte(WiviaProtocol.RESUME_RESPONSE);
            response.add(_intToBytes(existingBytes, 8));
            socket.add(response.toBytes());
            await socket.flush();
            
            buffer.removeRange(0, queryLen);
            continue;
          }
          
          // File Header: [0x01][4B nameLen][name][8B size][8B offset][4B current][4B total]
          if (typeByte == WiviaProtocol.FILE_HEADER) {
            if (buffer.length < 5) break; // Wait for name length
            
            final nameLen = _bytesToInt(buffer.sublist(1, 5));
            // New header length includes 8B offset
            final headerLen = 1 + 4 + nameLen + 8 + 8 + 4 + 4;
            
            if (buffer.length < headerLen) break; // Wait for full header
            
            _isReceiving = true;
            
            try {
              fileName = utf8.decode(buffer.sublist(5, 5 + nameLen), allowMalformed: true);
            } catch (e) {
              fileName = String.fromCharCodes(buffer.sublist(5, 5 + nameLen));
            }
            fileName = _sanitizeFileName(fileName!);
            
            fileSize = _bytesToInt(buffer.sublist(5 + nameLen, 5 + nameLen + 8));
            final int offset = _bytesToInt(buffer.sublist(5 + nameLen + 8, 5 + nameLen + 16));
            currentFile = _bytesToInt(buffer.sublist(5 + nameLen + 16, 5 + nameLen + 20));
            totalFiles = _bytesToInt(buffer.sublist(5 + nameLen + 20, 5 + nameLen + 24));
            
            onFileStart?.call(fileName!, fileSize, currentFile, totalFiles);
            
            stopwatch = Stopwatch()..start();
            lastBytes = 0;
            smoothedSpeed = 0;
            
            // Create output directory
            Directory downloadDir;
            try {
              downloadDir = Directory(_downloadPath);
              if (!await downloadDir.exists()) {
                await downloadDir.create(recursive: true);
              }
            } catch (e) {
              downloadDir = Directory('/storage/emulated/0/WIVIA');
              if (!await downloadDir.exists()) {
                await downloadDir.create(recursive: true);
              }
            }
            
            outputFile = File('${downloadDir.path}/$fileName');
            
            // RESUME SUPPORT: If offset > 0, open in append mode
            if (offset > 0 && await outputFile!.exists()) {
              final existingSize = await outputFile!.length();
              if (existingSize == offset) {
                // Perfect match - append mode
                fileSink = outputFile!.openWrite(mode: FileMode.append);
                bytesReceived = offset;
                print("RECEIVER: Resuming from offset $offset for '$fileName'");
              } else {
                // Size mismatch - start fresh
                await outputFile!.delete();
                fileSink = outputFile!.openWrite();
                bytesReceived = 0;
                print("RECEIVER: Size mismatch, starting fresh for '$fileName'");
              }
            } else {
              // Fresh transfer
              if (await outputFile!.exists()) {
                await outputFile!.delete(); 
              }
              fileSink = outputFile!.openWrite();
              bytesReceived = 0;
            }
            
            buffer.removeRange(0, headerLen);
            continue;
          }
          
          // File Data: [0x02][4B length][data...]
          if (typeByte == WiviaProtocol.FILE_DATA && fileName != null) {
            if (buffer.length < 5) break; // Wait for length
            
            expectedDataLength = _bytesToInt(buffer.sublist(1, 5));
            buffer.removeRange(0, 5); // Remove type and length bytes
            waitingForDataLength = true;
            continue;
          }
          
          // File End: [0x03]
          if (typeByte == WiviaProtocol.FILE_END && fileName != null) {
            buffer.removeAt(0);
            
            // CRITICAL: Flush and close file BEFORE sending ACK
            await fileSink!.flush();
            await fileSink!.close();
            fileSink = null; // Prevent double closure
            
            // CRITICAL: Send ACK immediately after file is saved
            print("RECEIVER: Finished saving ${fileName ?? 'unknown'}. Sending ACK..."); // Debug
            socket.add([WiviaProtocol.FILE_ACK]);
            await socket.flush();
            
            // Record in history
            final elapsedSeconds = stopwatch!.elapsed.inSeconds;
            final avgSpeed = elapsedSeconds > 0 ? bytesReceived / elapsedSeconds : bytesReceived.toDouble();
            await HistoryService.addRecord(TransferRecord(
              fileName: fileName!,
              fileSize: fileSize,
              speedMBps: avgSpeed / (1024 * 1024),
              timestamp: DateTime.now(),
              isSent: false,
              deviceName: _connectedDeviceName,
            ));
            
            onFileComplete?.call(outputFile!, avgSpeed / (1024 * 1024));
            
            // Check if this was the last file
            if (currentFile >= totalFiles) {
              _isReceiving = false;
              onAllFilesComplete?.call();
            }
            
            // Reset for next file
            fileName = null;
            fileSink = null;
            outputFile = null;
            continue;
          }
          
          // Unknown byte, skip it
          buffer.removeAt(0);
        }
      },
      onError: (e) {
        onError?.call('Receive error: $e');
        _isReceiving = false;
      },
      onDone: () {
        _isReceiving = false;
        _connectionController.add(false);
      },
    );
  }
  
  /// Connect to receiver
  Future<bool> connect(String ip, int port) async {
    try {
      _clientSocket = await Socket.connect(ip, port, timeout: const Duration(seconds: 10));
      _clientSocket!.setOption(SocketOption.tcpNoDelay, true);
      _connectionController.add(true);
      _startHeartbeat();
      _listenForAck();
      return true;
    } catch (e) {
      onError?.call('Connection failed: $e');
      return false;
    }
  }
  
  /// Listen for ACK and RESUME_RESPONSE on sender side
  void _listenForAck() {
    _socketSubscription?.cancel();
    final responseBuffer = <int>[];
    
    _socketSubscription = _clientSocket!.listen(
      (data) {
        responseBuffer.addAll(data);
        
        // Process response buffer
        while (responseBuffer.isNotEmpty) {
          final typeByte = responseBuffer[0];
          
          // Handle FILE_ACK (single byte)
          if (typeByte == WiviaProtocol.FILE_ACK) {
            if (_ackCompleter != null && !_ackCompleter!.isCompleted) {
              _ackCompleter!.complete(true);
            }
            responseBuffer.removeAt(0);
            continue;
          }
          
          // Handle RESUME_RESPONSE: [0x06][8B offset]
          if (typeByte == WiviaProtocol.RESUME_RESPONSE) {
            if (responseBuffer.length < 9) break; // Wait for full response
            
            final offset = _bytesToInt(responseBuffer.sublist(1, 9));
            if (_resumeOffsetCompleter != null && !_resumeOffsetCompleter!.isCompleted) {
              _resumeOffsetCompleter!.complete(offset);
            }
            responseBuffer.removeRange(0, 9);
            continue;
          }
          
          // Unknown byte, skip
          responseBuffer.removeAt(0);
        }
      },
      onError: (e) {
        if (!(_ackCompleter?.isCompleted ?? true)) {
          _ackCompleter?.complete(false);
        }
        if (!(_resumeOffsetCompleter?.isCompleted ?? true)) {
          _resumeOffsetCompleter?.complete(0);
        }
      },
    );
  }
  
  /// Send multiple files - BLOCKING wait for ACK after each
  Future<bool> sendFiles({
    required List<File> files,
    required String deviceName,
    required Function(String error) onError,
    required Function() onComplete,
  }) async {
    if (_clientSocket == null) {
      onError('Not connected');
      return false;
    }
    
    _connectedDeviceName = deviceName;
    
    const int maxRetries = 3; // Number of attempts per file

    for (int i = 0; i < files.length; i++) {
      int attempts = 0;
      bool success = false;

      while (attempts < maxRetries && !success) {
        if (_isCancelled) break;

        attempts++;
        if (attempts > 1) {
          print("Retrying file ${i + 1}: Attempt $attempts");
          // Notify UI about retry
           _progressController.add(TransferProgressData(
            bytesTransferred: 0,
            totalBytes: await files[i].length(),
            speedMBps: 0,
            elapsed: Duration.zero,
            estimatedRemaining: Duration.zero,
            fileName: files[i].path.split(Platform.pathSeparator).last,
            currentFile: i + 1,
            totalFiles: files.length,
            isRetrying: true,
          ));
          await Future.delayed(const Duration(seconds: 1)); // Wait before retry
        }

        success = await _sendFileAndWaitAck(
          file: files[i],
          currentFile: i + 1,
          totalFiles: files.length,
          onError: (err) => print("Attempt $attempts failed: $err"),
        );
      }

      if (!success) {
        onError("Failed to transfer ${files[i].path.split(Platform.pathSeparator).last} after $maxRetries attempts.");
        return false; 
      }
      
      // Optional: Small delay to let the socket 'breathe' and prevent buffer collision
      await Future.delayed(const Duration(milliseconds: 50));
    }
    
    if (!_isCancelled) {
      onComplete();
    }
    
    return true;
  }
  
  /// Send single file and BLOCK until ACK received - WITH RESUME SUPPORT
  Future<bool> _sendFileAndWaitAck({
    required File file,
    required int currentFile,
    required int totalFiles,
    required Function(String error) onError,
  }) async {
    if (_clientSocket == null) return false;
    
    try {
      final fileName = file.path.split(Platform.pathSeparator).last;
      final fileSize = await file.length();
      final fileNameBytes = utf8.encode(fileName);
      
      // 0. QUERY RECEIVER FOR RESUME OFFSET
      int offset = 0;
      try {
        offset = await _queryResumeOffset(fileName);
        if (offset > 0 && offset < fileSize) {
          print("SENDER: Receiver has $offset bytes, resuming from there");
        } else if (offset >= fileSize) {
          // File already complete on receiver
          print("SENDER: Receiver already has complete file, skipping");
          return true;
        } else {
          offset = 0;
        }
      } catch (e) {
        print("SENDER: Resume query failed, starting fresh: $e");
        offset = 0;
      }
      
      // 1. SEND HEADER with OFFSET (BytesBuilder with copy: false avoids memory copies)
      // Format: [0x01][4B nameLen][name][8B size][8B offset][4B current][4B total]
      final header = BytesBuilder(copy: false);
      header.addByte(WiviaProtocol.FILE_HEADER);
      header.add(_intToBytes(fileNameBytes.length, 4));
      header.add(fileNameBytes);
      header.add(_intToBytes(fileSize, 8));
      header.add(_intToBytes(offset, 8)); // NEW: Resume offset
      header.add(_intToBytes(currentFile, 4));
      header.add(_intToBytes(totalFiles, 4));
      
      _clientSocket!.add(header.toBytes());
      await _clientSocket!.flush(); // Ensure header is sent before data
      
      // 2. DATA STREAMING (Memory Efficient - RAF keeps RAM usage constant)
      int bytesSent = offset; // Start from resume offset!
      int chunkCount = 0;
      final stopwatch = Stopwatch()..start();
      int lastBytes = offset;
      DateTime lastUpdate = DateTime.now();
      double smoothedSpeed = 0;
      
      // Open file in READ mode only - does not load file into RAM
      final raf = await file.open(mode: FileMode.read);
      
      try {
        // RESUME MAGIC: Seek to offset position (instant, doesn't read through)
        if (offset > 0) {
          await raf.setPosition(offset);
          print("SENDER: Seeked to position $offset");
        }
        
        while (bytesSent < fileSize) {
          if (_isCancelled) {
            _clientSocket!.add([WiviaProtocol.CANCEL]);
            await _clientSocket!.flush();
            return false;
          }
          
          // Read a small chunk (128KB window that moves through the file)
          final chunk = await raf.read(bufferSize);
          if (chunk.isEmpty) break;
          
          // Send chunk: [0x02][4B length][data] - using copy: false
          final chunkHeader = BytesBuilder(copy: false);
          chunkHeader.addByte(WiviaProtocol.FILE_DATA);
          chunkHeader.add(_intToBytes(chunk.length, 4));
          _clientSocket!.add(chunkHeader.toBytes());
          _clientSocket!.add(chunk);
          
          bytesSent += chunk.length;
          chunkCount++;
          
          // Progressive flush every 8 chunks to prevent buffer bloating
          // while maximizing throughput (not flushing every chunk)
          if (chunkCount % 8 == 0) {
            await _clientSocket!.flush();
          }
          
          // Throttled UI updates (every 200ms) to save CPU on large files
          final now = DateTime.now();
          if (now.difference(lastUpdate).inMilliseconds >= 200) {
            final timeDelta = now.difference(lastUpdate).inMilliseconds / 1000;
            if (timeDelta > 0) {
              final instantSpeed = (bytesSent - lastBytes) / timeDelta;
              smoothedSpeed = (0.2 * instantSpeed) + (0.8 * smoothedSpeed);
              
              final remaining = fileSize - bytesSent;
              final eta = smoothedSpeed > 0 
                  ? Duration(seconds: (remaining / smoothedSpeed).round())
                  : Duration.zero;
              
              _progressController.add(TransferProgressData(
                bytesTransferred: bytesSent,
                totalBytes: fileSize,
                speedMBps: smoothedSpeed / (1024 * 1024),
                elapsed: stopwatch.elapsed,
                estimatedRemaining: eta,
                fileName: fileName,
                currentFile: currentFile,
                totalFiles: totalFiles,
                isResuming: offset > 0,
                resumeOffset: offset,
              ));
            }
            lastBytes = bytesSent;
            lastUpdate = now;
          }
        }
      } finally {
        await raf.close(); // Crucial: Release file handle
      }
      
      // 3. PREPARE FOR ACK
      _ackCompleter = Completer<bool>();
      print("SENDER: Waiting for ACK for $fileName"); // Debug
      
      // 4. SEND END MARKER
      _clientSocket!.add([WiviaProtocol.FILE_END]);
      await _clientSocket!.flush();
      
      // 5. WAIT FOR ACK (longer timeout for large files)
      final timeoutSeconds = fileSize > 100 * 1024 * 1024 ? 120 : 30; // 2 min for 100MB+
      final ackReceived = await _ackCompleter!.future.timeout(
        Duration(seconds: timeoutSeconds),
        onTimeout: () {
          print("Error: Receiver timed out waiting for ACK.");
          return false;
        },
      );
      
      if (ackReceived) {
        print("SENDER: ACK Received. Moving to next file."); // Debug
        final elapsedSeconds = stopwatch.elapsed.inSeconds;
        // For resumed transfers, calculate speed based on bytes actually sent this session
        final bytesThisSession = bytesSent - offset;
        final avgSpeed = elapsedSeconds > 0 ? bytesThisSession / elapsedSeconds : bytesThisSession.toDouble();
        await HistoryService.addRecord(TransferRecord(
          fileName: fileName,
          fileSize: fileSize,
          speedMBps: avgSpeed / (1024 * 1024),
          timestamp: DateTime.now(),
          isSent: true,
          deviceName: _connectedDeviceName,
        ));
        
        // Update progress with completion
        _progressController.add(TransferProgressData(
          bytesTransferred: fileSize,
          totalBytes: fileSize,
          speedMBps: avgSpeed / (1024 * 1024),
          elapsed: stopwatch.elapsed,
          estimatedRemaining: Duration.zero,
          fileName: fileName,
          currentFile: currentFile,
          totalFiles: totalFiles,
          isComplete: true,
        ));
      }
      return ackReceived;
    } catch (e) {
      onError('Large file transfer failed: $e');
      return false;
    }
  }
  
  /// Query receiver for how much of a file they already have (for resume)
  Future<int> _queryResumeOffset(String fileName) async {
    if (_clientSocket == null) return 0;
    
    _resumeOffsetCompleter = Completer<int>();
    
    // Send RESUME_QUERY: [0x05][4B nameLen][name]
    final fileNameBytes = utf8.encode(fileName);
    final query = BytesBuilder(copy: false);
    query.addByte(WiviaProtocol.RESUME_QUERY);
    query.add(_intToBytes(fileNameBytes.length, 4));
    query.add(fileNameBytes);
    
    _clientSocket!.add(query.toBytes());
    await _clientSocket!.flush();
    
    // Wait for RESUME_RESPONSE with timeout
    return await _resumeOffsetCompleter!.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => 0, // Default to 0 (fresh transfer) on timeout
    );
  }
  
  String _sanitizeFileName(String fileName) {
    return fileName
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'\x00'), '')
        .trim();
  }
  
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_clientSocket != null) {
        try {
          _clientSocket!.add([WiviaProtocol.HEARTBEAT]);
        } catch (e) {
          _handleDisconnection();
        }
      }
    });
  }
  
  void _handleDisconnection() {
    _connectionController.add(false);
    _clientSocket = null;
    _heartbeatTimer?.cancel();
    _ackCompleter?.complete(false);
  }
  
  void cancelTransfer() {
    _isCancelled = true;
    try {
      _clientSocket?.add([WiviaProtocol.CANCEL]);
      _clientSocket?.flush();
    } catch (_) {}
    _ackCompleter?.complete(false);
  }
  
  void resetCancel() {
    _isCancelled = false;
  }
  
  Future<void> disconnect() async {
    _heartbeatTimer?.cancel();
    _socketSubscription?.cancel();
    await _clientSocket?.close();
    _clientSocket = null;
    _connectionController.add(false);
  }
  
  Future<void> stopServer() async {
    _isCancelled = true;
    _heartbeatTimer?.cancel();
    _socketSubscription?.cancel();
    await _clientSocket?.close();
    await _serverSocket?.close();
    _clientSocket = null;
    _serverSocket = null;
    _isServerRunning = false;
    _isReceiving = false;
    _connectionController.add(false);
  }
  
  void dispose() {
    stopServer();
    _progressController.close();
    _connectionController.close();
    _instance = null;
  }
  
  Uint8List _intToBytes(int value, int length) {
    final bytes = Uint8List(length);
    for (int i = length - 1; i >= 0; i--) {
      bytes[i] = value & 0xFF;
      value >>= 8;
    }
    return bytes;
  }
  
  int _bytesToInt(List<int> bytes) {
    int value = 0;
    for (final byte in bytes) {
      value = (value << 8) | byte;
    }
    return value;
  }
}
