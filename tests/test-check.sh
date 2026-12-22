#!/usr/bin/env bash
# Test cho check.sh. Cùng 17 case với tests/test-check.ps1.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
INSTALL="$REPO/install.sh"
CHECK="$REPO/check.sh"
PASS=0; FAIL=0; CASE=""

new_env() {
  T="$(mktemp -d)"
  export HOME="$T/home"; mkdir -p "$HOME"
  P="$T/proj with space"; mkdir -p "$P"
  OUT="$T/out.txt"; ERR="$T/err.txt"
}
run_install() { bash "$INSTALL" "$@" >"$OUT" 2>"$ERR" </dev/null; RC=$?; }
run_check() { bash "$CHECK" "$@" >"$OUT" 2>"$ERR" </dev/null; RC=$?; }
ok() {
  if eval "$2"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL [$CASE] $1"; sed 's/^/    out: /' "$OUT" 2>/dev/null | head -20; sed 's/^/    err: /' "$ERR" 2>/dev/null | head -5; fi
}

# 1. empty_project
CASE=empty_project; new_env
run_check --mode readiness --target "$P" --no-fetch
ok "readiness exit 1" '[ "$RC" -eq 1 ]'
ok "có NOT INSTALLED" 'grep -q "\[NOT INSTALLED\]" "$OUT"'
run_check --mode uptodate --target "$P" --no-fetch
ok "uptodate exit 1" '[ "$RC" -eq 1 ]'
run_check --mode all --target "$P" --no-fetch
ok "all exit 1" '[ "$RC" -eq 1 ]'

# 2. detect_android
CASE=detect_android; new_env
printf 'plugins { id("com.android.application") }\n' >"$P/build.gradle.kts"
run_check --mode readiness --target "$P" --no-fetch
ok "nhận diện Android" 'grep -q "Loại dự án: Android" "$OUT"'

# 3. detect_cmp
CASE=detect_cmp; new_env
mkdir -p "$P/composeApp/src/commonMain"
printf 'plugins { kotlin("multiplatform"); id("org.jetbrains.compose") }\n' >"$P/composeApp/build.gradle.kts"
run_check --mode readiness --target "$P" --no-fetch
ok "nhận diện CMP" 'grep -q "Jetpack Compose Multiplatform" "$OUT"'

# 4. detect_other
CASE=detect_other; new_env
printf '{}\n' >"$P/package.json"
run_check --mode readiness --target "$P" --no-fetch
ok "nhận diện Khác và bỏ qua rule" 'grep -q "Loại dự án: Khác" "$OUT" && grep -q "BỎ QUA" "$OUT"'

# 5. project_install_ready_and_uptodate
CASE=project_install_ready_and_uptodate; new_env
run_install --tools claude,antigravity --scope project --target "$P"
run_check --mode all --target "$P" --no-fetch
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "báo READY project" 'grep -q "\[READY\]" "$OUT" && grep -q "project (đủ 22 skill + rule)" "$OUT"'
ok "báo UP-TO-DATE" 'grep -q "\[UP-TO-DATE\]" "$OUT" && grep -q "MỚI NHẤT" "$OUT"'

# 6. global_only_makes_project_ready
CASE=global_only_makes_project_ready; new_env
run_install --tools codex --scope global
run_check --mode all --tools codex --target "$P" --no-fetch
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "báo READY global" 'grep -q "\[READY\]" "$OUT" && grep -q "global (đủ 22 skill + rule)" "$OUT"'
ok "báo UP-TO-DATE" 'grep -q "\[UP-TO-DATE\]" "$OUT"'

# 7. crlf_vs_lf_still_uptodate
CASE=crlf_vs_lf_still_uptodate; new_env
run_install --tools codex --scope project --target "$P"
awk '{printf "%s\r\n", $0}' "$P/.agents/skills/android-code-review/SKILL.md" >"$T/s.tmp" && mv "$T/s.tmp" "$P/.agents/skills/android-code-review/SKILL.md"
awk '{printf "%s\r\n", $0}' "$P/AGENTS.md" >"$T/a.tmp" && mv "$T/a.tmp" "$P/AGENTS.md"
run_check --mode uptodate --tools codex --target "$P" --no-fetch
ok "CRLF vẫn UP-TO-DATE (exit 0)" '[ "$RC" -eq 0 ]'

