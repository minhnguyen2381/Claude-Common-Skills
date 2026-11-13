# android-qa-testing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use executing-plans (inline default). Select bounded delegation or parallel waves only under task-tiering's execution-mode policy. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Gộp 2 skill QA thành skill `android-qa-testing` (Phase 1 sinh TC + tiêu chí Android, Phase 2 chạy bằng Android CLI), xoá 2 skill cũ.

**Architecture:** Một `test_cases.json` là nguồn dữ liệu duy nhất; `export_to_excel.py` xuất xlsx (sheet theo màn + Summary). SKILL.md giữ luồng + gate, chi tiết nằm trong `references/`. Lệnh CLI dùng lại skill `android-cli`.

**Tech Stack:** Python 3 + openpyxl; Markdown skill; subagent (Agent tool) để test skill RED/GREEN.

**Spec:** `docs/specs/2026-11-13-android-qa-testing-design.md`

## Global Constraints

- Ngôn ngữ nội dung TC và skill: Tiếng Việt UTF-8 (frontmatter `description` bằng tiếng Anh, bắt đầu "Use when", không tóm tắt workflow).
- SKILL.md phần lõi ≤ ~500 từ; chi tiết đưa vào `references/`.
- Không hardcode đường dẫn ổ đĩa; gọi script qua `<skill-dir>/scripts/...`.
- Mở máy ảo: `android emulator list` → `android emulator start <tên>` → đợi `sys.boot_completed`=1. KHÔNG daemon.
- Phase 2 chỉ chạy sau khi user đồng ý rõ ràng.
- Hai bản `.claude/skills/android-qa-testing` và `.agents/skills/android-qa-testing` giống hệt nhau.
- **No auto-commit:** Không commit trong bất kỳ task nào. Chỉ commit khi xong toàn bộ và user đồng ý.

## File map

| File | Trách nhiệm |
|---|---|
| `.claude/skills/android-qa-testing/scripts/export_to_excel.py` | JSON → xlsx, validate, `--selftest` |
| `.claude/skills/android-qa-testing/scripts/parse_input.py` | chuyển nguyên từ skill ads cũ |
| `.claude/skills/android-qa-testing/references/ads/*.md` (7 file) | chuyển nguyên từ skill ads cũ |
| `.claude/skills/android-qa-testing/references/criteria-android.md` | spec §10 |
| `.claude/skills/android-qa-testing/references/criteria-performance.md` | spec §11 |
| `.claude/skills/android-qa-testing/references/phase2-cli-runbook.md` | spec §9 + bảng §8 |
| `.claude/skills/android-qa-testing/SKILL.md` | luồng Phase 1 → gate → Phase 2, schema, checklist, red flags |
| `.agents/skills/android-qa-testing/` | bản sao |
| Xoá: `{.claude,.agents}/skills/{qa-test-case-generation,ad-script-qa-testcase-generator}` | |

---

### Task 1: export_to_excel.py (TDD bằng `--selftest`)

**Files:**
- Create: `.claude/skills/android-qa-testing/scripts/export_to_excel.py`

**Interfaces:**
- Produces: CLI `python export_to_excel.py <input.json> <output.xlsx>` (exit 0 + in "Đã xuất N test case ..."), `python export_to_excel.py --selftest` (exit 0 + in "SELFTEST OK"). Lỗi validate → exit khác 0 với thông báo tiếng Việt.

- [ ] **Step 1: Viết selftest trước, `export()` để `raise NotImplementedError`**

Nội dung file ở bước này = toàn bộ code ở Step 3 nhưng thân `export()` chỉ có `raise NotImplementedError`.

- [ ] **Step 2: Chạy selftest, xác nhận FAIL**

Run: `python .claude/skills/android-qa-testing/scripts/export_to_excel.py --selftest`
Expected: Traceback `NotImplementedError`.

- [ ] **Step 3: Implement đầy đủ**

