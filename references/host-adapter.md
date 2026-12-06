# 이슈 호스트 어댑터

이슈를 읽고 쓰는 스킬이 공유하는 규칙. **어느 호스트인지 판별하는 자리를 여기 하나로 둔다.**
**`issue`·`plan`·`step`·`next`·`milestone`·`summary`·`briefing` 이 시작 전에 읽는다. `merge` 는 `--close` 를 받았을 때만, `mr` 은 이슈 작업일 때만 읽는다.**

브랜치 이름·Step 모델·note 종류은 `worktree-discipline.md`, 커밋 메시지 형식은
`commit-convention.md` 를 본다.

## 판별은 번호 → remote 주소 순서로 — 묻지 않는다

**먼저 이슈 번호를 본다.** 번호가 `L<N>`(인자 `L12`·`#L12`, 브랜치 `<prefix>/#L<N>-<slug>`)이면
remote 와 상관없이 **로컬 이슈**다 — 아래 `## 로컬 이슈`. 호스트 저장소에서도 로컬 이슈를 쓸 수 있어서
remote 를 먼저 보면 로컬 이슈 작업이 호스트 CLI 로 새어 나간다.

번호가 정수면 `git remote get-url origin` 의 호스트 부분만 본다. `-R <repo>` 처럼 다른 저장소를
명시받았으면 그 주소로 판별한다.

| remote 호스트 | 호스트 | CLI |
|---|---|---|
| `github.com` | GitHub | `gh` |
| `gitlab.com` | GitLab | `glab` |
| Gitea·Forgejo·Codeberg | Gitea 계열 | `tea` |
| remote 없음 | 호스트 없음 | 이슈를 만들 때만 「로컬 이슈로 만들까요」 를 묻는다 — `## 로컬 이슈` |
| 그 외 | 판별 실패 | 아래 `## 판별이 안 되면 묻는다` |

- **자체호스팅은 주소만으로 판별하지 못한다.** `gitlab.example.com` 처럼 이름에 단서가 있으면 그걸 쓴다
- `tea` 는 Gitea 서버용으로 만들어졌다. Forgejo·Codeberg 는 Gitea 에서 갈라져 나온 것이라
  대체로 통하지만 **공식 문서가 보장하지는 않는다** — 실패하면 API 로 내려간다

## 판별이 안 되면 묻는다 — CLI 를 하나씩 시험하지 않는다

주소에 단서가 없으면 사용자에게 어느 호스트인지 묻고 멈춘다 — 로컬 이슈는 보기에 넣지 않는다(`--local` 로만 켠다).
`gh` → 실패 → `glab` → 실패 → `tea` 순으로 찔러보지 않는다.

**Why:** 실패한 호출이 남기는 것이 호스트마다 다르다. 조회는 대개 무해하지만 생성·수정이
섞이면 어디까지 반영됐는지 알 수 없게 된다. 판별은 쓰기 전에 끝나 있어야 한다.

## CLI 가 실패하면 에러를 읽는다 — 다른 CLI 로 재시도하지 않는다

각 CLI 는 남의 호스트에서 실패할 때 이유를 밝힌다. `glab` 은 설정된 remote 까지 찍어준다:

```
ERROR: could not determine base repository: none of the git remotes
configured for this repository point to a known GitLab host.
Configured remotes: github.com
```

이 메시지가 곧 판별 결과다. 읽고 이 문서의 표로 돌아온다.

## CLI 로 안 되는 것은 API 로 내려간다

CLI 하위명령이 없거나 호스트마다 모델이 다른 작업(마일스톤이 대표적)은 raw API 를 쓴다.
**통로가 호스트마다 다르고, Gitea 계열에는 아예 없다:**

| CLI | raw API 통로 |
|---|---|
| `gh` | `gh api` |
| `glab` | `glab api` |
| `tea` | **없음** — `curl` + 토큰 |
| 판별 실패 | 해당 없음 (위에서 이미 멈춘다) |

- 표에 없는 호스트(Bitbucket 등)도 CLI 가 없으니 전부 이 경로다
- ⚠️ **API 로 내려가도 본문 쓰기는 그대로 계약 대상이다** — `body-rewrite.md`

## 이슈 명령 대응 — 스킬은 이 표를 보고 부른다

각 스킬 본문에 한 호스트의 명령을 박아두지 않는다. **하는 일(왼쪽 열)로 찾아 이 표에서 꺼낸다.**

