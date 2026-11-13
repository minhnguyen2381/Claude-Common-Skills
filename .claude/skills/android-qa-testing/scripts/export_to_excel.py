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
        wb.close()
    print("SELFTEST OK")


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):  # console Windows cp1252 không in được tiếng Việt
        stream.reconfigure(encoding="utf-8")
    if sys.argv[1:] == ["--selftest"]:
        selftest()
    elif len(sys.argv) == 3:
        export(sys.argv[1], sys.argv[2])
    else:
        sys.exit(__doc__)
