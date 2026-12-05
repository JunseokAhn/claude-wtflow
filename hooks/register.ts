// 힌트 줄 mod — 프롬프트 아래 힌트 줄(권한 모드·`? for shortcuts` 줄) 끝에 작업 진행을 붙인다(#86).
//
//   %2 › #86 › Step 1/3 › Task 3/4 … → /wtflow:auto --no-quiz   (앞의 ` · ` 는 엔진이 tail 앞에 붙인다)
//   `→` 뒤는 칠 다음 명령 — Tab 제안과 같은 판정(#94·#98). 작업 브랜치 밖에서는 `#? → /wtflow:issue` 꼴
//
// 값은 네트워크 없이 로컬 git 과 진행 메모(references/progress-memo.md)로만 계산한다.
// 힌트 줄은 프롬프트를 그릴 때마다 다시 그려져서, 계산은 세션 시작·턴 끝·Bash 호출 뒤에만 하고
// 그리는 쪽은 저장해 둔 값을 읽기만 한다.
//
// 그리는 법 — 엔진 줄의 tail 글자로만 붙인다. 링크는 걸지 않는다:
// 링크를 걸려면 엔진 줄을 트리에 넣어 직접 그려야 하는데, 엔진 줄이 한 줄을 통째로 차지해
// 붙인 부분이 늘 아랫줄로 밀렸다(2.1.330). tail 은 같은 줄 끝에 붙고 폭이 모자라면 엔진이 자른다.
// 터미널 밖 화면은 아직 tail 을 그리지 않는다.
//
// modules 를 모르는 Claude Code 는 이 파일을 읽지 않고, 명령 훅(hooks.json 의 "hooks")은 그대로 돈다.

import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Progress } from '../types'

const progress = atom({ plugin: 'wtflow', key: 'progress' } as const, null)
const pendingIssue = atom({ plugin: 'wtflow', key: 'pendingIssue' } as const, null)

/** Step 커밋 수를 셀 때 기준점 후보 — 앞쪽부터가 아니라 셋 중 가장 가까운 것을 쓴다 */
const BASES = ['origin/develop', 'develop', 'origin/main', 'main']

const MIRROR = /-(\d{3})$/

/**
 * 작업 브랜치(accumulator) — `<prefix>/#<N>-<slug>` 또는 slug 없는 `<prefix>/#<N>`(N 은 `94` · `L3`).
 * 번호 뒤는 끝이거나 `-` 여야 한다 — 막지 않으면 `#83` 작업이 `#830` 브랜치를 제 것으로 읽는다(#83)
 */
const WORK = /^[^/]+\/#(L?\d+)(?:-.+)?$/

/**
 * 새 mirror·스쿼시가 붙는 이름 — 작업 브랜치에서 slug 를 뗀 `<prefix>/#<N>`(#83).
 * 작업 브랜치는 머지 메시지에 설명이 남게 slug 를 갖고, 꼬리를 다는 브랜치만 짧게 둔다
 */
function mirrorBase(accumulator: string): string {
  return /^[^/]+\/#L?\d+/.exec(accumulator)?.[0] ?? accumulator
}

/** 칸 구분 — 마일스톤 › 이슈 › Step › Task 로 좁혀 들어가는 경로로 읽히게 */
const SEP = ' › '

/** Step 상태 — 폭을 아끼려 글자 대신 기호. 뜻은 README 의 `### 힌트 줄 진행 표시` */
const STATE = { done: '✓', working: '…', ready: '○' } as const

/** git 을 돌려 성공이면 stdout, 실패면 null */
async function git($: EngineInterface, args: string[]): Promise<string | null> {
  const ran = await $.process.run(['git', ...args])

  return ran.exitCode === 0 ? ran.stdout.trim() : null
}

/** git 을 돌려 종료 코드가 0 인지 — merge-base --is-ancestor 용 */
async function gitOk($: EngineInterface, args: string[]): Promise<boolean> {
  const ran = await $.process.run(['git', ...args])

  return ran.exitCode === 0
}

