# Keep CameraX, MLKit Barcode Scanning, and Flutter plugin entrypoints intact under R8
-keep class androidx.camera.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.libraries.barhopper.** { *; }
-keep class com.google.photos.** { *; }
-keep class dev.steenbakker.mobile_scanner.** { *; }

# Keep Flutter plugin classes & JNI/native bridges
-keep class io.flutter.plugins.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.github.dart_lang.jni_flutter.** { *; }
-keep class com.baseflow.permissionhandler.** { *; }
-keep class app.web.groons.print_bluetooth_thermal.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class com.tekartik.sqflite.** { *; }

-keepclassmembers class * extends java.lang.Enum {
    <fields>;
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# Optional desktop / Play Services references in transitive deps
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
