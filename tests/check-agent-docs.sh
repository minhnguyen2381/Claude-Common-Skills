#!/usr/bin/env bash
# Kiểm tra INSTALL-FOR-AGENTS.md và README.md: UTF-8 không BOM, đủ 7 bước,
# đủ 4 thư viện thứ 3 chính chủ và các chốt chặn an toàn khi cài bằng Agent.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AGENT_DOC="$ROOT/INSTALL-FOR-AGENTS.md"
README_DOC="$ROOT/README.md"
fail=0
err() { echo "LỖI: $*"; fail=1; }

for f in "$AGENT_DOC" "$README_DOC"; do
  [ -f "$f" ] || { err "thiếu file $f"; continue; }
  bom=$(head -c 3 "$f" | od -An -tx1 | tr -d ' \n')
  [ "$bom" != "efbbbf" ] || err "$f có UTF-8 BOM"
done

for step in 1 2 3 4 5 6 7; do
  grep -qE "^## Bước ${step}:" "$AGENT_DOC" || err "INSTALL-FOR-AGENTS.md thiếu tiêu đề '## Bước ${step}:'"
done

REPOS=(
  "obra/superpowers"
  "Graphify-Labs/graphify"
  "multica-ai/andrej-karpathy-skills"
  "DietrichGebert/ponytail"
)
for repo in "${REPOS[@]}"; do
  grep -Fq "$repo" "$AGENT_DOC" || err "INSTALL-FOR-AGENTS.md thiếu '$repo'"
  grep -Fq "$repo" "$README_DOC" || err "README.md thiếu '$repo'"
done
grep -Fq "android init" "$README_DOC" || err "README.md thiếu Android CLI"
grep -Fq '`android update` rồi sang bước 3' "$AGENT_DOC" || err "Android CLI đã có thì vẫn phải chạy android init (bước 3)"
grep -Fq "cmd /c 'curl" "$AGENT_DOC" || err "lệnh cài Android CLI cho PowerShell phải bọc cmd /c bằng nháy đơn"

REQUIRED_MARKERS=(
  "skills/karpathy-guidelines"
  "skills/ponytail"
  "agy plugin install https://github.com/obra/superpowers"
  "/plugin install superpowers@claude-plugins-official"
  "/add-plugin superpowers"
  "uv tool install graphifyy"
  "graphify install --platform"
  "graphify update ."
  "BEGIN common-skills"
  "graphify-out/"
  "replaced ->"
  "ktfmt-format hook"
  "hooks/ktfmt-format/install_hook.py"
  "dl.google.com/android/cli"
  "android init"
)
for m in "${REQUIRED_MARKERS[@]}"; do
  grep -Fq "$m" "$AGENT_DOC" || err "INSTALL-FOR-AGENTS.md thiếu chốt chặn '$m'"
done

# GitNexus có giấy phép không cho dùng thương mại: tài liệu phân phối và skill không được nhắc tới nó.
# grep -iF bị crash trên Git for Windows nên dùng lớp ký tự để không phân biệt hoa thường.
NEXUS_RE='[Gg][Ii][Tt][Nn][Ee][Xx][Uu][Ss]'
nexus_hits=$(grep -rl "$NEXUS_RE" "$AGENT_DOC" "$README_DOC" "$ROOT/skills" | tr '\n' ' ')
[ -z "$nexus_hits" ] || err "còn nhắc GitNexus (giấy phép phi thương mại): $nexus_hits"

grep -Fq "check-agent-docs.sh" "$README_DOC" || err "README.md mục Phát triển chưa có check-agent-docs.sh"
grep -Fq "test-check.sh" "$README_DOC" || err "README.md mục Phát triển chưa có test-check.sh"
grep -Fq "test-check.ps1" "$README_DOC" || err "README.md mục Phát triển chưa có test-check.ps1"
grep -Fq "check-ported-skills.sh" "$README_DOC" || err "README.md mục Phát triển chưa có check-ported-skills.sh"
grep -Fq "check-ktfmt-hook.sh" "$README_DOC" || err "README.md mục Phát triển chưa có check-ktfmt-hook.sh"

