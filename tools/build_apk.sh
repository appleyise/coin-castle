#!/bin/sh
# 디버그 APK를 build/coin-castle.apk로 만든다. coin-castle 폴더에서 실행: sh tools/build_apk.sh
# 필요: JDK 17, Android SDK(%LOCALAPPDATA%/Android/Sdk), Godot 4.7.2 내보내기 템플릿 (인수인계.md "안드로이드 APK")
G=../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe
mkdir -p build
"$G" --headless --path . --export-debug "Android" build/coin-castle.apk 2>&1 \
  | grep -E "ERROR|error:" | grep -v "No project icon" 
ls -la build/coin-castle.apk
