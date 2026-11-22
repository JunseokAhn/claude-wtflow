// 힌트 줄 mod(hooks/register.ts)가 세션 동안 들고 있는 값의 계약.
// claude plugin validate 가 모듈이 부르는 $.state 키를 이 선언과 대조한다.

/** 힌트 줄 끝에 붙일 진행 표시 — 작업 브랜치도 아니고 이슈 없는 변경도 없으면 null */
export type Progress = {
  /** 마일스톤 표기 `%2` · `%L1` — 배정이 없으면 없음 */
  milestone?: string
  /** 이슈 표기 `#86` · `#L3` — 이슈가 아직 없으면 `#?` */
  issue: string
  /** 나머지 글자 — `Step 1/3 › Task 3/4 …`. 계획 전·작업 브랜치 밖이면 빈 글자 */
  rest: string
  /** `→` 뒤에 붙일 다음 명령 — `/wtflow:issue` · `/wtflow:plan 98` 등(#98). 없으면 `→` 를 안 붙인다 */
  next?: string
}

declare module 'claude-code' {
  interface PluginState {
    wtflow: {
      progress: Progress | null
      /** 직전 답변이 만든 이슈 번호 `94` · `L3` — 아직 작업 브랜치가 없을 때 `/wtflow:plan <N>` 제안에 쓴다(#94) */
      pendingIssue: string | null
    }
  }
}
