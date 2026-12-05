#!/usr/bin/env python3
"""guard-body-edit.sh 의 판정부 — Bash 명령 문자열에서 이슈·MR 본문을 바꾸는 명령을 찾는다.

입력 : PreToolUse payload JSON (stdin)
출력 : 막을 명령이 있으면 `<대상>\t<안내 경로>` 한 줄. 없으면 아무것도 안 찍는다
종료 : 언제나 0 — 판정 못 하면 통과(fail-open)는 부르는 쪽 정책이다

명령 문자열 전체를 정규식으로 훑으면 커밋 메시지·echo 인자·heredoc 본문 안에 그 글자가 있기만 해도 막혔다(#20).
그래서 셸이 읽는 대로 명령을 나눠 **명령 자리의 첫 단어**만 본다:

  1. heredoc 본문을 지운다 — 명령이 아니라 입력 데이터다
  2. shlex 로 낱말을 나누고 `;`·`&`·`|`·`(`·`)`·줄바꿈에서 명령을 끊는다
  3. 명령마다 앞의 변수 대입(`FOO=1`)과 감싸는 명령(`sudo`·`env`·`command`·`time` …)을 건너뛰고 첫 단어를 본다
  4. 다른 명령 문자열을 실행하는 자리는 그 안을 다시 판정한다 — `bash -c '…'`·`sh -c`·`eval …`·`$(…)`·백틱
     나눠서 첫 단어만 보면 따옴표 안이 통째로 빠지므로, 이 자리를 안 보면 새 우회로가 된다
"""
import json
import os
import re
import shlex
import sys

SENTINEL = "WTFLOW_BODY_REWRITE=1"   # 계약을 다 탄 재작성 — 붙은 그 명령 하나만 통과
ROUTE_ISSUE = "/wtflow:issue --rewrite <N>"
ROUTE_LOCAL = "/wtflow:issue --rewrite L<N>"
ROUTE_MR = "/wtflow:mr --rewrite"

SEPARATORS = {";", "&", "|", "&&", "||", "(", ")", ";;", "|&", "\n"}
KEYWORDS = {"if", "then", "else", "elif", "fi", "do", "done", "while", "until", "!", "{", "}", "time"}
# 뒤 낱말을 명령으로 실행하는 감싸는 명령 — 앞 플래그는 건너뛴다
WRAPPERS = {"sudo", "env", "command", "exec", "nohup", "nice", "builtin", "xargs", "timeout", "caffeinate"}
SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}
ASSIGN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
HEREDOC = re.compile(r"<<-?[ \t]*(['\"]?)([A-Za-z0-9_.-]+)\1")
MAX_DEPTH = 4


def strip_heredocs(cmd: str) -> str:
    """`<<X` 다음 줄부터 X 만 있는 줄까지를 지운다. `<<<`(here-string)은 heredoc 이 아니다."""
    out, lines, i = [], cmd.split("\n"), 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        delims = [m.group(2) for m in HEREDOC.finditer(line) if not line[max(0, m.start() - 1):m.start()] == "<"]
        i += 1
        for d in delims:
            while i < len(lines) and lines[i].strip() != d:
                i += 1
            i += 1   # 닫는 줄
    return "\n".join(out)


def substitutions(cmd: str):
    """`$(…)`·백틱 안 문자열 — 큰따옴표 안에서도 실행되므로 따옴표와 상관없이 꺼낸다."""
    found, i = [], 0
    while True:
        i = cmd.find("$(", i)
        if i < 0:
            break
        depth, j = 1, i + 2
        while j < len(cmd) and depth:
            depth += {"(": 1, ")": -1}.get(cmd[j], 0)
            j += 1
        found.append(cmd[i + 2:j - 1])
        i = j
    found += re.findall(r"`([^`]*)`", cmd)
    return found


def tokens(cmd: str):
    lex = shlex.shlex(cmd.replace("\n", " \n "), posix=True, punctuation_chars=";&|()")
    lex.whitespace = " \t\r"          # 줄바꿈은 명령 구분자로 남긴다
    lex.whitespace_split = True
    lex.commenters = "#"
    try:
        return list(lex)
    except ValueError:                 # 따옴표가 안 닫힘 — 셸도 실행 못 하는 명령이지만 낱말은 본다
        return cmd.split()


def commands(toks):
    cur = []
    for t in toks:
        if t in SEPARATORS:
            if cur:
                yield cur
            cur = []
        else:
            cur.append(t)
    if cur:
        yield cur


