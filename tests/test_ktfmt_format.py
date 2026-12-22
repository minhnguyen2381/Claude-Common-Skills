"""Test hook ktfmt-format/format_changed.py. Chạy: python -m unittest tests/test_ktfmt_format.py

Test hành vi cần ktfmt thật: đặt KTFMT_TEST_DIR, hoặc đã cài vào <claude home>/hooks/ktfmt-format/.
Không có thì các test đó SKIP.
"""
import difflib
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOOK_SCRIPT = ROOT / "hooks" / "ktfmt-format" / "format_changed.py"
sys.path.insert(0, str(HOOK_SCRIPT.parent))
import format_changed as fc  # noqa: E402


def _ktfmt_dir():
    env = os.environ.get("KTFMT_TEST_DIR")
    if env:
        return Path(env)
    home = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    return home / "hooks" / "ktfmt-format"


KTFMT_DIR = _ktfmt_dir()
HAS_KTFMT = fc.ktfmt_command(KTFMT_DIR) is not None

OLD_LONG = '    val old = listOf(1, 2, 3).map { it * 2 }.filter { it > 2 }.joinToString(separator = ", ", prefix = "[", postfix = "]")'
NEW_LONG = OLD_LONG.replace("val old", "val result")
UGLY = "    val ugly    =    listOf(1,2,3)"
BANNER = 'val banner = """\n      hello\n   world\n""".trimIndent()\n'
BASE = (
    "package demo\n\nimport kotlin.math.max\nimport java.util.Locale\n\n"
    + BANNER
    + "\nfun old() {\n" + OLD_LONG + "\n" + UGLY + "\n}\n"
)


def fake_patch(old, new):
    """structuredPatch giống Claude Code (3 dòng ngữ cảnh) giữa 2 nội dung."""
    a, b = old.splitlines(), new.splitlines()
    hunks = []
    for group in difflib.SequenceMatcher(None, a, b, autojunk=False).get_grouped_opcodes(3):
        lines = []
        for tag, i1, i2, j1, j2 in group:
            if tag == "equal":
                lines += [" " + s for s in a[i1:i2]]
            if tag in ("replace", "delete"):
                lines += ["-" + s for s in a[i1:i2]]
            if tag in ("replace", "insert"):
                lines += ["+" + s for s in b[j1:j2]]
        first, last = group[0], group[-1]
        hunks.append({
            "oldStart": first[1] + 1, "oldLines": last[2] - first[1],
            "newStart": first[3] + 1, "newLines": last[4] - first[3], "lines": lines,
        })
    return hunks


