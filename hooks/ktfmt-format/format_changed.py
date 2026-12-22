"""PostToolUse hook (Claude Code): ktfmt chỉ các dòng Kotlin agent vừa viết, trong dự án Android/CMP.

Dòng cần format lấy từ tool_response.structuredPatch của chính lần sửa. Sau khi ktfmt chạy, chỉ giữ
các thay đổi chạm vào dòng agent viết; không bao giờ đổi dòng import/package. Kết quả ghép phải giữ
nguyên mọi token (bỏ qua khoảng trắng và dấu phẩy) so với bản agent viết, không thì bỏ. Mọi lỗi đều exit 0.
"""
import difflib
import json
import re
import subprocess
import sys
from pathlib import Path

HOOK_DIR = Path(__file__).resolve().parent
KTFMT_FLAGS = ["--kotlinlang-style", "--enable-editorconfig", "--do-not-remove-unused-imports"]
ANDROID_MARKERS = ("com.android", "org.jetbrains.compose")
GRADLE_FILES = ("settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts", "gradle/libs.versions.toml")


def added_lines(patch):
    """Số dòng (1-based, file mới) của các dòng '+' trong structuredPatch."""
    result = set()
    for hunk in patch or []:
        line_no = hunk["newStart"]
        for text in hunk["lines"]:
            if text.startswith("+"):
                result.add(line_no)
                line_no += 1
            elif not text.startswith(("-", "\\")):
                line_no += 1
    return result


def to_ranges(numbers):
    """{1, 2, 3, 7} -> [(1, 3), (7, 7)]."""
    ranges = []
    for n in sorted(numbers):
        if ranges and n == ranges[-1][1] + 1:
            ranges[-1] = (ranges[-1][0], n)
        else:
            ranges.append((n, n))
    return ranges


def _has_import(lines):
    return any(line.lstrip().startswith(("import ", "package ")) for line in lines)


def _key(line):
    """Dòng bỏ khoảng trắng và dấu phẩy: dấu phẩy cuối ktfmt tự thêm không làm lệch phép căn dòng."""
    return re.sub(r"[\s,]", "", line)


def same_tokens(a, b):
    return _key(a) == _key(b)


def split_lines(text):
    """Tách theo '\\n' (giống structuredPatch và ktfmt), không theo \\f, \\u2028… như str.splitlines."""
    return re.findall(r"[^\n]*\n|[^\n]+$", text)


def keep_touched(original, formatted, touched):
    """Nhận bản formatted chỉ cho dòng/khối chạm vào dòng `touched` (1-based, theo original)."""
    out = []
    matcher = difflib.SequenceMatcher(None, [_key(s) for s in original], [_key(s) for s in formatted], autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":  # cùng token từng dòng: dòng agent viết lấy bản formatted (khoảng trắng), còn lại giữ nguyên
            for k in range(i2 - i1):
                take = (i1 + k + 1) in touched and not _has_import([original[i1 + k]])
                out.append(formatted[j1 + k] if take else original[i1 + k])
            continue
        if i1 == i2:  # chèn thuần giữa dòng i1 và i1 + 1
            hit = i1 in touched or (i1 + 1) in touched
        else:
            hit = any(n in touched for n in range(i1 + 1, i2 + 1))
        if hit and not _has_import(original[i1:i2]) and not _has_import(formatted[j1:j2]):
            out.extend(formatted[j1:j2])
        else:
            out.extend(original[i1:i2])
    return out


def is_android_project(file_path):
    """Gốc Gradle gần nhất (có settings.gradle[.kts]) có nhắc com.android / org.jetbrains.compose."""
    for folder in Path(file_path).resolve().parents:
        if (folder / "settings.gradle").is_file() or (folder / "settings.gradle.kts").is_file():
            for name in GRADLE_FILES:
                f = folder / name
                if f.is_file() and any(m in f.read_text(encoding="utf-8", errors="ignore") for m in ANDROID_MARKERS):
                    return True
            return False
    return False


def ktfmt_command(hook_dir):
    """Bản native cạnh script nếu có, không thì java -jar ktfmt.jar; None nếu chưa cài."""
    for name in ("ktfmt.exe", "ktfmt"):
        if (hook_dir / name).is_file():
            return [str(hook_dir / name)]
    jar = hook_dir / "ktfmt.jar"
    return ["java", "-jar", str(jar)] if jar.is_file() else None


def run(payload, hook_dir=HOOK_DIR):
    path = Path(payload.get("tool_input", {}).get("file_path", ""))
    if path.suffix not in (".kt", ".kts") or not path.is_file() or not is_android_project(path):
        return
    command = ktfmt_command(hook_dir)
    if command is None:
        return
    response = payload.get("tool_response") or {}
    if response.get("userModified"):  # dev đã sửa đề xuất trước khi nhận: dòng '+' không còn chỉ của agent
        return
    raw = path.read_bytes().decode("utf-8")
    text = raw.replace("\r\n", "\n")
    lines = split_lines(text)
    if response.get("type") == "create":
        touched = set(range(1, len(lines) + 1))
    else:
        touched = added_lines(response.get("structuredPatch"))
    if not touched:
        return
    ranges = [f"--lines={a}:{b}" for a, b in to_ranges(touched)]
    result = subprocess.run(
        command + KTFMT_FLAGS + [f"--stdin-name={path}"] + ranges + ["-"],
        input=text.encode("utf-8"), capture_output=True, timeout=25,
    )
    if result.returncode != 0:
        return
    formatted = split_lines(result.stdout.decode("utf-8").replace("\r\n", "\n"))
    merged = "".join(keep_touched(lines, formatted, touched))
    if merged == text or not same_tokens(merged, text):  # chốt an toàn: không bao giờ thêm/bớt code
        return
    if "\r\n" in raw:
        merged = merged.replace("\n", "\r\n")
    path.write_bytes(merged.encode("utf-8"))


def read_payload(stream):
    """Claude Code gửi UTF-8; đọc bytes để không phụ thuộc code page của console (cp1252 trên Windows)."""
    return json.load(getattr(stream, "buffer", stream))


def main():
    try:
        run(read_payload(sys.stdin))
    except Exception:  # hook không bao giờ được làm hỏng lượt sửa của agent
        pass
    sys.exit(0)


if __name__ == "__main__":
    main()
