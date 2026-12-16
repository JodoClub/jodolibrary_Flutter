# Flutter embedding & plugins ship their own consumer rules; keep extra rules minimal.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**
# Google Play Core (deferred components) is referenced by Flutter but not bundled.
-dontwarn com.google.android.play.core.**

# Firebase Core, Auth, Messaging
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# Flutter Local Notifications
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**

# Flutter Secure Storage
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# Razorpay Android Checkout SDK
-keep class com.razorpay.** { *; }
-dontwarn com.razorpay.**
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Core library desugaring
-dontwarn java.lang.invoke.**