/** 진행 메모 `<git-dir>/wtflow-memo` 의 `키=값` 줄 — 없으면 빈 Map */
async function readMemo($: EngineInterface): Promise<Map<string, string>> {
  const memo = new Map<string, string>()
  const dir = await git($, ['rev-parse', '--absolute-git-dir'])
  if (dir === null) return memo

  const ran = await $.process.run(['cat', `${dir}/wtflow-memo`])
  if (ran.exitCode !== 0) return memo

  for (const line of ran.stdout.split('\n')) {
    const at = line.indexOf('=')
    if (at > 0) memo.set(line.slice(0, at).trim(), line.slice(at + 1).trim())
  }

  return memo
}

/** `1=0 2=2 3=0` 에서 그 Step 의 예정 커밋 수 — 하위 작업을 안 나눈 Step(0·없음)은 커밋 하나짜리라 1 */
function plannedOf(tasks: string | undefined, step: number): number {
  for (const pair of (tasks ?? '').split(/\s+/)) {
    const [n, count] = pair.split('=')
    if (Number(n) === step) return Math.max(1, Number(count) || 0)
  }

  return 1
}

/**
 * 지금 Step 의 커밋 수 — mirror 의 reflog 에 남은 서로 다른 커밋 수.
 *
 * step 스킬과 훅(guard-direct-commit.sh)은 커밋마다 그 Step 의 mirror 를 새 커밋으로 옮긴다.
 * 그래서 끝난 Step 을 나중에 고쳐 커밋이 다른 Step 사이에 끼어도 Step 마다 따로 센다.
 * 경계부터 세면 끼어든 다른 Step 의 커밋 뒤만 세게 된다. reflog 가 없으면(만료·꺼짐) 경계 셈으로 물러선다.
 */
async function stepCommits(
  $: EngineInterface,
  accumulator: string,
  name: string,
  tip: string,
  others: string[],
): Promise<number> {
  const logged = await git($, ['reflog', 'show', '--format=%H', `refs/heads/${name}`])
  const seen = new Set((logged ?? '').split('\n').filter(Boolean))
  if (seen.size > 0) return seen.size

  return countFromBound($, accumulator, tip, others)
}

/**
 * 기준점 후보 — 선행 브랜치에서 분기한 작업(#109)이면 그 브랜치를 앞에 더한다.
 * 선행이 안 들어간 동안 기본 브랜치와 갈라진 곳은 선행 커밋까지 세게 된다. 가장 가까운 것을 쓰므로 더하기만 하면 된다
 */
async function basesOf($: EngineInterface, accumulator: string): Promise<string[]> {
  const pred = await git($, ['config', '--get', `branch.${accumulator}.wtflowBase`])

  return pred ? [pred, ...BASES] : BASES
}

/** reflog 가 없을 때 — 바로 앞 경계(다른 mirror tip 또는 기준 브랜치와 갈라진 곳)부터 이 mirror tip 까지 */
async function countFromBound($: EngineInterface, accumulator: string, tip: string, others: string[]): Promise<number> {
  const bounds: string[] = []

  for (const other of others) {
    if (other !== tip && (await gitOk($, ['merge-base', '--is-ancestor', other, tip]))) bounds.push(other)
  }
  for (const base of await basesOf($, accumulator)) {
    const found = await git($, ['merge-base', tip, base])
    if (found !== null) bounds.push(found)
  }

  let least = Number.POSITIVE_INFINITY
  for (const bound of bounds) {
    const count = Number(await git($, ['rev-list', '--count', `${bound}..${tip}`]))
    if (Number.isFinite(count) && count < least) least = count
  }

  return Number.isFinite(least) ? least : 0
}

/**
 * 작업 브랜치 밖의 표시(#98) — 막 만든 이슈가 있으면 `#N → /wtflow:plan N`,
 * 이슈 없이 바꾼 코드가 있으면 `#? → /wtflow:issue`, 둘 다 아니면 null(아무것도 안 붙임).
 * 판정은 Tab 제안(#94)과 같은 함수를 써서 힌트 줄과 제안이 늘 같은 명령을 가리킨다
 */
