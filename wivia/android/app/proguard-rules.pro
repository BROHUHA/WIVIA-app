# Keep Flutter and its internals
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }

# Keep your WIVIA data models from being renamed
-keep class com.wivia.wivia.models.** { *; }

# Keep network and socket classes
-keep class java.net.** { *; }
-keep class com.pravera.flutter_foreground_task.** { *; }
