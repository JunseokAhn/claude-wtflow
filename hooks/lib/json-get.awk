# 훅 공용 — stdin 의 JSON 에서 `-v path=a.b` 의 문자열 값을 찍는다(끝 줄바꿈 없음). json.awk 와 함께 싣는다:
#   printf '%s' "$payload" | LC_ALL=C awk -v path=tool_input.command -f hooks/lib/json.awk -f hooks/lib/json-get.awk
{ buf = buf $0 "\n" }
END { printf "%s", json_get(buf, path) }
