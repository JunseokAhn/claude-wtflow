# 브랜치 메모

작업 브랜치(accumulator)에 붙여 두는 `git config` 값. **plan·step 이 쓰고, 힌트 줄 mod 와 세션 이름 훅이 읽는다.**
**`plan`(계약 4·9)·`step`(계약 6) 이 쓰기 전에 읽는다.**

**Why:** 힌트 줄은 프롬프트를 그릴 때마다 새로 계산된다. 거기서 이슈 본문을 호스트에서 읽으면 화면마다 네트워크를 탄다.
계획을 정하는 자리(plan)와 작업 항목을 닫는 자리(step)가 이미 그 값을 알고 있으니 그때 로컬에 적어 둔다.

## 칸

키는 전부 `branch.<accumulator>.<칸>` 이다 — `git config "branch.<accumulator>.wtflowSteps" 3`.

| 칸 | 값 | 쓰는 자리 | 빈 칸이면 |
|---|---|---|---|
| `wtflowTitle` | 짧은 작업 이름 — `힌트 줄 진행 표시` | plan 계약 4 | 세션 이름이 slug 로 |
| `wtflowIssueUrl` | 이슈 링크 — 호스트는 웹 URL, 로컬 이슈는 `file://<메인 체크아웃>/.claude/issues/L<N>.md` | plan 계약 9 | 이슈 번호를 링크 없이 |
| `wtflowMilestone` | 마일스톤 표기 — 호스트 `%<식별자>` · 로컬 `%L<N>` | plan 계약 9 | 마일스톤 칸을 뺌 |
| `wtflowMilestoneUrl` | 마일스톤 링크 — 호스트는 웹 URL, 로컬 마일스톤은 note 파일 `file://` | plan 계약 9 | 마일스톤 표기를 링크 없이 |
| `wtflowSteps` | 작업 항목 수 — `3` | plan 계약 9 | `Step <지금>` 만 (전체 수 없음) |
| `wtflowTasks` | Step 마다 예정 커밋 수(`Na` 하위 작업 수) — `1=0 2=2 3=0` | plan 계약 9 | `commit <현재>` 만 |
| `wtflowDone` | 닫은 Step 번호 — `1 3` | step 계약 6 | 전부 진행 중으로 |

- **값은 한 줄이다** — 칸마다 `git config` 한 번. 여러 값은 공백으로 잇는다
- **`wtflowTasks` 의 0 은 하위 작업이 없다는 뜻이다** — 그 Step 은 예정 수 없이 현재 커밋 수만 보인다
- **`wtflowDone` 은 번호 목록이다** — Step 을 번호 순서와 다르게 닫을 수 있다(`wtflow:step` 의 `## mirror 불변식`). 이미 있는 번호는 다시 넣지 않는다
- **마일스톤 표기는 모든 호스트에서 `%` 다** — GitLab 의 마일스톤 참조 표기를 빌린다. GitHub 에는 공식 표기가 없다.
  식별자는 note 경로에 쓰는 것과 같다(`host-adapter.md` 의 `## 마일스톤` — GitLab `iid` · GitHub `number`)

## 값의 출처

| 칸 | 호스트 이슈 | 로컬 이슈 |
|---|---|---|
| `wtflowIssueUrl` | 계약 1 의 이슈 조회 응답 — GitHub `url` · GitLab `web_url` | 메인 체크아웃 경로 + `.claude/issues/L<N>.md` |
| `wtflowMilestone`·`wtflowMilestoneUrl` | 계약 6b 의 마일스톤 배정 — 링크는 note 머리의 `web_url`, note 가 없으면 GitHub `<저장소 URL>/milestone/<number>` · GitLab 마일스톤 응답 `web_url` | `view L<N> --milestone` 의 `L<M>` — 링크는 그 note 파일 |

- **응답에 없는 값을 지어내지 않는다** — 링크를 못 구하면 그 칸을 비운다. 힌트 줄은 링크 없이 글자만 보인다
- **마일스톤 배정이 없으면 두 칸 다 쓰지 않는다.** 재플랜에서 배정이 풀렸으면 `git config --unset` 으로 지운다

## 쓰는 때

| 때 | 칸 |
|---|---|
| plan — 워크트리를 만들 때(계약 4) | `wtflowTitle` |
| plan — Step 표와 `Na` 분할이 확정된 뒤(계약 9, §9 커밋 경계 답 뒤) | `wtflowIssueUrl`·`wtflowMilestone`·`wtflowMilestoneUrl`·`wtflowSteps`·`wtflowTasks` |
| 재플랜 — 델타 plan 표가 확정된 뒤 | 위 다섯 칸을 다시 — 전체 수가 바뀌었을 수 있다. `wtflowDone` 은 건드리지 않는다 |
| step — 작업 항목을 닫을 때(계약 6) | `wtflowDone` 에 그 Step 번호를 더한다 |

- **닫는 커밋에서만 `wtflowDone` 을 쓴다** — 닫기 전 커밋은 그 Step 이 진행 중이다
- **체크박스 동기화가 실패해도 `wtflowDone` 은 쓴다** — 로컬 기록이라 호스트 실패와 상관없다
- 정리할 것이 따로 없다 — `git branch -m` 이면 따라가고 `-D`(`wtflow-clean`)면 같이 지워진다
- 표준 칸 `description` 을 쓰지 않는다 — format-patch·request-pull 도 읽는 칸이라 이미 쓰는 사람과 겹친다
