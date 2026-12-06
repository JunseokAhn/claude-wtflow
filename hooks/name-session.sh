#!/usr/bin/env bash
#
# UserPromptSubmit — 작업 브랜치(accumulator)에 선 세션에 이슈 번호·작업 이름을 세션 이름으로 붙인다.
#
# 세션이 이름 없이 떠서 프롬프트 칸과 /resume 목록에서 어느 작업인지 구분이 안 됐다(#63).
# 모델이 세션 이름을 바꿀 도구는 없고, 훅 출력의 `sessionTitle` 만 받는다(UserPromptSubmit·SessionStart).
# 디렉토리 이동 훅(CwdChanged)은 받지 않는다 — 그래서 `/wtflow:plan <N>` 을 입력하는 그 순간에
# 이슈 제목을 줄인 이름을 붙인다(#115). 브랜치가 아직 없어도 붙는다.
#
# 이름 꼴
#   이슈 작업   <prefix>/#<N>         →  #<N>-<짧은 이름>    (로컬 이슈 #L<N> 도 같은 꼴)
#               예전 꼴 <prefix>/#<N>-<slug> 도 같다
#   <짧은 이름> 은 /wtflow:plan 이 브랜치 메모 `branch.<accumulator>.wtflowTitle` 에 적어 둔 한글 이름.
#   없으면(이 기능 전에 만든 브랜치 등) slug 를, slug 도 없으면 prefix 를 쓴다(#83-feat).
#   전용 칸을 쓰는 이유 — 표준 칸 `description` 은 format-patch·request-pull 도 읽어 이미 쓰는 사람과 겹친다.
#
# 덮어쓰는 이름은 둘뿐이다 — 비어 있거나, 위 꼴(`#<숫자>-`)로 시작하는 것.
# 사용자가 /rename · claude -n 으로 정한 이름은 건드리지 않는다. 이 훅은 입력마다 돌므로,
# 덮어쓰면 사용자가 바꾼 이름이 다음 입력에서 되돌아간다.
#
# 이름은 그 워크트리에 **들어온** 세션에만 붙인다 — `cd` 로 들르기만 한 세션은 건드리지 않는다(#84).
# 훅의 cwd 는 셸 cwd 를 따라가서, 다른 일을 하던 세션이 확인차 `cd` 만 해도 이름이 덮였다.
# 들어온 세션은 둘 중 하나다(둘 다 세션 기록 transcript 에서 읽는다):
#   - EnterWorktree 로 들어옴 — 마지막 `worktree-state` 줄의 worktreePath 가 지금 워크트리
#   - 그 워크트리에서 처음 띄움 — 기록에 처음 남은 cwd 가 지금 워크트리 안
# 기록을 못 읽으면(첫 입력이라 아직 없음 등) 예전처럼 이름을 붙인다.
#
# 판정 못 하면 아무것도 내지 않는다(fail-open). UserPromptSubmit 의 stdout 은 모델 컨텍스트에
# 실리므로 JSON 한 줄 말고는 찍지 않는다.
set -u

payload=$(cat)

# JSON 에서 점 경로(`a.b`) 값 하나를 꺼낸다 — 문자열 이스케이프가 섞이므로 손 파싱하지 않는다.
# jq·python3 없이 POSIX awk 로 읽는다(맥·리눅스·윈도우 Git Bash 공통 — hooks/lib/json.awk)
command -v awk >/dev/null 2>&1 || exit 0   # awk 없음 → fail-open
lib=$(cd "$(dirname "$0")/lib" && pwd) || exit 0   # 절대경로 — 아래에서 cwd 로 옮겨 가도 같은 곳을 가리키게
jget() { printf '%s' "$1" | LC_ALL=C awk -v path="$2" -f "$lib/json.awk" -f "$lib/json-get.awk" 2>/dev/null; }

# 물리 경로로 맞춘다 — /tmp 와 /private/tmp 처럼 같은 곳을 다르게 적은 경로를 같게 본다
phys() { (cd "$1" 2>/dev/null && pwd -P); }

cwd=$(jget "$payload" cwd) || exit 0
current=$(jget "$payload" session_title) || exit 0
transcript=$(jget "$payload" transcript_path) || exit 0

[ -n "$cwd" ] && [ -d "$cwd" ] || exit 0
cd "$cwd" 2>/dev/null || exit 0

[ -z "${WTFLOW_NAMING:-}" ] || exit 0      # 짧은 이름을 만드는 요약 호출 안 — 다시 들어가지 않는다

