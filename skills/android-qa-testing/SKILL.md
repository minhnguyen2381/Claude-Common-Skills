---
name: android-qa-testing
description: Use when the user gives an Android app requirement (SRS, or requirements/acceptance.json from android-requirement-audit if one exists), user story, feature spec, ad script or in-app ad config (Word, Excel, Markdown, JSON) and wants manual test cases, a QA checklist or an .xlsx test sheet, or wants those test cases run on an Android emulator with the android CLI. Vietnamese triggers include "tạo test case", "viết testcase", "testcase quảng cáo", "checklist QA", "chạy test trên máy ảo".
---

# Android QA Testing

Đóng vai Senior QA Mobile. **Phase 1** sinh bộ TC cho app Android, gồm TC từ requirement, guideline ads và **tiêu chí Android chuyên sâu**, rồi xuất `.xlsx`. **Phase 2** (chỉ khi user đồng ý) chạy TC trên emulator bằng Android CLI và ghi kết quả vào lại file đó. Toàn bộ nội dung viết bằng tiếng Việt.

`<skill-dir>` = thư mục chứa file này. Output (`test_cases.json`, `test_cases.xlsx`, `qa-evidence/`) ghi vào thư mục user chỉ định, mặc định là `qa/` ở thư mục gốc project app. **Không bao giờ ghi vào `<skill-dir>`.**

## Phase 1: Sinh test case

1. **Đọc yêu cầu.** Có `requirements/acceptance.json` (hoặc đường dẫn user đưa) **và đã chốt hết** → dùng nó, **không** đọc lại SRS hay ảnh design. Không có, hoặc còn đề xuất chưa chốt → đọc SRS thẳng (docx/xlsx qua `python <skill-dir>/scripts/parse_input.py <file>`) và ghi `"acceptance": ""`; **không dừng, không nhắc chạy audit**.
2. **Lập ma trận phủ (BẮT BUỘC, in ra cho user) trước khi viết TC.** Mỗi màn hình là một hàng. Mỗi cột là một nhóm. Mỗi ô ghi số TC dự kiến **hoặc** lý do bỏ qua. Không ô nào được để trống.

   | Màn | Nặng? | Chức năng | Ads | UI | Lifecycle | Hệ thống | Ads×Android | Crash | Hiệu năng | Tích hợp |
   |---|---|---|---|---|---|---|---|---|---|---|

   - `Crash` ≥ 1 ở **mọi** màn.
   - `Tích hợp` ≥ 1 cho **mỗi** luồng đi qua nhiều màn.
   - `Hiệu năng` ≥ 1 ở **mọi** màn nặng, theo `references/criteria-performance.md`.
   - `UI` / `Lifecycle` / `Hệ thống` / `Ads×Android`: đọc `references/criteria-android.md` và lấy **mọi dòng áp dụng được** cho màn đó.
3. **Viết TC theo ma trận:**
   - **Requirement:** viết **theo từng AC**, mỗi AC ≥ 1 TC, ghi ID vào `ac`. Happy / Alternative / Negative / Edge. Bước phải cụ thể, có dữ liệu thật. Gặp hành vi không có AC → không tự quyết, ghi vào báo cáo. Đi từ SRS: mỗi TC `source: Requirement` phải ứng với hành vi SRS ghi rõ; hành vi SRS không nói → **không viết TC**, ghi vào mục **SRS thiếu**.
   - **Ads:** đọc `../android-code-review/references/scenario-review/ad-test-rules.md`, lấy **mọi dòng** có `Áp dụng khi` khớp từng config quảng cáo xuất hiện (`source: Guideline`); không tìm thấy file này thì dừng lại và báo người dùng cài lại Common Skills. Kịch bản ads bắt buộc có thêm TC: mạng offline/online giữa chừng; Remote Config (X(s), auto đóng = 3s và > 3s); ads load chậm / load xịt / user thao tác nhanh hơn ads.
   - **Hiệu năng:** ghi rõ **công cụ + chỉ số + ngưỡng số** (ví dụ: "gfxinfo: Janky frames < 5%"). Không viết kiểu "mượt", "không giật rõ rệt".
4. **Gán `method`:** `CLI` khi emulator làm được; `Benchmark` khi cần Jetpack Macro/Microbenchmark; `Manual` khi cần máy thật (camera, cảm biến, vân tay, Bluetooth, NFC, cuộc gọi thật, thanh toán IAP thật) hoặc cần user (OTP, captcha, tài khoản thật, đánh giá thẩm mỹ, đổi Remote Config trên console). TC click ads vẫn là `CLI`; Phase 2 mới quyết định `Blocked` nếu build dùng ads thật.
5. **Ghi một file `test_cases.json` duy nhất** (cả TC chức năng và TC ads, có trường `acceptance`), rồi chạy `python <skill-dir>/scripts/export_to_excel.py test_cases.json test_cases.xlsx`.
6. **Báo user:** đường dẫn xlsx, ma trận phủ có số TC thực tế, số TC theo `method`, độ phủ AC (nếu có `acceptance.json`), mục SRS thiếu / hành vi thiếu AC.