| 하는 일 | GitHub (`gh`) | GitLab (`glab`) | Gitea (`tea`) | 로컬 (`wtflow-local-issue`) |
|---|---|---|---|---|
| 이슈 본문·제목 조회 | `gh issue view <N> --json body,title` | `glab issue view <N> --output json` | `tea issue <N> --output json` | `wtflow-local-issue view L<N>` — `--body`·`--title` 로 한 칸만 |
| 이슈 생성 | `gh issue create -t … -l … -F <파일>` | `glab issue create -t … -l … -d "…"` | `tea issue create -t … -l …` | `wtflow-local-issue new -t … -l … -F <파일>` — 만든 번호 `L<N>` 한 줄 |
| 이슈 본문 쓰기 | `gh issue edit <N> --body-file <파일>` | `glab issue update <N> -d "$(cat <파일>)"` | `tea issue edit <N>` | `wtflow-local-issue edit L<N> -F <파일>` |
| 이슈 체크박스 한 줄 켜기 | `wtflow-issue-check <N> <k> [--section <섹션>]` | 같은 스크립트 | 없음 — 본문 쓰기 명령 미확인, 수동 | `wtflow-issue-check L<N> <k>` — `check` 로 넘김 |
| 이슈 닫기 | `gh issue close <N>` | `glab issue close <N>` | `tea issue close <N>` | `wtflow-local-issue close L<N>` — `closed/` 로 이동 |
| 이슈 담당자 지정 — 자기 | `gh issue edit <N> --add-assignee @me` | `glab issue update <N> --assignee <사용자>` — 사용자 이름은 `glab api user` 의 `username`, 미확인 | `tea issues edit <N> --add-assignees <사용자>` — 미확인 | 없음 — 이 PC 에만 있어 담당자가 늘 자기다 |
| 이슈 담당자 해제 — 남 | `gh issue edit <N> --remove-assignee <계정>` | `glab issue update <N> --unassign` — 미확인 | 미확인 | 없음 |
| 이슈 다시 열기 | `gh issue reopen <N>` | `glab issue reopen <N>` | `tea issue reopen <N>` | `wtflow-local-issue reopen L<N>` |
| 이슈 댓글 달기 | `gh issue comment <N> --body-file <파일>` | `glab issue note <N> -m "$(cat <파일>)"` | `tea comment <N> "$(cat <파일>)"` | 없음 |
| 이슈 날짜 조회 — 시작일·마감일 | 없음 — 날짜 칸이 없다 | `glab api "projects/<group>%2F<repo>/issues/<N>"` 의 `start_date`·`due_date` | 미확인 | 없음 — 날짜 칸은 `created` 하나 |
| 이슈 시작일 쓰기 | 없음 | `glab api --method PUT "projects/<group>%2F<repo>/issues/<N>" -f start_date=<YYYY-MM-DD>` — GitLab 19.1 부터 | 미확인 | 없음 |
| 이슈 마감일 쓰기 | 없음 | `glab api --method PUT "projects/<group>%2F<repo>/issues/<N>" -f due_date=<YYYY-MM-DD>` | 미확인 | 없음 |
| 라벨 목록 | `gh label list` | `glab label list -R <repo>` | `tea label ls` | 없음 — 라벨을 자유롭게 적는다 |
| 이슈 진행 신호 조회 — 상태·담당자·본문·연결 PR | `gh issue view <N> -R <owner>/<repo> --json state,assignees,body,closedByPullRequestsReferences` | `glab api "projects/<group>%2F<repo>/issues/<N>"` + `…/issues/<N>/related_merge_requests` | `tea issue <N> --output json` — 연결 PR 은 미확인 | `wtflow-local-issue view L<N> --state` + `--body` — 연결 PR 없음 |

⚠️ **응답 필드 이름이 다르다 — 명령만 갈아끼우면 깨진다:**

| | 본문 | 번호 |
|---|---|---|
| GitHub | **`body`** | `number` |
| GitLab | **`description`** | `iid` |
| 로컬 | **`view --body`** 출력 — JSON 이 아니다 | `L<N>` — 정수가 아니다 |

`gh issue view <N> --json description` 은 존재하지 않는 필드라 그 자리에서 실패한다.
`gh` 의 `--json` 은 필드를 **명시해야** 하고(`--output json` 처럼 통째로 주지 않는다),
없는 이름을 주면 쓸 수 있는 필드 목록과 함께 에러를 낸다.

