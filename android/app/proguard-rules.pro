# Flutter & JNI
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep VYBE native service, widget, and bridge classes
-keep class com.vybe.music.vybe_music.** { *; }

# Keep AndroidX Media3 & Guava ListenableFuture reflection hooks
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# Suppress unused Play Core deferred-components references in Flutter embedding
-dontwarn com.google.android.play.core.**

# Strip debug logs in release builds
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}

