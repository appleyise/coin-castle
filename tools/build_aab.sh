#!/bin/sh
# 구글 플레이에 올릴 AAB(앱 묶음)를 build/coin-castle.aab로 만든다. (v0.95, 클라우드에서 먼저 성공시킴)
# coin-castle 폴더에서 실행: sh tools/build_aab.sh
#
# APK(tools/build_apk.sh)와 다른 점
# - 내보내기 설정 "Android AAB"를 쓴다(Gradle 빌드 켬, 형식 AAB). "Android"(APK)는 그대로 둔다.
# - Gradle 빌드에는 프로젝트 안 android/build/ 템플릿이 필요하다. 없으면 내보내기 템플릿의 android_source.zip을 풀어 만든다.
#   android/는 .gitignore에 있어 저장소에 안 올라간다.
# - 업로드 키(출시 키)로 서명한다. 키 파일·비밀번호는 저장소에 두지 않고 아래 환경 변수로만 넘긴다.
#     GODOT_ANDROID_KEYSTORE_RELEASE_PATH      키 파일 경로 (예: 저장소 밖 ~/keys/coin-castle-upload.keystore)
#     GODOT_ANDROID_KEYSTORE_RELEASE_USER      별칭(alias)
#     GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD  비밀번호
# - 필요: JDK 17 이상, Android SDK(platforms;android-36, build-tools), 처음 한 번은 인터넷(Gradle이 내려받는다, 첫 빌드 3~5분)
# - 버전 번호: main.gd의 VERSION(숫자 부분 → versionName)과 VERSION_CODE(→ versionCode)를 두 내보내기 설정에 넣는다.
#   플레이는 같은 versionCode를 두 번 받지 않으므로 올릴 때마다 VERSION_CODE를 올려야 한다.
G="${GODOT:-../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"

if [ -z "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ] || [ ! -f "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH" ]; then
  echo "업로드 키가 없음: GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD 를 정하고 다시 실행"
  exit 1
fi

# 버전 맞추기 (2026-12-14): versionName = main.gd VERSION의 숫자 부분(예 0.9.0), versionCode = main.gd VERSION_CODE
NAME=$(grep -o 'const VERSION := "v[0-9.]*' main.gd | grep -o '[0-9][0-9.]*')
CODE=$(grep -o 'const VERSION_CODE := [0-9]*' main.gd | grep -o '[0-9]*$')
if [ -z "$NAME" ] || [ -z "$CODE" ]; then
  echo "main.gd에서 VERSION / VERSION_CODE를 못 읽음"
  exit 1
fi
sed -i "s/^version\/code=.*/version\/code=$CODE/; s/^version\/name=.*/version\/name=\"$NAME\"/" export_presets.cfg
echo "버전: $NAME (versionCode $CODE)"

# Gradle 템플릿 (없을 때만)
if [ ! -f android/build/build.gradle ]; then
  for d in "$APPDATA/Godot/export_templates/4.7.2.stable" "$HOME/.local/share/godot/export_templates/4.7.2.stable"; do
    if [ -f "$d/android_source.zip" ]; then TPL="$d"; break; fi
  done
  if [ -z "$TPL" ]; then
    echo "android_source.zip을 못 찾음 (Godot 내보내기 템플릿 4.7.2를 먼저 설치)"
    exit 1
  fi
  mkdir -p android/build
  unzip -qo "$TPL/android_source.zip" -d android/build
  cp "$TPL/version.txt" android/.build_version
  touch android/build/.gdignore
  echo "Gradle 템플릿 설치: android/build"
fi

# v0.17.0: 새 버전이 나왔는지 구글 플레이에 물어보는 코드(tools/android/UpdateCheck.java)와 그 라이브러리를 넣는다
J=android/build/src/main/java/com/amesroom/coincastle
mkdir -p "$J"
cp tools/android/UpdateCheck.java "$J/"
DEP='    implementation "com.google.android.play:app-update:2.1.0"'
grep -qF 'com.google.android.play:app-update' android/build/build.gradle \
  || sed -i "0,/^dependencies {/s||dependencies {\n$DEP|" android/build/build.gradle

mkdir -p build
rm -f build/coin-castle.aab
"$G" --headless --path . --export-release "Android AAB" build/coin-castle.aab 2>&1 \
  | grep -E "ERROR|error:|FAILED" | grep -v "No project icon"
if [ ! -f build/coin-castle.aab ]; then
  echo "AAB 만들기 실패"
  exit 1
fi
ls -la build/coin-castle.aab
