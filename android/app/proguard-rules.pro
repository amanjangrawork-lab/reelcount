# ReelCount release rules. Room and Kotlin coroutines need no extra keeps for
# this app, but the accessibility service is referenced only from the manifest,
# so R8 must keep it.
-keep class com.reelcount.service.** { *; }
-keep class com.reelcount.widget.** { *; }
-keep class com.reelcount.ReelCountApp { *; }
-keep class com.reelcount.MainActivity { *; }
