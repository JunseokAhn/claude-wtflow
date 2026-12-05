# 훅 공용 — JSON 에서 점 경로(`a.b`) 의 문자열 값 하나를 꺼낸다. POSIX awk 함수만 둔다(본체 없음).
#
# jq·python3 없이 맥·리눅스·윈도우(Git Bash)에서 돌게 하려고 둔다(#20). 다른 awk 파일과 함께 `-f` 로 싣는다:
#   LC_ALL=C awk -f hooks/lib/json.awk -f <본체.awk>
# LC_ALL=C 로 바이트 단위로 돌린다 — 한글 바이트를 글자로 다시 해석하지 않고 그대로 옮긴다.
#
#   json_get(s, path)  s 에서 path 의 값이 문자열이면 이스케이프를 푼 값, 아니면(없음·숫자·객체) 빈 문자열

function json_get(s, path,    want, nw, n, i, c, depth, key, r, j, p1, p2, rest, d, ok) {
  nw = split(path, want, ".")
  n = length(s); depth = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "{" || c == "[") { depth++; key[depth] = ""; continue }
    if (c == "}" || c == "]") { depth--; continue }
    if (c != "\"") continue
    # 문자열 — 다음 `"` 까지, `\` 뒤 한 글자는 건너뛴다
    i++; r = ""
    while (i <= n) {
      rest = substr(s, i); p1 = index(rest, "\""); p2 = index(rest, "\\")
      if (!p1) return ""
      if (p2 && p2 < p1) { r = r substr(rest, 1, p2 + 1); i += p2 + 1; continue }
      r = r substr(rest, 1, p1 - 1); i += p1 - 1; break
    }
    j = i + 1
    while (j <= n && index(" \t\r\n", substr(s, j, 1))) j++
    if (substr(s, j, 1) == ":") { key[depth] = r; i = j; continue }       # 키
    if (depth != nw) continue
    ok = 1
    for (d = 1; d <= nw; d++) if (key[d] != want[d]) { ok = 0; break }
    if (ok) return json_unescape(r)
  }
  return ""
}

# \uXXXX 는 UTF-8 바이트로 되살린다(서로게이트 쌍 포함)
function json_unescape(r,    out, p, d, cp, lo) {
  out = ""
  while ((p = index(r, "\\")) > 0) {
    out = out substr(r, 1, p - 1); d = substr(r, p + 1, 1)
    if (d == "u") {
      cp = json_hex(substr(r, p + 2, 4)); r = substr(r, p + 6)
      if (cp >= 55296 && cp < 56320 && substr(r, 1, 2) == "\\u") {
        lo = json_hex(substr(r, 3, 4)); r = substr(r, 7)
        cp = 65536 + (cp - 55296) * 1024 + (lo - 56320)
      }
      out = out json_utf8(cp); continue
    }
    if (d == "n") out = out "\n"
    else if (d == "t") out = out "\t"
    else if (d == "r") out = out "\r"
    else if (d == "b") out = out "\b"
    else if (d == "f") out = out "\f"
    else out = out d
    r = substr(r, p + 2)
  }
  return out r
}

function json_hex(h,    v, i) {
  v = 0; h = tolower(h)
  for (i = 1; i <= 4; i++) v = v * 16 + index("0123456789abcdef", substr(h, i, 1)) - 1
  return v
}

function json_utf8(cp) {
  if (cp < 128) return sprintf("%c", cp)
  if (cp < 2048) return sprintf("%c%c", 192 + int(cp / 64), 128 + cp % 64)
  if (cp < 65536) return sprintf("%c%c%c", 224 + int(cp / 4096), 128 + int(cp / 64) % 64, 128 + cp % 64)
  return sprintf("%c%c%c%c", 240 + int(cp / 262144), 128 + int(cp / 4096) % 64, 128 + int(cp / 64) % 64, 128 + cp % 64)
}
