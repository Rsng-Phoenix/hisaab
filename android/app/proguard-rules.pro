# Google ML Kit text reader: Hisaab ships only the Latin reader. The plugin also mentions the
# Chinese, Devanagari, Japanese and Korean readers, which are not included, so the shrinker
# must not stop on them. (Fix given by the google_mlkit_text_recognition plugin.)
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
