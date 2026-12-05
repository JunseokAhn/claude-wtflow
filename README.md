# claude-wtflow
claude cli로 병렬작업을 수행할 때 필요한 요청들을 스킬로 만들어둔 스킬세트.
작업단위별로 브랜치와 커밋을 분리하여 작업추적 및 수행을 돕습니다.
최소한의 인지적 노력으로 사용자 의도를 코드에 누락 없이 반영하는 것을 추구합니다.

![워크트리 기반 작업 규율](./assets/workflow-worktree.svg)

## 설치

```
/plugin marketplace add JunseokAhn/claude-wtflow
/plugin install wtflow@claude-kit
```


## 스킬

```
  /wtflow:milestone  여러 이슈에 걸친 큰 작업단위의 공통 계약 작성 + 이슈 분할 생성 ( wtflow:issue의 오케스트레이터, --close : 이슈가 전부 닫힌 마일스톤 닫기)
  /wtflow:issue      3~5개의 작업항목을 포함한 이슈를 생성 (--local : 호스트 대신 로컬 이슈 #L<N>, --to-host L<N> : 로컬 이슈를 호스트로, --from-commits : 이슈 없이 쌓은 커밋으로 이슈 역작성)
  /wtflow:plan N     이슈번호(42 · L3)를 받아 작업계획 수립 — 작업 설명을 주면 이슈부터 만든다
  /wtflow:step N     N번째 작업 항목 하나를 구현·검증·커밋
  /wtflow:next       남은 첫 작업 항목 하나를 구현·검증·커밋
  /wtflow:auto       작업계획을 태스크단위로 전부 실행 및 단위별 커밋

  /wtflow:briefing   작업 중 맥락 다시 잡기 (한 것 · 정한 이유 · 다음 항목 · 남은 항목)
  /wtflow:summary    작업을 마친 뒤 결과를 문서형태로 정리 (--mr : MR 본문)

  /wtflow:merge      워크트리 충돌시 해소 (--from·--into : 원본·대상 지정 — --from 은 이슈 번호도, --step N : 원본 작업의 작업 항목 N 까지만, --into develop --clean : MR 없이 로컬 develop 에 합친 뒤 정리, --close : 이슈도 닫기)
  /wtflow:squash     커밋 이력을 고른 단위로 접어 별도 브랜치로 (원본 보존)
  /wtflow:clean      생성된 워크트리·브랜치·이슈 note 제거 (-e 8 9 : 8·9번만 남기고 전부, --merged : 병합된 작업 전부)

  /wtflow:mr         작업 브랜치를 origin 에 올리고 MR 생성 — 이슈 없는 브랜치면 역작성부터 제안 (--clean : MR 을 올린 뒤 브랜치 정리, -f : 미병합본이 있어도 전부)
                     로컬 이슈 작업이면 로컬 MR 파일 작성 (--remote : 호스트 MR 로, --rewrite : 본문 다시 받기)
```

## 작업단위 분리

wtflow가 자동으로 브랜치를 생성합니다.
작업항목 단위별로 브랜치를 생성하여 검증 및 항목단위 롤백을 돕습니다.


| 이슈 | 워크트리 | 브랜치 | 커밋 |
|---|---|---|---|
| 작업항목1 | `feat/#1-wtflow-intro` | `feat/#1-wtflow-intro-001` | commit1<br>commit2 |
| 작업항목2 | `feat/#1-wtflow-intro` | `feat/#1-wtflow-intro-002` | commit3 |
| 작업항목3 | `feat/#1-wtflow-intro` | `feat/#1-wtflow-intro-003` | commit4<br>commit5 |

작업 브랜치에서 입력하면 세션 이름이 `#<이슈번호>-<작업 이름>` 으로 붙습니다. iTerm 탭에도 띄우려면 프로필 설정 General → Title 의 "Applications in terminal may change the title" 을 켜 주세요.

### 힌트 줄 진행 표시

프롬프트 아래 힌트 줄(권한 모드가 보이는 줄) 끝에 지금 진행과 다음에 칠 명령이 붙습니다.

```
⏵⏵ auto mode on (shift+tab to cycle) · %2 › #86 › Step 2/3 › Task 1/2 … → /wtflow:auto --no-quiz
```

wtflow 의 작업은 이 순서로 갑니다. 힌트 줄의 `→` 뒤가 지금 단계에서 칠 명령입니다.

```
이슈 없이 고치는 중      #? → /wtflow:issue
        │ /wtflow:issue
        ▼
이슈만 있음(계획 전)     #94 → /wtflow:plan 94
        │ /wtflow:plan 94
        ▼
작업 항목 진행 중        %2 › #94 › Step 2/4 › Task 1/1 … → /wtflow:auto --no-quiz
        │ /wtflow:auto --no-quiz
        ▼
작업 항목 전부 닫힘      %2 › #94 › 완료 4/4 ✓ → /wtflow:mr
```

