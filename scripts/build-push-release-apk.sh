#!/bin/bash
set -euo pipefail
export JAVA_HOME="${JAVA_HOME:-/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
# 永远用固定 Gradle 家目录，禁止沙箱临时目录导致每次重下 Gradle
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export PATH="$JAVA_HOME/bin:$HOME/development/flutter/bin:$ANDROID_HOME/platform-tools:$PATH"

cd "$(dirname "$0")/.."
SERIAL="$(adb devices | awk '/[[:space:]]device$/{print $1; exit}')"
if [[ -z "${SERIAL}" ]]; then
  echo "未检测到已连接的安卓手机（adb devices 为空）"
  exit 1
fi

echo "==> 设备: ${SERIAL}"
echo "==> GRADLE_USER_HOME=${GRADLE_USER_HOME}"
echo "==> START $(date +%H:%M:%S) flutter build apk --release (本机 ABI 优先: arm)"
# 红米 9A 等设备只要 armeabi-v7a；日常测试别再打双 ABI
flutter build apk --release --target-platform android-arm
APK="build/app/outputs/flutter-apk/app-release.apk"
DIST="dist/File2File-Android-release.apk"
mkdir -p dist
cp -f "$APK" "$DIST"
ls -lh "$APK" "$DIST"
echo "==> END $(date +%H:%M:%S)"

echo "==> 推送到手机 /sdcard/Download/File2File-release.apk ..."
adb -s "$SERIAL" push "$APK" /sdcard/Download/File2File-release.apk
adb -s "$SERIAL" shell ls -lh /sdcard/Download/File2File-release.apk
echo "==> 完成。请在手机「文件管理 / Download」里安装 File2File-release.apk"
