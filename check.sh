#!/usr/bin/env bash
# Kiểm tra trạng thái cài đặt & cập nhật của Common Skills cho Claude Code, Codex, Antigravity, Cursor, Grok Build.
#
# Chạy mặc định (readiness + uptodate): bash check.sh
# Kiểm tra dự án:                     bash check.sh --mode readiness --target "/duong/dan/project"
# Kiểm tra up-to-date:                bash check.sh --mode uptodate
#
# Tham số:
#   --mode      readiness | uptodate | all (mặc định: all)
#   --target    thư mục gốc project cần kiểm tra (mặc định: thư mục hiện tại)
#   --tools     claude,codex,antigravity,cursor,grok | all (mặc định: all)
#   --no-fetch  bỏ qua git fetch origin, chỉ đối chiếu với bản nguồn cục bộ
#   -h, --help  in hướng dẫn sử dụng
#
# Mã thoát: 0 = đạt, 1 = chưa cài/thiếu/lỗi thời, 2 = sai tham số.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SRC="$SCRIPT_DIR/skills"
RULE_SRC="$SCRIPT_DIR/rules/android-rule.md"
BEGIN_PREFIX='<!-- BEGIN common-skills'
END_MARK='<!-- END common-skills -->'

TOOL_KEYS=(claude codex antigravity cursor grok)
OLD_NAMES=(kotlin-naming-kdoc)

MODE="all"
TARGET=""
TOOLS="all"
NO_FETCH=0
EXPLICIT_TOOLS=0
SELECTED=()
TEMP_EXTRACT=""

cleanup() {
  if [ -n "$TEMP_EXTRACT" ] && [ -d "$TEMP_EXTRACT" ]; then
    rm -rf "$TEMP_EXTRACT"
  fi
}
trap cleanup EXIT

usage_error() {
  echo "Lỗi: $1" >&2
  echo "Ví dụ: bash check.sh --mode all --target \"/duong/dan/project\"" >&2
  exit 2
}

tool_label() {
  case "$1" in
    claude) echo "Claude Code" ;;
    codex) echo "Codex" ;;
    antigravity) echo "Antigravity" ;;
    cursor) echo "Cursor" ;;
    grok) echo "Grok Build" ;;
  esac
}

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --mode) [ $# -ge 2 ] || usage_error "--mode cần giá trị"; MODE="$2"; shift 2 ;;
      --target) [ $# -ge 2 ] || usage_error "--target cần giá trị"; TARGET="$2"; shift 2 ;;
      --tools) [ $# -ge 2 ] || usage_error "--tools cần giá trị"; TOOLS="$2"; shift 2 ;;
      --no-fetch) NO_FETCH=1; shift ;;
      -h | --help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *) usage_error "tham số không hợp lệ: $1" ;;
    esac
  done
}

resolve_tools() {
  local raw item key found seen=" "
  local trimmed
  trimmed="$(echo "$TOOLS" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
  [ "$trimmed" != "all" ] && EXPLICIT_TOOLS=1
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
  MODE="$(echo "$MODE" | tr '[:upper:]' '[:lower:]')"
  case "$MODE" in readiness | uptodate | all) ;; *) usage_error "--mode phải là readiness, uptodate hoặc all" ;; esac
  resolve_tools
  [ -n "$TARGET" ] || TARGET="$PWD"
  [ -d "$TARGET" ] || usage_error "thư mục project không tồn tại: $TARGET"
  TARGET="$(cd "$TARGET" && pwd)"
  [ -d "$SKILLS_SRC" ] && [ -f "$RULE_SRC" ] || usage_error "không tìm thấy skills/ hoặc rules/ cạnh check.sh"
}

skills_dir_for() {
  local key="$1" scope="$2"
  if [ "$scope" = project ]; then
    case "$key" in
      claude) echo "$TARGET/.claude/skills" ;;
      codex | antigravity | cursor) echo "$TARGET/.agents/skills" ;;
      grok) echo "$TARGET/.grok/skills" ;;
    esac
  else
    case "$key" in
      claude) echo "$HOME/.claude/skills" ;;
      codex) echo "$HOME/.agents/skills" ;;
      antigravity) echo "$HOME/.gemini/config/skills" ;;
      cursor) echo "$HOME/.cursor/skills" ;;
      grok) echo "$HOME/.grok/skills" ;;
    esac
  fi
}

