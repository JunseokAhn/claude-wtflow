// 힌트 줄 mod — 프롬프트 아래 힌트 줄 끝에 작업 진행을 붙인다(#86).
//
// 지금은 연결만 한다. 진행 값 계산과 표시는 다음 커밋에서 붙는다.
// modules 를 모르는 Claude Code 는 이 파일을 읽지 않고, 명령 훅(hooks.json 의 "hooks")은 그대로 돈다.

import type { Register } from 'claude-code'

export const register: Register = () => {}
