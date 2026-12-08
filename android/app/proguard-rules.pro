# R8 rules for the release build (see build.gradle.kts). Flutter adds its
# own rules for the engine; these cover the plugins that use reflection or
# reference optional classes.

## ML Kit text recognition
# The plugin refers to the Chinese, Devanagari, Japanese and Korean models,
# which MindStack does not bundle (it reads Latin script only). Without these
# lines R8 stops with "Missing class com.google.mlkit.vision.text.chinese...".
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.google.mlkit.** { *; }

## flutter_local_notifications
# Scheduled notifications are stored with Gson, which reads generic types by
# reflection. The plugin ships rules since v19; these keep that true if a
# dependency update drops them.
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken

## drift (sqlite3) and pdfrx (PDFium)
# Both reach their native libraries through Dart FFI, not Java, so R8 has
# nothing of theirs to keep.
