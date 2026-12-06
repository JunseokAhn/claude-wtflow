#!/usr/bin/env bash
#
# issue-short-name.sh <N> — 이슈 제목을 세션 이름에 쓸 짧은 이름(공백 포함 20자 이내)으로 줄여 한 줄 찍는다.
#
# name-session.sh 가 `/wtflow:plan <N>` 입력 때 부른다(#115). 그 입력이 세션 이름을 바꿀 수 있는
# 마지막 자리다 — 뒤이은 plan 질문에 답하는 것은 입력이 아니라 훅이 안 돈다. 그래서 plan 을 기다리지 않고
# 여기서 제목을 조회해 줄인다.
#
#   1. 제목 조회 — L<N> 이면 로컬 이슈 파일, 정수면 origin 주소로 GitHub(gh)·GitLab(glab)
#   2. 요약 — 작은 모델(claude -p --model haiku)에 줄이게 한다. 사용자 설정·플러그인·MCP 를 안 싣는다
#      (--setting-sources "" · --strict-mcp-config) — 실으면 다른 플러그인의 시작 훅까지 돌아 10초 가까이 걸렸다
#   3. 요약이 실패하거나 20자를 넘으면 제목에서 prefix 를 떼고 낱말 단위로 20자까지 자른다
#
# 제목을 못 읽으면 아무것도 찍지 않고 1 로 끝난다. stdout 은 이름 한 줄뿐이다.
set -u

num=${1#\#}
[ -n "$num" ] || exit 1
here=$(cd "$(dirname "$0")" && pwd)

# 한글을 글자 단위로 세려면 UTF-8 로캘이 필요하다 — 없으면 바이트로 세어 더 짧게 잘릴 뿐이다
for loc in C.UTF-8 en_US.UTF-8; do
  if LC_ALL=$loc true 2>/dev/null && [ "$(LC_ALL=$loc bash -c 'x=가; echo ${#x}')" = 1 ]; then
    export LC_ALL=$loc; break
  fi
done

title=''
case $num in
  L[0-9]*)
    title=$("$here/../../scripts/wtflow-local-issue" view "$num" --title 2>/dev/null | head -n 1)
    ;;
  *[!0-9]*) exit 1 ;;
  *)
    url=$(git remote get-url origin 2>/dev/null) || exit 1
    case $url in
      *github.com*)
        title=$(gh issue view "$num" --json title -q .title 2>/dev/null | head -n 1)
        ;;
      *gitlab*)
        json=$(glab issue view "$num" -F json 2>/dev/null) || exit 1
        title=$(printf '%s' "$json" | LC_ALL=C awk -v path=title -f "$here/json.awk" -f "$here/json-get.awk" 2>/dev/null)
        ;;
    esac
    ;;
esac
[ -n "$title" ] || exit 1

# 제목 앞 conventional prefix — `fix(issue): ` · `feat!: ` · `chore: `
bare=$(printf '%s' "$title" | sed -E 's/^[A-Za-z]+(\([^)]*\))?!?:[[:space:]]*//')

fits() { [ -n "$1" ] && [ "${#1}" -le 20 ]; }

name=''
if [ -z "${WTFLOW_NO_SUMMARY:-}" ] && command -v claude >/dev/null 2>&1; then
  prompt="이슈 제목을 세션 이름으로 쓸 짧은 한국어 명사구로 줄여라.
- 공백 포함 20자 이내
- 제목 앞의 conventional prefix(fix(scope): 등)와 이슈 번호는 뺀다
- 무엇에 대한 작업인지 알 수 있게 대상 명사를 남긴다
- 설명·따옴표 없이 이름 한 줄만 답한다

예
제목: feat(session): 작업 세션 이름을 이슈 번호와 제목으로 자동 지정
이름: 세션 이름 자동 지정
제목: fix(hooks): 이슈 없는 MR 차단 훅도 jq·python3 없이 동작하도록 전환
이름: MR 차단 훅 의존성 제거

제목: $title
이름:"
  # 저장소 밖에서 띄운다 — 이 저장소의 CLAUDE.md·설정을 싣지 않게.
  # WTFLOW_NAMING 은 혹시 훅이 실려도 이 훅이 다시 요약을 부르지 않게 하는 표시다
  name=$(cd "${TMPDIR:-/tmp}" && printf '%s' "$prompt" | WTFLOW_NAMING=1 claude -p --model haiku \
    --no-session-persistence --setting-sources "" --strict-mcp-config --tools "" 2>>"${WTFLOW_NAMING_LOG:-/dev/null}" |
    tr -d '\r' | sed -e '/^[[:space:]]*$/d' | head -n 1)
  name=$(printf '%s' "$name" | sed -E -e 's/^[[:space:]]*이름[[:space:]]*:[[:space:]]*//' \
    -e 's/^["'"'"'`「]+//' -e 's/["'"'"'`」]+$//' -e 's/[[:space:]]+$//')
fi

# 요약이 안 맞으면 낱말 단위로 자른다 — 첫 낱말부터 20자를 넘으면 글자로 자른다
if ! fits "$name"; then
  name=''
  set -f                                   # 제목의 `*` 가 파일 이름으로 펼쳐지지 않게
  for w in $bare; do
    if [ -z "$name" ]; then cand=$w; else cand="$name $w"; fi
    fits "$cand" || break
    name=$cand
  done
  [ -n "$name" ] || name=${bare:0:20}
fi

[ -n "$name" ] || exit 1
printf '%s\n' "$name"
