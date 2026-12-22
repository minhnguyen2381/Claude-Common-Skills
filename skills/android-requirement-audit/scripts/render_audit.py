"""Kiểm acceptance.json của skill android-requirement-audit rồi dựng audit.md.

Cách dùng:
    python render_audit.py <acceptance.json> [--out <audit.md>]
    python render_audit.py --selftest
"""
import copy
import json
import os
import re
import sys
import tempfile

ITEM_KINDS = {"Phần tử", "Trạng thái"}
ITEM_SOURCES = {"SRS", "Design", "Cả hai", "Không có"}
CATEGORIES = {"Thiếu hẳn", "Mâu thuẫn", "Chỉ có trong SRS", "Chỉ có trong design", "Bổ sung"}
VERDICTS = {"Hợp lý", "Bất hợp lý", ""}
OWNERS = {"BA", "Designer", "Dev"}
AC_KINDS = {"Chức năng", "UI", "Phi chức năng"}
AC_SOURCES = {"SRS", "Design", "Cả hai"}
STD_STATES = ("Mặc định", "Rỗng", "Đang tải", "Lỗi", "Mất mạng")
IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp"}
VAGUE_WORDS = ("mượt", "nhanh", "hợp lý", "phù hợp", "thân thiện", "dễ dùng", "đẹp", "ổn định", "tốt")
LIMITS = {"problem": 160, "basis": 160, "criterion": 160, "text": 100, "pros": 60, "cons": 60}
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
WHEN_THEN_RE = re.compile(r"(?<!\w)khi(?!\w).*(?<!\w)thì(?!\w)", re.IGNORECASE)

# region impl
def too_long(errors, owner, field, value):
    limit = LIMITS[field]
    if len(value) > limit:
        errors.append(f"{owner}: `{field}` dài {len(value)} ký tự (tối đa {limit})")


def list_images(design_dir):
    found = set()
    for root, _, files in os.walk(design_dir):
        for name in files:
            if os.path.splitext(name)[1].lower() in IMAGE_EXT:
                rel = os.path.relpath(os.path.join(root, name), design_dir)
                found.add(rel.replace(os.sep, "/"))
    return found


def check_inventory(inventory, errors):
    item_ids, screens = set(), []
    for screen in inventory:
        name = screen.get("screen", "")
        if not name:
            errors.append("có màn thiếu `screen`")
        screens.append(name)
        states = []
        for item in screen.get("items", []):
            iid = item.get("id", "")
            if not iid or iid in item_ids:
                errors.append(f"{name}: item ID trống hoặc trùng `{iid}`")
            item_ids.add(iid)
            if item.get("kind") not in ITEM_KINDS:
                errors.append(f"{iid}: `kind` không hợp lệ")
            if item.get("source") not in ITEM_SOURCES:
                errors.append(f"{iid}: `source` không hợp lệ")
            if not item.get("name"):
                errors.append(f"{iid}: thiếu `name`")
            if item.get("kind") == "Trạng thái":
                states.append(item.get("name", "").lower())
        na = screen.get("states_na", {})
        for st in STD_STATES:
            if not any(s.startswith(st.lower()) for s in states) and not str(na.get(st, "")).strip():
                errors.append(f'{name}: thiếu trạng thái "{st}" (thêm item hoặc ghi lý do vào `states_na`)')
    return item_ids, screens


def check_proposal(p, screens, item_ids, errors):
    pid = p.get("id", "")
    if p.get("screen") not in screens:
        errors.append(f"{pid}: `screen` không có trong inventory")
    if p.get("category") not in CATEGORIES:
        errors.append(f"{pid}: `category` không hợp lệ")
    if p.get("verdict", "") not in VERDICTS:
        errors.append(f"{pid}: `verdict` không hợp lệ")
    if not isinstance(p.get("blocking"), bool):
        errors.append(f"{pid}: `blocking` phải là true/false")
    owners = p.get("owner", [])
    if not owners or any(o not in OWNERS for o in owners):
        errors.append(f"{pid}: `owner` phải là mảng con của BA/Designer/Dev")
    for field in ("problem", "basis"):
        if not p.get(field):
            errors.append(f"{pid}: thiếu `{field}`")
        else:
            too_long(errors, pid, field, p[field])
    for iid in p.get("items", []):
        if iid not in item_ids:
            errors.append(f"{pid}: item `{iid}` không có trong inventory")
    options = p.get("options", [])
    keys = [o.get("key") for o in options]
    if not 1 <= len(options) <= 3 or len(set(keys)) != len(keys) or any(k not in ("A", "B", "C") for k in keys):
        errors.append(f"{pid}: cần 1–3 phương án, `key` A/B/C không trùng")
    if sum(o.get("recommended") is True for o in options) != 1:
        errors.append(f"{pid}: cần đúng một phương án `recommended`")
    for o in options:
        for field in ("text", "pros", "cons"):
            if not o.get(field):
                errors.append(f"{pid}/{o.get('key')}: thiếu `{field}`")
            else:
                too_long(errors, f"{pid}/{o.get('key')}", field, o[field])
    last = ""
    for dec in p.get("decisions", []):
        when = dec.get("date", "")
        if not DATE_RE.match(when) or when < last:
            errors.append(f"{pid}: `date` quyết định sai dạng yyyy-mm-dd hoặc lùi ngày")
        last = max(last, when)
        if ("choice" in dec) == ("custom" in dec):
            errors.append(f"{pid}: mỗi quyết định cần đúng một trong `choice`/`custom`")
        elif "choice" in dec and dec["choice"] not in keys:
            errors.append(f"{pid}: chọn phương án `{dec['choice']}` không tồn tại")