# JSON 문자열로 옮긴다 — 이름은 한 줄이라 `\`·`"` 만 이스케이프하고 제어문자는 뗀다
jstr() { printf '%s' "$1" | tr -d '\000-\037' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# `/wtflow:plan <N>` 입력 — 이 입력에서 바로 이름을 붙인다(#115).
# plan 은 이 뒤로 셋업·설계·완료 조건 질문을 잇는데, 질문에 답하는 것은 입력이 아니라 이 훅이 안 돈다.
# 다음 입력까지 이름이 비어 있으면 그동안 이슈 본문이 바뀌어도 이름(`#<N>-`)으로 고르는 알림 대상에서 빠졌다.
# 짧은 이름은 이슈 제목을 줄여 만들고(lib/issue-short-name.sh), 같은 값을 모델에게도 넘겨
# plan 이 셋업 확인에서 그대로 쓰게 한다 — plan 뒤에 이름이 다시 바뀌지 않는다.
prompt=$(jget "$payload" prompt)
if [[ $prompt =~ ^[[:space:]]*/wtflow:plan[[:space:]]+#?(L?[0-9]+)([[:space:]]|$) ]]; then
  pnum=${BASH_REMATCH[1]}
  case "$current" in
    "#${pnum}-"*) exit 0 ;;                # 이미 이 이슈 이름 — 재플랜이면 정해 둔 짧은 이름을 지킨다
  esac
  if [ -n "$current" ]; then
    [[ $current =~ ^#L?[0-9]+- ]] || exit 0  # 사용자가 정한 이름은 그대로
  fi
  short=$("$lib/issue-short-name.sh" "$pnum" 2>/dev/null | head -n 1)
  [ -n "$short" ] || exit 0                # 제목을 못 읽음 → 예전처럼 다음 입력에서 붙는다
  ctx="wtflow: 세션 이름을 #${pnum}-${short} 로 붙였다. /wtflow:plan 계약 3 의 세션 짧은 이름은 이 값(${short})을 그대로 쓴다."
  printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","sessionTitle":"%s","additionalContext":"%s"}}\n' \
    "$(jstr "#${pnum}-${short}")" "$(jstr "$ctx")"
  exit 0
fi

branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || exit 0

# accumulator 만 — mirror(-NNN)·스쿼시(-squash)는 같은 prefix 를 쓰므로 꼬리로 거른다
case "$branch" in
  *-[0-9][0-9][0-9]|*-squash) exit 0 ;;
esac

rest=${branch#*/}                          # prefix/ 를 뗀 나머지
[ "$rest" != "$branch" ] || exit 0         # prefix 없는 브랜치(main·develop 등)

case "$rest" in
  \#[0-9]*|\#L[0-9]*)                       # 호스트 이슈 #<N> · 로컬 이슈 #L<N> — slug 는 없을 수 있다
    num=${rest#\#}; num=${num%%-*}
    case "${num#L}" in *[!0-9]*|'') exit 0 ;; esac   # #83abc 처럼 번호 뒤가 `-` 가 아니면 작업 브랜치 아님
    slug=''
    [ "$rest" = "#$num" ] || slug=${rest#\#"$num"-}
    head="#${num}-"
    ;;
  *) exit 0 ;;                             # 작업 브랜치 아님
esac

short=$(git config --get "branch.${branch}.wtflowTitle" 2>/dev/null | head -n 1)
[ -n "$short" ] || short=$slug
# slug 도 없으면(`feat/#83`) prefix 를 쓴다 — `#83` 만 붙이면 아래 덮어쓰기 판정(`#<숫자>-`)과
# 세션을 이름으로 고르는 이슈 변경 알림·note 잠금이 그 이름을 이 훅이 붙인 것으로 못 알아본다
[ -n "$short" ] || short=${branch%%/*}
title="${head}${short}"

# 이 워크트리에 들어온 세션인가 — `cd` 로 들르기만 한 세션이면 이름을 붙이지 않는다
if [ -n "$transcript" ] && [ -r "$transcript" ]; then
  top=$(phys "$(git rev-parse --show-toplevel 2>/dev/null)") || exit 0
  [ -n "$top" ] || exit 0

  state=$(grep '"type":"worktree-state"' "$transcript" 2>/dev/null | tail -n 1)
  entered=$(jget "$state" worktreeSession.worktreePath)
  [ -n "$entered" ] && entered=$(phys "$entered")

  first=$(grep -m 1 '"cwd":"' "$transcript" 2>/dev/null)
  started=$(jget "$first" cwd)
  [ -n "$started" ] && started=$(phys "$started")

  # 기록이 아직 없으면(첫 입력) 판정하지 않는다 — 예전처럼 이름을 붙인다
  if [ -n "$entered$started" ]; then
    case "$started/" in
      "$top"/*) ;;                           # 이 워크트리에서 처음 띄운 세션
      *) [ "$entered" = "$top" ] || exit 0 ;; # EnterWorktree 로 들어오지 않았으면 들른 것
    esac
  fi
fi

# 사용자가 정한 이름은 그대로 둔다 — 비었거나 이 훅이 붙인 꼴일 때만 바꾼다
if [ -n "$current" ]; then
  [[ $current =~ ^#L?[0-9]+- ]] || exit 0
fi

[ "$current" = "$title" ] && exit 0        # 이미 맞음

printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","sessionTitle":"%s"}}\n' "$(jstr "$title")"
exit 0