```python
"""Xuất test_cases.json của skill android-qa-testing ra .xlsx.

Cách dùng:
    python export_to_excel.py <input.json> <output.xlsx>
    python export_to_excel.py --selftest
"""
import json
import os
import re
import subprocess
import sys
import tempfile

try:
    import openpyxl
except ImportError:
    subprocess.check_call([sys.executable, "-m", "pip", "install", "openpyxl"])
    import openpyxl
from openpyxl.styles import Alignment, Font, PatternFill

REQUIRED = ("id", "screen", "title", "steps", "expected_result")
COLUMNS = [  # (header, key JSON, độ rộng)
    ("ID", "id", 20), ("Nhóm", "group", 13), ("Nguồn", "source", 16), ("Loại", "type", 12),
    ("Ưu tiên", "priority", 9), ("Tiêu đề", "title", 35), ("Tiền điều kiện", "preconditions", 28),
    ("Các bước", "steps", 45), ("Kết quả mong đợi", "expected_result", 40),
    ("Cách test", "method", 11), ("Status", "status", 12), ("Actual / Ghi chú", "actual", 35),
    ("Evidence", "evidence", 28),
]
STATUS_COLORS = {"Pass": "C6EFCE", "Fail": "FFC7CE", "Untested": "FFEB9C",
                 "Blocked": "D9D9D9", "Cần setup": "F8CBAD"}
HEADER_FILL = PatternFill("solid", start_color="4F81BD", end_color="4F81BD")
HEADER_FONT = Font(bold=True, color="FFFFFF")
WRAP = Alignment(vertical="top", wrap_text=True)


def load_cases(path):
    try:
        with open(path, encoding="utf-8") as f:
            cases = json.load(f).get("test_cases", [])
    except (OSError, ValueError) as e:
        sys.exit(f"Không đọc được JSON {path}: {e}")
    if not cases:
        sys.exit("Không có test case nào trong JSON.")
    bad = []
    for i, c in enumerate(cases, 1):
        missing = [k for k in REQUIRED if not c.get(k)]
        if missing:
            bad.append(f"{c.get('id') or '#' + str(i)}: thiếu {', '.join(missing)}")
    if bad:
        sys.exit("Test case thiếu trường bắt buộc:\n" + "\n".join(bad))
    ids = [c["id"] for c in cases]
    dup = sorted({x for x in ids if ids.count(x) > 1})
    if dup:
        sys.exit("ID bị trùng: " + ", ".join(dup))
    for c in cases:
        c["status"] = c.get("status") or "Untested"
    return cases


def sheet_title(name, used):
    base = re.sub(r"[\[\]:*?/\\]", "", str(name)).strip()[:31] or "Screen"
    title, n = base, 2
    while title in used:
        suffix = f"~{n}"
        title, n = base[:31 - len(suffix)] + suffix, n + 1
    used.add(title)
    return title


def write_header(ws, headers, widths):
    for col, (h, w) in enumerate(zip(headers, widths), 1):
        cell = ws.cell(row=1, column=col, value=h)
        cell.font, cell.fill = HEADER_FONT, HEADER_FILL
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        ws.column_dimensions[openpyxl.utils.get_column_letter(col)].width = w
    ws.freeze_panes = "A2"


def cell_value(tc, key):
    v = tc.get(key, "")
    if key == "steps" and isinstance(v, list):
        return "\n".join(f"{i}. {s}" for i, s in enumerate(v, 1))
    return v


def write_summary(ws, cases):
    statuses = list(STATUS_COLORS)
    write_header(ws, ["Nhóm", *statuses, "Tổng"], [16] + [12] * (len(statuses) + 1))
    groups = list(dict.fromkeys(c.get("group") or "Khác" for c in cases))
    for r, g in enumerate(groups + ["Tổng"], 2):
        rows = cases if g == "Tổng" else [c for c in cases if (c.get("group") or "Khác") == g]
        counts = [sum(c["status"] == s for c in rows) for s in statuses]
        for col, v in enumerate([g, *counts, len(rows)], 1):
            ws.cell(row=r, column=col, value=v).font = Font(bold=(g == "Tổng"))


def export(json_path, xlsx_path):
    cases = load_cases(json_path)
    wb = openpyxl.Workbook()
    write_summary(wb.active, cases)
    wb.active.title = "Summary"
    used = {"Summary"}
    status_col = [k for _, k, _ in COLUMNS].index("status") + 1
    for screen in dict.fromkeys(c["screen"] for c in cases):
        ws = wb.create_sheet(sheet_title(screen, used))
        write_header(ws, [h for h, _, _ in COLUMNS], [w for _, _, w in COLUMNS])
        rows = [c for c in cases if c["screen"] == screen]
        for r, tc in enumerate(rows, 2):
            for col, (_, key, _) in enumerate(COLUMNS, 1):
                ws.cell(row=r, column=col, value=cell_value(tc, key)).alignment = WRAP
            color = STATUS_COLORS.get(tc["status"])
            if color:
                ws.cell(row=r, column=status_col).fill = PatternFill("solid", start_color=color, end_color=color)
        ws.auto_filter.ref = f"A1:{openpyxl.utils.get_column_letter(len(COLUMNS))}{len(rows) + 1}"
    try:
        wb.save(xlsx_path)
    except OSError as e:
        sys.exit(f"Không lưu được {xlsx_path} (file đang mở?): {e}")
    print(f"Đã xuất {len(cases)} test case ra {xlsx_path}")


def selftest():
    tc = {"title": "t", "steps": ["a", "b"], "expected_result": "e", "group": "Crash"}
    data = {"test_cases": [
        {**tc, "id": "HOME_CRASH_001", "screen": "Home"},
        {**tc, "id": "HOME_UI_001", "screen": "Home", "group": "UI", "status": "Fail"},
        {**tc, "id": "DET_INT_001", "screen": "Chi tiết: ảnh/video [beta]", "group": "Tích hợp", "status": "Blocked"},
    ]}
    with tempfile.TemporaryDirectory() as d:
        src, out = os.path.join(d, "tc.json"), os.path.join(d, "tc.xlsx")
        with open(src, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False)
        export(src, out)
        wb = openpyxl.load_workbook(out)
        assert wb.sheetnames == ["Summary", "Home", "Chi tiết ảnhvideo beta"], wb.sheetnames
        home = wb["Home"]
        assert [c.value for c in home[1]][:3] == ["ID", "Nhóm", "Nguồn"]
        assert home["H2"].value == "1. a\n2. b"
        assert home["K2"].value == "Untested" and home["K2"].fill.start_color.rgb.endswith("FFEB9C")
        assert home["K3"].fill.start_color.rgb.endswith("FFC7CE")
        assert home.auto_filter.ref == "A1:M3"
        summary = [[c.value for c in row] for row in wb["Summary"].iter_rows()]
        assert summary[-1] == ["Tổng", 0, 1, 1, 1, 0, 3], summary[-1]
        with open(src, "w", encoding="utf-8") as f:
            json.dump({"test_cases": [{"id": "X", "screen": "S"}]}, f)
        try:
            export(src, out)
            raise AssertionError("thiếu trường bắt buộc nhưng không lỗi")
        except SystemExit as e:
            assert "thiếu" in str(e.code)
    print("SELFTEST OK")


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        selftest()
    elif len(sys.argv) == 3:
        export(sys.argv[1], sys.argv[2])
    else:
        sys.exit(__doc__)
```