RULE_DOC="$ROOT/rules/android-rule.md"
[ -f "$RULE_DOC" ] || err "thiếu $RULE_DOC"
if [ -f "$RULE_DOC" ]; then
  rbom=$(head -c 3 "$RULE_DOC" | od -An -tx1 | tr -d ' \n')
  [ "$rbom" != "efbbbf" ] || err "$RULE_DOC có UTF-8 BOM"
  rbytes=$(wc -c <"$RULE_DOC" | tr -d ' ')
  [ "$rbytes" -lt 2000 ] || err "$RULE_DOC vượt quá 2000 bytes ($rbytes)"
  grep -Fq "BẮT BUỘC: android-coding-style" "$RULE_DOC" || err "$RULE_DOC thiếu chuỗi bắt buộc"
  ! grep -Fq "debug-with-log" "$RULE_DOC" || err "$RULE_DOC vẫn còn mục debug-with-log"
  # Đếm CR bằng tr (grep của Git for Windows coi mọi dòng đều có \r). Toàn LF (clone trên Linux/macOS)
  # hoặc toàn CRLF (core.autocrlf trên Windows) đều hợp lệ; chỉ cấm trộn lẫn.
  rcr=$(tr -cd '\r' <"$RULE_DOC" | wc -c | tr -d ' ')
  rlines=$(wc -l <"$RULE_DOC" | tr -d ' ')
  [ "$rcr" -eq 0 ] || [ "$rcr" -eq "$rlines" ] || err "$RULE_DOC trộn LF/CRLF ($rcr CR / $rlines dòng)"
  grep -Fq "Android" "$RULE_DOC" && grep -Fq "Compose Multiplatform" "$RULE_DOC" || err "$RULE_DOC thiếu phạm vi Android & Compose Multiplatform"
  grep -Fq "BỎ QUA" "$RULE_DOC" || err "$RULE_DOC thiếu quy định bỏ qua dự án khác"
  grep -Fq "## Android CLI" "$RULE_DOC" || err "$RULE_DOC thiếu mục Android CLI"
  grep -Fq "android docs search" "$RULE_DOC" || err "$RULE_DOC thiếu android docs"
  grep -Fq "Chưa có" "$RULE_DOC" || err "$RULE_DOC thiếu đường lui khi chưa có lệnh android"
fi

for f in "$AGENT_DOC" "$README_DOC"; do
  grep -Fq ".claude/agents" "$f" || err "$f chưa nhắc .claude/agents"
done
for a in skill-worker skill-editor skill-analyst; do
  grep -Fq "$a" "$README_DOC" || err "README.md chưa nhắc agent $a"
done

AGENTS_DOC="$ROOT/AGENTS.md"
if [ -f "$AGENTS_DOC" ]; then
  [ "$(head -c 3 "$AGENTS_DOC" | od -An -tx1 | tr -d ' \n')" != "efbbbf" ] || err "AGENTS.md có UTF-8 BOM"
  [ "$(wc -l <"$AGENTS_DOC" | tr -d ' ')" -lt 60 ] || err "AGENTS.md phải < 60 dòng"
  for m in 'phải khớp `name:`' '2000' 'UTF-8 có BOM' 'reviewing-skill-effectiveness' '## Phát triển'; do
    grep -Fq -- "$m" "$AGENTS_DOC" || err "AGENTS.md thiếu '$m'"
  done
else
  err "thiếu $AGENTS_DOC"
fi

if grep -Fq "kể cả project không phải Android" "$README_DOC"; then
  err "README.md vẫn còn cảnh báo cũ 'kể cả project không phải Android'"
fi

for doc in "$README_DOC" "$AGENT_DOC"; do
  for marker in "check.cmd" "check.sh" "readiness" "uptodate"; do
    grep -Fq "$marker" "$doc" || err "$doc thiếu '$marker'"
  done
done

grep -Fq "Kiểm tra dự án này đã chạy được bộ Common Skills chưa bằng script từ https://github.com/minhnguyen2381/Claude-Common-Skills" "$README_DOC" || err "README.md thiếu prompt kiểm tra readiness"
grep -Fq "Kiểm tra bộ Common Skills đang cài đã up-to-date với bản mới nhất tại https://github.com/minhnguyen2381/Claude-Common-Skills chưa" "$README_DOC" || err "README.md thiếu prompt kiểm tra up-to-date"

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
