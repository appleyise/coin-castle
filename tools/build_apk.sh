#!/bin/sh
# 디버그 APK를 build/coin-castle.apk로 만들고, Google Drive의 "coin-castle-apk" 폴더에 버전 이름으로 복사한다.
# coin-castle 폴더에서 실행: sh tools/build_apk.sh
# 필요: JDK 17, Android SDK(%LOCALAPPDATA%/Android/Sdk), Godot 4.7.2 내보내기 템플릿 (인수인계.md "안드로이드 APK")
# Drive 폴더는 APK_DIR로 바꿀 수 있다. Drive 데스크톱 앱이 없으면 복사는 건너뛴다.
G=../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe
APK_DIR="${APK_DIR:-/g/내 드라이브/coin-castle-apk}"
KEEP=3   # Drive 폴더에 남겨둘 최근 APK 수 (오래된 건 Drive 휴지통으로 간다)

mkdir -p build
rm -f build/coin-castle.apk
"$G" --headless --path . --export-debug "Android" build/coin-castle.apk 2>&1 \
  | grep -E "ERROR|error:" | grep -v "No project icon"
if [ ! -f build/coin-castle.apk ]; then
  echo "APK 만들기 실패"
  exit 1
fi
ls -la build/coin-castle.apk

VER=$(grep -o 'const VERSION := "v[0-9.]*"' main.gd | grep -o 'v[0-9.]*')
if [ -d "$(dirname "$APK_DIR")" ]; then
  mkdir -p "$APK_DIR"
  cp build/coin-castle.apk "$APK_DIR/coin-castle-$VER.apk"
  echo "Drive에 복사: $APK_DIR/coin-castle-$VER.apk"
  # 오래된 것 정리 (버전 순으로 정렬해 최근 KEEP개만 남긴다)
  ls "$APK_DIR"/coin-castle-v*.apk 2>/dev/null | sort -V | head -n -$KEEP | while read -r f; do rm -f "$f"; echo "지움: $f"; done
else
  echo "Drive 폴더가 없어 복사를 건너뜀 ($APK_DIR)"
fi
