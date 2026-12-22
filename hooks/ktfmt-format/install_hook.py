"""Cài hook ktfmt-format cho Claude Code (Global).

Tải ktfmt 0.65.1 đúng nền tảng (native, hoặc jar khi không có bản native), kiểm sha256, chép vào
<claude home>/hooks/ktfmt-format/ rồi gộp mục PostToolUse vào <claude home>/settings.json.
<claude home> = biến CLAUDE_CONFIG_DIR nếu có, không thì ~/.claude.
Chạy: python install_hook.py   (thoát 0 = xong; khác 0 = lỗi, settings.json chưa bị ghi)
"""
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

VERSION = "0.65.1"
BASE_URL = f"https://github.com/Kotlin/ktfmt/releases/download/v{VERSION}/"
WINDOWS_ZIP = ("ktfmt-windows-x86_64-0.65.1.zip", "fd509b1ec262bf655d1b9e7619eb3ffb457dd0cd2c9296f547dbfce8b729bf7a")
LINUX_TAR = ("ktfmt-linux-x86_64-0.65.1.tar.gz", "3793d49fd547cc83c78722167f515ee63b46b5cff5bccd48b50a8aa9502b9e2a")
MACOS_TAR = ("ktfmt-macos-aarch64-0.65.1.tar.gz", "693acc38e0f922e74560f2fde43b5b2af9ff7a9070fcc79401cd49c5cce9fa66")
JAR = ("ktfmt-0.65.1-with-dependencies.jar", "97caf2a7f78fe4d129e96b53d6df238d00540c2fc35cb930a86548ebfeb36da1")
NATIVE = {
    ("windows", "amd64"): WINDOWS_ZIP,
    ("linux", "x86_64"): LINUX_TAR,
    ("linux", "amd64"): LINUX_TAR,
    ("darwin", "arm64"): MACOS_TAR,
}
BINARY_NAMES = ("ktfmt.exe", "ktfmt", "ktfmt.jar")
HOOK_MARK = "ktfmt-format/format_changed.py"
MATCHER = "Edit|Write|MultiEdit"
STATUS = "Đang format các dòng Kotlin vừa sửa (ktfmt)..."


def pick_asset(system, machine):
    """(tên file, sha256, kind) cho nền tảng; kind là 'native' hoặc 'jar'."""
    asset = NATIVE.get((system.lower(), machine.lower()))
    return (asset[0], asset[1], "native") if asset else (JAR[0], JAR[1], "jar")


def binary_name(kind, system):
    if kind == "jar":
        return "ktfmt.jar"
    return "ktfmt.exe" if system.lower() == "windows" else "ktfmt"


def java_major(output):
    """Số phiên bản chính từ output `java -version` ("1.8.0" -> 8, "17.0.1" -> 17)."""
    match = re.search(r'version "(\d+)(?:\.(\d+))?', output)
    if not match:
        return None
    major = int(match.group(1))
    return int(match.group(2)) if major == 1 and match.group(2) else major


def check_java():
    try:
        result = subprocess.run(["java", "-version"], capture_output=True, text=True, timeout=30)
        output = result.stderr + result.stdout
    except (OSError, subprocess.SubprocessError):
        output = ""
    major = java_major(output)
    if major is None or major < 11:
        raise SystemExit("Lỗi: nền tảng này không có ktfmt native nên cần Java 11 trở lên (lệnh `java`). "
                         "Cài JDK 11+ rồi chạy lại. Chưa ghi gì.")


def claude_home():
    return Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")


def python_for_hook():
    """Interpreter đang chạy; trong venv thì dùng interpreter gốc vì venv có thể bị xoá."""
    exe = sys.executable
    if sys.prefix != sys.base_prefix:
        exe = getattr(sys, "_base_executable", exe)
    return exe


def hook_command(python_exe, script):
    """Lệnh hook (Claude Code chạy hook qua bash; trên Windows là Git Bash), đường dẫn viết bằng '/'."""
    return f'"{str(python_exe).replace(chr(92), "/")}" "{str(script).replace(chr(92), "/")}"'


def _is_ours(hook):
    return HOOK_MARK in str(hook.get("command", "")).replace("\\", "/")


def merge_settings(settings, command):
    """Bản sao settings: bỏ mục ktfmt-format cũ, thêm một mục mới; giữ nguyên mọi thứ khác."""
    data = json.loads(json.dumps(settings))
    try:
        hooks = data.setdefault("hooks", {})
        groups = []
        for group in hooks.get("PostToolUse", []):
            inner = group.get("hooks", [])
            kept = [h for h in inner if not _is_ours(h)]
            if not inner:
                groups.append(group)
            elif kept:
                groups.append({**group, "hooks": kept})
    except (AttributeError, TypeError):
        raise SystemExit("Lỗi: khoá \"hooks\" trong settings.json có dạng lạ (không phải object/danh sách như Claude "
                         "Code dùng). Chưa ghi gì; sửa file rồi chạy lại.")
    groups.append({"matcher": MATCHER, "hooks": [
        {"type": "command", "command": command, "timeout": 30, "statusMessage": STATUS}]})
    hooks["PostToolUse"] = groups
    return data


