#!/usr/bin/env bash
# Kiểm tra agents/: đúng 3 subagent Claude Code, frontmatter đúng, không BOM/CRLF;
# và mọi SKILL.md có khối "Giao subagent" thì có câu hỏi dev + fallback.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AG="$ROOT/agents"
SK="$ROOT/skills"
fail=0
err() { echo "LỖI: $*"; fail=1; }

[ -d "$AG" ] || { echo "LỖI: không có thư mục agents/"; exit 1; }

want="skill-analyst.md skill-editor.md skill-worker.md"
have=$(ls "$AG" | sort | tr '\n' ' ' | sed 's/ $//')
[ "$have" = "$want" ] || err "agents/ cần đúng: $want; đang có: $have"

fm() { sed -n "s/^$2:[[:space:]]*//p" "$1" | head -1 | tr -d '\r'; }
model_of() { case "$1" in skill-worker) echo haiku;; *) echo sonnet;; esac; }

for n in skill-worker skill-editor skill-analyst; do
  f="$AG/$n.md"
  [ -f "$f" ] || continue
  [ "$(fm "$f" name)" = "$n" ] || err "$n: name: sai"
  [ "$(fm "$f" model)" = "$(model_of $n)" ] || err "$n: model: phải là $(model_of $n)"
  [ "$(head -c3 "$f" | od -An -tx1 | tr -d ' ')" != "efbbbf" ] || err "$n: có BOM"
  [ "$(tr -cd '\r' <"$f" | wc -c | tr -d ' ')" -eq 0 ] || err "$n: có CRLF"
  tools=$(fm "$f" tools)
  dis=$(fm "$f" disallowedTools)
  if [ "$n" = skill-analyst ]; then
    echo "$tools" | grep -qE 'Edit|Write|Bash' && err "$n: tools: không được có Edit/Write/Bash"
    for t in Edit Write Bash; do echo "$dis" | grep -q "$t" || err "$n: disallowedTools: thiếu $t"; done
  else
    for t in Edit Bash; do echo "$tools" | grep -q "$t" || err "$n: tools: thiếu $t"; done
  fi
done

# skill bắt buộc có khối giao việc (Task 6/7 bổ sung danh sách)
REQUIRED="debug-with-log android-qa-testing implement-firebase-tracking skill-inspector android-code-review"
for s in $REQUIRED; do
  grep -qF '**Giao subagent:**' "$SK/$s/SKILL.md" || err "$s: thiếu khối **Giao subagent:**"
done
# mọi skill có khối giao việc phải có câu hỏi dev + fallback
for f in "$SK"/*/SKILL.md; do
  grep -qF '**Giao subagent:**' "$f" || continue
  s=$(basename "$(dirname "$f")")
  grep -qF 'Hỏi dev trước khi giao' "$f" || err "$s: thiếu 'Hỏi dev trước khi giao'"
  if [ "$s" = android-code-review ]; then
    grep -qF 'general-purpose' "$f" || err "$s: thiếu fallback general-purpose"
  else
    grep -qF '→ làm trực tiếp' "$f" || err "$s: thiếu fallback '→ làm trực tiếp'"
  fi
done

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
