# Keep Google ML Kit & Firebase ComponentRegistrars loaded via reflection
# Fixes NullPointerException in MlKitContext / SharedPrefManager on R8 release builds
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode_bundled.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }

# Keep Flutter plugin classes cleanly
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_barcode_scanning.** { *; }

# Suppress warnings for optional unused ML Kit text scripts (only Latin is bundled)
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Keep Android Home Screen AppWidgetProviders
-keep class com.finslip.finslip.MoneyTrackWidgetProvider { *; }
-keep class com.finslip.finslip.MoneyTrackSmallWidgetProvider { *; }
-keep class com.finslip.finslip.MoneyTrackLargeWidgetProvider { *; }
