# guard-body-edit.sh 의 판정부 — Bash 명령 문자열에서 이슈·MR 본문을 바꾸는 명령을 찾는다.
#
# 입력 : PreToolUse payload JSON (stdin)
# 출력 : 막을 명령이 있으면 `<대상>\t<안내 경로>` 한 줄. 없으면 아무것도 안 찍는다
#
# POSIX awk 만 쓴다 — python3·jq 없이 맥·리눅스·윈도우(Git Bash)에서 그대로 돈다.
# gawk 전용 기능(gensub·length(배열)·문자열 split(s, a, ""))을 쓰지 않는다.
#
# 명령 문자열 전체를 정규식으로 훑으면 커밋 메시지·echo 인자·heredoc 본문 안에 그 글자가 있기만 해도 막혔다(#20).
# 그래서 셸이 읽는 대로 명령을 나눠 **명령 자리의 첫 단어**만 본다:
#
#   1. heredoc 본문을 지운다 — 명령이 아니라 입력 데이터다
#   2. 따옴표를 풀며 낱말을 나누고 `;`·`&`·`|`·`(`·`)`·줄바꿈에서 명령을 끊는다
#   3. 명령마다 앞의 변수 대입(`FOO=1`)과 감싸는 명령(`sudo`·`env`·`command`·`timeout` …)을 건너뛰고 첫 단어를 본다
#   4. 다른 명령 문자열을 실행하는 자리는 그 안을 다시 판정한다 — `bash -c '…'`·`sh -c`·`eval …`·`$(…)`·백틱
#      나눠서 첫 단어만 보면 따옴표 안이 통째로 빠지므로, 이 자리를 안 보면 새 우회로가 된다

BEGIN {
  SENTINEL = "WTFLOW_BODY_REWRITE=1"   # 계약을 다 탄 재작성 — 붙은 그 명령 하나만 통과
  ROUTE_ISSUE = "/wtflow:issue --rewrite <N>"
  ROUTE_LOCAL = "/wtflow:issue --rewrite L<N>"
  ROUTE_MR = "/wtflow:mr --rewrite"
  MAX_DEPTH = 4
  SEP = "\034"                         # 명령 구분 자리 표시
  split("if then else elif fi do done while until ! { } time", tmp, " ")
  for (k in tmp) KEYWORD[tmp[k]] = 1
  # 뒤 낱말을 명령으로 실행하는 감싸는 명령 — 앞 플래그는 건너뛴다
  split("sudo env command exec nohup nice builtin xargs timeout caffeinate", tmp, " ")
  for (k in tmp) WRAPPER[tmp[k]] = 1
  split("bash sh zsh dash ksh", tmp, " ")
  for (k in tmp) SHELLS[tmp[k]] = 1
}

{ payload = payload $0 "\n" }

END {
  cmd = json_command(payload)
  if (cmd == "") exit 0
  hit = judge(cmd, 0)
  if (hit != "") print hit
}

# ── payload 에서 tool_input.command 꺼내기 ──────────────────────────────

function json_command(s,    n, i, c, depth, r, j, p1, p2, p, rest) {
  n = length(s); depth = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (c == "{" || c == "[") { depth++; JK[depth] = ""; continue }
    if (c == "}" || c == "]") { depth--; continue }
    if (c != "\"") continue
    # 문자열 — 다음 `"`·`\` 까지 건너뛴다
    i++; r = ""
    while (i <= n) {
      rest = substr(s, i)
      p1 = index(rest, "\""); p2 = index(rest, "\\")
      if (!p1) { i = n + 1; break }
      if (p2 && p2 < p1) { r = r substr(rest, 1, p2 + 1); i += p2 + 1; continue }
      r = r substr(rest, 1, p1 - 1); i += p1 - 1
      break
    }
    j = i + 1
    while (j <= n && index(" \t\r\n", substr(s, j, 1))) j++
    if (substr(s, j, 1) == ":") { JK[depth] = r; i = j; continue }      # 키
    if (depth == 2 && JK[1] == "tool_input" && JK[2] == "command") return json_unescape(r)
  }
  return ""
}

function json_unescape(r,    out, p, d, code) {
  out = ""
  while ((p = index(r, "\\")) > 0) {
    out = out substr(r, 1, p - 1)
    d = substr(r, p + 1, 1)
    if (d == "n") out = out "\n"
    else if (d == "t") out = out "\t"
    else if (d == "r") out = out "\r"
    else if (d == "b" || d == "f") out = out " "
    else if (d == "u") {
      code = hexval(substr(r, p + 2, 4))
      if (code == 10) out = out "\n"
      else if (code == 9) out = out "\t"
      else if (code >= 32 && code < 127) out = out sprintf("%c", code)
      else out = out "?"                  # ASCII 밖 글자는 판정에 쓰이지 않는다
      r = substr(r, p + 6); continue
    }
    else out = out d
    r = substr(r, p + 2)
  }
  return out r
}

