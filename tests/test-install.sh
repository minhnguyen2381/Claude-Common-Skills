#!/usr/bin/env bash
# Test cho install.sh. Mỗi case chạy trong một thư mục tạm riêng:
#   $T/home              -> dùng làm $HOME (cài global)
#   $T/proj with space   -> project đích (có dấu cách trong đường dẫn)
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
INSTALL="$REPO/install.sh"
PASS=0; FAIL=0; CASE=""
BEGIN='<!-- BEGIN common-skills (managed by Claude-Common-Skills installer) -->'

new_env() {
  T="$(mktemp -d)"
  export HOME="$T/home"; mkdir -p "$HOME"
  P="$T/proj with space"; mkdir -p "$P"
  OUT="$T/out.txt"; ERR="$T/err.txt"
}
run() { bash "$INSTALL" "$@" >"$OUT" 2>"$ERR" </dev/null; RC=$?; }
ok() {
  if eval "$2"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL [$CASE] $1"; sed 's/^/    out: /' "$OUT" 2>/dev/null | head -20; sed 's/^/    err: /' "$ERR" 2>/dev/null | head -5; fi
}
skills_in() { find "$1" -mindepth 2 -maxdepth 2 -name SKILL.md 2>/dev/null | wc -l | tr -d ' '; }
blocks_in() { grep -c 'BEGIN common-skills' "$1" 2>/dev/null || echo 0; }
is_empty_dir() { [ -z "$(ls -A "$1")" ]; }

CASE=project_all_twice; new_env
run --tools all --scope project --target "$P"
run --tools all --scope project --target "$P"
ok "exit 0" '[ "$RC" -eq 0 ]'
ok ".claude/skills có 22" '[ "$(skills_in "$P/.claude/skills")" -eq 22 ]'
ok ".agents/skills có 22" '[ "$(skills_in "$P/.agents/skills")" -eq 22 ]'
ok ".grok/skills có 22" '[ "$(skills_in "$P/.grok/skills")" -eq 22 ]'
ok "AGENTS.md 1 khối" '[ "$(blocks_in "$P/AGENTS.md")" -eq 1 ]'
ok "CLAUDE.md 1 khối" '[ "$(blocks_in "$P/CLAUDE.md")" -eq 1 ]'
ok "lần hai không xoá skill vừa cài" '! grep -q "removed ->" "$OUT"'
ok "có nội dung rule" 'grep -q "BẮT BUỘC: android-coding-style" "$P/AGENTS.md"'

CASE=keeps_user_content; new_env
printf '# Mine\r\nkeep me' >"$P/CLAUDE.md"
run --tools claude --scope project --target "$P"
expected_head="$(printf '# Mine\r\nkeep me\r\n\r\n%s' "$BEGIN")"
ok "giữ nội dung + 1 dòng trống + khối" '[ "$(head -c ${#expected_head} "$P/CLAUDE.md")" = "$expected_head" ]'
ok "mọi dòng đều CRLF" '[ "$(tr -cd "\n" <"$P/CLAUDE.md" | wc -c)" -eq "$(grep -c $'"'"'\r$'"'"' "$P/CLAUDE.md")" ]'

CASE=bom_existing_block; new_env
printf '\xEF\xBB\xBF# Doc\n%s\nold\n<!-- END common-skills -->\nafter\n' "$BEGIN" >"$P/AGENTS.md"
run --tools codex --scope project --target "$P"
ok "1 khối" '[ "$(blocks_in "$P/AGENTS.md")" -eq 1 ]'
ok "nội dung cũ trong khối bị thay" '! grep -qx "old" "$P/AGENTS.md"'
ok "có rule mới" 'grep -q "BẮT BUỘC" "$P/AGENTS.md"'
ok "giữ phần trước và sau khối" 'grep -q "^# Doc" "$P/AGENTS.md" && grep -qx "after" "$P/AGENTS.md"'
ok "không còn BOM" '[ "$(head -c3 "$P/AGENTS.md" | od -An -tx1 | tr -d " ")" != "efbbbf" ]'

