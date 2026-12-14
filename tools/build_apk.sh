#!/bin/sh
# 디버그 APK를 build/coin-castle.apk로 만들고, Google Drive의 "coin-castle-apk" 폴더에 버전 이름으로 복사한다.
# coin-castle 폴더에서 실행: sh tools/build_apk.sh
# 필요: JDK 17, Android SDK(%LOCALAPPDATA%/Android/Sdk), Godot 4.7.2 내보내기 템플릿 (인수인계.md "안드로이드 APK")
# Drive 폴더는 APK_DIR로 바꿀 수 있다. Drive 데스크톱 앱이 없으면 복사는 건너뛴다.
G=../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe
APK_DIR="${APK_DIR:-/g/내 드라이브/coin-castle-apk}"
KEEP=3   # Drive 폴더에 남겨둘 최근 APK 수 (오래된 건 Drive 휴지통으로 간다)

# 버전 맞추기 (2026-12-14): versionName = main.gd VERSION의 숫자 부분(예 0.9.0), versionCode = main.gd VERSION_CODE
NAME=$(grep -o 'const VERSION := "v[0-9.]*' main.gd | grep -o '[0-9][0-9.]*')
CODE=$(grep -o 'const VERSION_CODE := [0-9]*' main.gd | grep -o '[0-9]*$')
if [ -z "$NAME" ] || [ -z "$CODE" ]; then
  echo "main.gd에서 VERSION / VERSION_CODE를 못 읽음"
  exit 1
fi
sed -i "s/^version\/code=.*/version\/code=$CODE/; s/^version\/name=.*/version\/name=\"$NAME\"/" export_presets.cfg
echo "버전: $NAME (versionCode $CODE)"

mkdir -p build
rm -f build/coin-castle.apk
"$G" --headless --path . --export-debug "Android" build/coin-castle.apk 2>&1 \
  | grep -E "ERROR|error:" | grep -v "No project icon"
if [ ! -f build/coin-castle.apk ]; then
  echo "APK 만들기 실패"
  exit 1
fi
ls -la build/coin-castle.apk

VER=$(grep -o 'const VERSION := "v[0-9.]*' main.gd | grep -o 'v[0-9.]*')
if [ -d "$(dirname "$APK_DIR")" ]; then
  mkdir -p "$APK_DIR"
  cp build/coin-castle.apk "$APK_DIR/coin-castle-$VER.apk"
  echo "Drive에 복사: $APK_DIR/coin-castle-$VER.apk"
  # 오래된 것 정리 (만든 시각 순으로 최근 KEEP개만 남긴다. 버전 이름 체계가 0.98 → 0.9.0으로 바뀌어 이름 순 정렬은 틀린다)
  ls -t "$APK_DIR"/coin-castle-v*.apk 2>/dev/null | tail -n +$((KEEP + 1)) | while read -r f; do rm -f "$f"; echo "지움: $f"; done
else
  echo "Drive 폴더가 없어 복사를 건너뜀 ($APK_DIR)"
fi