rule_file_for() {
  local key="$1" scope="$2"
  if [ "$scope" = project ]; then
    case "$key" in
      claude) echo "$TARGET/CLAUDE.md" ;;
      *) echo "$TARGET/AGENTS.md" ;;
    esac
  else
    case "$key" in
      claude) echo "$HOME/.claude/CLAUDE.md" ;;
      codex) echo "$HOME/.codex/AGENTS.md" ;;
      antigravity) echo "$HOME/.gemini/AGENTS.md" ;;
      cursor) echo "" ;;
      grok) echo "$HOME/.grok/AGENTS.md" ;;
    esac
  fi
}

marker_lines() {
  awk -v b="$BEGIN_PREFIX" -v e="$END_MARK" -v bom=$'\xEF\xBB\xBF' '
    { sub(/\r$/, "") }
    NR == 1 && index($0, bom) == 1 { $0 = substr($0, 4) }
    !bl && index($0, b) == 1 { bl = NR; next }
    bl && !el && $0 == e { el = NR }
    END { print bl + 0, el + 0 }
  ' "$1"
}

detect_project_type() {
  local root="$1"
  local has_cmp_dir=0 has_manifest=0 has_kmp=0 has_compose=0 has_android=0
  [ -d "$root/composeApp/src/commonMain" ] && has_cmp_dir=1

  while IFS= read -r -d '' f; do
    case "$(basename "$f")" in
      AndroidManifest.xml) has_manifest=1 ;;
      build.gradle | build.gradle.kts | settings.gradle | settings.gradle.kts | libs.versions.toml)
        grep -qE 'kotlin\("multiplatform"\)|kotlin-multiplatform|org\.jetbrains\.kotlin\.multiplatform' "$f" 2>/dev/null && has_kmp=1 || true
        grep -qE 'org\.jetbrains\.compose|composeMultiplatform|jetbrainsCompose|compose-multiplatform' "$f" 2>/dev/null && has_compose=1 || true
        grep -qE 'com\.android\.application|com\.android\.library|androidApplication|androidLibrary' "$f" 2>/dev/null && has_android=1 || true
        ;;
    esac
  done < <(find "$root" -maxdepth 4 \( -name .git -o -name build -o -name .gradle -o -name node_modules -o -name .idea \) -prune -o -type f -print0 2>/dev/null)

  if [ "$has_cmp_dir" = 1 ] || { [ "$has_kmp" = 1 ] && [ "$has_compose" = 1 ]; }; then
    echo "cmp"
  elif [ "$has_manifest" = 1 ] || [ "$has_android" = 1 ]; then
    echo "android"
  else
    echo "other"
  fi
}

sha256_pipe() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print tolower($1)}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | awk '{print tolower($1)}'
  else
    openssl dgst -sha256 | awk '{print tolower($NF)}'
  fi
}

normalized_hash() {
  local file="$1" nul_count
  nul_count="$(tr -dc '\000' <"$file" | wc -c | tr -d ' ')"
  if [ "$nul_count" -gt 0 ]; then
    sha256_pipe <"$file"
  else
    awk 'NR==1{sub(/^\xEF\xBB\xBF/, "")} {gsub(/\r/, ""); printf "%s%s", (NR>1?"\n":""), $0}' "$file" | sha256_pipe
  fi
}

