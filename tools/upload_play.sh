#!/bin/sh
# 만든 AAB를 구글 플레이 비공개 테스트(Alpha)에 올리고 검토로 보낸다 (2026-12-16)
# 사용: sh tools/upload_play.sh <aab 파일> <출시 노트 파일(한국어, 500자 이하)>
#   --check 만 주면 로그인과 앱 접근만 확인하고 아무것도 바꾸지 않는다
# 키: 저장소 밖 ../coin-castle-keys/play-upload.json (구글 클라우드 서비스 계정). 저장소·화면·로그에 내용을 남기지 않는다
# 정식 출시(production) 트랙에는 올리지 않는다. 트랙은 아래 TRACK 하나뿐
KEY="${PLAY_KEY:-../coin-castle-keys/play-upload.json}"
PKG=com.amesroom.coincastle
TRACK=alpha
API=https://androidpublisher.googleapis.com
[ -f "$KEY" ] || { echo "업로드 키가 없음: $KEY"; exit 1; }

umask 077
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT

field() { tr -d '\r\n' < "$2" | sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p"; }
b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# 1) 서비스 계정 키로 한 시간짜리 출입증(access token)을 받는다
printf '%b' "$(field private_key "$KEY")" > "$T/key.pem"
NOW=$(date +%s)
HEAD=$(printf '{"alg":"RS256","typ":"JWT"}' | b64)
BODY=$(printf '{"iss":"%s","scope":"https://www.googleapis.com/auth/androidpublisher","aud":"https://oauth2.googleapis.com/token","iat":%s,"exp":%s}' \
  "$(field client_email "$KEY")" "$NOW" $((NOW + 3600)) | b64)
SIG=$(printf '%s.%s' "$HEAD" "$BODY" | openssl dgst -sha256 -sign "$T/key.pem" -binary | b64)
rm -f "$T/key.pem"
printf 'grant_type=urn%%3Aietf%%3Aparams%%3Aoauth%%3Agrant-type%%3Ajwt-bearer&assertion=%s.%s.%s' "$HEAD" "$BODY" "$SIG" > "$T/req"
curl -sS -o "$T/token.json" --data "@$T/req" https://oauth2.googleapis.com/token
TOKEN=$(field access_token "$T/token.json")
[ -n "$TOKEN" ] || { echo "로그인 실패:"; cat "$T/token.json"; exit 1; }
printf 'header = "Authorization: Bearer %s"\n' "$TOKEN" > "$T/auth"

call() { # call <결과 이름> <curl 옵션...>  실패하면 구글의 답을 보여 주고 멈춘다
  out="$T/$1"; shift
  code=$(curl -sS -K "$T/auth" -o "$out" -w '%{http_code}' "$@")
  case "$code" in 2*) ;; *) echo "실패 ($code):"; cat "$out"; exit 1 ;; esac
}

# 2) 수정 묶음(edit)을 연다. commit하기 전에는 스토어에 아무 변화가 없다
call edit.json -X POST -H 'Content-Length: 0' "$API/androidpublisher/v3/applications/$PKG/edits"
EDIT=$(field id "$T/edit.json")
[ -n "$EDIT" ] || { echo "edit id를 못 읽음"; exit 1; }
E_URL="$API/androidpublisher/v3/applications/$PKG/edits/$EDIT"
if [ "$1" = "--check" ]; then
  call track.json "$E_URL/tracks/$TRACK"
  cat "$T/track.json"
  call del.json -X DELETE "$E_URL"
  echo "확인 끝 (바꾼 것 없음)"
  exit 0
fi

AAB="$1"; NOTES="$2"
[ -f "$AAB" ] && [ -f "$NOTES" ] || { echo "사용: sh tools/upload_play.sh <aab> <출시 노트 파일>"; exit 1; }

# 3) AAB를 올리고 테스트 트랙에 건 다음 확정한다 (확정하면 구글 검토로 간다)
call bundle.json -X POST -H 'Content-Type: application/octet-stream' --data-binary "@$AAB" \
  "$API/upload/androidpublisher/v3/applications/$PKG/edits/$EDIT/bundles?uploadType=media"
CODE=$(tr -d '\r\n' < "$T/bundle.json" | sed -n 's/.*"versionCode": *\([0-9]*\).*/\1/p')
[ -n "$CODE" ] || { echo "versionCode를 못 읽음"; exit 1; }
echo "올림: versionCode $CODE"
TEXT=$(sed 's/\\/\\\\/g; s/"/\\"/g' "$NOTES" | tr -d '\r' | awk '{printf "%s%s", (NR>1 ? "\\n" : ""), $0}')
printf '{"track":"%s","releases":[{"versionCodes":["%s"],"status":"completed","releaseNotes":[{"language":"ko-KR","text":"%s"}]}]}' "$TRACK" "$CODE" "$TEXT" > "$T/track-in.json"
call track.json -X PUT -H 'Content-Type: application/json' --data-binary "@$T/track-in.json" "$E_URL/tracks/$TRACK"
call commit.json -X POST -H 'Content-Length: 0' "$E_URL:commit"
echo "비공개 테스트($TRACK)에 걸고 검토로 보냄: versionCode $CODE"