| 칸 | 뜻 |
|---|---|
| `%2` | 마일스톤 (로컬 마일스톤은 `%L1`) — 배정이 없으면 빠짐 |
| `#86` · `#?` | 이슈 (로컬 이슈는 `#L3`) — 아직 이슈가 없으면 `#?` |
| `Step 2/3` | 지금 작업 항목 / 전체 작업 항목 |
| `Task 1/2` | 이 작업 항목의 커밋 수 / 계획한 하위 작업 수 — 하위 작업을 안 나눈 작업 항목은 `/1` |
| `…` · `✓` · `○` | 진행 중 · 완료(이 작업 항목을 닫음) · 착수 전 |
| `완료 3/3 ✓` | 작업 항목을 전부 닫았을 때 — Step·Task 칸 대신 보임 |
| `→ <명령>` | 다음에 칠 명령 — 아래 `### Tab 제안을 다음 단계로` 의 Tab 제안과 늘 같음 |

- **`›` 는 경로, `→` 는 다음 명령입니다** — 앞은 마일스톤 › 이슈 › 작업 항목 › 하위 작업으로 좁혀 들어가는 자리, 뒤는 칠 명령
- **네트워크를 쓰지 않습니다** — `/wtflow:plan`·`/wtflow:step` 이 남긴 기록과 로컬 git 만으로 셉니다
- **터미널에서만 보입니다** — 데스크톱 앱은 이 줄을 그리지 않습니다. 폭이 모자라면 `→` 뒤부터 잘립니다
- 작업 브랜치도 아니고 이슈 없이 바꾼 코드도 없으면 아무것도 붙지 않습니다
- Claude Code 2.1.330 의 mod(hooks 모듈) 기능으로 만들었습니다 — 그 기능을 모르는 예전 버전에서의 동작은 아직 확인하지 않았습니다

### Tab 제안을 다음 단계로

Claude Code 가 턴이 끝난 뒤 흐리게 띄우는 제안(Tab 으로 받는 문장)을 지금 단계에 맞는 wtflow 명령으로 바꿉니다.
제안만 받아 작업을 이어 가도 issue → plan → auto → mr 순서를 벗어나지 않게 하려는 것입니다.

| 지금 상태 | 바뀌는 제안 |
|---|---|
| 작업 브랜치가 아닌데 이슈 없이 바꾼 코드가 있음 | `/wtflow:issue` |
| 방금 이슈를 만들었고 아직 작업 브랜치가 없음 | `/wtflow:plan <N>` |
| 작업 브랜치 · 계획 전 | `/wtflow:plan <N>` |
| 작업 브랜치 · 남은 작업 항목 있음 | `/wtflow:auto --no-quiz` |
| 작업 브랜치 · 작업 항목 전부 닫힘 | `/wtflow:mr` |

- **이슈 없이 바꾼 코드** — 커밋 안 한 추적 파일 변경, 또는 기본·작업 브랜치가 아닌 브랜치의 커밋.
  `merge --into develop` 을 쓰면 develop 이 origin 보다 앞서는 게 정상이라 그건 세지 않습니다
- **`--no-quiz` 를 붙입니다** — 퀴즈만 빼고 결정·의도 재확인은 남깁니다. 질문을 전부 끄는 `--no-ask` 는 직접 칠 때만 씁니다
- 위에 해당하지 않을 때 Claude Code 가 옵션 없는 `/wtflow:auto` 를 제안하면 `--no-quiz` 를 붙입니다
- develop 에서 이슈 없이 고치다 `/wtflow:plan` 으로 넘어오면 그 변경을 새 작업 브랜치로 옮기고, 원본을 되돌릴지 묻습니다
- 바꿀 것이 없으면 Claude Code 의 제안을 그대로 둡니다. 다른 플러그인이 낸 제안은 건드리지 않습니다

### 이슈 없는 MR

이슈도 계획도 없이 쌓은 커밋을 MR 로 올리려 하면 push 전에 멈추고 묻습니다 — 이슈 역작성(호스트) · 이슈 역작성(로컬) · 그대로 올림.

| 올리는 길 | 묻는 곳 |
|---|---|
| `/wtflow:mr` | 스킬이 직접 |
| `gh pr create` · `glab mr create` · `tea pr create` 직접 호출 | 훅(`hooks/guard-issueless-mr.sh`)이 막고 같은 질문으로 돌림 |

- **역작성** — `/wtflow:issue --from-commits` 가 커밋에서 이슈를 쓰고 브랜치 이름을 `<prefix>/#<N>-<slug>` 로 바꿉니다. MR 은 그 이슈에 엮입니다
- **그대로 올림** — 지금처럼 올라갑니다. 팀이 이슈 없는 MR 을 허용하는 정책은 그대로입니다
- 이슈 번호가 붙은 작업 브랜치(mirror·squash 포함)와 develop·main·master 를 소스로 한 릴리스 MR 은 묻지 않습니다


## 로컬 이슈

모든 작업은 이슈에서 시작합니다. GitHub·GitLab·Gitea 를 쓰지 않는 저장소나 호스트에 올리기 이른 작업은
로컬 이슈 `#L<N>` 으로 같은 흐름(체크박스·완료 조건·재플랜)을 탑니다.