def body_flag(args, flags):
    """본문 플래그가 있나 — `--body x`·`--body=x`, 짧은 플래그는 붙여 쓴 `-Fb.md` 까지."""
    for a in args:
        if a in flags:
            return True
        for f in flags:
            if f.startswith("--") and a.startswith(f + "="):
                return True
            if not f.startswith("--") and a.startswith(f) and len(a) > 2 and not a.startswith("--"):
                return True
    return False


def judge_argv(argv):
    """명령 하나(감싸는 명령·대입을 벗긴 뒤)의 판정 — 막을 대상이면 (대상, 경로)."""
    if not argv:
        return None
    word = os.path.basename(argv[0])
    rest = argv[1:]
    # 본문 플래그 — gh 는 `--body`(-b)·`--body-file`(-F), glab 은 `--description`(-d), tea 는 `--description`(-d)
    host_flags = {
        "gh": {"-b", "-F", "--body", "--body-file"},
        "glab": {"-d", "--description"},
        "tea": {"-d", "--description"},
    }

    if word == "wtflow-local-issue" and rest[:1] == ["edit"] and body_flag(rest[1:], {"-F"}):
        return ("로컬 이슈", ROUTE_LOCAL)
    if word in host_flags and len(rest) >= 2:
        noun, verb = rest[0], rest[1]
        flags = host_flags[word]
        if noun in {"issue", "issues", "i"} and verb in {"edit", "update", "e"} and body_flag(rest[2:], flags):
            return ("이슈", ROUTE_ISSUE)
        if noun in {"pr", "pulls", "pull", "mr"} and verb in {"edit", "update", "e"} and body_flag(rest[2:], flags):
            return ("MR", ROUTE_MR)
    if word in ("gh", "glab") and rest[:1] == ["api"]:
        return judge_api(rest[1:])
    return None


def judge_api(args):
    """raw API 로 본문 필드를 쓰는 호출. 마일스톤 설명·댓글은 본문 쓰기가 아니다.
    `--input <파일>` 은 요청 본문을 통째로 파일에서 읽어 필드를 볼 수 없다 — 이슈·MR 엔드포인트면 본문 쓰기로 본다."""
    field = re.compile(r"(body|description)=")
    writes_body = False
    for i, a in enumerate(args):
        nxt = args[i + 1] if i + 1 < len(args) else ""
        if a in ("-f", "-F", "--field", "--raw-field") and field.match(nxt):
            writes_body = True                                   # -f body=x
        elif re.match(r"^--(raw-)?field=(body|description)=", a):
            writes_body = True                                   # --field=body=x
        elif re.match(r"^-[fF](body|description)=", a):
            writes_body = True                                   # -fbody=x
        elif a == "--input" or a.startswith("--input="):
            writes_body = True
    if not writes_body:
        return None
    paths = [a for a in args if "/" in a and not a.startswith("-")]
    for p in paths:
        if re.search(r"/(comments|notes)(/|$|\?)", p):
            return None
    for p in paths:
        if re.search(r"/(pulls|merge_requests)/", p):
            return ("MR", ROUTE_MR)
        if re.search(r"/issues/", p):
            return ("이슈", ROUTE_ISSUE)
    return None


def judge(cmd: str, depth: int = 0):
    if depth > MAX_DEPTH or not cmd.strip():
        return None
    for inner in substitutions(cmd):
        hit = judge(inner, depth + 1)
        if hit:
            return hit
    for argv in commands(tokens(strip_heredocs(cmd))):
        hit = judge_command(argv, depth)
        if hit:
            return hit
    return None


def judge_command(argv, depth):
    i = 0
    while i < len(argv):
        t = argv[i]
        if t == SENTINEL:
            return None                              # 센티넬이 붙은 이 명령 하나만 예외
        if ASSIGN.match(t) or t in KEYWORDS:
            i += 1
            continue
        if os.path.basename(t) in WRAPPERS:
            i += 1
            while i < len(argv) and (argv[i].startswith("-") or ASSIGN.match(argv[i])
                                     or (os.path.basename(t) == "timeout" and re.match(r"^\d", argv[i]))):
                i += 1
            continue
        break
    argv = argv[i:]
    if not argv:
        return None
    word = os.path.basename(argv[0])
    if word in SHELLS and "-c" in argv[1:]:
        k = argv.index("-c", 1)
        return judge(argv[k + 1], depth + 1) if k + 1 < len(argv) else None
    if word == "eval":
        return judge(" ".join(argv[1:]), depth + 1)
    return judge_argv(argv)


def main():
    try:
        cmd = json.load(sys.stdin).get("tool_input", {}).get("command", "") or ""
    except Exception:
        return
    hit = judge(cmd)
    if hit:
        print(f"{hit[0]}\t{hit[1]}")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass   # fail-open
