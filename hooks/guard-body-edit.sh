#!/usr/bin/env bash
#
# PreToolUse(Bash) — 이슈·MR 본문을 스킬 밖에서 고치는 호출을 막는다.
#
# 본문 재작성에는 지켜야 할 계약이 있다(저장소 템플릿 준수, 미리보기 + 확인, 분량 상한).
# 그 계약은 wtflow:issue `## 재작성 모드` 와 wtflow:mr `## 재작성 모드` 안에만 있으므로,
# `glab issue update -d` 를 직접 부르면 계약이 통째로 통과된다. 실제로 그렇게 새어나갔고,
# 4개 절 12줄이던 이슈가 확인 없이 7개 절 29줄이 된 사고가 있었다.
# raw API(`gh api`·`glab api` 의 body·description 필드)도 같다 — CLI 만 막으면 그 길로 새어 나가
# 재작성 뒤의 작업 중 세션 알림까지 빠진다(#100).
#
# 예외는 둘이고, 둘 다 명령 앞에 센티넬을 붙여 스스로를 밝힌다 — 훅은 명령 문자열만 보므로,
# 호출자가 밝히는 것 말고 구별할 방법이 없다. 스킬을 거친 호출인지 아닌지는 명령 형태로
# 판정할 수 없기 때문이다.
#
#   WTFLOW_CHECKBOX_SYNC=1  wtflow:step 의 체크박스 동기화·wtflow:merge --close 의 작업 항목 켜기. 본문을 다시 쓰는 게 아니라
#                           `- [ ]` 한 줄을 켜는 것이라 계약을 탈 이유가 없다.
#   WTFLOW_BODY_REWRITE=1   wtflow:issue·wtflow:mr 의 `## 재작성 모드` 가 계약을 전부 통과한 뒤
#                           내는 마지막 쓰기. 이게 없으면 훅이 안내하는 경로가 훅 자신에게 막힌다.
#
# 둘을 한 값으로 합치지 않는다 — 체크박스 예외의 "한 줄만 바꾼다" 는 좁은 계약이
# 본문 전체 재작성까지 덮어버린다.
#
# 로컬 이슈(#L<N>)도 같다 — 본문은 `wtflow-local-issue edit <L<N>> -F <파일>` 로만 바뀐다.
# 로컬 MR(.claude/mrs/L<N>.md)도 같다 — `wtflow-local-mr edit <L<N>> -F <파일>`.
# 파일을 Edit 도구로 직접 고치는 길은 이 훅이 못 본다(matcher 가 Bash) — 그래서 host-adapter 가 그 길을 금지한다.
#
# 판정 못 하면 통과시킨다(fail-open). 훅이 못 읽는 payload 때문에 작업이 서는 것이,
# 막지 못한 본문 수정 하나보다 나쁘다.
set -u

SENTINEL_CHECKBOX='WTFLOW_CHECKBOX_SYNC=1'
SENTINEL_REWRITE='WTFLOW_BODY_REWRITE=1'

payload=$(cat)

# command 추출 — 문자열 이스케이프가 섞이므로 손 파싱하지 않는다.
if command -v jq >/dev/null 2>&1; then
  cmd=$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
elif command -v python3 >/dev/null 2>&1; then
  cmd=$(printf '%s' "$payload" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("tool_input",{}).get("command",""))
except Exception: pass' 2>/dev/null) || exit 0
else
  exit 0                                   # 파서 없음 → fail-open
fi

[ -n "$cmd" ] || exit 0

# 예외 — 스킬이 센티넬로 스스로를 밝힌 호출. 센티넬은 바로 뒤 명령 하나에만 붙는다 —
# 그 명령을 다음 `;`·`&`·`|` 까지 지우고, 남은 줄을 아래에서 센티넬 없는 호출과 똑같이 판정한다.
# 줄 어디에든 센티넬이 있으면 통째로 통과시키면 `WTFLOW_CHECKBOX_SYNC=1 gh issue edit … && gh pr edit <N> --body …`
# 의 뒤쪽 MR 본문 수정까지 예외가 된다.
#   WTFLOW_CHECKBOX_SYNC=1  wtflow:step 체크박스 동기화
#   WTFLOW_BODY_REWRITE=1   wtflow:issue·wtflow:mr 재작성 모드
cmd=$(printf '%s' "$cmd" \
  | sed -E "s/(^|[;&|[:space:]])($SENTINEL_CHECKBOX|$SENTINEL_REWRITE)[[:space:]][^;&|]*/\\1/g")

