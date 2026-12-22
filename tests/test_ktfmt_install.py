"""Test hooks/ktfmt-format/install_hook.py (không tải mạng). Chạy: python -m unittest tests/test_ktfmt_install.py"""
import hashlib
import io
import json
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "hooks" / "ktfmt-format"))
import install_hook as ih  # noqa: E402

OTHER_HOOK = {"matcher": "Bash", "hooks": [{"type": "command", "command": "node other-hook.cjs", "timeout": 10}]}


class PickAssetTest(unittest.TestCase):
    def test_native_platforms(self):
        self.assertEqual(ih.pick_asset("Windows", "AMD64")[0], "ktfmt-windows-x86_64-0.65.1.zip")
        self.assertEqual(ih.pick_asset("Linux", "x86_64")[0], "ktfmt-linux-x86_64-0.65.1.tar.gz")
        self.assertEqual(ih.pick_asset("Darwin", "arm64")[0], "ktfmt-macos-aarch64-0.65.1.tar.gz")
        self.assertEqual(ih.pick_asset("Darwin", "arm64")[2], "native")

    def test_other_platforms_use_jar(self):
        for system, machine in (("Darwin", "x86_64"), ("Linux", "aarch64"), ("Windows", "ARM64")):
            name, sha, kind = ih.pick_asset(system, machine)
            self.assertEqual((name, kind), ("ktfmt-0.65.1-with-dependencies.jar", "jar"))

    def test_binary_name(self):
        self.assertEqual(ih.binary_name("native", "Windows"), "ktfmt.exe")
        self.assertEqual(ih.binary_name("native", "Linux"), "ktfmt")
        self.assertEqual(ih.binary_name("jar", "Windows"), "ktfmt.jar")


class JavaMajorTest(unittest.TestCase):
    def test_parses_versions(self):
        self.assertEqual(ih.java_major('openjdk version "17.0.19" 2026-04-21'), 17)
        self.assertEqual(ih.java_major('java version "1.8.0_392"'), 8)
        self.assertEqual(ih.java_major('openjdk version "21" 2023-09-19'), 21)
        self.assertIsNone(ih.java_major("command not found"))


