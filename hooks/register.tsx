// 힌트 줄 mod — 프롬프트 아래 힌트 줄(권한 모드·`? for shortcuts` 줄) 끝에 작업 진행을 붙인다(#86).
//
//   %2 · #86 · Step 1/3 · commit 3/4 진행 중
//
// 값은 네트워크 없이 로컬 git 과 진행 메모(references/progress-memo.md)로만 계산한다.
// 힌트 줄은 프롬프트를 그릴 때마다 다시 그려져서, 계산은 세션 시작·턴 끝·Bash 호출 뒤에만 하고
// 그리는 쪽은 저장해 둔 값을 읽기만 한다.
//
// 그리는 법 — 엔진이 그린 줄(권한 모드 표시가 든 줄)을 트리 안에 그대로 두고 그 옆에 링크를 붙인다.
// 트리가 거부되면 .catch 가 링크 없는 tail 글자로 물러선다. 터미널이 아니면 손대지 않는다 —
// 다른 화면은 tail 을 그리지 않는다.
//
// modules 를 모르는 Claude Code 는 이 파일을 읽지 않고, 명령 훅(hooks.json 의 "hooks")은 그대로 돈다.

import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { Progress } from '../types'

const progress = atom({ plugin: 'wtflow', key: 'progress' } as const, null)

/** Step 커밋 수를 셀 때 기준점 후보 — 앞쪽부터가 아니라 셋 중 가장 가까운 것을 쓴다 */
const BASES = ['origin/develop', 'develop', 'origin/main', 'main']

const MIRROR = /-(\d{3})$/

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

/** `1=0 2=2 3=0` 에서 그 Step 의 예정 커밋 수 — 없으면 0 */
function plannedOf(tasks: string | undefined, step: number): number {
  for (const pair of (tasks ?? '').split(/\s+/)) {
    const [n, count] = pair.split('=')
    if (Number(n) === step) return Number(count) || 0
  }

  return 0
}

/** 지금 Step 의 커밋 수 — 바로 앞 경계(다른 mirror tip 또는 기준 브랜치와 갈라진 곳)부터 이 mirror tip 까지 */
async function stepCommits($: EngineInterface, tip: string, others: string[]): Promise<number> {
  const bounds: string[] = []

  for (const other of others) {
    if (other !== tip && (await gitOk($, ['merge-base', '--is-ancestor', other, tip]))) bounds.push(other)
  }
  for (const base of BASES) {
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

/** 지금 워크트리의 진행 — 작업 브랜치(`<prefix>/#<N>-<slug>` · `#L<N>`)가 아니면 null */
async function compute($: EngineInterface): Promise<Progress | null> {
  const head = await git($, ['symbolic-ref', '--quiet', '--short', 'HEAD'])
  if (head === null) return null

  // mirror(-NNN)·스쿼시(-squash)를 체크아웃했어도 그 작업의 진행을 보인다
  const accumulator = head.replace(/-(\d{3}|squash)$/, '')
  const matched = /^[^/]+\/#(L?\d+)-./.exec(accumulator)
  if (matched === null) return null

  const memo = await readMemo($)
  const steps = Number(memo.get('steps')) || 0
  const total = steps > 0 ? `/${steps}` : ''

  // 지금 Step = HEAD 의 조상인 mirror 중 HEAD 에 가장 가까운 것 — Step 은 번호 순서와 다르게 닫힐 수 있어
  // 번호로 고르지 않는다. 커밋 시각도 같은 초에 겹칠 수 있어 거리로 잰다
  const listed = await git($, [
    'for-each-ref',
    '--format=%(refname:short) %(objectname)',
    `refs/heads/${accumulator}-*`,
  ])
  const mirrors = (listed ?? '')
    .split('\n')
    .map(row => row.split(' '))
    .filter(([name]) => name !== undefined && name.startsWith(`${accumulator}-`) && MIRROR.test(name))
    .map(([name, tip]) => ({ step: Number(MIRROR.exec(name ?? '')?.[1]), tip: tip ?? '' }))

  let current: { step: number; tip: string } | undefined
  let nearest = Number.POSITIVE_INFINITY
  for (const mirror of mirrors) {
    if (!(await gitOk($, ['merge-base', '--is-ancestor', mirror.tip, 'HEAD']))) continue
    const distance = Number(await git($, ['rev-list', '--count', `${mirror.tip}..HEAD`]))
    if (Number.isFinite(distance) && distance < nearest) {
      nearest = distance
      current = mirror
    }
  }

  let rest: string
  if (current === undefined) {
    rest = `Step 0${total} 착수 전`
  } else {
    const count = await stepCommits($, current.tip, mirrors.map(m => m.tip))
    const planned = plannedOf(memo.get('tasks'), current.step)
    const commits = planned > 0 ? `${count}/${planned}` : `${count}`
    const done = (memo.get('done') ?? '').split(/\s+/).includes(String(current.step))
    rest = `Step ${current.step}${total} · commit ${commits} ${done ? '완료' : '진행 중'}`
  }

  return {
    milestone: memo.get('milestone') || undefined,
    milestoneUrl: memo.get('milestoneUrl') || undefined,
    issue: `#${matched[1]}`,
    issueUrl: memo.get('issueUrl') || undefined,
    rest,
  }
}

/** 다시 계산해 저장 — 같으면 쓰지 않아 다시 그리지 않는다 */
async function refresh($: EngineInterface): Promise<void> {
  const next = await compute($)
  const before = await read($, progress)
  if (JSON.stringify(next) === JSON.stringify(before)) return

  await update($, progress, () => next)
}

/** 링크 없이 붙일 때의 글자 */
function plain(p: Progress): string {
  return [p.milestone, p.issue, p.rest].filter(Boolean).join(' · ')
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    const started = await next(e)
    await refresh($)

    return started
  }).catch(($, e, next) => next(e))

  on('turn.complete', async ($, e, next) => {
    const done = await next(e)
    await refresh($)

    return done
  }).catch(($, e, next) => next(e))

  // 커밋·브랜치 생성·체크아웃은 대개 Bash 로 일어난다
  on('tool.call', { tool: 'Bash' }, async ($, e, next) => {
    const ran = await next(e)
    await refresh($)

    return ran
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'PromptHint' }, async ($, e, next) => {
    const p = await read($, progress)
    if (p === null || e.surface !== 'terminal') return next(e)

    const { Box, Link, Text } = $.ui.resolve(e)
    const line = await next(e)
    const mark = (label: string, href: string | undefined) =>
      href === undefined ? label : <Link href={href}>{label}</Link>

    // 엔진 줄은 폭을 다 차지하려 해서 그대로 두면 붙인 글자가 아랫줄로 밀린다 —
    // 엔진 줄을 줄어들 수 있는 상자에 담고, 붙인 글자는 줄어들지 않게 둔다
    return (
      <Box flexDirection="row" flexWrap="nowrap">
        <Box flexShrink={1} flexGrow={0}>
          {line}
        </Box>
        <Box flexShrink={0}>
          <Text dimColor wrap="truncate">
            {' · '}
            {p.milestone === undefined ? null : mark(p.milestone, p.milestoneUrl)}
            {p.milestone === undefined ? null : ' · '}
            {mark(p.issue, p.issueUrl)}
            {` · ${p.rest}`}
          </Text>
        </Box>
      </Box>
    )
  }).catch(async ($, e, next) => {
    // 트리가 거부되면 링크 없이 엔진이 그리는 tail 로 물러선다
    if (next.called) return next(e)
    const p = await read($, progress)

    return p === null ? next(e) : next({ ...e, props: { ...e.props, tail: ` · ${plain(p)}` } })
  })
}
