#!/usr/bin/env bash
# Kiểm tra các thành phần chuyển đổi: 3 skill dev (expert-consultation,
# self-evolve, skill-inspector), công cụ maintainer (.agents/skills/,
# AGENTS.md), khung eval (scripts/, evals/) và chạy thử --dry-run.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
fail=0
err() { echo "LỖI: $*"; fail=1; }

DEV_SKILLS="expert-consultation self-evolve skill-inspector"
EVAL_PACKS="expert-consultation self-evolve"
MAINT=".agents/skills/reviewing-skill-effectiveness"

# 1. Tồn tại + frontmatter name:
REQUIRED=(
  skills/self-evolve/reference.md
  skills/skill-inspector/LICENSE
  skills/skill-inspector/SOURCE.md
  "$MAINT/SKILL.md" "$MAINT/reference.md"
  AGENTS.md scripts/skill_eval.py
  scripts/run-skill-eval.sh scripts/run-skill-eval.ps1
  scripts/score-skill-eval.sh scripts/score-skill-eval.ps1
  evals/README.md
)
for s in $DEV_SKILLS; do REQUIRED+=("skills/$s/SKILL.md"); done
for p in $EVAL_PACKS; do
  for f in cases.json response.schema.json prompt-template.md README.md; do REQUIRED+=("evals/$p/$f"); done
done
for f in "${REQUIRED[@]}"; do [ -f "$f" ] || err "thiếu $f"; done

for dir in $(for s in $DEV_SKILLS; do echo "skills/$s"; done) "$MAINT"; do
  [ -f "$dir/SKILL.md" ] || continue
  want=$(basename "$dir")
  fm=$(sed -n 's/^name:[[:space:]]*//p' "$dir/SKILL.md" | head -1 | tr -d '\r')
  [ "$fm" = "$want" ] || err "$dir/SKILL.md có name: '$fm' (cần '$want')"
done

# 2. Không BOM, .ps1 parse được
SCAN_DIRS=()
for s in $DEV_SKILLS; do [ -d "skills/$s" ] && SCAN_DIRS+=("skills/$s"); done
for d in "$MAINT" evals; do [ -d "$d" ] && SCAN_DIRS+=("$d"); done
NEW_FILES=$( { [ "${#SCAN_DIRS[@]}" -gt 0 ] && find "${SCAN_DIRS[@]}" -type f; ls scripts/* AGENTS.md 2>/dev/null; } | sort -u)
for f in $NEW_FILES; do
  case "$f" in
    *.md | *.json | *.py | *.sh)
      [ "$(head -c 3 "$f" | od -An -tx1 | tr -d ' \n')" != "efbbbf" ] || err "$f có UTF-8 BOM" ;;
    *.ps1)
      if command -v powershell >/dev/null 2>&1; then
        out=$(powershell -NoProfile -Command "\$e=\$null; [void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path '$f'), [ref]\$null, [ref]\$e); \$e.Count")
        [ "$(echo "$out" | tr -d '\r ')" = "0" ] || err "$f lỗi cú pháp PowerShell"
      fi ;;
  esac
done

# 3. Từ khoá cấm (rò rỉ từ bộ nguồn)
if [ "${#SCAN_DIRS[@]}" -gt 0 ]; then
  hits=$(grep -rnE 'tiered-agent-kit|task-tiering|tiering-gate|learning-signal|capture-reusable-knowledge|running-cursor-eval|\bT[0-4]\b' "${SCAN_DIRS[@]}" 2>/dev/null)
  [ -z "$hits" ] || err "còn từ khoá cấm:
$hits"
fi

# 4. Nội dung lõi
S=skills/self-evolve/SKILL.md
grep -Fq "khối \`common-skills\`" "$ROOT/$S" || err "$S phải nêu cách nhận ra skill của bộ (khối common-skills)"
if [ -f "$S" ]; then
  for kw in 'Future trigger' 'Changed action' 'Evidence' 'Scope' 'Novel delta' 'BEGIN learned-rules' 'END learned-rules' 'END common-skills' '.agents/learnings/' 'discard' 'pending' 'propose'; do
    grep -qF -- "$kw" "$S" || err "$S thiếu '$kw'"
  done
fi
E=skills/expert-consultation/SKILL.md
if [ -f "$E" ]; then
  for kw in 'systematic-debugging' 'debug-with-log' 'BLOCKED'; do grep -qF -- "$kw" "$E" || err "$E thiếu '$kw'"; done
fi
L=skills/skill-inspector/LICENSE
[ -f "$L" ] && { grep -qF 'Apache License' "$L" && grep -qF 'NVIDIA' "$L" || err "$L không phải Apache-2.0 của NVIDIA"; }
SRC=skills/skill-inspector/SOURCE.md
[ -f "$SRC" ] && { grep -qF 'github.com/NVIDIA/skillspector' "$SRC" && grep -qF 'f161b700d83d1e685f501c525d4cf7a8a49bd82e' "$SRC" || err "$SRC thiếu nguồn/revision"; }

# 5. Dry-run (cần Python 3 thật; stub Microsoft Store bị loại bằng --version)
pick_python() {
  for p in python3 python; do
    if command -v "$p" >/dev/null 2>&1 && "$p" --version >/dev/null 2>&1; then echo "$p"; return 0; fi
  done
  return 1
}
if [ -f scripts/run-skill-eval.sh ] && [ -f scripts/skill_eval.py ]; then
  if py=$(pick_python); then
    pydir=$(dirname "$(command -v "$py")")
    # PATH chỉ còn Python + tiện ích hệ thống để giả lập máy không có codex.
    # Nếu codex nằm chung thư mục (vd. Homebrew /opt/homebrew/bin) thì không giả lập được: bỏ assertion codex_path.
    RESTRICTED_PATH="$pydir:/usr/bin:/bin"
    expect_offline=1
    PATH="$RESTRICTED_PATH" command -v codex >/dev/null 2>&1 && { expect_offline=0; echo "NOTE: codex nằm cùng PATH với Python, bỏ qua assertion codex_path dry-run"; }
    for p in $EVAL_PACKS; do
      [ -f "evals/$p/cases.json" ] || continue
      tmp=$(mktemp -d)
      if PATH="$RESTRICTED_PATH" bash scripts/run-skill-eval.sh \
          --skill-path "skills/$p/SKILL.md" --cases-path "evals/$p/cases.json" \
          --schema-path "evals/$p/response.schema.json" --prompt-template-path "evals/$p/prompt-template.md" \
          --cheap-model dry --strong-model dry --repetitions 1 --output-dir "$tmp" --dry-run >"$tmp.log" 2>&1; then
        ls "$tmp"/*.prompt.md >/dev/null 2>&1 || err "dry-run $p không sinh .prompt.md"
        [ -f "$tmp/run-config.json" ] || err "dry-run $p không sinh run-config.json"
        if [ "$expect_offline" -eq 1 ]; then
          grep -q '"codex_path": "dry-run"' "$tmp/run-config.json" 2>/dev/null || err "dry-run $p: run-config.json thiếu codex_path dry-run"
        fi
        echo "dry-run $p: OK"
      else
        err "dry-run $p thất bại: $(tail -3 "$tmp.log")"
      fi
      rm -rf "$tmp" "$tmp.log"
    done
  else
    echo "SKIP dry-run (không có Python 3)"
  fi
fi

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
