#!/usr/bin/env bash
# Kiểm hook ktfmt-format: đủ file, không BOM, không trộn LF/CRLF, chạy unit test
# (test hành vi với ktfmt thật tự SKIP nếu máy chưa cài hook / chưa đặt KTFMT_TEST_DIR).
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fail=0
err() { echo "LỖI: $*"; fail=1; }

FILES=(
  "$ROOT/hooks/ktfmt-format/format_changed.py"
  "$ROOT/hooks/ktfmt-format/install_hook.py"
  "$ROOT/tests/test_ktfmt_format.py"
  "$ROOT/tests/test_ktfmt_install.py"
)
for f in "${FILES[@]}"; do
  [ -f "$f" ] || { err "thiếu $f"; continue; }
  [ "$(head -c3 "$f" | od -An -tx1 | tr -d ' ')" != "efbbbf" ] || err "$f có BOM"
  # Toàn LF hoặc toàn CRLF (core.autocrlf trên Windows) đều hợp lệ; chỉ cấm trộn lẫn.
  cr=$(tr -cd '\r' <"$f" | wc -c | tr -d ' '); lines=$(wc -l <"$f" | tr -d ' ')
  [ "$cr" -eq 0 ] || [ "$cr" -eq "$lines" ] || err "$f trộn LF/CRLF ($cr CR / $lines dòng)"
done

pick_python() {
  for p in python3 python; do
    if command -v "$p" >/dev/null 2>&1 && "$p" --version >/dev/null 2>&1; then echo "$p"; return 0; fi
  done
  return 1
}
if py=$(pick_python); then
  (cd "$ROOT" && "$py" -B -m unittest tests/test_ktfmt_install.py tests/test_ktfmt_format.py) || err "unit test hook ktfmt-format fail"
else
  err "không tìm thấy Python 3 (python3/python)"
fi

[ "$fail" -eq 0 ] && echo OK
exit "$fail"
