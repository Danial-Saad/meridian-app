# flutter_local_notifications stores scheduled notifications as JSON via Gson.
# R8 strips the generic type info Gson needs, which breaks scheduled reminders
# in release builds only.
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