async function outside($: EngineInterface): Promise<Progress | null> {
  const pending = await read($, pendingIssue)
  if (pending !== null) return { issue: `#${pending}`, rest: '', next: `/wtflow:plan ${pending}` }

  return (await issueLessChange($)) ? { issue: '#?', rest: '', next: '/wtflow:issue' } : null
}

type Mirror = { name: string; step: number; tip: string }

/**
 * 이 작업의 mirror — 이름·Step 번호·tip. 두 꼴을 다 읽는다(#83):
 * 번호에 바로 붙은 `<prefix>/#<N>-NNN`, 예전 꼴 작업 브랜치 이름에 붙은 `<prefix>/#<N>-<slug>-NNN`
 */
async function mirrorsOf($: EngineInterface, accumulator: string): Promise<Mirror[]> {
  const owners = [...new Set([mirrorBase(accumulator), accumulator])]
  const listed = await git($, [
    'for-each-ref',
    '--format=%(refname:short) %(objectname)',
    ...owners.map(owner => `refs/heads/${owner}-*`),
  ])

  return (listed ?? '')
    .split('\n')
    .map(row => row.split(' '))
    // 꼬리가 정확히 `-NNN` 인 것만 — `feat/#83` 의 글롭은 다른 작업 브랜치 `feat/#83-<slug>` 의 mirror 도 받는다
    .filter(([name]) => name !== undefined && owners.some(owner => /^-\d{3}$/.test(name.slice(owner.length)) && name.startsWith(owner)))
    .map(([name, tip]) => ({ name: name ?? '', step: Number(MIRROR.exec(name ?? '')?.[1]), tip: tip ?? '' }))
}

/** 지금 워크트리의 진행 — 작업 브랜치(`<prefix>/#<N>-<slug>` · `#L<N>-<slug>`)가 아니면 그 밖의 표시(outside) */
async function compute($: EngineInterface): Promise<Progress | null> {
  const work = await workBranch($)
  if (work === null) return outside($)
  const { accumulator, issue } = work

  const memo = await readMemo($)
  const steps = Number(memo.get('steps')) || 0
  const mirrors = await mirrorsOf($, accumulator)

  // 계획 전 — Step 이 아직 없으니 Step 칸 대신 칠 명령을 보인다(#98).
  // 메모가 없어도 mirror 가 있으면 계획 뒤다 — 메모 쓰기가 막혔던 브랜치를 계획 전으로 읽지 않는다(#99)
  if (steps === 0 && mirrors.length === 0) return { issue: `#${issue}`, rest: '', next: `/wtflow:plan ${issue}` }
  const total = steps > 0 ? `/${steps}` : ''

  // 지금 Step = HEAD 의 조상인 mirror 중 HEAD 에 가장 가까운 것 — Step 은 번호 순서와 다르게 닫힐 수 있어
  // 번호로 고르지 않는다. 커밋 시각도 같은 초에 겹칠 수 있어 거리로 잰다

  let current: Mirror | undefined
  let nearest = Number.POSITIVE_INFINITY
  for (const mirror of mirrors) {
    if (!(await gitOk($, ['merge-base', '--is-ancestor', mirror.tip, 'HEAD']))) continue
    const distance = Number(await git($, ['rev-list', '--count', `${mirror.tip}..HEAD`]))
    if (Number.isFinite(distance) && distance < nearest) {
      nearest = distance
      current = mirror
    }
  }

  // 닫은 Step 번호 — 전부 닫았으면 마지막으로 고친 Step 대신 전체 완료를 보인다.
  // 끝난 Step 을 나중에 고치면 그 Step 이 「지금 Step」 으로 잡혀 남은 일이 있는 것처럼 읽혔다
  const closed = new Set((memo.get('done') ?? '').split(/\s+/).filter(Boolean).map(Number))
  const allClosed = steps > 0 && Array.from({ length: steps }, (_, i) => i + 1).every(n => closed.has(n))

  let rest: string
  if (allClosed) {
    rest = `완료 ${steps}/${steps} ${STATE.done}`
  } else if (current === undefined) {
    rest = `Step 0${total} ${STATE.ready}`
  } else {
    const count = await stepCommits($, accumulator, current.name, current.tip, mirrors.map(m => m.tip))
    const planned = plannedOf(memo.get('tasks'), current.step)
    // 계획보다 커밋이 늘면 분모도 따라간다 — 하위 작업 계획은 이슈에 남지 않아 넘친 수를 보일 까닭이 없다
    const tasks = `${count}/${Math.max(planned, count)}`
    const done = closed.has(current.step)
    rest = `Step ${current.step}${total}${SEP}Task ${tasks} ${done ? STATE.done : STATE.working}`
  }

  return {
    milestone: memo.get('milestone') || undefined,
    issue: `#${issue}`,
    rest,
    // Tab 제안과 같은 판정을 그대로 불러 힌트 줄과 제안이 어긋나지 않게 한다(#98) — auto --no-quiz · mr
    next: (await nextCommand($)) ?? undefined,
  }
}