def load_settings(path):
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
    except ValueError as error:
        raise SystemExit(f"Lỗi: {path} không phải JSON hợp lệ ({error}). Chưa ghi gì; sửa file rồi chạy lại.")
    if not isinstance(data, dict):
        raise SystemExit(f"Lỗi: {path} phải là một object JSON. Chưa ghi gì.")
    return data


def write_settings(path, data):
    """Ghi settings (sao lưu bản cũ nếu có); trả về đường dẫn bản sao lưu hoặc None."""
    path = path.resolve()  # settings.json là symlink (dotfiles) thì ghi vào file thật, không thay bằng file thường
    path.parent.mkdir(parents=True, exist_ok=True)
    backup = None
    if path.exists():
        backup = path.with_name(path.name + ".bak-ktfmt-format")
        shutil.copy2(path, backup)
    tmp = path.with_name(path.name + ".tmp-ktfmt-format")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp, path)
    return backup


def verify_sha256(path, expected):
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != expected:
        raise SystemExit(f"Lỗi: sha256 của {path.name} không khớp (nhận được {digest}). Chưa ghi gì.")


def download(name, sha256, folder):
    target = folder / name
    try:
        urllib.request.urlretrieve(BASE_URL + name, target)
    except OSError as error:
        raise SystemExit(f"Lỗi: không tải được {BASE_URL + name} ({error}). Chưa ghi gì.")
    verify_sha256(target, sha256)
    return target


def extract_binary(archive, folder):
    """Lấy file thực thi ktfmt từ zip/tar.gz (tìm theo tên file, không phụ thuộc thư mục); jar trả về nguyên."""
    if archive.name.endswith(".jar"):
        return archive
    data = None
    if archive.name.endswith(".zip"):
        with zipfile.ZipFile(archive) as z:
            member = next((m for m in z.namelist() if m.rsplit("/", 1)[-1] == "ktfmt.exe"), None)
            data = z.read(member) if member else None
    else:
        with tarfile.open(archive, "r:gz") as t:
            member = next((m for m in t.getmembers() if m.isfile() and m.name.rsplit("/", 1)[-1] == "ktfmt"), None)
            data = t.extractfile(member).read() if member else None
    if data is None:
        raise SystemExit(f"Lỗi: không tìm thấy file thực thi ktfmt trong {archive.name}. Chưa ghi gì.")
    target = folder / "native.bin"
    target.write_bytes(data)
    return target


def install_files(binary, target_name, hook_dir, script_src):
    """Chép binary + format_changed.py (tên tạm rồi đổi tên), xoá binary kiểu khác còn sót."""
    try:
        hook_dir.mkdir(parents=True, exist_ok=True)
        for src, name in ((binary, target_name), (script_src, "format_changed.py")):
            tmp = hook_dir / (name + ".tmp")
            shutil.copyfile(src, tmp)
            if name in ("ktfmt", "ktfmt.exe"):
                os.chmod(tmp, 0o755)
            os.replace(tmp, hook_dir / name)
        for name in BINARY_NAMES:
            if name != target_name and (hook_dir / name).exists():
                (hook_dir / name).unlink()
    except OSError as error:
        raise SystemExit(f"Lỗi: không ghi được vào {hook_dir} ({error}). Nếu ktfmt đang chạy, đóng Claude Code "
                         "rồi chạy lại. settings.json chưa bị ghi.")


def smoke_test(command):
    """Chạy thử `<ktfmt> --version`; không chạy được (glibc cũ, macOS chặn, thiếu Java…) thì dừng trước khi ghi settings."""
    try:
        ok = subprocess.run(command + ["--version"], capture_output=True, timeout=60).returncode == 0
    except (OSError, subprocess.SubprocessError):
        ok = False
    if not ok:
        raise SystemExit(f"Lỗi: đã chép ktfmt nhưng chạy thử `{' '.join(command)} --version` thất bại trên máy này. "
                         "settings.json chưa bị ghi nên hook chưa bật.")


def main():
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    home = claude_home()
    settings_path = home / "settings.json"
    hook_dir = home / "hooks" / "ktfmt-format"
    command = hook_command(python_for_hook(), hook_dir / "format_changed.py")
    merged = merge_settings(load_settings(settings_path), command)  # settings hỏng thì dừng trước khi tải
    system = platform.system()
    name, sha256, kind = pick_asset(system, platform.machine())
    if kind == "jar":
        check_java()
    target_name = binary_name(kind, system)
    with tempfile.TemporaryDirectory() as tmp:
        archive = download(name, sha256, Path(tmp))
        binary = extract_binary(archive, Path(tmp))
        install_files(binary, target_name, hook_dir, Path(__file__).with_name("format_changed.py"))
    installed = hook_dir / target_name
    smoke_test(["java", "-jar", str(installed)] if kind == "jar" else [str(installed)])
    backup = write_settings(settings_path, merged)
    print(f"ktfmt   -> {hook_dir / target_name} ({'native' if kind == 'native' else 'jar, cần Java 11+'}, {VERSION})")
    print(f"hook    -> {settings_path} (PostToolUse {MATCHER})")
    print(f"backup  -> {backup}" if backup else "backup  -> (trước đó chưa có settings.json)")
    print("Mở phiên Claude Code mới (hoặc gõ /hooks) để nạp hook.")


if __name__ == "__main__":
    main()