CASE=old_names_removed; new_env
mkdir -p "$P/.claude/skills/kotlin-naming-kdoc" "$P/.claude/skills/my-skill"
run --tools claude --scope project --target "$P"
ok "xoá thư mục tên cũ" '[ ! -e "$P/.claude/skills/kotlin-naming-kdoc" ]'
ok "giữ skill khác" '[ -d "$P/.claude/skills/my-skill" ]'
ok "báo removed" 'grep -q "removed ->" "$OUT"'

CASE=global_claude_cursor; new_env
run --tools claude,cursor --scope global
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "~/.claude/skills có coding-style" '[ -f "$HOME/.claude/skills/android-coding-style/SKILL.md" ]'
ok "~/.claude/CLAUDE.md 1 khối" '[ "$(blocks_in "$HOME/.claude/CLAUDE.md")" -eq 1 ]'
ok "~/.cursor/skills có 22" '[ "$(skills_in "$HOME/.cursor/skills")" -eq 22 ]'
ok "nhắc dán vào User Rules" 'grep -q "User Rules" "$OUT"'
ok "không đụng ~/.codex" '[ ! -e "$HOME/.codex" ]'
ok "không đụng project" 'is_empty_dir "$P"'

CASE=dedupe; new_env
run --tools codex,antigravity,cursor,codex --scope project --target "$P"
ok "chỉ .agents/skills" '[ "$(skills_in "$P/.agents/skills")" -eq 22 ] && [ ! -e "$P/.claude" ] && [ ! -e "$P/.grok" ]'
ok "AGENTS.md 1 khối" '[ "$(blocks_in "$P/AGENTS.md")" -eq 1 ]'
ok "không có CLAUDE.md" '[ ! -e "$P/CLAUDE.md" ]'

CASE=other_cwd; new_env
(cd "$P" && bash "$INSTALL" --tools claude --scope project >"$OUT" 2>"$ERR" </dev/null); RC=$?
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "cài vào cwd" '[ "$(skills_in "$P/.claude/skills")" -eq 22 ]'

CASE=dry_run; new_env
run --tools all --scope project --target "$P" --dry-run
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "không ghi gì" 'is_empty_dir "$P"'
ok "in [dry-run]" 'grep -q "\[dry-run\]" "$OUT"'

CASE=bad_tool; new_env
run --tools claud --scope project --target "$P"
ok "exit 2" '[ "$RC" -eq 2 ]'
ok "không ghi gì" 'is_empty_dir "$P"'

CASE=no_tty_missing_flags; new_env
timeout 5 bash "$INSTALL" >"$OUT" 2>"$ERR" </dev/null; RC=$?
ok "exit 2 (không treo)" '[ "$RC" -eq 2 ]'
ok "in lệnh mẫu có --tools" 'grep -q -- "--tools" "$ERR"'

CASE=menu; new_env
(cd "$P" && printf '1\n3\n\n2\n\n' | SKILLS_ASSUME_TTY=1 timeout 5 bash "$INSTALL" >"$OUT" 2>"$ERR"); RC=$?
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "cài claude + antigravity" '[ -d "$P/.claude/skills" ] && [ -d "$P/.agents/skills" ]'
ok "không cài grok" '[ ! -e "$P/.grok" ]'
ok "menu hiện [x]" 'grep -q "\[x\]" "$OUT"'

CASE=menu_empty_then_pick; new_env
(cd "$P" && printf '\n1\n\n2\n\n' | SKILLS_ASSUME_TTY=1 timeout 5 bash "$INSTALL" >"$OUT" 2>"$ERR"); RC=$?
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "báo chưa chọn tool" 'grep -q "Chưa chọn tool" "$OUT"'
ok "cài claude" '[ -d "$P/.claude/skills" ]'

CASE=menu_eof; new_env
(cd "$P" && printf '1\n' | SKILLS_ASSUME_TTY=1 timeout 5 bash "$INSTALL" >"$OUT" 2>"$ERR"); RC=$?
ok "exit 2 (không lặp vô hạn)" '[ "$RC" -eq 2 ]'
ok "không ghi gì" 'is_empty_dir "$P"'