# 본문 플래그는 수정 명령 자신에게 붙은 것만 본다 — 명령 뒤에서 `;`·`&`·`|` 를 만나기 전까지(줄바꿈은 grep 이 줄 단위라 저절로 끊긴다).
# 명령 줄 전체에서 찾으면 `git worktree add … -b <브랜치> && gh issue edit <N> --add-assignee @me` 처럼
# 체인 속 다른 명령의 `-b`·`-d`·`-F` 까지 본문 수정으로 읽어, 본문을 안 바꾸는 호출이 막혔다.
# 플래그가 없으면 본문 수정이 아니다 (제목·라벨·담당자만 바꾸는 호출은 통과)
own='([[:space:]][^;&|]*)?[[:space:]]'
host_flag='(-d|-b|--description|--body|--body-file)([[:space:]]|=)'

# 어느 표면인가 — 안내할 스킬 경로가 갈린다. 로컬 이슈(#L<N>)는 본문 플래그가 `-F` 다
if printf '%s' "$cmd" | grep -Eq '(^|[[:space:]/])wtflow-local-issue[[:space:]]+edit'"$own"'-F([[:space:]]|$)'; then
  target='로컬 이슈'
  route='/wtflow:issue --rewrite L<N>'
elif printf '%s' "$cmd" | grep -Eq '(^|[[:space:]/])wtflow-local-mr[[:space:]]+edit'"$own"'-F([[:space:]]|$)'; then
  target='로컬 MR'
  route='/wtflow:mr --rewrite'
elif printf '%s' "$cmd" | grep -Eq '(^|[[:space:]])(glab[[:space:]]+issue[[:space:]]+update|gh[[:space:]]+issue[[:space:]]+edit)'"$own$host_flag"; then
  target='이슈'
  route='/wtflow:issue --rewrite <N>'
elif printf '%s' "$cmd" | grep -Eq '(^|[[:space:]])(glab[[:space:]]+mr[[:space:]]+update|gh[[:space:]]+pr[[:space:]]+edit)'"$own$host_flag"; then
  target='MR'
  route='/wtflow:mr --rewrite'
else
  # raw API — `gh api`·`glab api` 로 본문 필드를 쓰는 호출. CLI 만 막으면 여기로 새어 나가 알림·확인이 통째로 빠진다.
  # 본문 필드(body·description)를 쓰는 이슈·MR 엔드포인트만 본다 — 마일스톤 설명(`milestones/…  -F description=`)과
  # 댓글(`…/comments`·`…/notes` 의 `-f body=`)은 본문 쓰기가 아니라 통과시킨다
  api_field='(-f|-F|--field|--raw-field)[[:space:]]+(body|description)='
  target=''
  while IFS= read -r seg; do
    [ -n "$seg" ] || continue
    printf '%s' "$seg" | grep -Eq "$api_field" || continue
    printf '%s' "$seg" | grep -Eq '/(comments|notes)([[:space:]/?"'"'"']|$)' && continue
    if printf '%s' "$seg" | grep -Eq '/(pulls|merge_requests)/'; then
      target='MR'; route='/wtflow:mr --rewrite'; break
    elif printf '%s' "$seg" | grep -Eq '/issues/'; then
      target='이슈'; route='/wtflow:issue --rewrite <N>'; break
    fi
  done <<EOF
$(printf '%s' "$cmd" | grep -oE '(^|[[:space:]])(gh|glab)[[:space:]]+api[^;&|]*')
EOF
  [ -n "$target" ] || exit 0
fi

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s 본문을 스킬 밖에서 고치려 했습니다. 재작성에는 지켜야 할 계약이 있습니다 — 저장소 템플릿 준수, 절·줄 수 변화 미리보기, 사용자 확인. 직접 호출하면 그게 전부 통과됩니다.\\n\\n%s 를 대신 쓰세요.\\n\\n이미 그 재작성 모드를 타고 계약(정리 문서 재수집·상한 재검사·사용자 확인)을 전부 통과한 마지막 쓰기라면 prefix 가 빠진 것입니다 — 명령 앞에 %s 를 붙이세요. 계약을 건너뛰고 붙이면 예외가 그대로 우회로가 됩니다.\\n\\n체크박스 동기화(`- [ ]` 한 줄만 켜는 wtflow:step — /wtflow:next 도 그 경로를 탄다)라면 %s 를 붙이세요."}}\n' \
  "$target" "$route" "$SENTINEL_REWRITE" "$SENTINEL_CHECKBOX"
exit 0
