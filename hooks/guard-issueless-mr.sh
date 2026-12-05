#!/usr/bin/env bash
#
# PreToolUse(Bash) — 연결된 이슈가 없는 브랜치에서 MR 생성 명령을 직접 부르면 막고 이슈 역작성을 안내한다(#93).
#
# 이슈도 plan 도 없이 쌓은 커밋이 MR 로 올라가면 완료 조건·의도 재확인을 거치지 않은 채 리뷰로 넘어간다.
# /wtflow:mr 은 스스로 묻지만(그 스킬의 `## 이슈 없는 작업`), gh pr create·glab mr create·tea pr create 를
# 직접 부르면 그 질문이 통째로 빠진다. 이 훅이 그 길을 같은 질문으로 돌린다.
#
# 팀 정책상 이슈 없는 MR 도 허용한다 — 막는 것은 묻지 않고 올리는 것뿐이다. 물어서 「그대로 올림」 을 받았으면
# 명령 앞에 센티넬을 붙여 스스로를 밝힌다. 훅은 명령 문자열만 보므로 물었는지를 스스로 알 수 없다.
#
#   WTFLOW_ISSUELESS_MR=1   이슈 없이 올리기로 사용자가 정한 MR 생성. 바로 뒤 명령 하나에만 붙는다
#
# 이슈 연결 판정 — 소스 브랜치(-H/--head · -s/--source-branch, 없으면 지금 브랜치)에서
#   -NNN·-squash 를 뗀 이름에 /#<N>- 또는 /#L<N>- 가 있으면 연결됨
#   develop·main·master 는 릴리스 MR 이라 통과
#
# 소스 브랜치를 알 수 없으면(detached HEAD 등) 막는다 — 모르는 브랜치를 이슈가 있다고 볼 근거가 없다.
# 명령 자체를 못 읽으면(파서 없음) 통과시킨다 — MR 생성인지조차 모르는 호출까지 막지 않는다.
set -u

SENTINEL='WTFLOW_ISSUELESS_MR=1'

payload=$(cat)

if command -v jq >/dev/null 2>&1; then
  cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
  cwd=$(printf '%s' "$payload" | jq -r '.cwd // empty' 2>/dev/null)
elif command -v python3 >/dev/null 2>&1; then
  cmd=$(printf '%s' "$payload" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("tool_input",{}).get("command",""))
except Exception: pass' 2>/dev/null) || exit 0
  cwd=$(printf '%s' "$payload" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("cwd",""))
except Exception: pass' 2>/dev/null)
else
  exit 0
fi

[ -n "$cmd" ] || exit 0

# 센티넬이 붙은 명령은 다음 `;`·`&`·`|` 까지 지운다 — 체인 속 다른 생성 명령은 그대로 판정한다
cmd=$(printf '%s' "$cmd" | sed -E "s/(^|[;&|[:space:]])$SENTINEL[[:space:]][^;&|]*/\\1/g")

# MR 생성 명령 하나씩 — 명령 뒤 `;`·`&`·`|` 를 만나기 전까지가 그 명령의 인자다
segs=$(printf '%s' "$cmd" | grep -oE '(^|[[:space:]])(gh[[:space:]]+pr|glab[[:space:]]+mr|tea[[:space:]]+(pr|pulls))[[:space:]]+create([[:space:]][^;&|]*)?')
[ -n "$segs" ] || exit 0

current=''
if [ -n "${cwd:-}" ] && [ -d "$cwd" ]; then
  current=$(cd "$cwd" && git symbolic-ref --quiet --short HEAD 2>/dev/null)
else
  current=$(git symbolic-ref --quiet --short HEAD 2>/dev/null)
fi

# 이슈가 연결됐거나 릴리스 MR 이면 0
linked() {
  local acc
  acc=$(printf '%s' "$1" | sed -E 's/-([0-9]{3}|squash)$//')
  case "$acc" in develop|main|master) return 0 ;; esac
  printf '%s' "$acc" | grep -Eq '^[^/]+/#L?[0-9]+-.'
}

blocked=''
while IFS= read -r seg; do
  [ -n "$seg" ] || continue
  # -H/--head (gh·tea) · -s/--source-branch (glab) — `=` 꼴과 따옴표도 받는다
  src=$(printf '%s' "$seg" | sed -nE "s/.*[[:space:]](-H|--head|-s|--source-branch)(=|[[:space:]]+)(\"[^\"]*\"|'[^']*'|[^[:space:]]+).*/\\3/p" | head -n 1)
  src=${src#\"}; src=${src%\"}; src=${src#\'}; src=${src%\'}
  src=${src##*:}                            # gh 의 <owner>:<branch>
  [ -n "$src" ] || src=$current
  if [ -z "$src" ]; then                    # detached 등 소스 브랜치를 모름 → 막고 밝히게 한다
    blocked='(알 수 없음 — detached HEAD 등)'
    break
  fi
  linked "$src" && continue
  blocked=$src
  break
done <<EOF
$segs
EOF

[ -n "$blocked" ] || exit 0

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"연결된 이슈가 없는 브랜치(%s)에서 MR 을 만들려 했습니다. 이슈 없이 올리면 완료 조건·의도 재확인을 거치지 않은 채 리뷰로 넘어갑니다.\\n\\n먼저 AskUserQuestion 으로 사용자에게 물으세요 — 보기 : 이슈 역작성 — 호스트 (추천) · 이슈 역작성 — 로컬 · 그대로 올림.\\n- 역작성 : /wtflow:issue --from-commits '"'"'%s'"'"' (로컬이면 --local) — 커밋으로 이슈를 만들고 브랜치를 <prefix>/#<N>-<slug> 로 바꿉니다. 그 뒤 /wtflow:mr 로 올리세요\\n- 그대로 올림 : 같은 명령 앞에 %s 를 붙여 다시 실행하세요. 묻지 않고 붙이면 예외가 그대로 우회로가 됩니다\\n- 소스 브랜치를 알 수 없었다면 : -H/--head(gh·tea)·-s(glab) 로 소스 브랜치를 밝혀 다시 실행하세요\\n\\nMR 은 /wtflow:mr 로 올리면 이 질문까지 스킬이 합니다."}}\n' \
  "$blocked" "$blocked" "$SENTINEL"
exit 0
