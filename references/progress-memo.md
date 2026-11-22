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
- **워크트리마다 따로다** — 다른 워크트리·메인 체크아웃은 읽지 않는다. git 이 추적하지 않아 커밋에 섞이지 않는다
- **정리할 것이 따로 없다** — 워크트리를 지우면(`git worktree remove`·`wtflow-clean`) 그 디렉토리와 함께 사라진다
- 작업 이름 `wtflowTitle` 은 이 파일이 아니라 `git config "branch.<accumulator>.wtflowTitle"` 에 둔다 — plan 계약 4 가
  워크트리에 들어가기 **전에** 써서 막히지 않고, 세션 이름 훅이 브랜치 이름으로 찾는다

## 형식 — 한 줄에 `키=값`

```
issueUrl=https://github.com/<owner>/<repo>/issues/86
milestone=%2
milestoneUrl=https://github.com/<owner>/<repo>/milestone/2
steps=3
tasks=1=0 2=2 3=0
done=1
```

| 키 | 값 | 쓰는 자리 | 없으면 |
|---|---|---|---|
| `issueUrl` | 이슈 링크 — 호스트는 웹 URL, 로컬 이슈는 `file://<메인 체크아웃>/.claude/issues/L<N>.md` | plan 계약 9 | 이슈 번호를 링크 없이 |
| `milestone` | 마일스톤 표기 — 호스트 `%<식별자>` · 로컬 `%L<N>` | plan 계약 9 | 마일스톤 칸을 뺌 |
| `milestoneUrl` | 마일스톤 링크 — 호스트는 웹 URL, 로컬 마일스톤은 note 파일 `file://` | plan 계약 9 | 마일스톤 표기를 링크 없이 |
| `steps` | 작업 항목 수 | plan 계약 9 | `Step <지금>` 만 (전체 수 없음) |
| `tasks` | Step 마다 예정 커밋 수(`Na` 하위 작업 수) — `<Step>=<수>` 를 공백으로 | plan 계약 9 | `commit <현재>` 만 |
| `done` | 닫은 Step 번호 — 공백으로 | step 계약 6 | 전부 진행 중으로 |

- **키는 한 번씩만 나온다** — 쓸 때는 그 키의 줄을 바꾸고 나머지 줄은 그대로 둔다. 파일이 없으면 만든다
- **`tasks` 의 0 은 하위 작업이 없다는 뜻이다** — 그 Step 은 예정 수 없이 현재 커밋 수만 보인다
- **`done` 은 번호 목록이다** — Step 을 번호 순서와 다르게 닫을 수 있다(`wtflow:step` 의 `## mirror 불변식`). 이미 있는 번호는 다시 넣지 않는다
- **마일스톤 표기는 모든 호스트에서 `%` 다** — GitLab 의 마일스톤 참조 표기를 빌린다. GitHub 에는 공식 표기가 없다.
  식별자는 note 경로에 쓰는 것과 같다(`host-adapter.md` 의 `## 마일스톤` — GitLab `iid` · GitHub `number`)

## 값의 출처

| 키 | 호스트 이슈 | 로컬 이슈 |
|---|---|---|
| `issueUrl` | 계약 1 의 이슈 조회 응답 — GitHub `url` · GitLab `web_url` | 메인 체크아웃 경로 + `.claude/issues/L<N>.md` |
| `milestone`·`milestoneUrl` | 계약 6b 의 마일스톤 배정 — 링크는 note 머리의 `web_url`, note 가 없으면 GitHub `<저장소 URL>/milestone/<number>` · GitLab 마일스톤 응답 `web_url` | `view L<N> --milestone` 의 `L<M>` — 링크는 그 note 파일 |

- **응답에 없는 값을 지어내지 않는다** — 링크를 못 구하면 그 줄을 쓰지 않는다. 힌트 줄은 링크 없이 글자만 보인다
- **마일스톤 배정이 없으면 두 줄 다 쓰지 않는다.** 재플랜에서 배정이 풀렸으면 그 줄을 지운다

## 쓰는 때

| 때 | 키 |
|---|---|
| plan — Step 표와 `Na` 분할이 확정된 뒤(계약 9, §9 커밋 경계 답 뒤) | `issueUrl`·`milestone`·`milestoneUrl`·`steps`·`tasks` |
| 재플랜 — 델타 plan 표가 확정된 뒤 | 위 다섯 키를 다시 — 전체 수·예정 커밋 수가 바뀌었을 수 있다. `done` 은 건드리지 않는다 |
| step — 작업 항목을 닫을 때(계약 6) | `done` 에 그 Step 번호를 더한다 |

- **닫는 커밋에서만 `done` 을 쓴다** — 닫기 전 커밋은 그 Step 이 진행 중이다
- **체크박스 동기화가 실패해도 `done` 은 쓴다** — 로컬 기록이라 호스트 실패와 상관없다
- **구현 중 하위 작업이 늘어도 `tasks` 를 고치지 않는다** — 힌트 줄이 `commit 5/4` 처럼 계획보다 늘었음을 그대로 보인다
