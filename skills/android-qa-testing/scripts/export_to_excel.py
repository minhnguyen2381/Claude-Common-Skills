"""Xuất test_cases.json của skill android-qa-testing ra .xlsx.

Cách dùng:
    python export_to_excel.py <input.json> <output.xlsx>
    python export_to_excel.py --selftest

test_cases.json bắt buộc có trường "acceptance": đường dẫn acceptance.json của
android-requirement-audit (tương đối so với file JSON), hoặc "" khi user
đồng ý test thẳng từ SRS. Có acceptance thì mỗi AC còn hiệu lực phải có ≥ 1 TC.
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
    ("Evidence", "evidence", 28), ("AC", "ac", 14),
]
STATUS_COLORS = {"Pass": "C6EFCE", "Fail": "FFC7CE", "Untested": "FFEB9C",
                 "Blocked": "D9D9D9", "Cần setup": "F8CBAD"}
HEADER_FILL = PatternFill("solid", start_color="4F81BD", end_color="4F81BD")
HEADER_FONT = Font(bold=True, color="FFFFFF")
WRAP = Alignment(vertical="top", wrap_text=True)


def load_data(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        sys.exit(f"Không đọc được JSON {path}: {e}")
    cases = data.get("test_cases", [])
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
    if "acceptance" not in data:
        sys.exit('Thiếu trường "acceptance": ghi đường dẫn acceptance.json, '
                 'hoặc "" nếu user đồng ý test thẳng từ SRS.')
    for c in cases:
        c["status"] = c.get("status") or "Untested"
    return data, cases


def check_acceptance(data, cases, json_path):
    """Trả về số AC còn hiệu lực (đã phủ đủ), None khi không có acceptance; sys.exit khi thiếu phủ."""
    ref = data["acceptance"]
    if not ref:
        return None
    path = os.path.join(os.path.dirname(os.path.abspath(json_path)), ref)
    try:
        with open(path, encoding="utf-8") as f:
            acc = json.load(f)
    except (OSError, ValueError) as e:
        sys.exit(f"Không đọc được acceptance {path}: {e}")
    pending = [p["id"] for p in acc.get("proposals", []) if not p.get("removed") and not p.get("decisions")]
    if pending:
        sys.exit("acceptance.json còn đề xuất chưa chốt: " + ", ".join(pending)
                 + ". Chạy android-requirement-audit để chốt trước.")
    acs = {a["id"]: a for a in acc.get("acceptance", [])}
    live = [i for i, a in acs.items() if not a.get("removed")]
    used = {i for c in cases for i in c.get("ac", [])}
    errors = [f"{c['id']}: AC `{i}` không có trong acceptance.json"
              for c in cases for i in c.get("ac", []) if i not in acs]
    errors += [f"{i}: chưa có TC nào (`ac`)" for i in live if i not in used]
    if errors:
        sys.exit("Độ phủ AC chưa đạt:\n" + "\n".join(errors))
    for c in cases:
        for i in c.get("ac", []):
            if acs[i].get("removed"):
                rep = acs[i].get("replaced_by")
                print(f"Cảnh báo: {c['id']} trỏ tới {i} đã bỏ" + (f", thay bởi {rep}" if rep else "") + ": cần sửa TC")
    return len(live)


def sheet_title(name, used):
    base = re.sub(r"[\[\]:*?/\\]", "", str(name)).strip()[:31] or "Screen"
    title, n = base, 2
    while title in used:
        suffix = f"~{n}"
        title, n = base[:31 - len(suffix)] + suffix, n + 1
    used.add(title)
    return title


def put(ws, row, col, value):
    """Ghi ô; chuỗi bắt đầu bằng = + - @ luôn lưu dạng text để Excel không chạy như công thức."""
    cell = ws.cell(row=row, column=col, value=value)
    if isinstance(value, str) and value[:1] in "=+-@":
        cell.data_type = "s"
    return cell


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
    if key == "ac" and isinstance(v, list):
        return ", ".join(v)
    return v


def write_summary(ws, cases, ac_total):
    statuses = list(STATUS_COLORS)
    write_header(ws, ["Nhóm", *statuses, "Tổng"], [16] + [12] * (len(statuses) + 1))
    groups = list(dict.fromkeys(c.get("group") or "Khác" for c in cases))
    r = 1
    for r, g in enumerate(groups + ["Tổng"], 2):
        rows = cases if g == "Tổng" else [c for c in cases if (c.get("group") or "Khác") == g]
        counts = [sum(c["status"] == s for c in rows) for s in statuses]
        for col, v in enumerate([g, *counts, len(rows)], 1):
            put(ws, r, col, v).font = Font(bold=(g == "Tổng"))
    coverage = f"{ac_total}/{ac_total}" if ac_total is not None else "Không có bản yêu cầu đã chốt"
    ws.cell(row=r + 1, column=1, value="Độ phủ AC").font = Font(bold=True)
    ws.cell(row=r + 1, column=2, value=coverage)


def export(json_path, xlsx_path):
    data, cases = load_data(json_path)
    ac_total = check_acceptance(data, cases, json_path)
    wb = openpyxl.Workbook()
    write_summary(wb.active, cases, ac_total)
    wb.active.title = "Summary"
    used = {"Summary"}
    status_col = [k for _, k, _ in COLUMNS].index("status") + 1
    for screen in dict.fromkeys(c["screen"] for c in cases):
        ws = wb.create_sheet(sheet_title(screen, used))
        write_header(ws, [h for h, _, _ in COLUMNS], [w for _, _, w in COLUMNS])
        rows = [c for c in cases if c["screen"] == screen]
        for r, tc in enumerate(rows, 2):
            for col, (_, key, _) in enumerate(COLUMNS, 1):
                put(ws, r, col, cell_value(tc, key)).alignment = WRAP
            color = STATUS_COLORS.get(tc["status"])
            if color:
                ws.cell(row=r, column=status_col).fill = PatternFill("solid", start_color=color, end_color=color)
        ws.auto_filter.ref = f"A1:{openpyxl.utils.get_column_letter(len(COLUMNS))}{len(rows) + 1}"
    try:
        wb.save(xlsx_path)
    except OSError as e:
        sys.exit(f"Không lưu được {xlsx_path} (file đang mở?): {e}")
    print(f"Đã xuất {len(cases)} test case ra {xlsx_path}")


def expect_exit(src, out, fragment):
    try:
        export(src, out)
    except SystemExit as e:
        assert fragment in str(e.code), f"cần '{fragment}', nhận: {e.code}"
        return
    raise AssertionError(f"không lỗi, cần '{fragment}'")


def selftest():
    tc = {"title": "t", "steps": ["a", "b"], "expected_result": "e", "group": "Crash"}
    data = {"acceptance": "", "test_cases": [
        {**tc, "id": "HOME_CRASH_001", "screen": "Home"},
        {**tc, "id": "HOME_UI_001", "screen": "Home", "group": "UI", "status": "Fail", "title": "=1+1"},
        {**tc, "id": "DET_INT_001", "screen": "Chi tiết: ảnh/video [beta]", "group": "Tích hợp", "status": "Blocked"},
    ]}
    with tempfile.TemporaryDirectory() as d:
        src, out = os.path.join(d, "tc.json"), os.path.join(d, "tc.xlsx")

        def save(obj, name="tc.json"):
            with open(os.path.join(d, name), "w", encoding="utf-8") as f:
                json.dump(obj, f, ensure_ascii=False)

        save(data)
        export(src, out)
        wb = openpyxl.load_workbook(out)
        assert wb.sheetnames == ["Summary", "Home", "Chi tiết ảnhvideo beta"], wb.sheetnames
        home = wb["Home"]
        assert [c.value for c in home[1]][:3] == ["ID", "Nhóm", "Nguồn"]
        assert home["N1"].value == "AC"
        assert home["H2"].value == "1. a\n2. b"
        assert home["F3"].value == "=1+1" and home["F3"].data_type == "s", "chuỗi đầu = phải lưu dạng text"
        assert home["K2"].value == "Untested" and home["K2"].fill.start_color.rgb.endswith("FFEB9C")
        assert home["K3"].fill.start_color.rgb.endswith("FFC7CE")
        assert home.auto_filter.ref == "A1:N3"
        summary = [[c.value for c in row] for row in wb["Summary"].iter_rows()]
        assert summary[-2] == ["Tổng", 0, 1, 1, 1, 0, 3], summary[-2]
        assert summary[-1][:2] == ["Độ phủ AC", "Không có bản yêu cầu đã chốt"], summary[-1]
        wb.close()

        save({"proposals": [{"id": "ĐX-01", "decisions": [{"date": "2026-12-02", "choice": "A"}]}],
              "acceptance": [{"id": "AC-01"}, {"id": "AC-02", "removed": True, "replaced_by": "AC-01"}]}, "acc.json")
        covered = {**data, "acceptance": "acc.json"}
        covered["test_cases"][0]["ac"] = ["AC-01"]
        save(covered)
        export(src, out)
        wb = openpyxl.load_workbook(out)
        assert wb["Home"]["N2"].value == "AC-01"
        assert [[c.value for c in row] for row in wb["Summary"].iter_rows()][-1][:2] == ["Độ phủ AC", "1/1"]
        wb.close()

        covered["test_cases"][0]["ac"] = []
        save(covered)
        expect_exit(src, out, "AC-01: chưa có TC nào")
        covered["test_cases"][0]["ac"] = ["AC-09"]
        save(covered)
        expect_exit(src, out, "AC `AC-09` không có trong acceptance.json")
        save({"proposals": [{"id": "ĐX-01", "decisions": []}], "acceptance": [{"id": "AC-01"}]}, "acc.json")
        covered["test_cases"][0]["ac"] = ["AC-01"]
        save(covered)
        expect_exit(src, out, "còn đề xuất chưa chốt: ĐX-01")
        save({"test_cases": data["test_cases"]})
        expect_exit(src, out, 'Thiếu trường "acceptance"')
        save({"acceptance": "", "test_cases": [{"id": "X", "screen": "S"}]})
        expect_exit(src, out, "thiếu")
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