⚠️ **본문 쓰기는 어느 호스트든 계약 대상이다** — 정당한 경로·환경변수·파일 경유는
`body-rewrite.md` 가 갖는다.

- 표에 없는 하는 일(마일스톤 등)은 `## CLI 로 안 되는 것은 API 로 내려간다` 로 간다

## 로컬 이슈 — 호스트 없이 쓰는 이슈

**이슈를 호스트에 두지 않는 저장소도 이슈 작업과 같은 흐름을 타게 하는 자리다.** 번호가 `L<N>` 인 이슈는
메인 체크아웃의 `.claude/issues/L<N>.md` 파일 하나이고, 읽고 쓰는 길은 스크립트 하나다:

```
${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-local-issue <new|view|edit|check|close|reopen|list> …
```

| | |
|---|---|
| 파일 자리 | 메인 체크아웃 `.claude/issues/` — 워크트리에서 불러도 같은 곳. 닫힌 이슈는 `closed/` |
| 번호 | `#L<N>` — 다음 번호는 `.claude/issues/`·`closed/` 를 함께 본 최댓값 + 1 |
| 파일 꼴 | 머리(`issue`·`title`·`labels`·`created`) + 이슈 템플릿과 같은 본문 |
| 커밋 제외 | 처음 쓸 때 `.git/info/exclude` 에 `.claude/issues/` 를 더한다 — 저장소 `.gitignore` 는 그대로 |
| 보이는 범위 | **그 PC 에만 있다** — 팀원이 못 본다. 공유가 필요하면 `/wtflow:issue --to-host L<N>` 으로 호스트 이슈로 옮긴다 — 작업 이름·경로도 새 번호로 바뀐다 |

- **파일을 Read·Edit·Write 로 직접 다루지 않는다** — 번호 매기기·`closed/` 이동·exclude 가 매번 같아야 하고,
  본문 쓰기는 본문 차단 훅이 지켜야 한다. 훅은 Bash 명령만 본다(`hooks/hooks.json` 의 `PreToolUse` matcher)
- **본문 쓰기는 호스트와 같은 계약이다** — `edit` 앞에 `WTFLOW_BODY_REWRITE=1`(재작성) 을 붙이고 그 경로는 `wtflow:issue --rewrite` 하나다
- **체크박스는 `edit` 가 아니라 `check` 로 켠다** — `check L<N> <k>` 는 `## 작업 항목` 의 k 번째, `--section "완료 조건"` 이면
  그 섹션의 k 번째 한 줄만 켠다. 한 줄만 바꾸는 명령이라 센티넬이 필요 없다.
  스킬은 호스트 이슈와 같은 `wtflow-issue-check L<N> <k>` 로 부른다 — 그 스크립트가 이 명령으로 넘긴다
- **표의 `없음` 칸은 건너뛰는 것이 정상 경로다** — 담당자·날짜·댓글이 없다. 경고하지 않는다
- **마일스톤은 로컬 마일스톤에만 배정한다** — `wtflow-local-issue milestone L<N> L<M>`(`## 마일스톤`). 호스트 마일스톤에는 못 넣는다
- **로컬은 `--local` 로 켠다** — `/wtflow:issue --local` 이면 호스트가 있어도 묻지 않고 로컬이다.
  묻는 것은 remote 가 아예 없을 때 하나뿐이다. 번호를 받은 뒤의 스킬은 번호만 보고 판별한다
- **MR 도 기본이 로컬이다** — 로컬 이슈 작업의 `/wtflow:mr` 은 로컬 MR, `--remote` 면 호스트 MR(`wtflow:mr` 의 `## 로컬 MR`)
  - 로컬 MR 은 메인 체크아웃 `.claude/mrs/L<N>.md` 하나다 — 번호는 로컬 이슈 그대로, 읽고 쓰는 길은 `${CLAUDE_PLUGIN_ROOT}/scripts/wtflow-local-mr`
  - 본문 쓰기는 로컬 이슈와 같은 계약이다 — `edit` 앞에 `WTFLOW_BODY_REWRITE=1`, 그 경로는 `wtflow:mr --rewrite` 하나다
  - `/wtflow:merge --into develop` 이 합친 뒤 `.claude/mrs/closed/` 로 옮긴다. 커밋 제외는 `.git/info/exclude` 의 `.claude/mrs/`

## 이슈 날짜 칸 — 있는 호스트에만 쓴다

