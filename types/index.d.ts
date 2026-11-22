// 힌트 줄 mod(hooks/register.ts)가 세션 동안 들고 있는 값의 계약.
// claude plugin validate 가 모듈이 부르는 $.state 키를 이 선언과 대조한다.

/** 힌트 줄 끝에 붙일 진행 표시 — 작업 브랜치가 아니면 null */
export type Progress = {
  /** 마일스톤 표기 `%2` · `%L1` — 배정이 없으면 없음 */
  milestone?: string
  milestoneUrl?: string
  /** 이슈 표기 `#86` · `#L3` */
  issue: string
  issueUrl?: string
  /** 나머지 글자 — `Step 1/3 · commit 3/4 진행 중` */
  rest: string
}

declare module 'claude-code' {
  interface PluginState {
    wtflow: { progress: Progress | null }
  }
}