compare_skill_tree() {
  local src_dir="$1" dest_dir="$2" src_list dest_list rel
  [ -d "$dest_dir" ] || { echo "missing"; return; }
  src_list="$(cd "$src_dir" && find . -type f | LC_ALL=C sort)"
  dest_list="$(cd "$dest_dir" && find . -type f | LC_ALL=C sort)"
  if [ "$src_list" != "$dest_list" ]; then
    echo "changed"
    return
  fi
  while IFS= read -r rel; do
    [ -z "$rel" ] && continue
    # Giống từng byte thì khỏi băm: Git Bash tạo process rất chậm, bộ skill có vài trăm file.
    cmp -s "$src_dir/${rel#./}" "$dest_dir/${rel#./}" && continue
    if [ "$(normalized_hash "$src_dir/${rel#./}")" != "$(normalized_hash "$dest_dir/${rel#./}")" ]; then
      echo "changed"
      return
    fi
  done <<<"$src_list"
  echo "match"
}

rule_inner_hash() {
  local file="$1" bl="$2" el="$3"
  awk -v bl="$bl" -v el="$el" '
    NR > bl && NR < el { gsub(/\r$/, ""); lines[++n] = $0 }
    END {
      start = 1
      while (start <= n && lines[start] == "") start++
      end = n
      while (end >= start && lines[end] == "") end--
      for (i = start; i <= end; i++) printf "%s\n", lines[i]
    }
  ' "$file" | sha256_pipe
}

canonical_rule_hash() {
  awk '
    NR==1{sub(/^\xEF\xBB\xBF/, "")}
    { gsub(/\r$/, ""); lines[++n] = $0 }
    END {
      end = n
      while (end >= 1 && lines[end] == "") end--
      for (i = 1; i <= end; i++) printf "%s\n", lines[i]
    }
  ' "$1" | sha256_pipe
}

CANON_ROOT="$SCRIPT_DIR"
VERSION_LABEL="local-working-tree"

resolve_canonical_source() {
  if command -v git >/dev/null 2>&1 && [ -d "$SCRIPT_DIR/.git" ]; then
    local head_sha head_date
    head_sha="$(git -C "$SCRIPT_DIR" rev-parse --short HEAD 2>/dev/null || true)"
    head_date="$(git -C "$SCRIPT_DIR" log -1 --format=%cs HEAD 2>/dev/null || true)"
    [ -n "$head_sha" ] && VERSION_LABEL="$head_sha ($head_date)"

    if [ "$NO_FETCH" = 0 ] && git -C "$SCRIPT_DIR" remote 2>/dev/null | grep -qx "origin"; then
      if git -C "$SCRIPT_DIR" fetch --quiet origin 2>/dev/null; then
        local remote_ref=""
        remote_ref="$(git -C "$SCRIPT_DIR" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)"
        if [ -z "$remote_ref" ] && git -C "$SCRIPT_DIR" show-ref --verify --quiet refs/remotes/origin/master 2>/dev/null; then
          remote_ref="refs/remotes/origin/master"
        fi
        if [ -n "$remote_ref" ]; then
          local local_full remote_full remote_short remote_date
          local_full="$(git -C "$SCRIPT_DIR" rev-parse HEAD 2>/dev/null || true)"
          remote_full="$(git -C "$SCRIPT_DIR" rev-parse "$remote_ref" 2>/dev/null || true)"
          remote_short="$(git -C "$SCRIPT_DIR" rev-parse --short "$remote_ref" 2>/dev/null || true)"
          remote_date="$(git -C "$SCRIPT_DIR" log -1 --format=%cs "$remote_ref" 2>/dev/null || true)"
          [ -n "$remote_short" ] && VERSION_LABEL="$remote_short ($remote_date)"
          if [ "$local_full" != "$remote_full" ]; then
            TEMP_EXTRACT="$(mktemp -d)"
            if git -C "$SCRIPT_DIR" archive --format=tar "$remote_ref" skills rules | tar -xf - -C "$TEMP_EXTRACT" 2>/dev/null; then
              if [ -d "$TEMP_EXTRACT/skills" ]; then
                CANON_ROOT="$TEMP_EXTRACT"
              fi
            fi
          fi
        fi
      else
        echo "Cảnh báo: không fetch được origin, đối chiếu với bản nguồn cục bộ."
      fi
    fi
  fi
}

# Tên file skill-*.md trong agents/ của repo cục bộ (rỗng nếu không có thư mục).
expected_agents() {
  local f
  for f in "$SCRIPT_DIR"/agents/skill-*.md; do [ -f "$f" ] && basename "$f"; done
  return 0
}

# Inspect 1 (tool, scope) -> sets INS_* globals
inspect_scope_tool() {
  local key="$1" scope="$2"
  INS_SKILLS_DIR="$(skills_dir_for "$key" "$scope")"
  INS_RULE_FILE="$(rule_file_for "$key" "$scope")"
  INS_STATUS=""
  INS_RULE_STATE="none"
  INS_BL=0
  INS_EL=0
  INS_REASONS=""
  INS_LEFTOVER_OLD=""
  INS_AGENTS_DIR=""
  INS_MISSING_AGENTS=""

  local present=0 own=0 missing_list="" sk old
  if [ -d "$INS_SKILLS_DIR" ]; then
    for sk in "${EXPECTED_SKILLS[@]}"; do
      if [ -s "$INS_SKILLS_DIR/$sk/SKILL.md" ]; then
        present=$((present + 1))
        case "$sk" in android-*) own=1 ;; esac
      else
        missing_list="${missing_list:+$missing_list, }$sk"
      fi
    done
    for old in "${OLD_NAMES[@]}"; do
      if [ -d "$INS_SKILLS_DIR/$old" ]; then
        INS_LEFTOVER_OLD="${INS_LEFTOVER_OLD:+$INS_LEFTOVER_OLD, }$old"
      fi
    done
  else
    for sk in "${EXPECTED_SKILLS[@]}"; do
      missing_list="${missing_list:+$missing_list, }$sk"
    done
  fi

  local skills_state="incomplete"
  # Tên như docx, pdf dễ trùng skill riêng của người dùng: không có skill android-* nào thì coi như chưa cài bộ này.
  if [ "$own" -eq 0 ] && [ -z "$INS_LEFTOVER_OLD" ]; then
    skills_state="none"
  elif [ "$present" -eq "${#EXPECTED_SKILLS[@]}" ] && [ -z "$INS_LEFTOVER_OLD" ]; then
    skills_state="ok"
  fi

  if [ "$key" = "cursor" ] && [ "$scope" = "global" ]; then
    INS_RULE_STATE="manual_cursor"
  elif [ -f "$INS_RULE_FILE" ]; then
    if [ "$(tr -dc '\000' <"$INS_RULE_FILE" | wc -c | tr -d ' ')" -gt 0 ]; then
      INS_RULE_STATE="broken_encoding"
    else
      read -r INS_BL INS_EL <<<"$(marker_lines "$INS_RULE_FILE")"
      if [ "$INS_BL" -eq 0 ]; then
        INS_RULE_STATE="none"
      elif [ "$INS_EL" -eq 0 ]; then
        INS_RULE_STATE="broken_marker"
      else
        INS_RULE_STATE="ok"
      fi
    fi
  fi

  local shared_agents_owned=0
  if [ "$scope" = "project" ] && [ "$key" != "claude" ] && [ "$skills_state" = "none" ] && [ "$INS_RULE_STATE" = "ok" ]; then
    if [ -d "$TARGET/.agents/skills" ] || [ -d "$TARGET/.grok/skills" ]; then
      shared_agents_owned=1
    fi
  fi

  local r=""
  if [ "$skills_state" = "incomplete" ]; then
    [ -n "$missing_list" ] && r="${r:+$r; }thiếu skill ($missing_list)"
    [ -n "$INS_LEFTOVER_OLD" ] && r="${r:+$r; }còn skill tên cũ ($INS_LEFTOVER_OLD)"
  fi
  case "$INS_RULE_STATE" in
    broken_encoding) r="${r:+$r; }file rule không phải UTF-8 ($INS_RULE_FILE)" ;;
    broken_marker) r="${r:+$r; }thiếu <!-- END common-skills --> trong $INS_RULE_FILE" ;;
    none)
      if [ "$skills_state" != "none" ]; then
        r="${r:+$r; }thiếu khối rule common-skills trong $INS_RULE_FILE"
      fi
      ;;
    ok)
      if [ "$skills_state" = "none" ] && [ "$shared_agents_owned" -eq 0 ]; then
        r="${r:+$r; }có khối rule trong $INS_RULE_FILE nhưng chưa có thư mục skills"
      fi
      ;;
  esac
  # Subagent chỉ áp dụng cho Claude Code; skills_state=none thì bỏ qua (chưa cài khác với hỏng).
  if [ "$key" = "claude" ]; then
    INS_AGENTS_DIR="$(dirname "$INS_SKILLS_DIR")/agents"
    if [ "$skills_state" = "ok" ]; then
      local ag
      for ag in $(expected_agents); do
        [ -s "$INS_AGENTS_DIR/$ag" ] || INS_MISSING_AGENTS="${INS_MISSING_AGENTS:+$INS_MISSING_AGENTS, }${ag%.md}"
      done
      [ -n "$INS_MISSING_AGENTS" ] && r="${r:+$r; }thiếu agent ($INS_MISSING_AGENTS)"
    fi
  fi
  INS_REASONS="$r"

  if [ "$skills_state" = "ok" ] && [ -z "$INS_MISSING_AGENTS" ] && { [ "$INS_RULE_STATE" = "ok" ] || [ "$INS_RULE_STATE" = "manual_cursor" ]; }; then
    INS_STATUS="installed_ok"
  elif [ "$skills_state" = "none" ] && { [ "$INS_RULE_STATE" = "none" ] || [ "$INS_RULE_STATE" = "manual_cursor" ] || [ "$shared_agents_owned" -eq 1 ]; }; then
    INS_STATUS="not_installed"
  else
    INS_STATUS="broken"
  fi
}

