---
name: briefing
description: 작업 도중 맥락을 다시 잡는 브리핑 — 지금까지 한 것·그렇게 정한 이유·다음 항목·남은 항목을 이슈 체크리스트·mirror 분기·커밋 본문에서 뽑아 출력(읽기 전용, 날조 금지). "어디까지 했지", "지금 상황 정리", "맥락 다시 잡아줘", "브리핑" 요청에. 끝난 뒤 정리·MR 본문은 wtflow:summary.
allowed-tools: Bash(git *), Bash(*/scripts/wtflow-local-issue *), Bash(*/scripts/wtflow-mirror-state *), Bash(gh *), Bash(glab *), Bash(tea *), Read
disable-model-invocation: false
---

# /wtflow:briefing — 작업 중 맥락 다시 잡기

**사용자에게 내는 응답·질문·안내의 언어는 `${CLAUDE_PLUGIN_ROOT}/references/response-language.md`(요청마다 정하는 응답 언어)를 따른다 — 시작 전에 읽는다.**

**시작 전에 `${CLAUDE_PLUGIN_ROOT}/references/worktree-discipline.md`(브랜치 이름 규칙·Step 모델·note 종류)와 `${CLAUDE_PLUGIN_ROOT}/references/host-adapter.md`(이슈 호스트 판별·CLI 대응)를 읽는다.**

작업 중에 **무엇을 했고 왜 그렇게 했고 다음에 무엇을 하는지**를 잊었을 때 다시 잡게 하는 출력이다. **읽기 전용** — 조회만 하고 아무것도 바꾸지 않는다.

| | 이 스킬 | `/wtflow:summary` | 힌트 줄 |
|---|---|---|---|
| 언제 | 작업 도중 — 사용자가 부를 때 | 작업을 다 끝낸 뒤 · MR 본문 | 늘 |
| 무엇 | 한 것 · 정한 이유 · 다음 항목 · 남은 항목 | 배경·목표·설계 개요·검증·기술 선택 | Step·Task 위치와 칠 명령 |

## 호출

`/wtflow:briefing [-N <이슈번호>] [-a <accumulator>]`

- 인자 없음(기본): 현재 워크트리 브랜치에서 자동 추론
- `-N <이슈번호>`: 이슈 번호 직접 지정 — `42` · `L3`
- `-a <accumulator>`: accumulator 브랜치명 직접 지정

## 계약

**셸 명령은 `worktree-discipline.md` 의 `### 격리 세션의 셸 명령` 꼴로 낸다** — 한 줄에 명령 하나, 변수 대입·`;` 체인 없이.

1. **대상 확정** — accumulator 는 `-a` → 자동 탐지(`worktree-discipline.md` 의 accumulator 탐지). 이슈 번호는 `-N` → accumulator 의 `/#` 뒤 번호.
   둘 다 못 구하면 한 줄 안내 후 종료. **`/+<slug>` 면 이전 안내 한 줄 후 종료**(`### 예전 +slug 작업 옮기기`)

2. **사실 수집 — 이 출처에서만 채운다**

   | 칸 | 출처 |
   |---|---|
   | 작업 항목·완료 여부 | 이슈 본문 `작업 항목` 체크리스트 — 위에서 N번째 = Step N, `- [x]` = 완료 (명령은 `host-adapter.md` 의 `## 이슈 명령 대응`) |
   | Step 별 커밋 | `${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-mirror-state '<accumulator>'` 의 `mirror` 줄 → Step 마다 `git log --format='%h %s' <앞 Step mirror>..<그 Step mirror>` (첫 Step 은 `base` 부터) |
   | 정한 이유 | 그 커밋들의 본문 `요약` 란(`git log --format=%b`) · **이 세션 대화에 남은 결정**(plan 의 결정 질문·커밋 경계 답, 구현 중 고른 안) |
   | 커밋 안 한 작업 | `git status --porcelain` — 파일 수만 |

   - ⚠️ **mirror·커밋 제목으로 작업 항목을 지어내지 않는다** — 이슈 본문을 못 읽으면 사유 한 줄 안내 후 종료
   - mirror 마다 git 을 체인으로 잇지 않는다 — 명령을 한 줄씩 낸다

3. **이유는 근거가 있는 것만 적는다** — 커밋 `요약` 란에도 대화에도 없으면 `(미상 — 기록 없음)` 으로 둔다.
   **세션이 끊긴 뒤면 plan 의 결정 답은 남아 있지 않다** — 그 사실을 지어낸 이유로 메우지 않는다
   - 출처가 대화면 줄 끝에 `(이 세션)` 을 붙인다 — 다음 세션에서 부르면 그 줄이 빠진다는 것이 보이게

4. **다음 항목** = `작업 항목` 에서 위에서부터 첫 `- [ ]` (그 Step 의 mirror 가 있으면 진행 중). 부를 명령 `/wtflow:step <N>` 을 함께 적는다.
   남은 항목이 없으면 `작업 항목이 모두 끝났습니다` 와 `${CLAUDE_PLUGIN_ROOT}/references/next-steps.md` 의 블록

5. **출력만 — 파일·이슈·커밋을 바꾸지 않는다.** 코드펜스로 감싸지 않는다 — 터미널에서 읽는 출력이다

## 출력 형식

제목·머리·안내 문장은 응답 언어로 옮겨 쓴다 — 기호·명령·줄 구성은 그대로(`response-language.md` 의 `## 고정 문장도 옮겨 쓴다`).

```
## 브리핑 — 이슈 #<N> <제목 한 줄>

### 지금까지 한 것
- Step 1 <작업 항목> ✅
  - <hash> <커밋 제목>
  - 이유 : <요약 란 한 줄>
- Step 2 <작업 항목> 🟡 진행 중
  - <hash> <커밋 제목>
  - 이유 : <결정 한 줄> (이 세션)

### 다음 항목
▸ Step 3 <작업 항목> — /wtflow:step 3

### 남은 항목
- Step 4 <작업 항목>

커밋 안 한 변경 : <n>개 파일      ← 있을 때만
```

**셀 수 있는 상한 (쓰고 나서 센다)**

| 대상 | 상한 |
|---|---|
| Step 하나의 커밋 줄 | 3줄 — 넘으면 마지막 줄을 `… 외 <n>개` |
| 이유 | 커밋마다 1줄 — 같은 이유면 Step 에 한 번만 |
| 그 밖 줄 | 1줄 |

- 커밋이 없는 완료 Step(체크만 켜짐)은 `지금까지 한 것` 에 항목 줄만 둔다
- 어느 mirror 에도 닿지 않는 커밋(`unclassified`)이 있으면 `지금까지 한 것` 끝에 `미분류 커밋 <n>개` 한 줄

## 결정·중단 트리거

- accumulator·이슈 번호 추출 불가 → `-N`·`-a` 지정 요청 후 종료
- 이슈 CLI 인증·조회 실패 → 사유 한 줄 후 종료
- `작업 항목` 체크리스트 없음 → `체크리스트가 없어 브리핑할 작업 항목이 없습니다` 후 종료

## 비고

- **자동으로 부르지 않는다** — 커밋 뒤·순회 중에 내지 않는다. 진행 위치는 힌트 줄이 늘 보이고, 이 출력은 사람이 맥락을 잃었을 때 부르는 것이다
- note 는 읽지 않는다 — 진행 상태가 없다(`worktree-discipline.md` 의 `## 상세는 이슈가 아니라 note 에`)