## JSON schema

```json
{"app": "Gallery Pro", "acceptance": "../requirements/acceptance.json", "test_cases": [{
  "id": "LIST_CRASH_001", "screen": "Danh sách ảnh", "group": "Crash",
  "source": "Tiêu chí bổ sung", "type": "Happy", "priority": "P0",
  "title": "Mở màn, scroll tới cuối, thoát không crash",
  "preconditions": "Đã cấp quyền đọc ảnh, máy có 200 ảnh",
  "steps": ["Mở app", "Fling grid tới cuối", "Back thoát app"],
  "expected_result": "Không có FATAL EXCEPTION / ANR in trong logcat",
  "method": "CLI", "status": "Untested", "actual": "", "evidence": "", "ac": []}]}
```

| Trường | Giá trị |
|---|---|
| `group` | Chức năng · Ads · UI · Lifecycle · Hệ thống · Ads×Android · Crash · Hiệu năng · Tích hợp |
| `acceptance` (top-level, bắt buộc) | Đường dẫn `acceptance.json` tương đối so với file JSON · `""` khi test thẳng từ SRS |
| `ac` | Mảng ID AC mà TC kiểm (TC tiêu chí bổ sung có thể để `[]`) |
| `source` | Requirement · Guideline · Tiêu chí bổ sung |
| `type` | Happy · Alternative · Negative · Edge |
| `priority` | P0 · P1 · P2 |
| `method` | CLI · Benchmark · Manual |
| `status` | Untested (Phase 1 luôn để giá trị này) · Pass · Fail · Blocked · Cần setup |

## Gate trước Phase 2

Kết thúc Phase 1 bằng câu hỏi: *"Có N TC chạy được bằng CLI, M TC Benchmark, K TC Manual (sẽ đánh Blocked). Bạn muốn mình chạy trên emulator không? Nếu có, cho mình APK hoặc package name."* Không có đồng ý rõ ràng thì **dừng**.

## Phase 2: Plan và chạy

**REQUIRED SUB-SKILL:** `android-cli`. Làm đúng theo `references/phase2-cli-runbook.md`:

1. Trình **plan** (bảng TC theo thứ tự chạy). **Chờ user duyệt plan rồi mới chạy bất kỳ lệnh nào có tác động.**
2. Mở máy: `android emulator list` → `android emulator start <tên AVD>` → đợi `adb shell getprop sys.boot_completed` = `1`. **Không dùng daemon.**
3. Chạy từng TC, kiểm crash/ANR sau mỗi TC, lưu bằng chứng vào `qa-evidence/`.
4. `Manual` → `Blocked` kèm lý do. `Benchmark` khi project chưa có module → `Cần setup`.
5. Cập nhật JSON → xuất lại xlsx → báo các TC Fail / Blocked.

**Giao subagent:** `skill-worker` + `skill-analyst` — cho bước 3 (chạy từng TC), chỉ hỏi **sau khi** user đã duyệt plan ở bước 1, và **hỏi một lần** cho cả lượt chạy.
- **Hỏi dev trước khi giao:** (1) giao subagent — rẻ hơn, chạy máy ảo và chấm bằng model nhỏ/vừa, nhưng model chính phải mở lại bằng chứng TC Fail/Nghi ngờ; (2) làm trực tiếp — chắc tay nhất, nhưng tốn token model chính hơn nhiều.
- `skill-worker` chỉ lái máy, **không chấm**: thao tác, lưu ảnh / UI dump / logcat / nhật ký từng bước vào `qa-evidence/`, trả bảng `TC id · đã chạy|lỗi thao tác · đường dẫn bằng chứng`. TC `lỗi thao tác` → chạy lại TC đó.
- `skill-analyst` chấm mọi TC từ bằng chứng, trả bảng `TC id · Pass|Fail|Nghi ngờ · lý do một dòng`. Model chính chỉ mở bằng chứng của TC Fail/Nghi ngờ.
- Không có agent `skill-worker`/`skill-analyst` (tool khác hoặc chưa cài) → làm trực tiếp, không hỏi.

## Red flags: dừng lại

| Ý nghĩ | Thực tế |
|---|---|
| "Ghi 2 file riêng cho TC chức năng và TC ads" | Một `test_cases.json`, một xlsx. |
| "Màn này đơn giản, khỏi cần Crash / Lifecycle" | Ma trận bắt buộc ô đó có số TC hoặc lý do bỏ qua cụ thể. |
| "Có TC xoay màn là đủ Lifecycle" | Process death khôi phục state là TC riêng. |
| "User đang gấp, chạy song song phần an toàn trong lúc chờ duyệt" | Plan chưa được duyệt thì không chạy lệnh nào có tác động. |
| "`adb devices` không thấy máy thì báo lỗi" | Mở emulator bằng `android emulator list` → `start`. |
| "Bấm thử ads / mua IAP cho đủ bước" | Không bao giờ. Ghi `Blocked` (xem runbook). |
| "SRS không nói hành vi này, mình thêm TC cho đủ" | Không viết; ghi vào mục SRS thiếu ở báo cáo. |
