# The Android reminders plugin serializes schedules via Gson and TypeToken.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }
-keep class es.alesis.lifequest.QuestWidgetProvider { *; }
-keep class es.alesis.lifequest.Embedding40 { *; }