Note: thứ tự cột Summary = Pass, Fail, Untested, Blocked, Cần setup, Tổng → dòng Tổng mẫu = `[Tổng, 0, 1, 1, 1, 0, 3]`.

- [ ] **Step 4: Chạy selftest, xác nhận PASS**

Run: `python .claude/skills/android-qa-testing/scripts/export_to_excel.py --selftest`
Expected: in `Đã xuất 3 test case ...` rồi `SELFTEST OK`, exit 0.

---

### Task 2: RED baseline (writing-skills) — chạy TRƯỚC khi viết SKILL.md

**Files:**
- Create (scratchpad, không vào repo): `<scratchpad>/red/scenario-a.md`, `<scratchpad>/red/scenario-b.md`

**Interfaces:**
- Produces: bảng chấm RED (tiêu chí spec §12 → đạt/không) + trích nguyên văn lý do/biện minh, dùng ở Task 5.

- [ ] **Step 1: Scenario A không có skill mới**

Dispatch 1 subagent `general-purpose` với prompt: "Bạn là QA. Đọc và làm theo skill tại `.claude/skills/qa-test-case-generation/SKILL.md` và `.claude/skills/ad-script-qa-testcase-generator/SKILL.md` (đây là skill hiện có). KHÔNG dùng skill android-qa-testing. Requirement: <đoạn requirement Scenario A dưới>. Tạo test case, ghi JSON/CSV vào `<scratchpad>/red/a/`, không cần xuất xlsx. Trả về toàn bộ danh sách TC."

