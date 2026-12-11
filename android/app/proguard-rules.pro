# R8(코드 축소/난독화) 규칙. 릴리스 빌드에만 적용된다.

# 최적화(코드 변형)는 끄고 축소와 난독화(이름 바꾸기)만 한다. Play 의 난독화 기준은 이름 바꾸기로 충족된다.
# 릴리스 빌드에서 문제가 없는 것을 확인한 뒤 필요하면 이 줄을 지워 최적화를 켤 수 있다.
-dontoptimize

# WorkManager(광고 SDK 가 사용): Room 이 WorkDatabase 구현 클래스를 이름으로 찾아 만들기 때문에 지워지거나 이름이 바뀌면 안 된다.
# (예전에 코드 축소를 켰다가 "Failed to create an instance of androidx.work.impl.WorkDatabase" 로 시작하자마자 종료됨)
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.**_Impl { *; }
-dontwarn androidx.work.**

# 카카오 SDK: JSON 모델과 Gson 어댑터는 이름/필드가 유지돼야 한다.
-keep class com.kakao.sdk.**.model.* { <fields>; }
-keep class * extends com.google.gson.TypeAdapter
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn com.kakao.sdk.**

# 구글 모바일 광고 SDK
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.**

# Flutter 가 Play 스토어 지연 로딩(deferred components)을 참조하지만 쓰지 않는다.
-dontwarn com.google.android.play.core.**
