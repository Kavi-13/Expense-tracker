# flutter_local_notifications stores scheduled notifications with Gson; keep its classes
# and generic signatures so R8 doesn't break reminders in release builds.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keepattributes Signature
-keepattributes *Annotation*