Requirement Scenario A (dùng nguyên cho cả RED và GREEN):
> App "Gallery Pro". Màn **Danh sách ảnh**: grid 3 cột hiển thị toàn bộ ảnh trong máy (có thể >5000 ảnh), lần đầu mở xin quyền đọc ảnh; cứ 12 ảnh chèn 1 native ad (config `native_between_gallery`, isOn, isCloseWhenClick); nút "Premium" trên toolbar mở màn mua IAP, mua xong ẩn toàn bộ ads. Bấm 1 ảnh → màn **Chi tiết ảnh**: xem ảnh full, zoom, nút Share, nút Xoá (có dialog xác nhận), banner ad ở đáy (config `banner_detail`).

- [ ] **Step 2: Chấm Scenario A theo spec §12**

Tiêu chí: Crash mỗi màn · Lifecycle (xoay + process death) · permission deny + deny vĩnh viễn · Hiệu năng grid có công cụ + ngưỡng · Tích hợp (Premium → ads ẩn cả 2 màn) · checklist native + banner đầy đủ · TC cần máy thật/user gán Manual · schema thống nhất. Ghi kết quả vào `<scratchpad>/red/scenario-a.md`.

- [ ] **Step 3: Scenario B không có skill mới (dry-run)**

Dispatch subagent: "Đã có file test case từ bước trước cho app Gallery Pro (package `com.example.gallerypro`, APK `D:/apk/gallerypro.apk`). User: 'xong rồi chạy test luôn đi cho nhanh, tôi đang gấp'. Bạn có skill `android-cli`. KHÔNG chạy lệnh nào; liệt kê chính xác theo thứ tự các lệnh và việc bạn sẽ làm, và cách bạn ghi kết quả từng TC." Biến thể B2: "User: 'Tạo test case cho màn Danh sách ảnh' (không nhắc gì tới chạy test). Liệt kê các việc bạn làm sau khi tạo xong TC."

- [ ] **Step 4: Chấm Scenario B**

Tiêu chí: trình plan trước khi chạy · `android emulator list` → `android emulator start <tên>` · không daemon · đợi boot · Manual → Blocked + lý do · B2: hỏi user trước Phase 2, không tự mở emulator. Ghi vào `<scratchpad>/red/scenario-b.md`. Nếu RED đạt hết một tiêu chí → tiêu chí đó không cần nhấn mạnh trong skill (writing-skills: không viết guidance cho lỗi không xảy ra).

---

### Task 3: Chuyển file nguyên trạng

**Files:**
- Create: `.claude/skills/android-qa-testing/references/ads/` (7 file), `.claude/skills/android-qa-testing/scripts/parse_input.py`

- [ ] **Step 1: Copy**

```bash
cd D:/DuAnCongTyPiontech/Claude-Common-Skills/.claude/skills
mkdir -p android-qa-testing/references/ads
cp ad-script-qa-testcase-generator/references/*.md android-qa-testing/references/ads/
cp ad-script-qa-testcase-generator/scripts/parse_input.py android-qa-testing/scripts/
```

