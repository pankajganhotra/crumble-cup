# The ads SDK brings WorkManager, whose Room database is created by reflection. R8 strips its constructor and the app dies on launch.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