작업 시작일·종료일을 이슈에 남기는 자리다(`wtflow:plan` 계약 7 · `wtflow:merge` 계약 9 · `wtflow:mr`).

| | 시작일 | 종료일 | 날짜 칸이 없을 때 |
|---|---|---|---|
| GitLab | `start_date` | `due_date` — 마감일 칸에 실제로 끝낸 날을 쓴다 | — |
| GitHub | 없음 | 없음 | **쓰지 않는다** — 담당자 지정·닫힘 시각이 타임라인에 이미 남는다 |
| Gitea 계열 | 미확인 | 미확인 | 확인 전까지 쓰지 않는다 |
| 로컬 이슈 | 없음 | 없음 | **쓰지 않는다** — 커밋 시각이 이미 남는다 |

- **날짜만 쓴다** — `YYYY-MM-DD`, 이 PC 의 로컬 날짜. 시각은 쓰지 않는다
- **시작일은 비었을 때만 쓴다** — 계획으로 정해 둔 시작일, 재플랜·다른 PC 의 plan 이 처음 시작한 날을 덮지 않게
- **응답에 `start_date` 필드가 없으면 그 인스턴스는 칸을 모르는 것이다**(GitLab 19.1 전) — 시작일 쓰기를 건너뛴다
- **본문 쓰기가 아니다** — 본문 플래그가 없어 `guard-body-edit.sh` 대상이 아니고 환경변수도 붙이지 않는다
- **실패해도 그 스킬의 일을 막지 않는다** — 이유 한 줄을 알리고 계획·머지·MR 은 그대로 간다

## 마일스톤 — 조직 레벨이 있는 호스트와 없는 호스트

**여기는 명령을 갈아끼우는 문제가 아니라 개념이 다른 문제다.**

| | 마일스톤이 사는 곳 | 여러 저장소가 공유 | 식별자 |
|---|---|---|---|
| GitLab | 그룹 **또는** 프로젝트 | ✅ 그룹 마일스톤 | `id`(글로벌) · `iid`(프로젝트 안 번호) |
| GitHub | 저장소만 | ❌ **조직 레벨이 없다** | `number` |
| Gitea 계열 | 저장소만 | ❌ | `id` |
| 로컬 | **로컬 마일스톤** — note 하나(`_milestone/open/L<N>-<slug>.md`). 로컬 이슈 머리의 `milestone` 칸으로 배정 | ❌ — 그 저장소의 로컬 이슈만 | `L<N>` |

**조직 레벨이 없는 호스트에서는 저장소 마일스톤으로 내리고, 여러 저장소를 묶는 일은 마일스톤 note 가 맡는다.**

- 저장소마다 **같은 제목**의 마일스톤을 만든다. 그게 사람이 보는 묶음이다
- 여러 저장소에 걸친 계약의 진실원은 원래도 note 였다(`worktree-discipline.md`). 잃는 건
  GitLab UI 에서 한 화면에 모아 보는 것뿐이고, 계약 자체는 안 잃는다
- ⚠️ **없는 조직 레벨을 흉내내지 않는다** — 조직 레벨 마일스톤이 없는 호스트에서 그걸 만들려고
  API 를 뒤지지 않는다. 없으면 없는 것이다

**note 경로에 쓰는 식별자도 다르다** — `~/.claude/notes/<group>/_milestone/open/<식별자>-<slug>.md` (닫으면 `closed/`):

| GitLab | GitHub | Gitea | 로컬 |
|---|---|---|---|
| `iid` | `number` | `id` | `L<N>` — 로컬 이슈 `view L<N> --milestone` |

- **로컬 마일스톤은 remote 가 없으면 `<group>` 자리에 저장소 폴더 이름을 쓴다** — 메인 체크아웃 폴더 이름

이슈 조회 응답에서 마일스톤 객체를 꺼낼 때 이 이름으로 읽는다. **`iid` 를 GitHub 응답에서 찾으면
비어 있고, 그러면 마일스톤이 없는 것으로 잘못 판정한다.**

### 마일스톤 설명 갱신 — 착수 표 게시

**설명은 파일로 넘긴다** — 표·백틱·줄바꿈이 인자에서 깨진다. 식별자는 경로 식별자와 다르다(GitLab 은 글로벌 `id`).