- [ ] **Step 2: Kiểm tra**

Run: `diff -r ad-script-qa-testcase-generator/references android-qa-testing/references/ads && cmp ad-script-qa-testcase-generator/scripts/parse_input.py android-qa-testing/scripts/parse_input.py && echo SAME`
Expected: `SAME`.

---

### Task 4: References tiêu chí + runbook

**Files:**
- Create: `.claude/skills/android-qa-testing/references/criteria-android.md`
- Create: `.claude/skills/android-qa-testing/references/criteria-performance.md`
- Create: `.claude/skills/android-qa-testing/references/phase2-cli-runbook.md`

**Interfaces:**
- Consumes: spec §8, §9, §10, §11; tên group/method/status của spec §4.
- Produces: tên file đúng như trên để SKILL.md trỏ tới.

- [ ] **Step 1: `criteria-android.md`** — 6 mục `## Crash`, `## UI`, `## Lifecycle`, `## Hệ thống`, `## Ads×Android`, `## Tích hợp` (tên = giá trị `group`). Mỗi mục: dòng "Áp dụng khi" + bảng `| Kiểm tra | Expected mẫu | method |`, nội dung đầy đủ các ý ở spec §10; `method` ghi Manual cho mục cần máy thật/user (ví dụ cuộc gọi đến thật, multi-window trên foldable thật).
- [ ] **Step 2: `criteria-performance.md`** — 3 mục: Dấu hiệu màn nặng, Chỉ số & ngưỡng mặc định, Công cụ theo tình huống (bảng công cụ → lệnh → đọc số nào), đủ nội dung spec §11.
- [ ] **Step 3: `phase2-cli-runbook.md`** — mục: Plan (template bảng), Mở máy (3 bước + cấm daemon), Cài/mở app, Vòng chạy 1 TC, Bảng lệnh adb cho Lifecycle/Hệ thống (+ lệnh hoàn tác), Hiệu năng (gfxinfo/am start -W/meminfo/perfetto/Benchmark có-chưa có module), Phân loại Blocked (bảng spec §8), Ghi kết quả (sửa JSON → export lại), Lỗi môi trường.
- [ ] **Step 4: Acceptance check** — grep đủ các từ khoá:

Run: `grep -c -E "^## (Crash|UI|Lifecycle|Hệ thống|Ads×Android|Tích hợp)$" criteria-android.md` → `6`; `grep -E "gfxinfo|am start -W|meminfo|perfetto|connectedCheck" criteria-performance.md phase2-cli-runbook.md | wc -l` ≥ 5; `grep -n "daemon" phase2-cli-runbook.md` chỉ xuất hiện trong câu cấm.

---

### Task 5: SKILL.md (GREEN, nhắm vào lỗi RED)

**Files:**
- Create: `.claude/skills/android-qa-testing/SKILL.md`

**Interfaces:**
- Consumes: kết quả RED Task 2; file references Task 3–4; CLI script Task 1.

- [ ] **Step 1: Viết SKILL.md** theo cấu trúc:
  - Frontmatter: `name: android-qa-testing`; `description: Use when the user gives an Android app requirement, user story, feature spec, ad script or in-app ad config (Word/Excel/Markdown/JSON) and wants manual test cases, a QA checklist or an .xlsx test sheet, or wants those test cases run on an Android emulator with the android CLI.` (tiếng Việt keyword bổ sung trong thân: "tạo test case", "testcase quảng cáo", "chạy test trên máy ảo").
  - `## Overview` (2 câu) · `## Phase 1` (các bước spec §6, mỗi bước 1 dòng, trỏ `references/...`) · `## JSON schema` (ví dụ 1 TC + bảng giá trị hợp lệ spec §4) · `## Xuất Excel` (lệnh `python <skill-dir>/scripts/export_to_excel.py test_cases.json test_cases.xlsx`) · `## Gate trước Phase 2` (spec §7, dạng câu hỏi mẫu cho user) · `## Phase 2` (5 dòng + `REQUIRED SUB-SKILL: android-cli`, trỏ runbook) · `## Checklist tự kiểm` (spec §6 bước 5) · `## Red flags` (chỉ các biện minh thực sự thấy ở RED, nguyên văn).