| | 호스트 이슈 | 로컬 이슈 |
|---|---|---|
| 만들기 | `/wtflow:issue "<설명>"` | `/wtflow:issue --local "<설명>"` — remote 가 없으면 물어봅니다 |
| 자리 | GitHub·GitLab·Gitea | 메인 체크아웃 `.claude/issues/L<N>.md` (닫으면 `closed/`) — 커밋되지 않습니다 |
| 브랜치 | `feat/#42-dark-mode` | `feat/#L3-dark-mode` |
| 마일스톤 | 호스트 마일스톤 | `/wtflow:milestone --local` — 로컬 이슈만 묶고 착수 표는 마일스톤 note 안에 |
| MR | 호스트 MR | 로컬 MR `.claude/mrs/L<N>.md` — 본문은 호스트 MR 과 같고 커밋되지 않습니다. 호스트에 올리려면 `/wtflow:mr --remote` |
| 합치기 | 호스트에서 MR 머지 | `/wtflow:merge --into develop --clean` — 합친 뒤 로컬 MR 을 `closed/` 로 옮깁니다 |
| 보이는 범위 | 팀 전체 | 그 PC 에만 — 공유하려면 `/wtflow:issue --to-host L3` |

예전 이슈 없는 작업(`feat/+dark-mode`)은 이슈를 만든 뒤 `scripts/wtflow-rename-work` 로 이름을 바꿔 옮깁니다.


## 확인 질문
작업 이전 사용자의 의도와 선호 접근방식을 확인하고, 작업 이후 달라진 내용과 코드를 유저가 이해하고 넘어가게 합니다.

| 구분 | 추구하는 방향 |
|---|---|
| **요건 정의** | 무엇을 만들지, 최종적으로 어떻게 동작해야하는지 |
| **접근방식 선택** | 어떤 방식으로 만들지 |
| **변경내용 이해** | 이 작업으로 무엇이 달라지는지 |
| **코드 이해** | 만들어진 코드가 어떻게 동작하는지 |

## 작업계획 공유

마일스톤으로 여러 이슈를 생성하고 동시에 실행할 경우,
공통계약 및 작업계획을 자동으로 공유하고 갱신합니다.

```
~/.claude/notes/<group>/
  <repo>/issue-<N>.md              착수 전 계약·배경의 1회 스냅샷 (issue 가 쓴다)
  _milestone/open/<iid>-<slug>.md  열린 마일스톤의 계약 — 여러 이슈·레포가 공유 (milestone 이 쓴다)
  _milestone/closed/               닫은 마일스톤의 note (milestone --close 가 open/ 에서 옮긴다)
```

예전 버전에서 `_milestone/` 바로 아래 둔 note 는 `open/` 으로 옮겨야 읽힙니다 — plan·milestone 이 만나면 옮기는 명령을 안내합니다.

다른 이슈에 반영할 변경이 생기면 명령을 안내하지 않고 질문 창으로 묻습니다. 고르면 그 자리에서 반영합니다.

| 언제 | 묻는 것 | 고르면 |
|---|---|---|
| 구현 중 마일스톤 공통 계약대로 짤 수 없을 때 | 계약을 바꿀지 · 계약대로 다시 짤지 · 멈출지 | `/wtflow:milestone --rewrite` → 묶인 이슈·작업 중 세션까지 전파 |
| 작업을 마친 보고에 다른 이슈로 넘길 변경이 남을 때 (auto 순회 끝 · step 마지막 항목 · merge --into develop) | 그 이슈에 반영할지 · 새 이슈로 만들지 · 보고에만 남길지 | `/wtflow:issue --rewrite <번호>` 또는 새 이슈 생성 |

미확인 사실·push 여부처럼 옮길 문서가 없는 비고는 묻지 않고 보고에만 남깁니다.
`/wtflow:auto --no-ask` 에서는 다른 이슈로 넘길 변경을 묻지 않고 대상 이슈 번호와 함께 보고에만 남깁니다. 마일스톤 계약 멈춤은 공통 계약을 모델이 정하지 않도록 `--no-ask` 여도 묻습니다.


## 컨벤션 승계

커밋·이슈·MR 형식 컨벤션을 wtflow에서 기본값으로 제공합니다.
저장소나 사용자가 이미 적어둔 컨벤션규칙이 있으면 승계해서 사용합니다.

아무것도 적어두지 않았다면 아래 값이 적용됩니다. **어느 것도 특정 언어나 라벨 체계를
강요하지 않습니다.**

| | 설정이 없을 때 |
|---|---|
| 제목의 언어·어투 | **정하지 않습니다.** 저장소의 최근 커밋을 보고 맞춥니다 |
| 이슈 라벨 | **붙이지 않습니다** |
| MR 본문 | 저장소 템플릿. 없으면 `templates/pull-request/default.md` |
| 이슈 본문 | 저장소 템플릿. 없으면 `templates/issue/*.md` (종류별) |

`templates/` 아래 파일을 그대로 고쳐 쓰거나, 저장소에 자기 템플릿을 두면 그쪽이 우선합니다.
이슈 템플릿은 종류(버그·기능·문서·인프라)마다 하나씩이고, 어느 것을 쓸지는 제목의
prefix 로 고릅니다.