def check_ac(ac, ac_by_id, screens, item_ids, prop_ids, errors):
    aid = ac.get("id", "")
    if ac.get("screen") not in screens:
        errors.append(f"{aid}: `screen` không có trong inventory")
    if ac.get("kind") not in AC_KINDS:
        errors.append(f"{aid}: `kind` không hợp lệ")
    if ac.get("source") not in AC_SOURCES and ac.get("source") not in prop_ids:
        errors.append(f"{aid}: `source` phải là SRS/Design/Cả hai hoặc ID đề xuất")
    for iid in ac.get("items", []):
        if iid not in item_ids:
            errors.append(f"{aid}: item `{iid}` không có trong inventory")
    rep = ac.get("replaced_by")
    if rep and (rep not in ac_by_id or ac_by_id[rep].get("removed")):
        errors.append(f"{aid}: `replaced_by` trỏ tới AC không có hoặc đã removed")
    crit = ac.get("criterion", "")
    if not crit:
        errors.append(f"{aid}: thiếu `criterion`")
        return
    too_long(errors, aid, "criterion", crit)
    if not WHEN_THEN_RE.search(crit):
        errors.append(f'{aid}: `criterion` phải có dạng "Khi … thì …"')
    vague = [w for w in VAGUE_WORDS if re.search(rf"(?<!\w){w}(?!\w)", crit, re.IGNORECASE)]
    if vague:
        errors.append(f"{aid}: `criterion` dùng từ mơ hồ: {', '.join(vague)}")


def check_images(data, base_dir, errors):
    design_dir = data["design_dir"]
    if not design_dir:
        return
    path = os.path.join(base_dir, design_dir)
    if not os.path.isdir(path):
        errors.append(f"không thấy folder design `{design_dir}`")
        return
    on_disk = list_images(path)
    listed = {img for s in data["inventory"] for img in s.get("images", [])}
    for img in sorted(on_disk - listed):
        errors.append(f"ảnh `{img}` chưa ghép với màn nào")
    for img in sorted(listed - on_disk):
        errors.append(f"ảnh `{img}` trong `images` không tồn tại")
    for s in data["inventory"]:
        has_screen_proposal = any(
            p.get("screen") == s.get("screen") and p.get("category") == "Chỉ có trong SRS" and not p.get("items")
            for p in data["proposals"])
        if not s.get("images") and not has_screen_proposal:
            errors.append(f'{s.get("screen")}: không có ảnh và chưa có đề xuất "Chỉ có trong SRS" cấp màn')