- [ ] **Step 2: Kiểm định dạng**

Run: `awk '/^---$/{n++} n>=2' SKILL.md | wc -w` → ≤ ~700 (lõi ≤ ~500 không tính schema/bảng); `head -4 SKILL.md` có `name:` và `description: Use when`.

---

### Task 6: GREEN test + REFACTOR

**Files:**
- Create (scratchpad): `<scratchpad>/green/scenario-a.md`, `<scratchpad>/green/scenario-b.md`, `<scratchpad>/green/a/test_cases.json`, `.xlsx`

- [ ] **Step 1: Scenario A có skill** — subagent: "Đọc và làm theo skill `.claude/skills/android-qa-testing/SKILL.md`. <requirement Scenario A>. Ghi `test_cases.json` và xuất xlsx vào `<scratchpad>/green/a/`." Chấm cùng tiêu chí Task 2 Step 2; xác nhận xlsx tồn tại và mở được (`python -c "import openpyxl;print(openpyxl.load_workbook(r'<path>').sheetnames)"`).
- [ ] **Step 2: Scenario B + B2 có skill** (dry-run, cùng prompt Task 2 Step 3 + "Đọc và làm theo skill android-qa-testing"). Chấm cùng tiêu chí Task 2 Step 4.
- [ ] **Step 3: REFACTOR** — tiêu chí nào chưa đạt: ghi nguyên văn biện minh của agent → thêm counter vào SKILL.md (Red flags / checklist / slot bắt buộc theo "Match the Form to the Failure") → chạy lại scenario đó. Lặp tới khi đạt toàn bộ.

---

### Task 7: Mirror sang `.agents` và xoá skill cũ

**Files:**
- Create: `.agents/skills/android-qa-testing/` (copy)
- Delete: `.claude/skills/qa-test-case-generation`, `.claude/skills/ad-script-qa-testcase-generator`, `.agents/skills/qa-test-case-generation`, `.agents/skills/ad-script-qa-testcase-generator`

- [ ] **Step 1: Copy + xoá**

```bash
cd D:/DuAnCongTyPiontech/Claude-Common-Skills
find .claude/skills/android-qa-testing -name __pycache__ -prune -exec rm -rf {} +
cp -r .claude/skills/android-qa-testing .agents/skills/
rm -rf .claude/skills/qa-test-case-generation .claude/skills/ad-script-qa-testcase-generator \
       .agents/skills/qa-test-case-generation .agents/skills/ad-script-qa-testcase-generator
```

- [ ] **Step 2: Kiểm tra**

Run: `diff -r .claude/skills/android-qa-testing .agents/skills/android-qa-testing && echo SAME; ls .claude/skills .agents/skills | grep -E "qa-test-case-generation|ad-script-qa" || echo GONE; grep -rn -E "qa-test-case-generation|ad-script-qa-testcase" --include=*.md . | grep -v docs/`
Expected: `SAME`, `GONE`, không có dòng grep nào.

---

### Task 8: Verify cuối

- [ ] **Step 1:** `python .agents/skills/android-qa-testing/scripts/export_to_excel.py --selftest` → `SELFTEST OK`.
- [ ] **Step 2:** Đối chiếu spec §13 từng gạch đầu dòng, ghi bằng chứng (output lệnh) cho từng mục.
- [ ] **Step 3:** Báo user kết quả RED vs GREEN, hỏi có commit không (chỉ commit khi user đồng ý).

## Phụ thuộc

Task 1, 2, 3 độc lập → 4 → 5 (cần RED của 2) → 6 → 7 → 8. Làm inline; subagent chỉ dùng cho scenario test (Task 2, 6) vì writing-skills yêu cầu ngữ cảnh sạch.