/** 기본 브랜치 이름 — 이 브랜치가 origin 보다 앞선 것은 `merge --into develop` 결과와 구별할 수 없어 세지 않는다 */
const DEFAULTS = new Set(['develop', 'main', 'master'])

/**
 * 이슈 없이 바꾼 코드가 있나(#94) — 작업 브랜치(`/#<N>` · `/#L<N>`, 예전 `/+<slug>`)가 아닌 곳에서
 *   ① 추적 파일에 커밋 안 한 변경이 있거나
 *   ② 기본 브랜치도 작업 브랜치도 아닌 브랜치가 기본 브랜치보다 앞선 커밋을 가졌으면 참.
 * git 저장소가 아니거나 HEAD 가 브랜치에 없으면(detached) 거짓 — 판정 못 하면 제안을 건드리지 않는다.
 */
async function issueLessChange($: EngineInterface): Promise<boolean> {
  const head = await git($, ['symbolic-ref', '--quiet', '--short', 'HEAD'])
  if (head === null) return false

  const accumulator = head.replace(/-(\d{3}|squash)$/, '')
  if (WORK.test(accumulator) || /^[^/]+\/\+./.test(accumulator)) return false

  const dirty = await git($, ['status', '--porcelain', '--untracked-files=no'])
  if (dirty !== null && dirty !== '') return true

  if (DEFAULTS.has(head)) return false
  for (const base of BASES) {
    const ahead = await git($, ['rev-list', '--count', `${base}..HEAD`])
    if (ahead !== null) return Number(ahead) > 0
  }

  return false
}

/** 작업 브랜치면 accumulator 와 이슈 번호(`94` · `L3`), 아니면 null — mirror·스쿼시를 체크아웃해도 그 작업으로 본다 */
async function workBranch($: EngineInterface): Promise<{ accumulator: string; issue: string } | null> {
  const head = await git($, ['symbolic-ref', '--quiet', '--short', 'HEAD'])
  if (head === null) return null

  const accumulator = head.replace(/-(\d{3}|squash)$/, '')
  const issue = WORK.exec(accumulator)?.[1]

  return issue === undefined ? null : { accumulator, issue }
}

/** 작업 브랜치면 이슈 번호, 아니면 null */
async function workIssue($: EngineInterface): Promise<string | null> {
  return (await workBranch($))?.issue ?? null
}

/** 답변이 안내한 `/wtflow:plan <N>` 의 번호 — 이슈를 막 만든 턴의 끝맺음. 여럿이면 마지막 것 */
function plannedIssue(answer: string): string | null {
  const found = [...answer.matchAll(/\/wtflow:plan\s+(L?\d+)\b/g)]

  return found.length > 0 ? (found[found.length - 1]?.[1] ?? null) : null
}

/**
 * 지금 단계에서 칠 다음 명령(#94) — 판정은 로컬 git·진행 메모만, 이슈 번호만 직전 답변에서.
 *   작업 브랜치 : 계획 전 → plan · 남은 항목 있음 → auto --no-quiz · 전부 닫힘 → mr
 *                 메모 없음 + mirror 있음 → next — 남은 항목 수를 모르니 이슈를 읽는 명령으로(#99)
 *   작업 브랜치 밖 : 막 만든 이슈 → plan <N> · 이슈 없는 변경 → issue
 * `--no-ask` 는 결정·의도 재확인까지 끄므로 제안하지 않는다 — 사용자가 직접 칠 때만 쓴다
 *
 * 메모가 이슈보다 낡았을 수 있다 — 다른 세션이 이슈에 작업 항목을 더하면 메모의 steps 가 모자란다.
 * 이슈를 이미 읽는 스킬(step·next·mr)이 그때 메모를 다시 맞추므로 여기서는 호스트를 부르지 않는다
 */
