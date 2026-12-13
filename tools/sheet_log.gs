// Coin Castle 판 기록 받는 쪽 (v0.97). 구글 시트 > 확장 프로그램 > Apps Script 에 통째로 붙여 넣고
// 배포 > 새 배포 > 웹 앱 (실행: 나, 액세스: 모든 사용자) 으로 배포한다. 나온 …/exec 주소를 game_base.gd LOG_URL에 넣는다.
// 게임은 {"id": 기기ID, "nick": 닉네임, "rows": [판 기록, ...]} 을 JSON으로 보낸다. 판 하나가 시트 한 줄이 된다.
const COLS = ["받은 시각", "기기ID", "닉네임", "판 시각", "버전", "스테이지", "모드", "결과", "별",
              "회관", "회관 최대", "버틴 초", "처치", "남은 코인", "보석", "집", "탑", "강화(코인·체력·베기·이동·결제·기사·자석)"];
const KEYS = ["t", "ver", "stage", "mode", "result", "stars", "hall", "hall_max", "secs", "kills", "coins", "gems", "houses", "towers", "ups"];

function doPost(e) {
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const data = JSON.parse(e.postData.contents);
    const sheet = SpreadsheetApp.getActiveSpreadsheet().getSheets()[0];
    if (sheet.getLastRow() === 0) sheet.appendRow(COLS);
    const now = new Date();
    const rows = (data.rows || []).slice(0, 300).map(function (r) {
      return [now, String(data.id || ""), String(data.nick || "").slice(0, 20)].concat(KEYS.map(function (k) { return r[k]; }));
    });
    if (rows.length > 0) sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, COLS.length).setValues(rows);
    return ContentService.createTextOutput(JSON.stringify({ ok: true, n: rows.length })).setMimeType(ContentService.MimeType.JSON);
  } finally {
    lock.releaseLock();
  }
}

function doGet() {
  return ContentService.createTextOutput("Coin Castle log endpoint");
}