| 호스트 | 설명 갱신 | 마크다운 표 | Mermaid |
|---|---|---|---|
| GitLab 그룹 | `glab api --method PUT "groups/<group>/milestones/<id>" -F description=@<파일>` | 렌더 | 렌더 |
| GitLab 프로젝트 | `glab api --method PUT "projects/<group>%2F<repo>/milestones/<id>" -F description=@<파일>` | 렌더 | 렌더 |
| GitHub | `gh api --method PATCH repos/<owner>/<repo>/milestones/<number> -F description=@<파일>` | 렌더 | **안 됨** — 코드 블록으로 보임 |
| Gitea | `PATCH /api/v1/repos/<owner>/<repo>/milestones/<id>` (`description`) | 미확인 | 미확인 |
| 로컬 | note 의 `## 진행 순서` 절을 바꾼다 — Edit 도구, 락 안에서(`note-lock.md`) | — | — |

- **조직 레벨이 없는 호스트는 `repos:` 의 저장소마다 갱신한다** — 같은 제목의 마일스톤이 저장소마다 따로 있다
- **미확인 칸이 있는 호스트에 게시하면** 게시 뒤 마일스톤 URL 을 주고 표로 보이는지 확인을 청한다.
  확인되면 이 표의 칸을 고친다
- GitLab 행의 `-F description=@<파일>` 꼴은 아직 실행해 확인하지 않았다 — 처음 게시할 때 응답의 `description` 을 대조한다

### 마일스톤 닫기 — 열린 이슈 조회 · 닫기

`wtflow:milestone --close` 가 쓴다. **열린 이슈 조회가 먼저다** — 하나라도 남으면 닫지 않는다.

| 호스트 | 열린 이슈 조회 | 마일스톤 닫기 |
|---|---|---|
| GitLab 그룹 | `glab api "groups/<group_id>/milestones/<id>/issues?state=opened&per_page=100"` | `glab api --method PUT "groups/<group>/milestones/<id>" -f state_event=close` |
| GitLab 프로젝트 | `glab api "projects/<group>%2F<repo>/milestones/<id>/issues?state=opened&per_page=100"` | `glab api --method PUT "projects/<group>%2F<repo>/milestones/<id>" -f state_event=close` |
| GitHub | `gh issue list -R <owner>/<repo> --milestone "<제목>" --state open --json number,title` | `gh api --method PATCH repos/<owner>/<repo>/milestones/<number> -f state=closed` |
| Gitea | `tea issues ls --milestones "<제목>" --state open` — 미확인 | `PATCH /api/v1/repos/<owner>/<repo>/milestones/<id>` (`state=closed`) — 미확인 |
| 로컬 | `wtflow-local-issue list` 의 열린 이슈마다 `view L<N> --milestone` 이 이 `L<M>` 인 것 | 호출 없음 — note 를 `closed/` 로 옮기는 것이 닫기다 |

- **조직 레벨이 없는 호스트는 `repos:` 의 저장소마다 조회하고 닫는다** — 한 저장소라도 열린 이슈가 남으면 어느 저장소도 닫지 않는다
- GitLab 의 식별자는 글로벌 `id` 다 — 경로 식별자 `iid` 가 아니다(위 `### 마일스톤 설명 갱신` 과 같다)
- GitLab·Gitea 행은 아직 실행해 확인하지 않았다 — 처음 닫을 때 응답의 상태 칸(`state`)이 `closed` 인지 대조한다

## 호스트마다 다른 건 명령 이름만이 아니다

명령만 갈아끼우면 되는 줄 알고 접근하면 깨진다. 아래로 갈수록 대응이 안 되고 **정책을 정해야 한다:**

| 다른 점 | 예 | 대응 |
|---|---|---|
| 명령 이름 | `glab issue update` ↔ `gh issue edit` | 표로 대응된다 |
| 플래그 | `-d` ↔ `--body` · `--body-file`(단축 `-F`) | 표로 대응된다 |
| 응답 필드 이름 | GitLab `description` ↔ GitHub `body` | 표로 대응된다 |
| 개념 자체 | GitLab 그룹 마일스톤 — GitHub 에 없음 | **대응이 없다 — 정책** |
| 값 자체 | 라벨 `종류:*` — 저장소마다 있을 수도 없을 수도 | **대응이 없다 — 정책** |

⚠️ **아래 두 줄을 표로 풀려고 하지 않는다.** 없는 것을 억지로 대응시키면 조용히 틀린 값이
들어간다. 없으면 없다고 적고, 그때 무엇을 할지를 정해 둔다.