CASE=missing_end_marker; new_env
printf '# Mine\n%s\nold rule\n\n## My notes\nkeep these\n' "$BEGIN" >"$P/AGENTS.md"
cp "$P/AGENTS.md" "$T/orig.md"
run --tools codex --scope project --target "$P"
ok "exit 2" '[ "$RC" -eq 2 ]'
ok "file giữ nguyên" 'cmp -s "$P/AGENTS.md" "$T/orig.md"'
ok "chưa cài skill" '[ ! -e "$P/.agents" ]'
ok "báo thiếu END" 'grep -q "END" "$ERR"'

CASE=inline_marker_mention; new_env
line='Note: the block between `<!-- BEGIN common-skills ... -->` and `<!-- END common-skills -->` is managed.'
printf '%s\n' "$line" >"$P/AGENTS.md"
run --tools codex --scope project --target "$P"
ok "exit 0" '[ "$RC" -eq 0 ]'
ok "giữ nguyên câu của người dùng" 'grep -qxF "$line" "$P/AGENTS.md"'
ok "đúng 1 khối (dòng BEGIN)" '[ "$(grep -c "^<!-- BEGIN common-skills" "$P/AGENTS.md")" -eq 1 ]'

CASE=utf16_file; new_env
printf '\xff\xfe#\x00 \x00M\x00\n\x00' >"$P/AGENTS.md"
cp "$P/AGENTS.md" "$T/orig.md"
run --tools codex --scope project --target "$P"
ok "exit 2" '[ "$RC" -eq 2 ]'
ok "file giữ nguyên" 'cmp -s "$P/AGENTS.md" "$T/orig.md"'
ok "chưa cài skill" '[ ! -e "$P/.agents" ]'

CASE=agents_project_claude; new_env
run --tools claude --scope project --target "$P"
ok "có 3 agent" '[ "$(ls "$P/.claude/agents"/skill-*.md | wc -l)" -eq 3 ]'
ok "báo agents ->" 'grep -q "agents  -> $P/.claude/agents" "$OUT"'

CASE=agents_global_claude; new_env
run --tools claude --scope global
ok "global có 3 agent" '[ "$(ls "$HOME/.claude/agents"/skill-*.md | wc -l)" -eq 3 ]'

CASE=no_agents_without_claude; new_env
run --tools codex,cursor --scope project --target "$P"
ok "không tạo .claude/agents" '[ ! -e "$P/.claude/agents" ]'

CASE=keeps_other_agents; new_env
mkdir -p "$P/.claude/agents"; echo mine >"$P/.claude/agents/my-agent.md"; echo old >"$P/.claude/agents/skill-worker.md"; echo mine >"$P/.claude/agents/worker.md"
run --tools claude --scope project --target "$P"
ok "giữ agent khác" '[ "$(cat "$P/.claude/agents/my-agent.md")" = mine ]'
ok "giữ worker.md của người dùng" '[ "$(cat "$P/.claude/agents/worker.md")" = mine ]'
ok "chép đè skill-worker" 'grep -q "^model: haiku" "$P/.claude/agents/skill-worker.md"'

CASE=agents_dry_run; new_env
run --tools claude --scope project --target "$P" --dry-run
ok "dry-run không ghi" '[ ! -e "$P/.claude/agents" ]'
ok "dry-run có báo" 'grep -q "\[dry-run\] agents  ->" "$OUT"'

CASE=same_name_skill_reported; new_env
mkdir -p "$P/.claude/skills/docx"; echo mine >"$P/.claude/skills/docx/SKILL.md"
run --tools claude --scope project --target "$P" --dry-run
ok "dry-run báo skill sẽ bị thay" 'grep -Fq "[dry-run] replaced -> $P/.claude/skills/docx" "$OUT"'
ok "dry-run không đụng skill" '[ "$(cat "$P/.claude/skills/docx/SKILL.md")" = mine ]'
run --tools claude --scope project --target "$P"
ok "báo đúng 1 skill bị thay" '[ "$(grep -c "replaced ->" "$OUT")" -eq 1 ]'
mkdir "$P/.claude/skills/docx/__pycache__"; echo x >"$P/.claude/skills/docx/__pycache__/a.pyc"
run --tools claude --scope project --target "$P"
ok "cài lại bản giống hệt thì không báo" '! grep -q "replaced ->" "$OUT"'

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