def check(data, base_dir):
    """Trả về danh sách lỗi; rỗng = hợp lệ."""
    errors = [f"thiếu trường `{k}`" for k in ("app", "design_dir", "inventory", "proposals", "acceptance")
              if k not in data]
    if errors:
        return errors
    if not data["inventory"]:
        errors.append("`inventory` rỗng")
    item_ids, screens = check_inventory(data["inventory"], errors)
    prop_ids = set()
    for p in data["proposals"]:
        pid = p.get("id", "")
        if not pid or pid in prop_ids:
            errors.append(f"đề xuất ID trống hoặc trùng `{pid}`")
        prop_ids.add(pid)
        check_proposal(p, screens, item_ids, errors)
    ac_by_id = {}
    for ac in data["acceptance"]:
        aid = ac.get("id", "")
        if not aid or aid in ac_by_id:
            errors.append(f"AC ID trống hoặc trùng `{aid}`")
        ac_by_id[aid] = ac
    for ac in data["acceptance"]:
        check_ac(ac, ac_by_id, screens, item_ids, prop_ids, errors)

    live_acs = [a for a in data["acceptance"] if not a.get("removed")]
    live_props = [p for p in data["proposals"] if not p.get("removed")]
    covered = {i for a in live_acs for i in a.get("items", [])} | {i for p in live_props for i in p.get("items", [])}
    for iid in sorted(item_ids - covered):
        errors.append(f"{iid}: chưa được AC hoặc đề xuất nào phủ")
    for p in live_props:
        decs = p.get("decisions", [])
        if not decs or str(decs[-1].get("custom", "")).startswith("Bỏ"):
            continue
        if not any(a.get("source") == p.get("id") for a in live_acs):
            errors.append(f"{p.get('id')}: đã chốt nhưng chưa có AC nào `source` = {p.get('id')}")
    check_images(data, base_dir, errors)
    return errors


def count_ads_red(data, base_dir, errors):
    ref = data.get("ads_findings", "")
    if not ref:
        return None
    try:
        with open(os.path.join(base_dir, ref), encoding="utf-8") as f:
            findings = json.load(f).get("findings", [])
    except (OSError, ValueError) as e:
        errors.append(f"không đọc được `ads_findings` {ref}: {e}")
        return None
    return sum(f.get("severity") == "🔴" for f in findings)


def cell(text):
    return str(text).replace("|", "\\|").replace("\n", " ")


def day_month(iso):
    _, month, day = iso.split("-")
    return f"{day}/{month}"


def decision_line(p):
    decs = p.get("decisions", [])
    if not decs:
        return None
    texts = {o["key"]: o["text"] for o in p["options"]}
    cur = decs[-1]
    if "choice" in cur:
        line = f"- **Đã chốt:** {cur['choice']} — {cell(texts[cur['choice']])}"
    else:
        line = f"- **Đã chốt (sửa):** {cell(cur['custom'])}"
    if len(decs) > 1:
        prev = decs[-2]
        line += f" ({day_month(cur['date'])}, đổi từ {prev.get('choice', 'sửa')} ngày {day_month(prev['date'])}"
        line += f", lý do: {cell(cur['note'])})" if cur.get("note") else ")"
    return line


def proposal_block(p):
    if p.get("removed"):
        return [f"### ~~{p['id']} · {p['screen']} · {p['category']}~~", ""]
    head = f"### {p['id']} · {p['screen']} · {p['category']}"
    if p.get("verdict"):
        head += f" · {p['verdict']}"
    out = [f"{head} → {' + '.join(p['owner'])}",
           f"- **Vấn đề:** {cell(p['problem'])}", f"- **Căn cứ:** {cell(p['basis'])}", "",
           "| PA | Nội dung | Ưu | Nhược |", "|---|---|---|---|"]
    for o in p["options"]:
        key = f"**{o['key']} ★**" if o.get("recommended") else o["key"]
        out.append(f"| {key} | {cell(o['text'])} | {cell(o['pros'])} | {cell(o['cons'])} |")
    line = decision_line(p)
    if line:
        out += ["", line]
    return out + [""]


def recent_changes(data):
    changed = [p for p in data["proposals"] if len(p.get("decisions", [])) > 1]
    if not changed:
        return []
    latest = max(p["decisions"][-1]["date"] for p in changed)
    out = []
    for p in changed:
        if p["decisions"][-1]["date"] != latest:
            continue
        acs = [a for a in data["acceptance"] if a.get("source") == p["id"]]
        targets = {a.get("replaced_by") for a in acs if a.get("removed")}
        parts = [f"{a['id']} → {a.get('replaced_by') or 'bỏ'}" for a in acs if a.get("removed")]
        parts += [f"+{a['id']}" for a in acs if not a.get("removed") and a["id"] not in targets]
        out.append(f"- {p['id']}: {', '.join(parts) or 'không đổi AC'}")
    return [f"## Thay đổi gần nhất ({day_month(latest)})", *out, ""]


