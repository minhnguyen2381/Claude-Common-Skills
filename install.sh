#!/usr/bin/env bash
# Bộ cài Common Skills cho Claude Code, Codex, Antigravity, Cursor, Grok Build.
#
# Chạy tay (có hỏi):    bash install.sh
# Chạy không tương tác: bash install.sh --tools claude,cursor --scope project --target "/duong/dan/project"
#
# Tham số:
#   --tools   claude,codex,antigravity,cursor,grok | all
#   --scope   global | project
#   --target  thư mục gốc project (mặc định: thư mục hiện tại; chỉ dùng khi --scope project)
#   --dry-run in ra những gì sẽ làm, không ghi file
#
# Claude Code còn được cài thêm 3 subagent skill-* vào thư mục agents/ cạnh skills/.
#
# Mã thoát: 0 = thành công, 2 = sai/thiếu tham số (khi đó không ghi gì).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SRC="$SCRIPT_DIR/skills"
AGENTS_SRC="$SCRIPT_DIR/agents"
RULE_SRC="$SCRIPT_DIR/rules/android-rule.md"
BEGIN_MARK='<!-- BEGIN common-skills (managed by Claude-Common-Skills installer) -->'
END_MARK='<!-- END common-skills -->'

TOOL_KEYS=(claude codex antigravity cursor grok)
TOOL_NAMES=("Claude Code" "Codex" "Antigravity" "Cursor" "Grok Build")
# Tên skill cũ (đã gộp vào skill khác), sẽ bị xoá ở thư mục đích. Không được trùng tên thư mục nào trong skills/.
OLD_NAMES=(kotlin-naming-kdoc)

TOOLS=""; SCOPE=""; TARGET=""; DRY_RUN=0
SELECTED=()

usage_error() {
  echo "Lỗi: $1" >&2
  echo "Ví dụ: bash install.sh --tools claude,cursor --scope project --target \"/duong/dan/project\"" >&2
  exit 2
}

has_tty() { [ -t 0 ] || [ "${SKILLS_ASSUME_TTY:-}" = "1" ]; }

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --tools) [ $# -ge 2 ] || usage_error "--tools cần giá trị"; TOOLS="$2"; shift 2 ;;
      --scope) [ $# -ge 2 ] || usage_error "--scope cần giá trị"; SCOPE="$2"; shift 2 ;;
      --target) [ $# -ge 2 ] || usage_error "--target cần giá trị"; TARGET="$2"; shift 2 ;;
      --dry-run) DRY_RUN=1; shift ;;
      -h | --help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *) usage_error "tham số không hợp lệ: $1" ;;
    esac
  done
}

# region Hỏi người dùng

prompt_tools() {
  local picked=(0 0 0 0 0) line i any
  while true; do
    echo "Bước 1/2 — Chọn tool (gõ số để bật/tắt, a = tất cả, Enter = xong):"
    for i in 0 1 2 3 4; do
      if [ "${picked[$i]}" = 1 ]; then echo "  $((i + 1)). [x] ${TOOL_NAMES[$i]}"; else echo "  $((i + 1)). [ ] ${TOOL_NAMES[$i]}"; fi
    done
    printf '> '
    IFS= read -r line || usage_error "đầu vào bị đóng khi đang chọn tool"
    line="${line//$'\r'/}"
    case "$line" in
      "")
        any=0
        for i in 0 1 2 3 4; do [ "${picked[$i]}" = 1 ] && any=1; done
        if [ "$any" = 1 ]; then break; fi
        echo "Chưa chọn tool nào. Gõ số (1-5) để chọn."
        ;;
      a | A) picked=(1 1 1 1 1) ;;
      [1-5]) i=$((line - 1)); picked[$i]=$((1 - picked[$i])) ;;
      *) echo "Không hiểu \"$line\". Gõ số 1-5, a, hoặc Enter." ;;
    esac
  done
  TOOLS=""
  for i in 0 1 2 3 4; do [ "${picked[$i]}" = 1 ] && TOOLS="$TOOLS,${TOOL_KEYS[$i]}"; done
  TOOLS="${TOOLS#,}"
}

prompt_scope() {
  local line
  while true; do
    echo "Bước 2/2 — Cài vào: 1. Global (mọi project)  2. Project (chỉ project này)"
    printf '> '
    IFS= read -r line || usage_error "đầu vào bị đóng khi đang chọn phạm vi"
    line="${line//$'\r'/}"
    case "$line" in
      1) SCOPE=global; return ;;
      2) SCOPE=project; return ;;
      *) echo "Gõ 1 hoặc 2." ;;
    esac
  done
}

prompt_target() {
  local line
  printf 'Thư mục gốc project (Enter = %s): ' "$PWD"
  IFS= read -r line || usage_error "đầu vào bị đóng khi đang nhập thư mục project"
  line="${line//$'\r'/}"
  TARGET="${line:-$PWD}"
}

# endregion

# region Kiểm tra tham số