# 8. outdated_skill_detected
CASE=outdated_skill_detected; new_env
run_install --tools claude --scope project --target "$P"
printf '\n<!-- modified -->\n' >>"$P/.claude/skills/android-code-review/SKILL.md"
rm -f "$P/.claude/skills/android-coding-style/base-kit.md"
run_check --mode uptodate --tools claude --target "$P" --no-fetch
ok "exit 1" '[ "$RC" -eq 1 ]'
ok "báo OUTDATED đúng 2 skill lệch" 'grep -q "\[OUTDATED\]" "$OUT" && grep -q "lệch android-code-review" "$OUT" && grep -q "lệch android-coding-style" "$OUT"'

# 9. outdated_rule_detected
CASE=outdated_rule_detected; new_env
run_install --tools codex --scope project --target "$P"
sed 's/Android & Compose Multiplatform/Legacy Only/g' "$P/AGENTS.md" >"$T/r.tmp" && mv "$T/r.tmp" "$P/AGENTS.md"
run_check --mode uptodate --tools codex --target "$P" --no-fetch
ok "exit 1" '[ "$RC" -eq 1 ]'
ok "báo lệch nội dung rule" 'grep -q "\[OUTDATED\]" "$OUT" && grep -q "lệch nội dung rule" "$OUT"'

# 10. broken_install_missing_skill_or_rule
CASE=broken_install_missing_skill_or_rule; new_env
run_install --tools codex --scope project --target "$P"
rm -rf "$P/.agents/skills/android-code-review"
run_check --mode readiness --tools codex --target "$P" --no-fetch
ok "exit 1 khi thiếu skill" '[ "$RC" -eq 1 ]'
ok "báo BROKEN" 'grep -q "\[BROKEN\]" "$OUT" && grep -q "android-code-review" "$OUT"'

# 11. bad_args
CASE=bad_args; new_env
run_check --mode invalid --target "$P" --no-fetch
ok "mode sai -> exit 2" '[ "$RC" -eq 2 ]'
run_check --mode all --target "$P/not-exists" --no-fetch
ok "target không tồn tại -> exit 2" '[ "$RC" -eq 2 ]'

CASE=claude_agents_ok; new_env
run_install --tools claude --scope project --target "$P"
run_check --mode all --tools claude --target "$P" --no-fetch
ok "exit 0" '[ "$RC" -eq 0 ]'

CASE=claude_missing_agent; new_env
run_install --tools claude --scope project --target "$P"
rm "$P/.claude/agents/skill-editor.md"
run_check --mode readiness --tools claude --target "$P" --no-fetch
ok "readiness exit 1" '[ "$RC" -eq 1 ]'
ok "nêu agent thiếu" 'grep -q "thiếu agent (skill-editor)" "$OUT"'

CASE=claude_agent_outdated; new_env
run_install --tools claude --scope project --target "$P"
echo x >>"$P/.claude/agents/skill-analyst.md"
run_check --mode uptodate --tools claude --target "$P" --no-fetch
ok "uptodate exit 1" '[ "$RC" -eq 1 ]'
ok "nêu lệch agent" 'grep -q "lệch agent skill-analyst" "$OUT"'

CASE=codex_ignores_agents; new_env
run_install --tools codex --scope project --target "$P"
run_check --mode all --tools codex --target "$P" --no-fetch
ok "codex không cần agent" '[ "$RC" -eq 0 ]'

# Bản chuẩn cũ chưa có agents/: check chạy từ bản sao repo không có agents/ không báo lỗi thời vì agent.
CASE=canon_without_agents; new_env
run_install --tools claude --scope project --target "$P"
mkdir "$T/repo-copy"; cp -R "$REPO/skills" "$REPO/rules" "$REPO/check.sh" "$T/repo-copy/"
bash "$T/repo-copy/check.sh" --mode all --tools claude --target "$P" --no-fetch >"$OUT" 2>"$ERR" </dev/null; RC=$?
ok "không lỗi thời vì agent" '[ "$RC" -eq 0 ]'

# 17. unrelated_same_name_skill: skill trùng tên của người dùng không phải là bản cài dở
CASE=unrelated_same_name_skill; new_env
run_install --tools claude --scope project --target "$P"
mkdir -p "$HOME/.claude/skills/docx"; echo mine >"$HOME/.claude/skills/docx/SKILL.md"
run_check --mode all --tools claude --target "$P" --no-fetch
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "không báo BROKEN" '! grep -q "\[BROKEN\]" "$OUT"'

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