def render(data, ads_red):
    live = [p for p in data["proposals"] if not p.get("removed")]
    pending = [p for p in live if not p.get("decisions")]
    live_acs = [a for a in data["acceptance"] if not a.get("removed")]
    when = data.get("date", "")
    shown = "/".join(reversed(when.split("-"))) if DATE_RE.match(when) else when
    if pending:
        summary = f"Cần bạn quyết: {len(pending)} đề xuất ({sum(p['blocking'] for p in pending)} chặn)"
    else:
        summary = "Đã chốt hết"
    summary += f" · {len(live_acs)} tiêu chí nghiệm thu"
    if not data["design_dir"]:
        summary += " · Không có design"
    else:
        missing = sum(1 for s in data["inventory"] if not s.get("images"))
        summary += f" · Thiếu ảnh: {missing} màn" if missing else ""
    lines = [f"# Audit yêu cầu — {data['app']} · {shown}", summary]
    if ads_red is not None:
        lines.append(f"Ads: {ads_red} điểm 🔴 — chốt theo `{data['ads_findings']}`")
    lines.append("")
    lines += recent_changes(data)
    order = {s["screen"]: i for i, s in enumerate(data["inventory"])}
    blocking = [p for p in live if p["blocking"]]
    others = sorted((p for p in live if not p["blocking"]), key=lambda p: order.get(p["screen"], 0))
    removed = [p for p in data["proposals"] if p.get("removed")]
    if blocking:
        lines += ["## Chặn — phải chốt trước khi code", ""]
        for p in blocking:
            lines += proposal_block(p)
    if others or removed:
        lines += ["## Đề xuất khác", ""]
        for p in others + removed:
            lines += proposal_block(p)
    lines += ["## Tiêu chí nghiệm thu", "", "| ID | Màn | Tiêu chí | Loại | Nguồn |", "|---|---|---|---|---|"]
    for a in data["acceptance"]:
        if a.get("removed"):
            arrow = f" → {a['replaced_by']}" if a.get("replaced_by") else ""
            lines.append(f"| ~~{a['id']}~~ | {cell(a['screen'])} | ~~{cell(a['criterion'])}~~{arrow} | {a['kind']} | {a['source']} |")
        else:
            lines.append(f"| {a['id']} | {cell(a['screen'])} | {cell(a['criterion'])} | {a['kind']} | {a['source']} |")
    return "\n".join(lines) + "\n"