function hexval(h,    v, i, c) {
  v = 0; h = tolower(h)
  for (i = 1; i <= length(h); i++) {
    c = index("0123456789abcdef", substr(h, i, 1))
    if (!c) return 63
    v = v * 16 + c - 1
  }
  return v
}

# ── 명령 나누기 ────────────────────────────────────────────────────────

# `<<X` 다음 줄부터 X 만 있는 줄까지를 지운다. `<<<`(here-string)은 heredoc 이 아니다
function strip_heredocs(cmd,    nl, lines, i, k, out, first, rest, prevc, before, w, nd, delim) {
  nl = split(cmd, lines, "\n")
  out = ""; first = 1; i = 1
  while (i <= nl) {
    out = out (first ? "" : "\n") lines[i]; first = 0
    nd = 0; rest = lines[i]; prevc = ""
    while (match(rest, /<<-?[ \t]*['"]?[A-Za-z0-9_.-]+/)) {
      before = (RSTART > 1) ? substr(rest, RSTART - 1, 1) : prevc
      if (before != "<") {
        w = substr(rest, RSTART, RLENGTH)
        sub(/^<<-?[ \t]*['"]?/, "", w)
        delim[++nd] = w
      }
      prevc = substr(rest, RSTART + RLENGTH - 1, 1)
      rest = substr(rest, RSTART + RLENGTH)
    }
    i++
    for (k = 1; k <= nd; k++) {
      while (i <= nl && trim(lines[i]) != delim[k]) i++
      i++                                 # 닫는 줄
    }
  }
  return out
}

function trim(s) { sub(/^[ \t\r]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }

# `$(…)`·백틱 안 문자열 — 큰따옴표 안에서도 실행되므로 따옴표와 상관없이 꺼낸다
function substitutions(cmd, found,    n, p, q, j, depth, c, rest, len) {
  n = 0; rest = cmd
  while ((p = index(rest, "$(")) > 0) {
    depth = 1; j = p + 2; len = length(rest)
    while (j <= len && depth > 0) {
      c = substr(rest, j, 1)
      if (c == "(") depth++
      else if (c == ")") depth--
      j++
    }
    found[++n] = substr(rest, p + 2, j - p - 3)
    rest = substr(rest, j)
  }
  rest = cmd
  while ((p = index(rest, "`")) > 0) {
    rest = substr(rest, p + 1)
    q = index(rest, "`")
    if (!q) break
    found[++n] = substr(rest, 1, q - 1)
    rest = substr(rest, q + 1)
  }
  return n
}

# 셸이 읽는 대로 낱말을 나눈다 — 따옴표를 풀고, 명령이 끊기는 자리에 SEP 를 넣는다
function tokenize(cmd, toks,    n, i, len, c, d, cur, has, q) {
  n = 0; cur = ""; has = 0; len = length(cmd); i = 1
  while (i <= len) {
    c = substr(cmd, i, 1)
    if (c == " " || c == "\t" || c == "\r") {
      if (has) { toks[++n] = cur; cur = ""; has = 0 }
      i++; continue
    }
    if (c == "\n" || c == ";" || c == "&" || c == "|" || c == "(" || c == ")") {
      if (has) { toks[++n] = cur; cur = ""; has = 0 }
      if (n == 0 || toks[n] != SEP) toks[++n] = SEP
      i++; continue
    }
    if (c == "#" && !has) {               # 낱말 첫머리의 # 부터 줄 끝까지는 주석
      while (i <= len && substr(cmd, i, 1) != "\n") i++
      continue
    }
    if (c == "'") {
      q = index(substr(cmd, i + 1), "'")
      if (!q) { cur = cur substr(cmd, i + 1); has = 1; break }   # 안 닫힘 — 끝까지 한 낱말
      cur = cur substr(cmd, i + 1, q - 1); has = 1; i += q + 1; continue
    }
    if (c == "\"") {
      has = 1; i++
      while (i <= len) {
        d = substr(cmd, i, 1)
        if (d == "\\" && i < len && index("\"\\$`", substr(cmd, i + 1, 1))) {
          cur = cur substr(cmd, i + 1, 1); i += 2; continue
        }
        if (d == "\"") break
        cur = cur d; i++
      }
      i++; continue
    }
    if (c == "\\" && i < len) {
      if (substr(cmd, i + 1, 1) != "\n") { cur = cur substr(cmd, i + 1, 1); has = 1 }   # \⏎ 는 줄 이음
      i += 2; continue
    }
    cur = cur c; has = 1; i++
  }
  if (has) toks[++n] = cur
  return n
}

# ── 판정 ───────────────────────────────────────────────────────────────

function judge(cmd, depth,    subs, ns, k, hit, toks, nt, argv, na) {
  if (depth > MAX_DEPTH || cmd ~ /^[ \t\r\n]*$/) return ""
  ns = substitutions(cmd, subs)
  for (k = 1; k <= ns; k++) {
    hit = judge(subs[k], depth + 1)
    if (hit != "") return hit
  }
  nt = tokenize(strip_heredocs(cmd), toks)
  na = 0
  for (k = 1; k <= nt + 1; k++) {
    if (k > nt || toks[k] == SEP) {
      if (na > 0) {
        hit = judge_command(argv, na, depth)
        if (hit != "") return hit
      }
      na = 0; continue
    }
    argv[++na] = toks[k]
  }
  return ""
}

function basename(s) { sub(/.*\//, "", s); sub(/\.exe$/, "", s); return s }

function is_assign(t) { return t ~ /^[A-Za-z_][A-Za-z0-9_]*=/ }

function judge_command(argv, na, depth,    i, t, b, word, k, rest) {
  i = 1
  while (i <= na) {
    t = argv[i]
    if (t == SENTINEL) return ""          # 센티넬이 붙은 이 명령 하나만 예외
    if (is_assign(t) || (t in KEYWORD)) { i++; continue }
    b = basename(t)
    if (b in WRAPPER) {
      i++
      while (i <= na && (argv[i] ~ /^-/ || is_assign(argv[i]) || (b == "timeout" && argv[i] ~ /^[0-9]/))) i++
      continue
    }
    break
  }
  if (i > na) return ""
  word = basename(argv[i])
  if (word in SHELLS) {
    for (k = i + 1; k <= na; k++)
      if (argv[k] == "-c") return (k < na) ? judge(argv[k + 1], depth + 1) : ""
  }
  if (word == "eval") {
    rest = ""
    for (k = i + 1; k <= na; k++) rest = rest (k > i + 1 ? " " : "") argv[k]
    return judge(rest, depth + 1)
  }
  return judge_argv(argv, i, na)
}

# 명령 하나(감싸는 명령·대입을 벗긴 뒤, argv[s] 가 첫 단어)의 판정 — 막을 대상이면 `<대상>\t<경로>`
function judge_argv(argv, s, na,    word, noun, verb, flags) {
  word = basename(argv[s])
  if (word == "wtflow-local-issue" && argv[s + 1] == "edit" && body_flag(argv, s + 2, na, " -F "))
    return "로컬 이슈\t" ROUTE_LOCAL
  # 본문 플래그 — gh 는 `--body`(-b)·`--body-file`(-F), glab·tea 는 `--description`(-d)
  if (word == "gh") flags = " -b -F --body --body-file "
  else if (word == "glab" || word == "tea") flags = " -d --description "
  else return ""
  if (na - s >= 2) {
    noun = argv[s + 1]; verb = argv[s + 2]
    if (verb == "edit" || verb == "update" || verb == "e") {
      if ((noun == "issue" || noun == "issues" || noun == "i") && body_flag(argv, s + 3, na, flags))
        return "이슈\t" ROUTE_ISSUE
      if ((noun == "pr" || noun == "pulls" || noun == "pull" || noun == "mr") && body_flag(argv, s + 3, na, flags))
        return "MR\t" ROUTE_MR
    }
  }
  if ((word == "gh" || word == "glab") && argv[s + 1] == "api") return judge_api(argv, s + 2, na)
  return ""
}

# 본문 플래그가 있나 — `--body x`·`--body=x`, 짧은 플래그는 붙여 쓴 `-Fb.md` 까지
function body_flag(argv, from, na, flags,    k, a, nf, fl, j, f) {
  nf = split(flags, fl, " ")
  for (k = from; k <= na; k++) {
    a = argv[k]
    if (a != "" && index(flags, " " a " ")) return 1
    for (j = 1; j <= nf; j++) {
      f = fl[j]
      if (substr(f, 1, 2) == "--") { if (substr(a, 1, length(f) + 1) == f "=") return 1 }
      else if (substr(a, 1, 2) == f && length(a) > 2) return 1
    }
  }
  return 0
}

# raw API 로 본문 필드를 쓰는 호출. 마일스톤 설명·댓글은 본문 쓰기가 아니다.
# `--input <파일>` 은 요청 본문을 통째로 파일에서 읽어 필드를 볼 수 없다 — 이슈·MR 엔드포인트면 본문 쓰기로 본다
function judge_api(argv, from, na,    k, a, nxt, writes) {
  writes = 0
  for (k = from; k <= na; k++) {
    a = argv[k]; nxt = (k < na) ? argv[k + 1] : ""
    if ((a == "-f" || a == "-F" || a == "--field" || a == "--raw-field") && nxt ~ /^(body|description)=/) writes = 1
    else if (a ~ /^--(raw-)?field=(body|description)=/) writes = 1    # --field=body=x
    else if (a ~ /^-[fF](body|description)=/) writes = 1              # -fbody=x
    else if (a == "--input" || a ~ /^--input=/) writes = 1
  }
  if (!writes) return ""
  for (k = from; k <= na; k++) {
    a = argv[k]
    if (index(a, "/") && a !~ /^-/ && a ~ /\/(comments|notes)(\/|\?|$)/) return ""
  }
  for (k = from; k <= na; k++) {
    a = argv[k]
    if (!index(a, "/") || a ~ /^-/) continue
    if (a ~ /\/(pulls|merge_requests)\//) return "MR\t" ROUTE_MR
    if (a ~ /\/issues\//) return "이슈\t" ROUTE_ISSUE
  }
  return ""
}
