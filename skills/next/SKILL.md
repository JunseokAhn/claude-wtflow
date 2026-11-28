---
name: next
description: 번호 없이 남은 첫 작업 항목 하나를 wtflow:step 으로 진행(구현→검증→로컬 커밋 후 멈춤). 인자 --manual/--push/--no-test/--no-quiz. "다음 거 진행/다음 작업 해줘/이어서 하나만" 요청과, 스킬 밖 커밋 뒤 훅이 안내할 때 호출. 다중 Step 순회는 wtflow:auto.
allowed-tools: Bash(git *), Bash(*/scripts/wtflow-local-issue *), Bash(*/scripts/wtflow-memo *), Bash(*/scripts/wtflow-mirror-state *), Bash(gh *), Bash(glab *), Bash(tea *), Read
disable-model-invocation: false
---

# /wtflow:next — 남은 첫 작업 항목 하나를 진행

**사용자에게 내는 응답·질문·안내의 언어는 `${CLAUDE_PLUGIN_ROOT}/references/response-language.md`(요청마다 정하는 응답 언어)를 따른다 — 시작 전에 읽는다.**

**시작 전에 `${CLAUDE_PLUGIN_ROOT}/references/worktree-discipline.md`(브랜치 이름 규칙·Step 모델·note 종류)와 `${CLAUDE_PLUGIN_ROOT}/references/host-adapter.md`(이슈 호스트 판별·CLI 대응)를 읽는다.**

이 스킬이 하는 일은 **번호 하나를 고르는 것뿐**이다. 고른 번호로 `/wtflow:step <N>` 을 부르고,
구현·검증·커밋·멈춤은 전부 그 스킬의 계약을 따른다.

## 호출

`/wtflow:next [--manual] [--no-test] [--no-quiz] [--push]`

- 인자는 고른 번호와 함께 `/wtflow:step` 에 그대로 넘긴다 — 뜻은 그 스킬의 `## 호출`

## 계약

1. **워크트리 안이어야 한다** — 밖이면 멈추고 `/wtflow:plan` 을 먼저 안내한다
2. **남은 첫 작업 항목을 고른다** — 작업 항목이 어디 사는지는 accumulator 이름이 정한다(`worktree-discipline.md`)

   - 이슈 본문 `작업 항목` 체크리스트(로컬 이슈면 그 파일)에서 **위에서부터 첫 `- [ ]` 줄의 번호**
   - **진행 중인 Step 이 있으면 그것을 고른다** — 첫 `- [ ]` 의 mirror 가 이미 있으면 그 항목은
     시작됐다가 안 닫힌 것이라, 새 항목보다 먼저 마저 한다. 고른 결과는 같다(같은 번호다)
   - **accumulator 가 `/+<slug>` 면 멈추고 이전을 안내한다** — 예전 이슈 없는 작업이다(`worktree-discipline.md` 의 `### 예전 +slug 작업 옮기기`)
   - **읽은 체크리스트로 진행 메모를 다시 맞춘다** — 고르기 전에, 묻지 않고.
     `${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-memo set steps=<항목 수> done="<- [x] 인 번호 …>"`.
     메모가 없거나 다른 세션이 항목을 더해 낡았으면 힌트 줄이 이것으로 바로잡힌다(`${CLAUDE_PLUGIN_ROOT}/references/progress-memo.md`)
3. **고른 번호를 한 줄로 알리고 위임한다** — `▸ 다음 작업 항목: Step <N> — <항목 요약>` 뒤 `/wtflow:step <N> [인자]`.
   묻지 않는다 — 고르는 규칙이 하나라 사용자가 정할 것이 없다
4. **남은 항목이 없으면 진행하지 않는다** — `작업 항목이 모두 끝났습니다` 와 `${CLAUDE_PLUGIN_ROOT}/references/next-steps.md` 의 다음 단계 블록을 낸다

## 결정·중단 트리거

- accumulator 탐지 실패 / 이슈 조회 실패 → 보고 후 중단. **번호를 추측해 고르지 않는다**
- 체크리스트 없는 이슈 본문 → 고를 근거가 없다 → 보고 후 중단(`/wtflow:plan` 으로 작업 항목을 먼저 만든다)

## 짧은 변형

- "다음 거" / "다음 작업 진행" / "이어서 하나만" → 인자 없이
- "다음 거 내가 짤게" → `--manual`
- "테스트 빼고" → `--no-test` · "퀴즈 빼고" → `--no-quiz`

## 비고

- **여러 항목을 연속으로 돌리지 않는다** — 한 번 호출 = 한 항목, 그리고 멈춤(`wtflow:step` 의 `## 한 번 호출 = 한 Step`). 끝까지 돌리려면 `/wtflow:auto`
