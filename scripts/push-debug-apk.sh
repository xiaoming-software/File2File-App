#!/bin/bash
# 日常 USB 真机验证：debug APK + 单 ABI，必须用固定 ~/.gradle，禁止沙箱临时 Gradle 家目录。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export JAVA_HOME="${JAVA_HOME:-/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home}"
export ANDROID_HOME="${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
# 关键：永远固定，避免 Cursor 沙箱每次换 GRADLE_USER_HOME 导致重下 Gradle
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle}"
export PATH="$HOME/development/flutter/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$PATH"

cd "$ROOT"

if [[ ! -x "$HOME/development/flutter/bin/flutter" ]]; then
  echo "未找到 flutter: $HOME/development/flutter/bin/flutter" >&2
  exit 1
fi
if [[ ! -x "$GRADLE_USER_HOME/wrapper/dists/gradle-9.3.1-bin/"*/gradle-9.3.1/bin/gradle ]]; then
  echo "警告: ~/.gradle 里可能没有 gradle-9.3.1，首次仍会下载。" >&2
fi

SERIAL="${1:-$(adb devices | awk '/[[:space:]]device$/{print $1; exit}')}"
if [[ -z "$SERIAL" ]]; then
  echo "未检测到 adb device" >&2
  exit 1
fi

echo "==> device=$SERIAL"
echo "==> GRADLE_USER_HOME=$GRADLE_USER_HOME"
echo "==> START $(date +%H:%M:%S)"
flutter build apk --debug --target-platform android-arm
echo "==> END $(date +%H:%M:%S)"
ls -lh build/app/outputs/flutter-apk/app-debug.apk
adb -s "$SERIAL" push build/app/outputs/flutter-apk/app-debug.apk /sdcard/Download/File2File-debug.apk
adb -s "$SERIAL" shell ls -lh /sdcard/Download/File2File-debug.apk
echo "==> 请在手机 Download 安装 File2File-debug.apk（小米需允许 USB 安装/未知来源）"
