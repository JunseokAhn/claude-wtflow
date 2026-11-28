---
name: progress
description: 워크트리 작업의 Step 진행 현황을 표로 출력(읽기 전용). 이슈(호스트·로컬 L<N>) 본문 체크리스트 + mirror 분기로 판정. 사용자 호출 + wtflow:step/auto가 매 커밋 후 자율 호출.
allowed-tools: Bash(git *), Bash(*/scripts/wtflow-local-issue *), Bash(*/scripts/wtflow-mirror-state *), Bash(gh *), Bash(glab *), Bash(tea *)
disable-model-invocation: false
---

# /wtflow:progress — 워크트리 Step 진행 현황

**사용자에게 내는 응답·질문·안내의 언어는 `${CLAUDE_PLUGIN_ROOT}/references/response-language.md`(요청마다 정하는 응답 언어)를 따른다 — 시작 전에 읽는다.**

**시작 전에 `${CLAUDE_PLUGIN_ROOT}/references/worktree-discipline.md`(브랜치 이름 규칙·Step 모델·note 종류)와 `${CLAUDE_PLUGIN_ROOT}/references/host-adapter.md`(이슈 호스트 판별·CLI 대응)를 읽는다.**

작업 항목(Step)별 진행 상태를 표 하나로 보여준다. **읽기 전용** — 조회만 하고 어떤 변경도 하지 않는다.

## 호출

`/wtflow:progress [-N <이슈번호>] [-a <accumulator>] [--quiet]`

- 인자 없음(기본): 현재 워크트리 브랜치에서 자동 추론
- `-N <이슈번호>`: 이슈 번호 직접 지정(추론 실패 시) — `42` · `L3`
- `-a <accumulator>`: accumulator 브랜치명 직접 지정(예 `feat/#19-sync-plan-limits-backend`, `feat/#L3-dark-mode-toggle`)
- `--quiet`: 부가 설명 생략, 표만(자율 호출 시 노이즈 최소화)

## 데이터 소스 (이 셋만 신뢰)

추측 금지. 상태는 이 소스에서만 파생한다.

1. **`작업 항목` 체크리스트** — wtflow:step 이 Step 완료 시 체크하는 그 리스트. **위에서 N번째 = Step N**, `- [x]`=완료. 위치는 **이슈 본문**(로컬 이슈면 `.claude/issues/L<N>.md`)
2. **mirror 분기 `<accumulator>-<NNN>`** — Step 귀속의 **유일 소스**: 번호(뒤 3자리)=Step, tip=그 Step 최신 커밋. (커밋 메시지에 `Step:` 트레일러 없음)
3. **워킹트리 상태** — dirty 여부·파일 수 (아래 활동 오버레이)

> **어떤 mirror tip 의 조상도 아닌 dangling 커밋**은 Step 단정 불가 → 표에 넣지 말고 **"미분류 커밋"** 줄로 노출(불변식이 지켜지면 안 생긴다).

**활동 오버레이(Step 귀속 소스 아님).** **미귀속 작업**(dirty **또는** 어떤 mirror 도 도달 못 하는 raw 커밋)이 있으면 활동 신호로 보고 **활성 Step(절차 7)를 🟡 진행 중** 으로 올린다. 단정 불가라 활성 Step 한 곳에만 적용하고 파일 수·미분류 커밋은 표 아래로 노출. "커밋했는데 대기로 보이는" 착시를 막는 best-effort 이고, 정확한 귀속은 wtflow:step 담당.

## 절차

**셸 명령은 `worktree-discipline.md` 의 `### 격리 세션의 셸 명령` 꼴로 낸다** — 한 줄에 명령 하나, 변수 대입·`;` 체인 없이. 워크트리에 격리된 세션은 그 밖의 꼴을 실행 전에 거부한다.

1. **워크트리 확인** — `git rev-parse --show-toplevel` + `git worktree list`. main 워킹트리면 경고만 하고 진행(워크트리 전용은 아니다 — `-N` 만으로도 동작).
2. **accumulator 확정 + 이슈 번호** — `-a` 우선. 없으면 자동 탐지(`worktree-discipline.md` 의 accumulator 탐지). **`/#` 뒤 이슈 번호(`42`·`L3`)** 가 대상 이슈다(`-N` 이 있으면 우선). accumulator 도 `-N` 도 못 구하면 표 없이 한 줄 안내 후 종료.
   - **accumulator 가 `/+<slug>` 면 표 없이 이전 안내 한 줄 후 종료** — 예전 이슈 없는 작업이다(`worktree-discipline.md` 의 `### 예전 +slug 작업 옮기기`)
   - accumulator 없이 `-N` 만 있으면 mirror 조회를 skip 하고 체크리스트만으로 표를 만든다.
3. **작업 항목 확보** — 이슈 본문 조회(명령·본문 필드 이름은 `host-adapter.md` 의 `## 이슈 명령 대응` — `L<N>` 이면 로컬 열). 못 읽으면 사유 한 줄 안내 후 종료
   - `작업 항목`(또는 `작업 계획`) 섹션 **안의** 체크리스트를 순서대로 추출. 각 항목: 순번(=Step)·텍스트·체크 여부. 섹션이 없으면 표 대상 없음, 한 줄 안내 후 종료
   - ⚠️ **mirror 만으로 이슈 항목을 지어내지 않는다.** 본문을 못 읽으면 종료지, 커밋 제목으로 대체하지 않는다
