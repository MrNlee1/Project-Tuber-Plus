# Dùng: source deploy/env-android.sh — trỏ tới công cụ trong D:\dev-tools, không đụng PATH hệ thống.
export PUB_CACHE='D:\dev-tools\pub-cache' GRADLE_USER_HOME='D:\dev-tools\gradle' ANDROID_HOME='D:\dev-tools\android-sdk'
export JAVA_HOME="$(cygpath -w "$(ls -d /d/dev-tools/jdk17/*/ | head -1)")" PATH="/d/dev-tools/flutter-sdk/flutter/bin:$PATH"
