#!/usr/bin/env bash
# Kiểm tra cấu trúc skill debug-with-log.
set -u
D="$(cd "$(dirname "$0")/.." && pwd)/skills/debug-with-log"
S="$D/SKILL.md"
fail=0
check() { eval "$2" || { echo "LỖI: $1"; fail=1; }; }

check "có SKILL.md" '[ -f "$S" ]'
check "SKILL.md frontmatter name: debug-with-log" '[ "$(sed -n "s/^name:[[:space:]]*//p" "$S" 2>/dev/null | head -1 | tr -d "\r")" = "debug-with-log" ]'
check "SKILL.md description chứa Use when" 'awk "NR==1 && /^---/{f=1;next} f && /^---/{exit} f{print}" "$S" 2>/dev/null | grep -q "^description:.*Use when"'
check "SKILL.md không có UTF-8 BOM" '[ -f "$S" ] && [ "$(head -c 3 "$S" | od -An -tx1 | tr -d " \n")" != "efbbbf" ]'

for kw in 'DBG_' '[H<n>][' '23' 'ĐÚNG' 'SAI' 'CHƯA RÕ' '3 vòng' 'System.out' 'release' 'android-coding-style' 'systematic-debugging' 'android run'; do
  check "SKILL.md chứa '$kw'" '[ -f "$S" ] && grep -qF -- "'"$kw"'" "$S"'
done

for kw in 'adb logcat -c' 'grep DBG_' 'Select-String'; do
  check "thư mục skill chứa '$kw'" '[ -d "$D" ] && grep -rqF -- "'"$kw"'" "$D"'
done

check "SKILL.md có ít nhất 3 dòng chứa DỪNG" '[ -f "$S" ] && [ "$(grep -c "DỪNG" "$S" 2>/dev/null)" -ge 3 ]'
check "SKILL.md có bước grep tag cũ ('chưa tồn tại')" '[ -f "$S" ] && grep -qF "chưa tồn tại" "$S"'
check "SKILL.md có bảng lý do biện hộ" '[ -f "$S" ] && grep -qF "| Lý do biện hộ" "$S"'
for kw in 'skill-worker' 'skill-editor' 'skill-analyst' 'Rủi ro luồng' 'git diff'; do
  check "SKILL.md chứa '$kw'" '[ -f "$S" ] && grep -qF -- "'"$kw"'" "$S"'
done
check "SKILL.md có ít nhất 3 khối **Giao subagent:**" '[ -f "$S" ] && [ "$(grep -cF "**Giao subagent:**" "$S" 2>/dev/null)" -ge 3 ]'
check "SKILL.md có mục Red flags" '[ -f "$S" ] && grep -qE "^## .*Red flags" "$S"'

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