resolve_tools() {
  local raw item key found seen=" "
  IFS=',' read -r -a raw <<<"$TOOLS"
  for item in "${raw[@]}"; do
    item="$(echo "$item" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
    [ -z "$item" ] && continue
    if [ "$item" = all ]; then
      for key in "${TOOL_KEYS[@]}"; do [[ "$seen" == *" $key "* ]] || { SELECTED+=("$key"); seen="$seen$key "; }; done
      continue
    fi
    found=0
    for key in "${TOOL_KEYS[@]}"; do [ "$key" = "$item" ] && found=1; done
    [ "$found" = 1 ] || usage_error "tool không hợp lệ: $item (chọn trong: ${TOOL_KEYS[*]}, all)"
    [[ "$seen" == *" $item "* ]] || { SELECTED+=("$item"); seen="$seen$item "; }
  done
  [ "${#SELECTED[@]}" -gt 0 ] || usage_error "chưa chọn tool nào"
}

validate() {
  if [ -z "$TOOLS" ]; then has_tty && prompt_tools || usage_error "thiếu --tools (không có terminal để hỏi)"; fi
  resolve_tools
  if [ -z "$SCOPE" ]; then has_tty && prompt_scope || usage_error "thiếu --scope (không có terminal để hỏi)"; fi
  case "$SCOPE" in global | project) ;; *) usage_error "--scope phải là global hoặc project" ;; esac
  if [ "$SCOPE" = project ]; then
    if [ -z "$TARGET" ]; then
      if has_tty; then prompt_target; else TARGET="$PWD"; fi
    fi
    [ -d "$TARGET" ] || usage_error "thư mục project không tồn tại: $TARGET"
    TARGET="$(cd "$TARGET" && pwd)"
  fi
  [ -d "$SKILLS_SRC" ] && [ -d "$AGENTS_SRC" ] && [ -f "$RULE_SRC" ] || usage_error "không tìm thấy skills/, agents/ hoặc rules/ cạnh install.sh"
}

# endregion

# region Đường dẫn theo tool

skills_dir_for() {
  local base
  if [ "$SCOPE" = project ]; then
    base="$TARGET"
    case "$1" in
      claude) echo "$base/.claude/skills" ;;
      codex | antigravity | cursor) echo "$base/.agents/skills" ;;
      grok) echo "$base/.grok/skills" ;;
    esac
  else
    base="$HOME"
    case "$1" in
      claude) echo "$base/.claude/skills" ;;
      codex) echo "$base/.agents/skills" ;;
      antigravity) echo "$base/.gemini/config/skills" ;;
      cursor) echo "$base/.cursor/skills" ;;
      grok) echo "$base/.grok/skills" ;;
    esac
  fi
}

# Thư mục subagent của Claude Code (cạnh thư mục skills).
agents_dir_for() { echo "$(dirname "$(skills_dir_for claude)")/agents"; }

# In rỗng nếu tool không có file rule (Cursor khi cài global).
rule_file_for() {
  if [ "$SCOPE" = project ]; then
    case "$1" in
      claude) echo "$TARGET/CLAUDE.md" ;;
      *) echo "$TARGET/AGENTS.md" ;;
    esac
  else
    case "$1" in
      claude) echo "$HOME/.claude/CLAUDE.md" ;;
      codex) echo "$HOME/.codex/AGENTS.md" ;;
      antigravity) echo "$HOME/.gemini/AGENTS.md" ;;
      cursor) echo "" ;;
      grok) echo "$HOME/.grok/AGENTS.md" ;;
    esac
  fi
}

# endregion

# region Ghi file

