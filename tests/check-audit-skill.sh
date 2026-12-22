#!/usr/bin/env bash
# Kiểm skill android-requirement-audit: cấu trúc, frontmatter, độ dài SKILL.md,
# không BOM, không trộn LF/CRLF, và chạy selftest của render_audit.py + export_to_excel.py.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/skills/android-requirement-audit"
fail=0
err() { echo "LỖI: $*"; fail=1; }

for f in SKILL.md references/audit-rules.md scripts/render_audit.py; do
  [ -f "$S/$f" ] || err "thiếu $f"
done
[ "$(sed -n 's/^name:[[:space:]]*//p' "$S/SKILL.md" | head -1 | tr -d '\r')" = "android-requirement-audit" ] || err "name: sai"
[ "$(wc -l <"$S/SKILL.md")" -le 120 ] || err "SKILL.md quá 120 dòng"
for f in "$S/SKILL.md" "$S/references/audit-rules.md" "$S/scripts/render_audit.py"; do
  [ -f "$f" ] || continue
  [ "$(head -c3 "$f" | od -An -tx1 | tr -d ' ')" != "efbbbf" ] || err "$f có BOM"
  # Toàn LF hoặc toàn CRLF (core.autocrlf trên Windows) đều hợp lệ; chỉ cấm trộn lẫn.
  cr=$(tr -cd '\r' <"$f" | wc -c | tr -d ' '); lines=$(wc -l <"$f" | tr -d ' ')
  [ "$cr" -eq 0 ] || [ "$cr" -eq "$lines" ] || err "$f trộn LF/CRLF ($cr CR / $lines dòng)"
done
grep -Fq "android-requirement-audit" "$ROOT/skills/android-qa-testing/SKILL.md" || err "QA skill chưa trỏ tới skill audit"
grep -Fq "android-requirement-audit" "$ROOT/skills/android-coding-style/SKILL.md" || err "coding-style chưa trỏ tới skill audit"
QA="$ROOT/skills/android-qa-testing/SKILL.md"
CS="$ROOT/skills/android-coding-style/SKILL.md"
! grep -Fq "Use FIRST" "$S/SKILL.md" || err "audit vẫn tự kích hoạt (Use FIRST)"
! grep -Fq "nhận kịch bản" "$S/SKILL.md" || err "audit còn trigger rộng 'nhận kịch bản'"
! grep -Fq "báo dev chạy \`android-requirement-audit\` trước" "$QA" || err "QA vẫn bắt buộc audit"
grep -Fq "SRS thiếu" "$QA" || err "QA thiếu mục 'SRS thiếu' chống bịa TC"
! grep -Fq "suggest running \`android-requirement-audit\` first" "$CS" || err "coding-style vẫn gợi ý chạy audit"
for f in "$S/SKILL.md" "$S/scripts/render_audit.py" "$QA"; do
  ! grep -Eq 'ads_findings|Ads×Android|\| Ads \|' "$f" || err "$f còn nội dung quảng cáo"
done
python "$S/scripts/render_audit.py" --selftest >/dev/null || err "render_audit.py --selftest fail"
python "$ROOT/skills/android-qa-testing/scripts/export_to_excel.py" --selftest >/dev/null || err "export_to_excel.py --selftest fail"

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