async function nextCommand($: EngineInterface): Promise<string | null> {
  const work = await workBranch($)
  if (work !== null) {
    const { accumulator, issue } = work
    const memo = await readMemo($)
    const steps = Number(memo.get('steps')) || 0
    if (steps === 0) return (await mirrorsOf($, accumulator)).length > 0 ? '/wtflow:next' : `/wtflow:plan ${issue}`

    const closed = new Set((memo.get('done') ?? '').split(/\s+/).filter(Boolean).map(Number))
    const allClosed = Array.from({ length: steps }, (_, i) => i + 1).every(n => closed.has(n))

    return allClosed ? '/wtflow:mr' : '/wtflow:auto --no-quiz'
  }

  const pending = await read($, pendingIssue)
  if (pending !== null) return `/wtflow:plan ${pending}`

  return (await issueLessChange($)) ? '/wtflow:issue' : null
}

/** 다시 계산해 저장 — 같으면 쓰지 않아 다시 그리지 않는다 */
async function refresh($: EngineInterface): Promise<void> {
  const next = await compute($)
  const before = await read($, progress)
  if (JSON.stringify(next) === JSON.stringify(before)) return

  await update($, progress, () => next)
}

/** 힌트 줄 끝에 붙일 글자 */
/** 다음 명령 앞 표시 — 경로(`›`)와 갈라 `→` 뒤는 칠 명령으로 읽히게(#98) */
const NEXT = ' → '

function plain(p: Progress): string {
  const path = [p.milestone, p.issue, p.rest].filter(Boolean).join(SEP)

  return p.next ? `${path}${NEXT}${p.next}` : path
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const started = await next(e)
    await refresh($)

    return started
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    const done = await next(e)

    // 이슈를 막 만든 턴이면 그 번호를 들고 있다가 plan 을 제안한다. 작업 브랜치에 들어가면 놓는다.
    // 힌트 줄이 이 값을 읽으므로 다시 계산하기 전에 쓴다 — 거꾸로면 한 턴 늦게 보인다
    if ((await workIssue($)) !== null) {
      await update($, pendingIssue, () => null)
    } else {
      const made = plannedIssue(e.answer)
      if (made !== null) await update($, pendingIssue, () => made)
    }
    await refresh($)

    return done
  }).catch(($, e, next) => next(e))

  // 커밋·브랜치 생성·체크아웃은 대개 Bash 로 일어난다
  on('tool.call', { tool: 'Bash' }, async ($, e, next) => {
    const ran = await next(e)
    await refresh($)

    return ran
  }).catch(($, e, next) => next(e))

  // 엔진이 턴 뒤에 내는 Tab 제안을 wtflow 의 다음 단계로 바꾼다(#94).
  // 다른 플러그인이 낸 제안(origin.kind === 'plugin')은 건드리지 않는다
  on('prompt.suggest', async ($, e, next) => {
    if (e.origin.kind !== 'suggestion') return next(e)

    const command = await nextCommand($)
    if (command !== null) return next({ ...e, text: command })

    // 단계를 판정 못 해도 엔진이 옵션 없는 auto 를 냈으면 퀴즈만 끈다 — 결정·의도 재확인은 남는다(#85 흡수)
    if (/^\/wtflow:auto\s*$/.test(e.text)) return next({ ...e, text: '/wtflow:auto --no-quiz' })

    return next(e)
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'PromptHint' }, async ($, e, next) => {
    const p = await read($, progress)
    if (p === null) return next(e)

    return next({ ...e, props: { ...e.props, tail: plain(p) } })
  }).catch(($, e, next) => next(e))
}
