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
# 예외는 하나이고, 명령 앞에 센티넬을 붙여 스스로를 밝힌다 — 훅은 명령 문자열만 보므로,
# 호출자가 밝히는 것 말고 구별할 방법이 없다. 스킬을 거친 호출인지 아닌지는 명령 형태로
# 판정할 수 없기 때문이다.
#
#   WTFLOW_BODY_REWRITE=1   wtflow:issue·wtflow:mr 의 `## 재작성 모드` 가 계약을 전부 통과한 뒤
#                           내는 마지막 쓰기. 이게 없으면 훅이 안내하는 경로가 훅 자신에게 막힌다.
#
# 체크박스 한 줄 켜기는 센티넬이 아니라 scripts/wtflow-issue-check 로 한다 — 본문 쓰기가 그 스크립트 안에 있어
# 이 훅에 걸리지 않고, 「한 줄만 바뀐다」 를 스크립트 코드가 보장한다. 예전 체크박스 센티넬(WTFLOW_CHECKBOX_SYNC=1)은
# 본문 전체 수정에 붙여도 구별되지 않아 없앴다(#20) — 붙여도 이제 예외가 아니다.
#
# 로컬 이슈(#L<N>)도 같다 — 본문은 `wtflow-local-issue edit <L<N>> -F <파일>` 로만 바뀐다.
# 로컬 MR(.claude/mrs/L<N>.md)도 같다 — `wtflow-local-mr edit <L<N>> -F <파일>`.
# 파일을 Edit 도구로 직접 고치는 길은 이 훅이 못 본다(matcher 가 Bash) — 그래서 host-adapter 가 그 길을 금지한다.
#
# 판정 못 하면 통과시킨다(fail-open). 훅이 못 읽는 payload 때문에 작업이 서는 것이,
# 막지 못한 본문 수정 하나보다 나쁘다.
#
# 판정은 guard-body-edit.awk 가 한다 — 명령을 셸 문법으로 나눠 명령 자리의 첫 단어만 본다.
# 문자열 전체를 정규식으로 훑으면 커밋 메시지·echo·heredoc 본문 안의 글자까지 막혔다(#20).
# 센티넬은 붙은 그 명령 하나에만 걸린다 — `WTFLOW_BODY_REWRITE=1 gh issue edit … && gh pr edit <N> --body …` 의
# 뒤쪽 MR 본문 수정은 예외가 아니다. POSIX awk 만 쓴다 — python3·jq 없이 맥·리눅스·윈도우(Git Bash)에서 돈다.
set -u

SENTINEL_REWRITE='WTFLOW_BODY_REWRITE=1'

command -v awk >/dev/null 2>&1 || exit 0
dir=$(dirname "$0")
hit=$(LC_ALL=C awk -f "$dir/lib/json.awk" -f "$dir/guard-body-edit.awk" 2>/dev/null) || exit 0
[ -n "$hit" ] || exit 0
target=${hit%%$'\t'*}
route=${hit#*$'\t'}

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s 본문을 스킬 밖에서 고치려 했습니다. 재작성에는 지켜야 할 계약이 있습니다 — 저장소 템플릿 준수, 절·줄 수 변화 미리보기, 사용자 확인. 직접 호출하면 그게 전부 통과됩니다.\\n\\n%s 를 대신 쓰세요.\\n\\n이미 그 재작성 모드를 타고 계약(정리 문서 재수집·상한 재검사·사용자 확인)을 전부 통과한 마지막 쓰기라면 prefix 가 빠진 것입니다 — 명령 앞에 %s 를 붙이세요. 계약을 건너뛰고 붙이면 예외가 그대로 우회로가 됩니다.\\n\\n체크박스 한 줄 켜기(wtflow:step 체크박스 동기화·wtflow:merge --close)라면 이슈 수정 명령 대신 scripts/wtflow-issue-check <N> <k> 를 부르세요 — 센티넬로는 통과하지 않습니다."}}\n' \
  "$target" "$route" "$SENTINEL_REWRITE"
exit 0