class PureFunctionsTest(unittest.TestCase):
    def test_added_lines_counts_only_plus_lines(self):
        patch = [{"newStart": 10, "lines": [" a", "-b", "+c", "+d", " e"]}]
        self.assertEqual(fc.added_lines(patch), {11, 12})

    def test_added_lines_multiple_hunks_and_no_newline_marker(self):
        patch = [
            {"newStart": 1, "lines": ["+x", "\\ No newline at end of file"]},
            {"newStart": 5, "lines": [" a", "+b"]},
        ]
        self.assertEqual(fc.added_lines(patch), {1, 6})

    def test_added_lines_none_is_empty(self):
        self.assertEqual(fc.added_lines(None), set())

    def test_to_ranges_groups_consecutive_numbers(self):
        self.assertEqual(fc.to_ranges({1, 2, 3, 7, 9, 10}), [(1, 3), (7, 7), (9, 10)])

    def test_keep_touched_takes_only_blocks_touching_added_lines(self):
        original = ["x\n", "long\n", "y\n", "z  =  1\n"]
        formatted = ["x\n", "l1\n", "l2\n", "y\n", "z = 1\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {2}), ["x\n", "l1\n", "l2\n", "y\n", "z  =  1\n"])

    def test_keep_touched_accepts_insert_next_to_added_line(self):
        self.assertEqual(fc.keep_touched(["a\n", "b\n"], ["a\n", "new\n", "b\n"], {2}), ["a\n", "new\n", "b\n"])

    def test_keep_touched_never_changes_import_lines(self):
        original = ["import b.B\n", "import a.A\n", "import c.C\n"]
        formatted = ["import a.A\n", "import b.B\n", "import c.C\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {1, 2, 3}), original)

    # Ba ca dưới dùng đúng output thật của ktfmt 0.65.1 (--lines thêm dấu phẩy cuối vào lời gọi không được chọn).
    def test_keep_touched_keeps_untouched_compose_call(self):
        original = ["    Column {\n", "        Text(\n", '            "a")\n', "        Text(\n", '            "b")\n', "    }\n"]
        formatted = ["    Column {\n", '        Text("a")\n', "        Text(\n", '            "b",)\n', "    }\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {3}),
                         ["    Column {\n", '        Text("a")\n', "        Text(\n", '            "b")\n', "    }\n"])

    def test_keep_touched_does_not_duplicate_identical_calls(self):
        original = ["    Log.d(TAG,\n", '        "message")\n', "    Log.d(TAG,\n", '        "message")\n', "}\n"]
        formatted = ['    Log.d(TAG, "message")\n', "    Log.d(TAG,\n", '        "message",)\n', "}\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {1}),
                         ['    Log.d(TAG, "message")\n', "    Log.d(TAG,\n", '        "message")\n', "}\n"])

    def test_keep_touched_adds_no_comma_to_adjacent_untouched_call(self):
        original = ["    Log.d(TAG,\n", '        "message")\n', "    Log.d(TAG,\n", '        "message")\n', "}\n"]
        formatted = ["    Log.d(TAG,\n", '        "message",)\n', '    Log.d(TAG, "message")\n', "}\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {3, 4}),
                         ["    Log.d(TAG,\n", '        "message")\n', '    Log.d(TAG, "message")\n', "}\n"])

    def test_keep_touched_formats_whitespace_only_change_on_touched_line(self):
        original = ["    val a    =    listOf(1,2)\n", "    val b    =    listOf(3,4)\n"]
        formatted = ["    val a = listOf(1, 2)\n", "    val b = listOf(3, 4)\n"]
        self.assertEqual(fc.keep_touched(original, formatted, {2}),
                         ["    val a    =    listOf(1,2)\n", "    val b = listOf(3, 4)\n"])

    def test_same_tokens_ignores_whitespace_and_commas_only(self):
        self.assertTrue(fc.same_tokens('Log.d(TAG,\n    "m")\n', 'Log.d(TAG, "m",)\n'))
        self.assertFalse(fc.same_tokens('Text("a")\nText("b")\n', 'Text("b")\n'))

    def test_split_lines_splits_on_newline_only(self):
        self.assertEqual(fc.split_lines("a\x0cb\u2028c\nd"), ["a\x0cb\u2028c\n", "d"])

    def test_read_payload_decodes_utf8_whatever_the_console_code_page(self):
        import io
        import json
        raw = json.dumps({"tool_input": {"file_path": "D:/Dự án/app/Foo.kt"}}, ensure_ascii=False).encode("utf-8")
        stream = io.TextIOWrapper(io.BytesIO(raw), encoding="cp1252")
        self.assertEqual(fc.read_payload(stream)["tool_input"]["file_path"], "D:/Dự án/app/Foo.kt")

    def test_run_refuses_merge_that_changes_code(self):
        """Chốt an toàn: nếu kết quả ghép thêm/bớt token so với bản agent viết thì không ghi file."""
        from unittest import mock
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "settings.gradle.kts").write_text('// com.android\n', encoding="utf-8")
            (root / "ktfmt.jar").write_bytes(b"")
            kt = root / "Foo.kt"
            content = "package demo\n\nval a = 1\nval b = 2\n"
            kt.write_text(content, encoding="utf-8")
            broken = subprocess.CompletedProcess([], 0, stdout=b"package demo\n\nval a = 1\n", stderr=b"")
            payload = {"tool_input": {"file_path": str(kt)},
                       "tool_response": {"structuredPatch": [{"newStart": 4, "lines": ["+val b = 2"]}]}}
            with mock.patch.object(fc.subprocess, "run", return_value=broken):
                fc.run(payload, root)
            self.assertEqual(kt.read_text(encoding="utf-8"), content)

    def test_ktfmt_command_prefers_native_then_jar(self):
        with tempfile.TemporaryDirectory() as tmp:
            d = Path(tmp)
            self.assertIsNone(fc.ktfmt_command(d))
            (d / "ktfmt.jar").write_bytes(b"")
            self.assertEqual(fc.ktfmt_command(d), ["java", "-jar", str(d / "ktfmt.jar")])
            (d / "ktfmt").write_bytes(b"")
            self.assertEqual(fc.ktfmt_command(d), [str(d / "ktfmt")])

    def test_is_android_project(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "app" / "src" / "Foo.kt"
            src.parent.mkdir(parents=True)
            src.write_text("package demo\n", encoding="utf-8")
            self.assertFalse(fc.is_android_project(src))  # chưa có gốc Gradle
            (root / "settings.gradle.kts").write_text('rootProject.name = "demo"\n', encoding="utf-8")
            self.assertFalse(fc.is_android_project(src))  # Kotlin thường
            (root / "gradle").mkdir()
            (root / "gradle" / "libs.versions.toml").write_text(
                '[plugins]\ncompose = { id = "org.jetbrains.compose", version = "1.7.0" }\n', encoding="utf-8")
            self.assertTrue(fc.is_android_project(src))


class HookProcessTest(unittest.TestCase):
    """Chạy hook như Claude Code; không cần ktfmt."""

    def run_hook(self, stdin):
        return subprocess.run([sys.executable, str(HOOK_SCRIPT)], input=stdin, text=True, capture_output=True, timeout=60)

    def test_garbage_stdin_exits_zero(self):
        self.assertEqual(self.run_hook("not json").returncode, 0)

    def test_non_kotlin_file_exits_zero_and_untouched(self):
        with tempfile.TemporaryDirectory() as tmp:
            txt = Path(tmp) / "notes.txt"
            txt.write_text("a    b\n", encoding="utf-8")
            result = self.run_hook('{"tool_input": {"file_path": %s}}' % json_str(txt))
            self.assertEqual(result.returncode, 0)
            self.assertEqual(txt.read_text(encoding="utf-8"), "a    b\n")


def json_str(path):
    import json
    return json.dumps(str(path))


@unittest.skipUnless(HAS_KTFMT, f"SKIP: chưa có ktfmt ở {KTFMT_DIR} (đặt KTFMT_TEST_DIR hoặc cài hook)")
class FormatBehaviourTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "settings.gradle.kts").write_text('rootProject.name = "demo"\n', encoding="utf-8")
        (self.root / "build.gradle.kts").write_text(
            'plugins {\n    id("com.android.application") version "8.7.0" apply false\n}\n', encoding="utf-8")
        self.kt = self.root / "app" / "Foo.kt"
        self.kt.parent.mkdir()

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, path, text, newline="\n"):
        path.write_bytes(text.replace("\n", newline).encode("utf-8"))

    def read(self, path):
        return path.read_bytes().decode("utf-8")

    def agent_edit(self, old, new, newline="\n"):
        """Giả lập agent: file đang là `old`, agent sửa thành `new`; chạy hook."""
        self.write(self.kt, new, newline)
        payload = {"tool_name": "Edit", "tool_input": {"file_path": str(self.kt)},
                   "tool_response": {"structuredPatch": fake_patch(old, new)}}
        fc.run(payload, KTFMT_DIR)
        return self.read(self.kt)

    def edit_adding_long_line(self):
        new = BASE.replace(UGLY + "\n", UGLY + "\n" + NEW_LONG + "\n")
        return self.agent_edit(BASE, new)

    def test_wraps_added_long_line(self):
        text = self.edit_adding_long_line()
        self.assertNotIn(NEW_LONG, text)
        self.assertIn("    val result =\n", text)
        added = text.split("val result =")[1].split("}")[0]
        self.assertTrue(all(len(line) <= 100 for line in added.splitlines()), added)

    def test_keeps_old_long_line_and_adjacent_ugly_line(self):
        text = self.edit_adding_long_line()
        self.assertIn(OLD_LONG, text)
        self.assertIn(UGLY, text)

    def test_keeps_import_order(self):
        text = self.edit_adding_long_line()
        self.assertIn("import kotlin.math.max\nimport java.util.Locale\n", text)

    def test_keeps_multiline_string_elsewhere(self):
        self.assertIn(BANNER, self.edit_adding_long_line())

    def test_added_import_stays_where_agent_put_it(self):
        new = BASE.replace("import java.util.Locale\n", "import java.util.Locale\nimport kotlin.math.abs\n") \
            + "\nfun added() {\n" + NEW_LONG + "\n}\n"
        text = self.agent_edit(BASE, new)
        self.assertIn("import kotlin.math.max\nimport java.util.Locale\nimport kotlin.math.abs\n", text)
        self.assertEqual(text.count("import kotlin.math.max"), 1)
        self.assertNotIn(NEW_LONG, text)

    def test_write_create_formats_whole_file(self):
        content = "package demo\n\nfun fresh() {\n" + NEW_LONG + "\n}\n"
        self.write(self.kt, content)
        fc.run({"tool_name": "Write", "tool_input": {"file_path": str(self.kt)},
                "tool_response": {"type": "create", "structuredPatch": []}}, KTFMT_DIR)
        self.assertNotIn(NEW_LONG, self.read(self.kt))

    def test_without_patch_file_is_untouched(self):
        content = BASE + "\nfun added() {\n" + NEW_LONG + "\n}\n"
        self.write(self.kt, content)
        fc.run({"tool_name": "Edit", "tool_input": {"file_path": str(self.kt)}, "tool_response": {}}, KTFMT_DIR)
        self.assertEqual(self.read(self.kt), content)

    def test_non_android_project_is_untouched(self):
        (self.root / "build.gradle.kts").write_text('plugins {\n    kotlin("jvm") version "2.1.0"\n}\n', encoding="utf-8")
        new = BASE.replace(UGLY + "\n", UGLY + "\n" + NEW_LONG + "\n")
        self.assertEqual(self.agent_edit(BASE, new), new)

    def test_broken_code_is_untouched(self):
        new = BASE.replace("fun old() {", "fun old( {")
        self.assertEqual(self.agent_edit(BASE, new), new)

    def test_crlf_file_keeps_crlf(self):
        new = BASE.replace(UGLY + "\n", UGLY + "\n" + NEW_LONG + "\n")
        self.write(self.kt, BASE, "\r\n")
        text = self.agent_edit(BASE, new, "\r\n")
        self.assertNotIn(NEW_LONG, text.replace("\r\n", "\n"))
        self.assertEqual(text.count("\r\n"), text.count("\n"))

    def test_compose_edit_keeps_the_other_call(self):
        old = 'package demo\n\nfun Screen() {\n    Column {\n        Text(\n            "x")\n        Text(\n            "b")\n    }\n}\n'
        text = self.agent_edit(old, old.replace('"x"', '"a"'))
        self.assertIn('        Text("a")\n', text)
        self.assertIn('        Text(\n            "b")\n', text)

    def test_identical_calls_are_not_duplicated(self):
        old = 'package demo\n\nfun f() {\n    Log.d(TAGX,\n        "message")\n    Log.d(TAG,\n        "message")\n}\n'
        text = self.agent_edit(old, old.replace("TAGX", "TAG"))
        self.assertEqual(text.count("Log.d("), 2)
        self.assertNotIn('"message",', text)

    def test_agent_whitespace_only_ugly_line_is_formatted(self):
        new = BASE.replace(UGLY + "\n", UGLY + "\n    val agentUgly    =    listOf(4,5,6)\n")
        text = self.agent_edit(BASE, new)
        self.assertIn("    val agentUgly = listOf(4, 5, 6)\n", text)
        self.assertIn(UGLY, text)

    def test_user_modified_edit_is_untouched(self):
        new = BASE.replace(UGLY + "\n", UGLY + "\n" + NEW_LONG + "\n")
        self.write(self.kt, new)
        fc.run({"tool_name": "Edit", "tool_input": {"file_path": str(self.kt)},
                "tool_response": {"structuredPatch": fake_patch(BASE, new), "userModified": True}}, KTFMT_DIR)
        self.assertEqual(self.read(self.kt), new)

    def test_vietnamese_text_is_preserved(self):
        base = BASE.replace("fun old() {", "// Hiển thị thông báo xen kẽ\nfun old() {")
        line = '    val message = listOf("Xin chào thế giới", "ưu đãi hôm nay").joinToString(separator = " — ", prefix = "[")'
        text = self.agent_edit(base, base.replace(UGLY + "\n", UGLY + "\n" + line + "\n"))
        self.assertIn("// Hiển thị thông báo xen kẽ", text)
        self.assertIn('"Xin chào thế giới"', text)
        self.assertIn('"ưu đãi hôm nay"', text)


if __name__ == "__main__":
    unittest.main()
