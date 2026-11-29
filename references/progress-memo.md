# 진행 메모

작업 워크트리에 붙여 두는 진행 값. **plan·step 이 쓰고, 힌트 줄 mod 가 읽는다.**
**`plan`(계약 9)·`step`(계약 6)·재플랜이 쓰기 전에 읽는다.**

**Why:** 힌트 줄은 프롬프트를 그릴 때마다 새로 계산된다. 거기서 이슈 본문을 호스트에서 읽으면 화면마다 네트워크를 탄다.
계획을 정하는 자리(plan)와 작업 항목을 닫는 자리(step)가 이미 그 값을 알고 있으니 그때 로컬에 적어 둔다.

## 자리 — 워크트리의 git 디렉토리 안 파일

```
<git-dir>/wtflow-memo          # git rev-parse --absolute-git-dir
                               # 예 <저장소>/.git/worktrees/86-prompt-hint-progress/wtflow-memo
```

- **`git config` 에 적지 않는다** — `branch.<b>.*` 는 공용 `.git/config` 에 쓰여서, 워크트리에 격리된 세션은 그 쓰기를 거부당한다.
  plan 계약 9 와 step 계약 6 은 둘 다 워크트리에 들어간 뒤에 돈다
- **읽고 쓰는 것은 `scripts/wtflow-memo` 한 줄로만 한다** — 경로를 명령 안에서 조립하지 않는다.
  격리 세션은 `"$(git rev-parse --absolute-git-dir)/wtflow-memo"` 처럼 git 을 끼운 명령을 「검증할 수 없다」 며 실행 전에 거부한다(#99).
  위치 탓이 아니다 — 같은 파일이라도 경로를 글자로 적은 쓰기는 통과한다

  ```
  ${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-memo set steps=3 tasks="1=0 2=2 3=0"   # 그 키 줄만 바꾼다
  ${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-memo add done 2                         # 번호 목록에 더한다 — 이미 있으면 건너뜀
  ${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-memo unset milestone                    # 그 키 줄을 지운다
  ${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-memo show                               # 그대로 찍는다
  ```
- **워크트리마다 따로다** — 다른 워크트리·메인 체크아웃은 읽지 않는다. git 이 추적하지 않아 커밋에 섞이지 않는다
- **정리할 것이 따로 없다** — 워크트리를 지우면(`git worktree remove`·`wtflow-clean`) 그 디렉토리와 함께 사라진다
- 작업 이름 `wtflowTitle` 은 이 파일이 아니라 `git config "branch.<accumulator>.wtflowTitle"` 에 둔다 — plan 계약 4 가
  워크트리에 들어가기 **전에** 써서 막히지 않고, 세션 이름 훅이 브랜치 이름으로 찾는다

## 형식 — 한 줄에 `키=값`

```
milestone=%2
steps=3
tasks=1=0 2=2 3=0
done=1
```

| 키 | 값 | 쓰는 자리 | 없으면 |
|---|---|---|---|
| `milestone` | 마일스톤 표기 — 호스트 `%<식별자>` · 로컬 `%L<N>` | plan 계약 9 | 마일스톤 칸을 뺌 |
| `steps` | 작업 항목 수 | plan 계약 9 | `Step <지금>` 만 (전체 수 없음) |
| `tasks` | Step 마다 예정 커밋 수(`Na` 하위 작업 수) — `<Step>=<수>` 를 공백으로 | plan 계약 9 | 예정 수 1 로 |
| `done` | 닫은 Step 번호 — 공백으로 | step 계약 6 | 전부 진행 중으로 |
| `contract_carry` | `done` — 닫기 전 계약 반영을 이미 물음 | `contract-carry-over.md` | 그 절차를 돈다 — 힌트 줄은 읽지 않는다 |

- **키는 한 번씩만 나온다** — 쓸 때는 그 키의 줄을 바꾸고 나머지 줄은 그대로 둔다. 파일이 없으면 만든다 — `wtflow-memo` 가 이렇게 쓴다
- **`tasks` 의 0 은 하위 작업이 없다는 뜻이다** — 그 Step 은 커밋 하나짜리라 예정 수를 1 로 본다(`Task 1/1`)
- **`done` 은 번호 목록이다** — Step 을 번호 순서와 다르게 닫을 수 있다(`wtflow:step` 의 `## mirror 불변식`). 이미 있는 번호는 다시 넣지 않는다
- **마일스톤 표기는 모든 호스트에서 `%` 다** — GitLab 의 마일스톤 참조 표기를 빌린다. GitHub 에는 공식 표기가 없다.
  식별자는 note 경로에 쓰는 것과 같다(`host-adapter.md` 의 `## 마일스톤` — GitLab `iid` · GitHub `number`)

## 값의 출처

- **`milestone`** — plan 계약 6b 의 마일스톤 배정. 호스트 마일스톤은 `%<식별자>`, 로컬 이슈는 `view L<N> --milestone` 의 `L<M>` 으로 `%L<M>`
- **마일스톤 배정이 없으면 쓰지 않는다.** 재플랜에서 배정이 풀렸으면 그 줄을 지운다
- **이슈 번호는 적지 않는다** — 힌트 줄이 브랜치 이름(`/#<N>-`·`/#L<N>-`)에서 읽는다
- **링크는 두지 않는다** — 힌트 줄은 엔진 줄 끝 글자(tail)로만 붙어 링크를 걸 수 없다(2.1.330).
  링크를 걸려고 줄을 직접 그리면 진행 표시가 아랫줄로 밀렸다

## 쓰는 때

| 때 | 키 |
|---|---|
| plan — Step 표와 `Na` 분할이 확정된 뒤(계약 9, §9 커밋 경계 답 뒤) | `milestone`·`steps`·`tasks` |
| 재플랜 — 델타 plan 표가 확정된 뒤 | 위 세 키를 다시 — 전체 수·예정 커밋 수가 바뀌었을 수 있다. `done` 은 건드리지 않는다 |
| step — 작업 항목을 닫을 때(계약 6) | `done` 에 그 Step 번호를 더한다 |
| 닫기 전 계약 반영을 물은 뒤 — step 마지막 작업 항목 · merge `--local --close` | `contract_carry=done` (`contract-carry-over.md`) |
| 이슈 체크리스트를 읽을 때 — step 체크박스 동기화 · next 항목 고르기 · mr 남은 항목 확인 | `steps`·`done` 을 체크리스트로 다시 — 항목 수와 `- [x]` 번호 |

- **이슈를 이미 읽는 자리에서 다시 맞춘다** — 다른 세션이 이슈에 작업 항목을 더하면 메모의 `steps` 가 모자라
  힌트 줄이 `/wtflow:mr` 을 안내한다. 힌트 줄은 화면마다 다시 계산돼 호스트를 부르지 않는다(#99)
  - 그래서 그 사이에는 낡은 값이 보인다 — 셋 중 하나가 돌 때까지다. mr 은 남은 항목을 보면 MR 을 만들지 않고 멈춘다
- **메모가 없어도 mirror 가 있으면 계획 뒤로 본다** — 힌트 줄은 전체 수 없이 `Step N` 을, 다음 명령은 `/wtflow:next` 를 보인다.
  메모 쓰기가 막혔던 브랜치가 계획 전(`/wtflow:plan`)으로 읽히지 않게 한다

- **닫는 커밋에서만 `done` 을 쓴다** — 닫기 전 커밋은 그 Step 이 진행 중이다
- **체크박스 동기화가 실패해도 `done` 은 쓴다** — 로컬 기록이라 호스트 실패와 상관없다
- **구현 중 하위 작업이 늘어도 `tasks` 를 고치지 않는다** — 힌트 줄이 실제 커밋 수를 분모로 올려 `Task 5/5` 로 보인다
