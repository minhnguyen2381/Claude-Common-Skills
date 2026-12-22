#!/usr/bin/env bash
# Kiểm tra thư mục skills/: đúng danh sách skill, name: khớp tên thư mục,
# và runbook QA dùng android CLI.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILLS="$ROOT/skills"
fail=0
err() { echo "LỖI: $*"; fail=1; }

WANT="android-code-review android-coding-style android-kotlin-design-patterns android-qa-testing android-requirement-audit android-yagni-kiss-dry-review clean-arch-code-android debug-with-log docx estimating-from-requirement-doc expert-consultation git-commit-multi-mission-push git-workflow github-academic-report implement-firebase-tracking pdf pptx self-evolve skill-creator skill-inspector tu-hoc-thoi-dai-ai xlsx"

[ -d "$SKILLS" ] || { echo "LỖI: không có thư mục skills/"; exit 1; }

have=$(find "$SKILLS" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')
[ "$have" = "$WANT" ] || err "skills/ cần đúng: $WANT; đang có: $have"

for dir in "$SKILLS"/*/; do
  name=$(basename "$dir")
  fm=$(sed -n 's/^name:[[:space:]]*//p' "$dir/SKILL.md" 2>/dev/null | head -1 | tr -d '\r')
  [ "$fm" = "$name" ] || err "$name/SKILL.md có name: '$fm'"
  grep -Fq "| \`$name\` |" "$ROOT/README.md" || err "README.md thiếu dòng bảng cho $name"
done

RB="$SKILLS/android-qa-testing/references/phase2-cli-runbook.md"
for kw in 'android install' 'android input tap' 'android input key' 'monkey -p' '--annotate'; do
  grep -Fq -- "$kw" "$RB" || err "runbook thiếu '$kw'"
done
! grep -Fq 'adb install -r' "$RB" || err "runbook còn adb install"

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