class SettingsTest(unittest.TestCase):
    def test_hook_command_uses_forward_slashes_and_quotes(self):
        cmd = ih.hook_command("C:\\Py\\python.exe", "C:\\Users\\a\\.claude\\hooks\\ktfmt-format\\format_changed.py")
        self.assertEqual(cmd, '"C:/Py/python.exe" "C:/Users/a/.claude/hooks/ktfmt-format/format_changed.py"')

    def test_merge_keeps_other_hooks_and_adds_ours(self):
        settings = {"model": "opus", "hooks": {"PostToolUse": [OTHER_HOOK]}}
        merged = ih.merge_settings(settings, '"py" "/h/ktfmt-format/format_changed.py"')
        groups = merged["hooks"]["PostToolUse"]
        self.assertEqual(merged["model"], "opus")
        self.assertEqual(groups[0], OTHER_HOOK)
        self.assertEqual(groups[1]["matcher"], "Edit|Write|MultiEdit")
        self.assertEqual(groups[1]["hooks"][0]["command"], '"py" "/h/ktfmt-format/format_changed.py"')
        self.assertEqual(groups[1]["hooks"][0]["timeout"], 30)

    def test_merge_twice_has_one_entry_even_with_backslash_paths(self):
        old = {"hooks": {"PostToolUse": [{"matcher": "Edit|Write|MultiEdit", "hooks": [
            {"type": "command", "command": '"py" "C:\\h\\ktfmt-format\\format_changed.py"'}]}]}}
        once = ih.merge_settings(old, '"py" "C:/h/ktfmt-format/format_changed.py"')
        twice = ih.merge_settings(once, '"py" "C:/h/ktfmt-format/format_changed.py"')
        commands = [h["command"] for g in twice["hooks"]["PostToolUse"] for h in g["hooks"]]
        self.assertEqual(commands, ['"py" "C:/h/ktfmt-format/format_changed.py"'])

    def test_merge_does_not_mutate_input(self):
        settings = {"hooks": {"PostToolUse": [OTHER_HOOK]}}
        ih.merge_settings(settings, "x")
        self.assertEqual(settings, {"hooks": {"PostToolUse": [OTHER_HOOK]}})

    def test_load_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            self.assertEqual(ih.load_settings(path), {})
            path.write_text("{ broken", encoding="utf-8")
            with self.assertRaises(SystemExit):
                ih.load_settings(path)
            path.write_text("[]", encoding="utf-8")
            with self.assertRaises(SystemExit):
                ih.load_settings(path)

    def test_merge_odd_shapes_exit_cleanly(self):
        for settings in ({"hooks": []}, {"hooks": {"PostToolUse": None}}, {"hooks": {"PostToolUse": [{"hooks": None}]}}):
            with self.assertRaises(SystemExit):
                ih.merge_settings(settings, "x")

    def test_load_settings_accepts_utf8_bom(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_bytes(b"\xef\xbb\xbf" + b'{"model": "opus"}')
            self.assertEqual(ih.load_settings(path), {"model": "opus"})

    def test_smoke_test(self):
        ih.smoke_test([sys.executable, "-c", "pass"])
        with self.assertRaises(SystemExit):
            ih.smoke_test([sys.executable, "-c", "import sys; sys.exit(3)"])
        with self.assertRaises(SystemExit):
            ih.smoke_test(["definitely-not-a-real-binary"])

    def test_write_settings_backs_up_and_writes_utf8(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            self.assertIsNone(ih.write_settings(path, {"a": 1}))
            backup = ih.write_settings(path, {"msg": "Đang format"})
            self.assertEqual(json.loads(backup.read_text(encoding="utf-8")), {"a": 1})
            self.assertIn("Đang format", path.read_text(encoding="utf-8"))


class FilesTest(unittest.TestCase):
    def test_verify_sha256(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp) / "x.bin"
            f.write_bytes(b"abc")
            ih.verify_sha256(f, hashlib.sha256(b"abc").hexdigest())
            with self.assertRaises(SystemExit):
                ih.verify_sha256(f, "0" * 64)

    def test_extract_binary_from_zip_and_tar(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            zpath = d / "ktfmt-windows-x86_64-0.65.1.zip"
            with zipfile.ZipFile(zpath, "w") as z:
                z.writestr("ktfmt-windows-x86_64-0.65.1/ktfmt.exe", b"EXE")
            self.assertEqual(ih.extract_binary(zpath, d).read_bytes(), b"EXE")
            tpath = d / "ktfmt-linux-x86_64-0.65.1.tar.gz"
            with tarfile.open(tpath, "w:gz") as t:
                info = tarfile.TarInfo("ktfmt-linux/bin/ktfmt")
                info.size = 3
                t.addfile(info, io.BytesIO(b"ELF"))
            self.assertEqual(ih.extract_binary(tpath, d).read_bytes(), b"ELF")
            jar = d / "ktfmt-0.65.1-with-dependencies.jar"
            jar.write_bytes(b"JAR")
            self.assertEqual(ih.extract_binary(jar, d), jar)

    def test_install_files_replaces_stale_binary(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            hook_dir = d / "hooks" / "ktfmt-format"
            hook_dir.mkdir(parents=True)
            (hook_dir / "ktfmt.jar").write_bytes(b"OLD")
            binary = d / "native.bin"
            binary.write_bytes(b"EXE")
            script = d / "format_changed.py"
            script.write_text("# hook\n", encoding="utf-8")
            ih.install_files(binary, "ktfmt.exe", hook_dir, script)
            self.assertEqual((hook_dir / "ktfmt.exe").read_bytes(), b"EXE")
            self.assertEqual((hook_dir / "format_changed.py").read_text(encoding="utf-8"), "# hook\n")
            self.assertFalse((hook_dir / "ktfmt.jar").exists())
            self.assertEqual(sorted(p.name for p in hook_dir.iterdir()), ["format_changed.py", "ktfmt.exe"])


if __name__ == "__main__":
    unittest.main()