5. **mirror 분기 Step 귀속** — `${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-mirror-state '<accumulator>'` 한 줄. `mirror` 줄마다 번호=Step, 해시·제목=그 Step 의 최신 커밋. mirror 가 있는 Step = 파악된 Step.
   - mirror 마다 git 을 따로 잇지 않는다 — 격리 세션이 그 체인을 거부한다(`worktree-discipline.md` 의 `### 격리 세션의 셸 명령`)
6. **미분류 커밋 판정** — 같은 출력의 `unclassified` 줄. 기본 브랜치와의 merge-base 부터 HEAD 까지 커밋 중 **어떤 mirror tip 에서도 닿지 않는** 것이다. 불변식 유지 시 0개. `base` 가 `-` 면 판정 불가 — 미분류 없음으로 본다.
7. **미귀속 작업 + 활성 Step 산정** — `git status --porcelain` + 6번 결과.
   - **미귀속 작업 있음** = dirty **또는** 미분류 커밋 ≥1
   - **활성 Step** = ① `--step` 명시값 → ② 파악된 Step 중 **미완료 최고 번호**(진행하던 Step 이어감) → ③ 첫 ⬜ 대기 Step(새로 시작). 전부 없으면 활성 Step 없음
8. **상태 판정 + 표 출력** — 아래 규칙. **현재 진행 Step** = 활성 Step(없으면 파악된 Step 중 tip 이 가장 최근인 것 — 번호 최대 ≠ 최근).

## 상태 판정 규칙 (Step i, 1-base)

"Step i 에 커밋이 잡혔다" = mirror `-<i>` 분기가 있다. 상태는 **완료/진행 중/대기 셋뿐** — "진행 중"은 귀속 커밋이든 미귀속 작업이든 하나로 합친다.

체크리스트가 완료를 말한다:

| 조건 | 표기 |
|------|------|
| 체크리스트 `- [x]` | ✅ 완료 |
| `- [ ]` + (커밋 파악됨 **또는** 활성 Step & 미귀속 작업 있음) | 🟡 진행 중 |
| `- [ ]` + 그 외 | ⬜ 대기 |

- **완료(✅)는 dirty 여도 그대로** — 닫힌 Step 은 활성 Step 산정에서 제외
- **현재 Step 표시**: 활성 Step 행 앞에 `▸`
- **계획 외 Step**: 항목 수보다 큰 Step(mirror)이 있으면 표 아래 `(계획 외 Step{n}: <tip>)` 한 줄. 추측해서 항목에 끼워 넣지 않는다
- **미분류 커밋**: 어느 Step 인지 단정 금지. 표 아래 `미분류 커밋 <n>개: <hash> <subject>…` 로 **반드시 노출**(`--quiet` 여도 — 귀속 미상임을 드러내려). 정확히 넣으려면 wtflow:step 으로 커밋하라 안내

## 출력 형식

표 제목·머리글·상태 이름·요약 줄은 응답 언어로 옮겨 쓴다 — 기호·명령·줄 구성은 그대로(`response-language.md` 의 `## 고정 문장도 옮겨 쓴다`).

```
## 진행 현황 — 이슈 #<N> <제목 한 줄>

| Step | 작업 항목 | 상태 | 최신 커밋 |
|---|-----------|------|-----------|
| 1 | <항목 텍스트> | ✅ 완료 | `<hash> <subject>` |
| 2 | <항목 텍스트> | 🟡 진행 중 | `<hash> <subject>` |
| ▸ 3 | <항목 텍스트> | 🟡 진행 중 | — (작업 중) |
| 4 | <항목 텍스트> | ⬜ 대기 | — |

완료 <x>/<전체>  ·  현재 Step<현재>
작업 중: <n>개 파일 변경        ← dirty 일 때만
```

- 최신 커밋 열 = 그 Step mirror tip 의 `%h %s`. 미귀속 작업으로만 진행 중이면 `— (작업 중)`(dirty) 또는 `— (미분류 <n>)`
- 제목·항목 텍스트가 길면 의미 보존하며 한 줄로 자른다
- `--quiet` 면 표 + 요약 줄 + (있으면) 작업 중·미분류 줄만

## 결정·skip 트리거 (걸리면 표 없이 한 줄 안내 후 종료, 추측 금지)

- 이슈 번호·accumulator 추출 불가 → `-N` 또는 `-a` 로 지정 요청
- 이슈 CLI 인증/조회 실패 → 실패 사유 한 줄
- accumulator 가 `/+<slug>` → 예전 이슈 없는 작업 — 이전 안내(`worktree-discipline.md` 의 `### 예전 +slug 작업 옮기기`)
- `작업 항목` 체크리스트 없음 → "체크리스트형 아님 — 진행 현황 대상 없음"
- 섹션/항목 순서 모호 → 추측 매핑 금지, 모호하다고만 보고

## 비고

- **wtflow:step** 이 커밋·체크박스 동기화·요약 직후 `--quiet` 로 1회 호출한다(step 계약 8). **wtflow:auto** 는 Step 마다 step 을 부르므로 Step마다 자동으로 이 표가 따라온다. 이 스킬이 종료돼도 커밋 흐름은 막지 않는다 — 진행 가시성용 부가 출력일 뿐
- 읽기 전용·멱등·무부작용 — 아무 때나 여러 번 호출해도 안전
- **note 는 상태 소스가 아니다 — 읽지 않는다.** note 엔 진행 상태가 없으므로(규율 문서) 대조할 것도 없다. 완료/진행 판정은 이슈 체크리스트·mirror·워킹트리에서만 나온다
