import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

/// Transfer history item model with Database ID
class TransferRecord {
  final int? id;
  final String fileName;
  final int fileSize;
  final double speedMBps;
  final DateTime timestamp;
  final bool isSent; // true = Sent, false = Received
  final String deviceName;

  TransferRecord({
    this.id,
    required this.fileName,
    required this.fileSize,
    required this.speedMBps,
    required this.timestamp,
    required this.isSent,
    required this.deviceName,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'file_name': fileName,
      'file_size': fileSize,
      'speed_mbps': speedMBps,
      'timestamp': timestamp.toIso8601String(),
      'is_sent': isSent ? 1 : 0,
      'device_name': deviceName,
    };
  }

  factory TransferRecord.fromMap(Map<String, dynamic> map) {
    return TransferRecord(
      id: map['id'],
      fileName: map['file_name'],
      fileSize: map['file_size'],
      speedMBps: (map['speed_mbps'] as num).toDouble(),
      timestamp: DateTime.parse(map['timestamp']),
      isSent: map['is_sent'] == 1,
      deviceName: map['device_name'],
    );
  }

  // Formatting Helpers
  String get sizeFormatted {
    if (fileSize <= 0) return '0 B';
    if (fileSize >= 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    } else if (fileSize >= 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else if (fileSize >= 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return '$fileSize B';
  }

  String get timeAgo {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }
}

/// Persistent History Service using Sqflite
class HistoryService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  static Future<Database> _initDB() async {
    String path = join(await getDatabasesPath(), 'wivia_history.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            file_name TEXT,
            file_size INTEGER,
            speed_mbps REAL,
            timestamp TEXT,
            is_sent INTEGER,
            device_name TEXT
          )
        ''');
      },
    );
  }

  static Future<void> addRecord(TransferRecord record) async {
    final db = await database;
    await db.insert(
      'history', 
      record.toMap(), 
      conflictAlgorithm: ConflictAlgorithm.replace
    );
  }

  // Alias for legacy calls, though we should prefer the method above
  static Future<List<TransferRecord>> getHistory() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query('history', orderBy: 'timestamp DESC');
    return List.generate(maps.length, (i) => TransferRecord.fromMap(maps[i]));
  }

  static Future<List<TransferRecord>> getSent() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'history', 
      where: 'is_sent = ?',
      whereArgs: [1],
      orderBy: 'timestamp DESC'
    );
    return List.generate(maps.length, (i) => TransferRecord.fromMap(maps[i]));
  }

  static Future<List<TransferRecord>> getReceived() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'history', 
      where: 'is_sent = ?',
      whereArgs: [0],
      orderBy: 'timestamp DESC'
    );
    return List.generate(maps.length, (i) => TransferRecord.fromMap(maps[i]));
  }

  static Future<void> deleteRecord(int id) async {
    final db = await database;
    await db.delete(
      'history',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> clearHistory() async {
    final db = await database;
    await db.delete('history');
  }
  
  // Dashboard Statistics
  static Future<Map<String, dynamic>> getStats() async {
    final db = await database;
    
    // Total Bytes
    final totalResult = await db.rawQuery('SELECT SUM(file_size) as total FROM history');
    final totalBytes = totalResult.first['total'] as int? ?? 0;
    
    // Total Sent
    final sentResult = await db.rawQuery('SELECT SUM(file_size) as total, COUNT(*) as count FROM history WHERE is_sent = 1');
    final sentBytes = sentResult.first['total'] as int? ?? 0;
    final sentCount = sentResult.first['count'] as int? ?? 0;
    
    // Total Received
    final receivedResult = await db.rawQuery('SELECT SUM(file_size) as total, COUNT(*) as count FROM history WHERE is_sent = 0');
    final receivedBytes = receivedResult.first['total'] as int? ?? 0;
    final receivedCount = receivedResult.first['count'] as int? ?? 0;
    
    return {
      'totalBytes': totalBytes,
      'totalCount': sentCount + receivedCount,
      'sentBytes': sentBytes,
      'sentCount': sentCount,
      'receivedBytes': receivedBytes,
      'receivedCount': receivedCount,
      'totalFormatted': _formatBytes(totalBytes),
      'sentFormatted': _formatBytes(sentBytes),
      'receivedFormatted': _formatBytes(receivedBytes),
    };
  }
  
  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    } else if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }
}