main() {
  parse_args "$@"
  validate

  EXPECTED_SKILLS=()
  local d
  while IFS= read -r d; do
    [ -n "$d" ] && EXPECTED_SKILLS+=("$d")
  done < <(for x in "$SKILLS_SRC"/*/; do basename "$x"; done | LC_ALL=C sort)

  local readiness_ok=1 uptodate_ok=1
  if [ "$MODE" = "uptodate" ] || [ "$MODE" = "all" ]; then
    resolve_canonical_source
  fi

  if [ "$MODE" = "readiness" ] || [ "$MODE" = "all" ]; then
    local proj_type
    proj_type="$(detect_project_type "$TARGET")"
    echo "=== KIỂM TRA DỰ ÁN (READINESS) ==="
    echo "Dự án: $TARGET"
    case "$proj_type" in
      cmp) echo "Loại dự án: Jetpack Compose Multiplatform (ÁP DỤNG rule bắt buộc android-coding-style)" ;;
      android) echo "Loại dự án: Android (ÁP DỤNG rule bắt buộc android-coding-style)" ;;
      *) echo "Loại dự án: Khác — không phải Android / Compose Multiplatform (rule android-coding-style tự động BỎ QUA)" ;;
    esac

    local ready_count=0 broken_count=0 t label p_status g_status p_reasons g_reasons
    for t in "${SELECTED[@]}"; do
      label="$(tool_label "$t")"
      inspect_scope_tool "$t" "project"
      p_status="$INS_STATUS"; p_reasons="$INS_REASONS"
      inspect_scope_tool "$t" "global"
      g_status="$INS_STATUS"; g_reasons="$INS_REASONS"

      if [ "$p_status" = "broken" ] || [ "$g_status" = "broken" ]; then
        broken_count=$((broken_count + 1))
        local det=""
        [ "$p_status" = "broken" ] && det="project: $p_reasons"
        [ "$g_status" = "broken" ] && det="${det:+$det | }global: $g_reasons"
        printf '  [BROKEN]        %-12s — %s\n' "$label" "$det"
      elif [ "$p_status" = "installed_ok" ] && [ "$g_status" = "installed_ok" ]; then
        ready_count=$((ready_count + 1))
        printf '  [READY]         %-12s — project + global (đủ %d skill + rule)\n' "$label" "${#EXPECTED_SKILLS[@]}"
      elif [ "$p_status" = "installed_ok" ]; then
        ready_count=$((ready_count + 1))
        printf '  [READY]         %-12s — project (đủ %d skill + rule)\n' "$label" "${#EXPECTED_SKILLS[@]}"
      elif [ "$g_status" = "installed_ok" ]; then
        ready_count=$((ready_count + 1))
        local extra=""
        [ "$t" = "cursor" ] && extra=" — lưu ý kiểm tra User Rules trong Cursor Settings"
        printf '  [READY]         %-12s — global (đủ %d skill + rule%s)\n' "$label" "${#EXPECTED_SKILLS[@]}" "$extra"
      else
        printf '  [NOT INSTALLED] %-12s — chưa cài ở project hay global\n' "$label"
      fi
    done

    if [ "$broken_count" -gt 0 ] || [ "$ready_count" -eq 0 ] || { [ "$EXPLICIT_TOOLS" = 1 ] && [ "$ready_count" -lt "${#SELECTED[@]}" ]; }; then
      readiness_ok=0
      echo "Kết luận Readiness: CHƯA SẴN SÀNG — cần cài mới hoặc cài lại tool bị thiếu/hỏng."
    else
      readiness_ok=1
      echo "Kết luận Readiness: SẴN SÀNG chạy Common Skills."
    fi
  fi

  if [ "$MODE" = "uptodate" ] || [ "$MODE" = "all" ]; then
    [ "$MODE" = "all" ] && echo ""
    echo "=== KIỂM TRA PHIÊN BẢN (UP-TO-DATE) ==="
    echo "Phiên bản chuẩn mới nhất: $VERSION_LABEL"

    local canon_skills_dir="$CANON_ROOT/skills"
    local canon_rule_file="$CANON_ROOT/rules/android-rule.md"
    local canon_rule_hash
    canon_rule_hash="$(canonical_rule_hash "$canon_rule_file")"

    local canon_skills=()
    while IFS= read -r d; do
      [ -n "$d" ] && canon_skills+=("$d")
    done < <(for x in "$canon_skills_dir"/*/; do basename "$x"; done | LC_ALL=C sort)

    local installed_count=0 outdated_count=0 scope t sk cmp issues
    for scope in project global; do
      for t in "${SELECTED[@]}"; do
        inspect_scope_tool "$t" "$scope"
        [ "$INS_STATUS" = "not_installed" ] && continue
        installed_count=$((installed_count + 1))
        issues=""

        for sk in "${canon_skills[@]}"; do
          cmp="$(compare_skill_tree "$canon_skills_dir/$sk" "$INS_SKILLS_DIR/$sk")"
          if [ "$cmp" = "missing" ]; then
            issues="${issues:+$issues; }thiếu $sk"
          elif [ "$cmp" = "changed" ]; then
            issues="${issues:+$issues; }lệch $sk"
          fi
        done
        [ -n "$INS_LEFTOVER_OLD" ] && issues="${issues:+$issues; }còn tên cũ: $INS_LEFTOVER_OLD"

        if [ "$t" = "claude" ] && [ -d "$CANON_ROOT/agents" ]; then
          local ag
          for ag in "$CANON_ROOT"/agents/skill-*.md; do
            [ -f "$ag" ] || continue
            if [ ! -f "$INS_AGENTS_DIR/$(basename "$ag")" ]; then
              issues="${issues:+$issues; }thiếu agent $(basename "$ag" .md)"
            elif [ "$(normalized_hash "$ag")" != "$(normalized_hash "$INS_AGENTS_DIR/$(basename "$ag")")" ]; then
              issues="${issues:+$issues; }lệch agent $(basename "$ag" .md)"
            fi
          done
        fi

        if [ "$INS_RULE_STATE" != "manual_cursor" ]; then
          if [ "$INS_RULE_STATE" != "ok" ]; then
            issues="${issues:+$issues; }thiếu/hỏng rule trong $INS_RULE_FILE"
          elif [ "$(rule_inner_hash "$INS_RULE_FILE" "$INS_BL" "$INS_EL")" != "$canon_rule_hash" ]; then
            issues="${issues:+$issues; }lệch nội dung rule trong $INS_RULE_FILE"
          fi
        fi

        local lbl="$(tool_label "$t") ($scope)"
        if [ -z "$issues" ]; then
          printf '  [UP-TO-DATE]    %-22s — khớp 100%%\n' "$lbl"
        else
          outdated_count=$((outdated_count + 1))
          printf '  [OUTDATED]      %-22s — %s\n' "$lbl" "$issues"
        fi
      done
    done

    if [ "$installed_count" -eq 0 ]; then
      uptodate_ok=0
      echo "  [NOT INSTALLED] Chưa phát hiện bản cài Common Skills nào ở Project hay Global."
      echo "Kết luận Up-to-date: CHƯA CÀI ĐẶT."
    elif [ "$outdated_count" -gt 0 ]; then
      uptodate_ok=0
      echo "Kết luận Up-to-date: ĐÃ LỖI THỜI — chạy lại install.sh để cập nhật."
    else
      uptodate_ok=1
      echo "Kết luận Up-to-date: MỚI NHẤT."
    fi
  fi

  case "$MODE" in
    readiness) [ "$readiness_ok" = 1 ] && exit 0 || exit 1 ;;
    uptodate) [ "$uptodate_ok" = 1 ] && exit 0 || exit 1 ;;
    *) [ "$readiness_ok" = 1 ] && [ "$uptodate_ok" = 1 ] && exit 0 || exit 1 ;;
  esac
}

main "$@"
