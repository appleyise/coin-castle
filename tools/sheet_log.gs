// Coin Castle 판 기록 받는 쪽 (v0.97, v0.10.1 중복 막기, v0.12.0 전체+1·공속·증원 열). 구글 시트 > 확장 프로그램 > Apps Script 에 통째로 붙여 넣고
// 배포 > 새 배포 > 웹 앱 (실행: 나, 액세스: 모든 사용자) 으로 배포한다. 나온 …/exec 주소를 game_base.gd LOG_URL에 넣는다.
// 게임은 {"id": 기기ID, "nick": 닉네임, "rows": [판 기록, ...]} 을 JSON으로 보낸다. 판 하나가 시트 한 줄이 된다.
// 시트에 붙은 스크립트가 아니라 따로 만든 스크립트면 SHEET_ID에 시트 주소의 /d/ 뒤 값을 넣는다 (여러 구글 계정에 로그인돼 있으면
// 시트의 확장 프로그램 > Apps Script가 안 열려서, script.google.com에서 따로 만들었다. 2026-12-14)
const SHEET_ID = "";
const COLS = ["받은 시각", "기기ID", "닉네임", "판 시각", "버전", "스테이지", "모드", "결과", "별",
              "회관", "회관 최대", "버틴 초", "처치", "남은 코인", "보석", "집", "탑", "강화(코인·체력·베기·이동·결제·기사·자석)", "끝없음 카드", "id", "전체+1", "공속", "증원"];
const KEYS = ["t", "ver", "stage", "mode", "result", "stars", "hall", "hall_max", "secs", "kills", "coins", "gems", "houses", "towers", "ups", "perks", "rid", "star", "rate", "reinf"];
const ID_COL = 20;              // T열: 판 기록 한 줄의 고유 id (v0.10.1부터 게임이 붙인다). v0.12.0부터 그 뒤(U~W)에 전체+1·공속·증원 산 횟수
const ID_LOOKBACK = 5000;       // 중복을 볼 때 아래에서부터 이만큼 줄만 읽는다

// v0.10.1: 게임이 응답을 못 받고 같은 줄을 다시 보내는 일이 있어(장면이 바뀌며 요청이 끊김), 이미 있는 id는 건너뛴다.
// id가 없는 줄(v0.10.0까지의 게임)은 그대로 적는다.
function doPost(e) {
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const data = JSON.parse(e.postData.contents);
    const book = SHEET_ID ? SpreadsheetApp.openById(SHEET_ID) : SpreadsheetApp.getActiveSpreadsheet();
    const sheet = book.getSheets()[0];
    if (sheet.getLastRow() === 0) sheet.appendRow(COLS);
    const head = sheet.getRange(1, 1, 1, COLS.length);   // 새로 생긴 열의 제목이 비어 있으면 채운다
    const hv = head.getValues()[0];
    if (hv.some(function (v, i) { return v === "" && COLS[i] !== ""; })) head.setValues([hv.map(function (v, i) { return v === "" ? COLS[i] : v; })]);
    const seen = {};
    const last = sheet.getLastRow();
    if (last >= 2) {
      const from = Math.max(2, last - ID_LOOKBACK + 1);
      sheet.getRange(from, ID_COL, last - from + 1, 1).getValues().forEach(function (v) {
        if (v[0] !== "") seen[String(v[0])] = true;
      });
    }
    const now = new Date();
    const rows = [];
    let skipped = 0;
    (data.rows || []).slice(0, 300).forEach(function (r) {
      const rid = r.rid ? String(r.rid) : "";
      if (rid !== "" && seen[rid]) { skipped++; return; }
      if (rid !== "") seen[rid] = true;
      rows.push([now, String(data.id || ""), String(data.nick || "").slice(0, 20)].concat(KEYS.map(function (k) { return r[k] === undefined ? "" : r[k]; })));
    });
    if (rows.length > 0) sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, COLS.length).setValues(rows);
    return ContentService.createTextOutput(JSON.stringify({ ok: true, n: rows.length, skipped: skipped })).setMimeType(ContentService.MimeType.JSON);
  } finally {
    lock.releaseLock();
  }
}

function doGet() {
  return ContentService.createTextOutput("Coin Castle log endpoint");
}