install_skills() {
  local dest="$1" old src name prefix=""
  [ "$DRY_RUN" = 1 ] && prefix="[dry-run] "
  for old in "${OLD_NAMES[@]}"; do
    if [ -d "$dest/$old" ]; then
      [ "$DRY_RUN" = 1 ] || rm -rf "${dest:?}/$old"
      echo "${prefix}removed -> $dest/$old"
    fi
  done
  [ "$DRY_RUN" = 1 ] || mkdir -p "$dest"
  for src in "$SKILLS_SRC"/*/; do
    name="$(basename "$src")"
    if [ -e "$dest/$name" ] && ! diff -rq -x __pycache__ "${src%/}" "$dest/$name" >/dev/null 2>&1; then
      echo "${prefix}replaced -> $dest/$name"
    fi
    [ "$DRY_RUN" = 1 ] && continue
    rm -rf "${dest:?}/$name"
    cp -R "${src%/}" "$dest/$name"
  done
  echo "${prefix}skills  -> $dest"
}

# Chép đè đúng các file skill-*.md, không đụng agent khác của dev.
install_agents() {
  local dest="$1" prefix="" src
  [ "$DRY_RUN" = 1 ] && prefix="[dry-run] "
  if [ "$DRY_RUN" = 0 ]; then
    mkdir -p "$dest"
    for src in "$AGENTS_SRC"/skill-*.md; do cp "$src" "$dest/$(basename "$src")"; done
  fi
  echo "${prefix}agents  -> $dest"
}

# Khối rule, mỗi dòng kết thúc bằng $1 (LF hoặc CRLF).
build_block() {
  local eol="$1" line out="$BEGIN_MARK$eol"
  while IFS= read -r line || [ -n "$line" ]; do
    out="$out${line%$'\r'}$eol"
  done <"$RULE_SRC"
  printf '%s' "$out$END_MARK$eol"
}

# In "<dòng BEGIN> <dòng END>" (0 nếu không có). Dấu mốc chỉ tính khi đứng đầu dòng:
# BEGIN là dòng bắt đầu bằng "<!-- BEGIN common-skills", END là dòng đúng bằng END_MARK nằm sau BEGIN.
marker_lines() {
  awk -v b="<!-- BEGIN common-skills" -v e="$END_MARK" -v bom=$'\xEF\xBB\xBF' '
    { sub(/\r$/, "") }
    NR == 1 && index($0, bom) == 1 { $0 = substr($0, 4) }
    !bl && index($0, b) == 1 { bl = NR; next }
    bl && !el && $0 == e { el = NR }
    END { print bl + 0, el + 0 }
  ' "$1"
}

# Kiểm tra file rule trước khi ghi bất cứ thứ gì; file hỏng thì dừng (mã 2), không đụng vào.
check_rule_file() {
  local file="$1" bl el
  [ -f "$file" ] || return 0
  if [ "$(tr -dc '\000' <"$file" | wc -c | tr -d ' ')" -gt 0 ]; then
    usage_error "$file không phải UTF-8 (có thể là UTF-16). Lưu lại file dạng UTF-8 rồi chạy lại."
  fi
  read -r bl el <<<"$(marker_lines "$file")"
  if [ "$bl" -gt 0 ] && [ "$el" -eq 0 ]; then
    usage_error "$file có dòng BEGIN common-skills nhưng thiếu dòng $END_MARK ở sau. Sửa tay rồi chạy lại."
  fi
}

upsert_rule() {
  local file="$1" content="" eol=$'\n' action=created block before after prefix="" bl=0 el=0
  [ "$DRY_RUN" = 1 ] && prefix="[dry-run] "
  if [ -f "$file" ]; then
    content="$(cat "$file"; printf x)"; content="${content%x}"
    content="${content#$'\xEF\xBB\xBF'}"
    [[ "$content" == *$'\r\n'* ]] && eol=$'\r\n'
    read -r bl el <<<"$(marker_lines "$file")"
    if [ "$bl" -gt 0 ]; then action=updated; else action=appended; fi
  fi
  block="$(build_block "$eol"; printf x)"; block="${block%x}"
  case "$action" in
    created) content="$block" ;;
    updated)
      before="$(head -n "$((bl - 1))" "$file"; printf x)"; before="${before%x}"
      before="${before#$'\xEF\xBB\xBF'}"
      after="$(tail -n "+$((el + 1))" "$file"; printf x)"; after="${after%x}"
      content="$before$block$after"
      ;;
    appended)
      [[ "$content" == *$'\n' ]] || content="$content$eol"
      content="$content$eol$block"
      ;;
  esac
  if [ "$DRY_RUN" = 0 ]; then
    mkdir -p "$(dirname "$file")"
    printf '%s' "$content" >"$file"
  fi
  echo "${prefix}rule    -> $file ($action)"
}

print_cursor_note() {
  echo ""
  echo "Cursor không có file rule toàn cục. Mở Cursor Settings → Rules → User Rules và dán đoạn sau:"
  echo "----"
  cat "$RULE_SRC"
  echo "----"
}

# endregion

main() {
  parse_args "$@"
  validate

  local key dir file dirs=" " files=" " cursor_global=0
  local skill_dirs=() rule_files=()
  for key in "${SELECTED[@]}"; do
    dir="$(skills_dir_for "$key")"
    [[ "$dirs" == *" $dir "* ]] || { skill_dirs+=("$dir"); dirs="$dirs$dir "; }
    file="$(rule_file_for "$key")"
    if [ -z "$file" ]; then cursor_global=1; continue; fi
    [[ "$files" == *" $file "* ]] || { rule_files+=("$file"); files="$files$file "; }
  done

  for file in "${rule_files[@]+"${rule_files[@]}"}"; do check_rule_file "$file"; done

  echo "Cài Common Skills — tool: ${SELECTED[*]} — phạm vi: $SCOPE${TARGET:+ — project: $TARGET}"
  for dir in "${skill_dirs[@]}"; do install_skills "$dir"; done
  for key in "${SELECTED[@]}"; do [ "$key" = claude ] && install_agents "$(agents_dir_for)"; done
  for file in "${rule_files[@]+"${rule_files[@]}"}"; do upsert_rule "$file"; done
  [ "$cursor_global" = 1 ] && print_cursor_note
  echo "Xong."
}

main "$@"
