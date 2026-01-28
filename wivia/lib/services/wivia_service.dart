import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'dart:isolate';
import 'wivia_network.dart';

/// Manages the Foreground Service to keep WIVIA alive during transfers
class WiviaService {
  
  /// Initialize the service (call this in main.dart)
  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'wivia_transfer_channel',
        channelName: 'WIVIA Transfer',
        channelDescription: 'Maintains connection during file transfer',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: const ForegroundTaskOptions(
        interval: 5000,
        isOnceEvent: false,
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true, // Crucial for P2P speed!
      ),
    );
  }

  /// Start the service (call when transfer begins)
  static Future<void> start() async {
    if (await FlutterForegroundTask.isRunningService) return;
    
    await FlutterForegroundTask.startService(
      notificationTitle: 'WIVIA: Transfer Active',
      notificationText: 'Maintaining high-speed connection...',
      callback: startCallback,
    );
  }

  /// Stop the service (call when transfer ends/errors)
  static Future<void> stop() async {
    await FlutterForegroundTask.stopService();
  }

  /// Update the notification with progress
  static void updateProgress(TransferProgressData progress) {
    FlutterForegroundTask.updateService(
      notificationTitle: progress.isComplete 
          ? 'Transfer Complete ✅' 
          : 'WIVIA: ${progress.fileName}',
      notificationText: progress.isComplete
          ? 'Tap to view history'
          : '${(progress.percentage * 100).toInt()}% • ${progress.speedMBps.toStringAsFixed(1)} MB/s',
    );
  }
}

// Top-level function required by the package
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(WiviaTaskHandler());
}

class WiviaTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, SendPort? sendPort) async {
    // Service started
  }

  @override
  void onRepeatEvent(DateTime timestamp, SendPort? sendPort) {
    // Periodic event (not used but required)
  }

  @override
  Future<void> onDestroy(DateTime timestamp, SendPort? sendPort) async {
    // Service stopped
  }
}
