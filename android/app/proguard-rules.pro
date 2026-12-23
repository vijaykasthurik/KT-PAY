# Keep Flutter & SQLite classes
-keep class io.flutter.** { *; }
-keep class com.tekartik.sqflite.** { *; }

# Unused Play Store deferred-components references in Flutter embedding
-dontwarn com.google.android.play.core.**
