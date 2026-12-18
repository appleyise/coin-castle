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

// v0.25.1 주간 도전 순위: GET ?week=N&secs=M -> {"ok":true,"week":N,"n":사람 수,"rank":M초면 몇 위,"top":[{"nick","secs"}, ...]}
// 기기마다 그 주 최고 기록 하나만 센다. 시트를 아래에서부터 RANK_LOOKBACK줄만 읽고, 같은 주 결과는 1분 동안 캐시에 둔다.
// 이 부분을 바꾸면 배포 > 배포 관리 > (연필) > 버전: 새 버전 > 배포 (주소는 그대로)
const RANK_LOOKBACK = 30000;
const RANK_TOP = 10;
function doGet(e) {
  const p = (e && e.parameter) || {};
  if (p.week === undefined) return ContentService.createTextOutput("Coin Castle log endpoint");
  const week = parseInt(p.week, 10);
  const mine = parseInt(p.secs || "0", 10) || 0;
  const cache = CacheService.getScriptCache();
  const key = "wk" + week;
  let board = null;
  const hit = cache.get(key);
  if (hit) {
    board = JSON.parse(hit);
  } else {
    const book = SHEET_ID ? SpreadsheetApp.openById(SHEET_ID) : SpreadsheetApp.getActiveSpreadsheet();
    const sheet = book.getSheets()[0];
    const last = sheet.getLastRow();
    const best = {};   // 기기ID -> [닉네임, 초]
    if (last >= 2) {
      const from = Math.max(2, last - RANK_LOOKBACK + 1);
      const mode = "주간" + week;
      sheet.getRange(from, 2, last - from + 1, 11).getValues().forEach(function (r) {   // B 기기ID ~ L 버틴 초
        if (String(r[5]) !== mode) return;   // G 모드
        const id = String(r[0]);
        const secs = Number(r[10]) || 0;
        if (!best[id] || secs > best[id][1]) best[id] = [String(r[1] || "이름 없음").slice(0, 12), secs];
        else if (r[1]) best[id][0] = String(r[1]).slice(0, 12);   // 닉네임은 나중 것
      });
    }
    board = Object.keys(best).map(function (id) { return best[id]; }).sort(function (a, b) { return b[1] - a[1]; });
    cache.put(key, JSON.stringify(board), 60);
  }
  let rank = 0;
  if (mine > 0) rank = board.filter(function (b) { return b[1] > mine; }).length + 1;
  const out = { ok: true, week: week, n: board.length, rank: rank,
    top: board.slice(0, RANK_TOP).map(function (b) { return { nick: b[0], secs: b[1] }; }) };
  return ContentService.createTextOutput(JSON.stringify(out)).setMimeType(ContentService.MimeType.JSON);
}