def run(json_path, out_path=None):
    try:
        with open(json_path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        sys.exit(f"Không đọc được {json_path}: {e}")
    base = os.path.dirname(os.path.abspath(json_path))
    errors = check(data, base)
    ads_red = None if errors else count_ads_red(data, base, errors)
    if errors:
        sys.exit("acceptance.json chưa hợp lệ:\n- " + "\n- ".join(errors))
    out_path = out_path or os.path.join(base, "audit.md")
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(render(data, ads_red))
    print(f"Đã dựng {out_path}")
# endregion


def sample():
    states = [{"id": f"LIST-S0{i}", "kind": "Trạng thái", "name": n, "source": "SRS"}
              for i, n in enumerate(("Mặc định", "Rỗng", "Đang tải", "Lỗi"), 1)]
    return {
        "app": "Gallery", "date": "2026-12-02", "design_dir": "design", "ads_findings": "",
        "inventory": [{"screen": "Danh sách", "images": ["list.png"], "items": [
            {"id": "LIST-E01", "kind": "Phần tử", "name": "Nút Chọn nhiều", "source": "Cả hai"},
            *states,
            {"id": "LIST-S05", "kind": "Trạng thái", "name": "Mất mạng", "source": "Không có"}]}],
        "proposals": [{
            "id": "ĐX-01", "screen": "Danh sách", "items": ["LIST-S05"], "category": "Thiếu hẳn",
            "verdict": "", "blocking": True, "owner": ["BA", "Designer"],
            "problem": "SRS và design đều không nói mất mạng thì hiện gì.",
            "basis": "Màn tải dữ liệu từ mạng.",
            "options": [
                {"key": "A", "text": "Empty state + nút Thử lại", "pros": "Rõ ràng",
                 "cons": "Cần thêm ảnh", "recommended": True},
                {"key": "C", "text": "Tự thử lại mỗi 10s", "pros": "Không cần thao tác",
                 "cons": "Tốn pin", "recommended": False}],
            "decisions": []}],
        "acceptance": [{
            "id": "AC-01", "screen": "Danh sách",
            "items": ["LIST-E01", "LIST-S01", "LIST-S02", "LIST-S03", "LIST-S04"],
            "criterion": "Khi bấm Chọn nhiều thì mỗi ảnh hiện checkbox",
            "kind": "Chức năng", "source": "Cả hai"}],
    }


def selftest():
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, "design"))
        open(os.path.join(d, "design", "list.png"), "wb").close()
        open(os.path.join(d, "design", "Thumbs.db"), "wb").close()

        def errs(data):
            return "\n".join(check(data, d))

        base = sample()
        assert errs(base) == "", errs(base)
        md = render(base, None)
        assert "Cần bạn quyết: 1 đề xuất (1 chặn) · 1 tiêu chí nghiệm thu" in md, md
        assert "| **A ★** | Empty state + nút Thử lại | Rõ ràng | Cần thêm ảnh |" in md, md
        assert "## Chặn — phải chốt trước khi code" in md and "Đã chốt" not in md, md

        done = copy.deepcopy(base)
        done["proposals"][0]["decisions"] = [
            {"date": "2026-11-25", "choice": "A"},
            {"date": "2026-12-02", "choice": "C", "note": "đã có ảnh"}]
        done["acceptance"] += [
            {"id": "AC-02", "screen": "Danh sách", "items": ["LIST-S05"],
             "criterion": "Khi mất mạng thì hiện empty state và nút Thử lại",
             "kind": "UI", "source": "ĐX-01", "removed": True, "replaced_by": "AC-03"},
            {"id": "AC-03", "screen": "Danh sách", "items": ["LIST-S05"],
             "criterion": "Khi mất mạng thì app tự thử lại sau 10 giây",
             "kind": "Chức năng", "source": "ĐX-01"}]
        assert errs(done) == "", errs(done)
        md = render(done, None)
        assert "Đã chốt hết · 2 tiêu chí nghiệm thu" in md, md
        assert "- **Đã chốt:** C — Tự thử lại mỗi 10s (02/12, đổi từ A ngày 25/11, lý do: đã có ảnh)" in md, md
        assert "## Thay đổi gần nhất (02/12)" in md and "- ĐX-01: AC-02 → AC-03" in md, md
        assert "| ~~AC-02~~ |" in md, md

        cases = [
            (lambda x: x["proposals"][0]["options"][0].__setitem__("pros", "x" * 61), "ĐX-01/A: `pros` dài 61"),
            (lambda x: x["acceptance"][0].__setitem__("criterion", "Khi mở màn thì danh sách hiện mượt"), "từ mơ hồ: mượt"),
            (lambda x: x["acceptance"][0].__setitem__("criterion", "Bấm Chọn nhiều hiện checkbox"), "Khi … thì"),
            (lambda x: x["acceptance"][0]["items"].remove("LIST-E01"), "LIST-E01: chưa được AC hoặc đề xuất nào phủ"),
            (lambda x: x["inventory"][0]["items"].pop(3), 'thiếu trạng thái "Đang tải"'),
            (lambda x: x["inventory"][0]["images"].clear(), "ảnh `list.png` chưa ghép với màn nào"),
            (lambda x: x["proposals"][0]["options"][1].__setitem__("recommended", True), "đúng một phương án `recommended`"),
            (lambda x: x["proposals"][0]["decisions"].append({"date": "2026-12-02", "choice": "B"}), "`B` không tồn tại"),
            (lambda x: x["proposals"][0]["decisions"].append({"date": "2026-12-02", "choice": "A"}), "chưa có AC nào"),
            (lambda x: x.pop("design_dir"), "thiếu trường `design_dir`"),
        ]
        for mutate, expect in cases:
            bad = copy.deepcopy(base)
            mutate(bad)
            got = errs(bad)
            assert expect in got, f"cần lỗi '{expect}', nhận:\n{got}"

        nodesign = copy.deepcopy(base)
        nodesign["design_dir"] = ""
        nodesign["inventory"][0]["images"] = []
        assert errs(nodesign) == "", errs(nodesign)
        assert "· Không có design" in render(nodesign, None)

        with open(os.path.join(d, "ads.json"), "w", encoding="utf-8") as f:
            json.dump({"findings": [{"severity": "🔴"}, {"severity": "🔴"}, {"severity": "🟡"}]}, f, ensure_ascii=False)
        withads = copy.deepcopy(base)
        withads["ads_findings"] = "ads.json"
        src = os.path.join(d, "acceptance.json")
        with open(src, "w", encoding="utf-8") as f:
            json.dump(withads, f, ensure_ascii=False)
        run(src)
        with open(os.path.join(d, "audit.md"), encoding="utf-8") as f:
            assert "Ads: 2 điểm 🔴 — chốt theo `ads.json`" in f.read()
    print("SELFTEST OK")


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):  # console Windows cp1252 không in được tiếng Việt
        stream.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    if args == ["--selftest"]:
        selftest()
    elif len(args) == 1:
        run(args[0])
    elif len(args) == 3 and args[1] == "--out":
        run(args[0], args[2])
    else:
        sys.exit(__doc__)
