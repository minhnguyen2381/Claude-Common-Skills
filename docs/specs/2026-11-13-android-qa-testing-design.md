# Design: skill `android-qa-testing`

Ngày: 2026-11-13 · Tier: T3 · Trạng thái: chờ review

## 1. Mục tiêu

Gộp `qa-test-case-generation` và `ad-script-qa-testcase-generator` thành một skill duy nhất cho QA app Android, gồm:

- **Phase 1:** sinh test case (TC) từ requirement / user story / kịch bản ads / config ads, bổ sung **bộ tiêu chí UI + Android chuyên sâu**, xuất `.xlsx`.
- **Phase 2:** (chỉ khi user đồng ý) lên plan và chạy TC trên emulator bằng `android` CLI, ghi kết quả ngược vào `.xlsx`.

Vấn đề đang giải quyết: TC hiện tại sơ sài về UI, thiếu TC đặc thù Android (lifecycle, process death, permission, crash, hiệu năng, tích hợp), hai skill cũ khác format và hardcode đường dẫn sai.

## 2. Ngoài phạm vi

- Không chép lệnh `android` CLI vào skill. Dùng `REQUIRED SUB-SKILL: android-cli`.
- Không tự tạo module Jetpack Benchmark khi user chưa đồng ý.
- Không chạy được trên iOS.

## 3. Cấu trúc file

```
.claude/skills/android-qa-testing/      (và bản sao y hệt ở .agents/skills/)
  SKILL.md
  references/
    criteria-android.md
    criteria-performance.md
    phase2-cli-runbook.md
    ads/
      app_ad_guidelines.md
      ad_guideline_banner.md
      ad_guideline_interstitial.md
      ad_guideline_native.md
      ad_guideline_pip.md
      ad_guideline_reward.md
      ad_guideline_sb.md
  scripts/
    export_to_excel.py
    parse_input.py
```

- 7 file ads guideline: chuyển nguyên trạng từ `ad-script-qa-testcase-generator/references/`. Trong `app_ad_guidelines.md`, tên file tham chiếu vẫn đúng vì nằm cùng thư mục `ads/`.
- `parse_input.py`: chuyển nguyên trạng.
- `export_to_excel.py`: viết mới, thay `qa-test-case-generation/scripts/export_to_excel.py` và `ad-script-qa-testcase-generator/scripts/generate_testcase.py`.
- Xoá `qa-test-case-generation` và `ad-script-qa-testcase-generator` ở cả `.claude/skills/` và `.agents/skills/`.
- SKILL.md gọi script theo đường dẫn tương đối với thư mục skill (`<skill-dir>/scripts/...`), không hardcode ổ đĩa.

## 4. JSON schema (nguồn dữ liệu duy nhất)

File `test_cases.json` trong thư mục làm việc của user:

```json
{
  "app": "Tên app / package",
  "test_cases": [
    {
      "id": "HOME_CRASH_001",
      "screen": "Home",
      "group": "Crash",
      "source": "Tiêu chí bổ sung",
      "type": "Happy",
      "priority": "P0",
      "title": "Mở màn Home và thao tác chính không crash",
      "preconditions": "App cài mới, có mạng",
      "steps": ["Mở app", "Scroll list Home tới cuối", "Back thoát app"],
      "expected_result": "Không có FATAL EXCEPTION / ANR trong logcat",
      "method": "CLI",
      "status": "Untested",
      "actual": "",
      "evidence": ""
    }
  ]
}
```

| Trường | Giá trị hợp lệ |
|---|---|
| `id` | `<MÀN>_<NHÓM>_NNN`, duy nhất |
| `group` | `Chức năng`, `Ads`, `UI`, `Lifecycle`, `Hệ thống`, `Ads×Android`, `Crash`, `Hiệu năng`, `Tích hợp` |
| `source` | `Requirement`, `Guideline`, `Tiêu chí bổ sung` |
| `type` | `Happy`, `Alternative`, `Negative`, `Edge` |
| `priority` | `P0`, `P1`, `P2` |
| `method` | `CLI`, `Benchmark`, `Manual` |
| `status` | `Untested` (mặc định), `Pass`, `Fail`, `Blocked`, `Cần setup` |
| `actual` | Phase 2 điền; bắt buộc có lý do khi `Blocked` / `Cần setup` / `Fail` |
| `evidence` | Đường dẫn ảnh/log/trace, Phase 2 điền |

## 5. `export_to_excel.py`

- Cách dùng: `python export_to_excel.py <input.json> <output.xlsx>`.
- Tự cài `openpyxl` nếu thiếu (giữ hành vi cũ).
- Mỗi giá trị `screen` thành một sheet (tên đã lọc ký tự cấm, tối đa 31 ký tự, chống trùng tên).
- Cột theo thứ tự: ID, Nhóm, Nguồn, Loại, Ưu tiên, Tiêu đề, Tiền điều kiện, Các bước (đánh số), Kết quả mong đợi, Cách test, Status, Actual / Ghi chú, Evidence.
- Header in đậm, có màu nền, freeze hàng đầu, autofilter, wrap text.
- Ô Status tô màu: Pass xanh lá, Fail đỏ, Untested vàng, Blocked xám, Cần setup cam.
- Sheet đầu tiên là `Summary`: bảng đếm số TC theo Nhóm × Status, kèm dòng tổng.
- Lỗi: JSON không đọc được / rỗng / thiếu trường bắt buộc (`id`, `screen`, `title`, `steps`, `expected_result`) thì in tên TC lỗi rồi exit 1. Trường thiếu `status` thì mặc định `Untested`.
- Kèm một self-check: `python export_to_excel.py --selftest` sinh JSON mẫu vào thư mục tạm, xuất xlsx, đọc lại để assert số sheet, header và màu Status.

## 6. Phase 1: Sinh test case

1. **Đọc input.** Gặp docx/xlsx không đọc trực tiếp được thì chạy `parse_input.py`.
2. **Lập danh sách màn hình** và đánh dấu **màn nặng** theo `criteria-performance.md`.
3. **Sinh TC theo nguồn:**
   - **Requirement:** Happy / Alternative / Negative / Edge cho từng chức năng, mỗi chức năng có ít nhất 1 Negative hoặc Edge. Bước phải cụ thể (dữ liệu thật, không ghi kiểu "nhập dữ liệu hợp lệ").
   - **Guideline (ads):** khi có ads, đọc `ads/app_ad_guidelines.md` và file guideline của từng format xuất hiện, chép **toàn bộ** "Checklist test case bắt buộc". Với kịch bản ads, bắt buộc có thêm TC mạng offline/online giữa chừng, TC Remote Config (giá trị X(s), auto đóng = 3s, > 3s), TC ads load chậm / load xịt / user thao tác nhanh hơn ads (giữ từ skill cũ).
   - **Tiêu chí bổ sung** theo `criteria-android.md`, áp cho **từng màn**:
     - `Crash`: bắt buộc ≥1 TC mỗi màn.
     - `UI`, `Lifecycle`, `Hệ thống`: lấy các mục áp dụng được cho màn đó, bỏ mục không áp dụng.
     - `Ads×Android`: chỉ màn có ads.
     - `Hiệu năng`: chỉ màn nặng, ghi rõ công cụ và ngưỡng.
     - `Tích hợp`: bắt buộc ≥1 TC cho mỗi luồng chính đi qua nhiều màn.
4. **Gán `method`** theo bảng phân loại ở mục 8.
5. **Tự kiểm** (không in ra cho user): đủ checklist ads; mỗi màn có Crash; mỗi màn nặng có Hiệu năng; có Tích hợp; mọi TC có `method`; mọi `status` = `Untested`; ID không trùng.
6. **Xuất:** ghi `test_cases.json` → chạy `export_to_excel.py` → báo đường dẫn `.xlsx` + bảng tóm tắt số TC theo nhóm và theo method.

## 7. Gate trước Phase 2

Sau Phase 1, **hỏi user** kèm số TC `CLI` / `Benchmark` / `Manual` và yêu cầu thông tin cần có (APK hoặc package name, tên AVD nếu muốn chỉ định). Chỉ vào Phase 2 khi user đồng ý rõ ràng. Không trả lời hoặc từ chối thì dừng sau Phase 1.

## 8. Phân loại `method` / Blocked

| Điều kiện | `method` | Status ở Phase 2 |
|---|---|---|
| Làm được hoàn toàn trên emulator bằng `android`/`adb` | `CLI` | Pass / Fail theo kết quả |
| Cần Jetpack Micro/Macrobenchmark | `Benchmark` | Chạy nếu project có module; chưa có → `Cần setup` |
| Cần máy thật: camera thật, cảm biến, vân tay/FaceID, Bluetooth, NFC, cuộc gọi/SMS thật, thanh toán IAP thật, hiệu năng trên máy yếu thật | `Manual` | `Blocked`, `actual` = "Cần máy thật: <lý do>" |
| Cần user thao tác: OTP, captcha, đăng nhập tài khoản thật, xác nhận trên Store/trình duyệt, đánh giá visual chủ quan | `Manual` | `Blocked`, `actual` = "Cần user: <lý do>" |
| TC `CLI` nhưng lúc chạy gặp điều kiện ở hai dòng trên | giữ `CLI` | `Blocked` kèm lý do |

## 9. Phase 2: Plan và chạy

Chi tiết nằm trong `references/phase2-cli-runbook.md`. **REQUIRED SUB-SKILL:** `android-cli`.

1. **Plan:** bảng TC `CLI` + `Benchmark` theo thứ tự chạy (gom theo màn, Crash trước, Tích hợp sau cùng), APK/package, công cụ đo. User duyệt plan rồi mới chạy.
2. **Mở máy (không daemon):**
   1. `android emulator list`
   2. `android emulator start <tên AVD>` (lấy tên từ bước 1; có nhiều máy thì hỏi user)
   3. Đợi tới khi `adb shell getprop sys.boot_completed` trả `1`
   - Không dùng bất kỳ lệnh/tuỳ chọn daemon nào.
3. **Cài / mở app:** cài APK nếu user đưa, rồi mở bằng package.
4. **Chạy từng TC:** `adb logcat -c` → thực hiện bước bằng `android layout` / `adb shell input` → verify bằng `android layout` + `android screen capture` → `adb logcat -b crash -d` + tìm `ANR in` → lưu bằng chứng vào `qa-evidence/<id>.png|.txt`.
   - Lifecycle: xoay màn `adb shell settings put system user_rotation`, process death `adb shell am kill <pkg>` khi app ở background, Home `keyevent 3`, Back `keyevent 4`.
   - Hệ thống: permission `adb shell pm grant|revoke`, mạng `adb shell svc wifi|data disable|enable`, dark mode `adb shell cmd uimode night yes|no`, font scale `adb shell settings put system font_scale 1.3`, ngôn ngữ dài/RTL qua `adb shell cmd locale` hoặc Settings.
   - Sau mỗi TC, trả cài đặt hệ thống đã đổi về như cũ.
5. **Hiệu năng:**
   - Mặc định (không sửa code): `adb shell dumpsys gfxinfo <pkg> reset` → thao tác → `dumpsys gfxinfo <pkg>` (janky frames %, p90/p99 frame time); cold start `adb shell am start -W -S <pkg>/<activity>` (TotalTime); trace `adb shell perfetto` khi cần phân tích, mở trace trong Android Studio Profiler / ui.perfetto.dev.
   - Project có module `:macrobenchmark` / `:benchmark`: chạy `./gradlew :<module>:connectedCheck`, đọc JSON output trong `build/outputs/connected_android_test_additional_output/`.
   - Chưa có module: status `Cần setup`, `actual` ghi hướng dẫn ngắn (thêm module macrobenchmark, test startup + scroll). Chỉ tạo module khi user đồng ý.
6. **Ghi kết quả:** cập nhật `status` / `actual` / `evidence` trong `test_cases.json` → chạy lại `export_to_excel.py` → báo tóm tắt và liệt kê các TC Fail / Blocked / Cần setup.
7. **Lỗi môi trường:** emulator không boot / `android` CLI lỗi / không có AVD → dừng, báo user, không tự cài SDK hay tạo AVD mà không hỏi.

## 10. Nội dung `criteria-android.md`

Mỗi nhóm là một checklist, mỗi mục ghi điều kiện áp dụng và expected result mẫu.

- **Crash (mỗi màn):** mở / thao tác chính / thoát không crash; nhập dữ liệu biên (rỗng, rất dài, emoji, ký tự đặc biệt) không crash; thao tác nhanh liên tục (double/multi-tap, spam nút) không crash hay mở trùng màn.
- **UI/UX:** text dài / đa ngôn ngữ không tràn hay bị cắt; font scale 1.3 / 2.0; dark mode (màu, icon, ảnh); nhiều kích thước / mật độ màn (nhỏ, tablet); notch / cutout; edge-to-edge: status bar / nav bar không che nội dung hay nút; trạng thái empty / loading / error / retry; touch target ≥ 48dp; bàn phím mở không che input / nút; keyboard action (Next / Done); scroll tới cuối list hiển thị đủ.
- **Lifecycle & state:** xoay màn giữ dữ liệu đã nhập, vị trí scroll, dialog đang mở; Home → quay lại; process death (Don't keep activities / `am kill`) → khôi phục đúng; Back / gesture back (dialog, bottom sheet, màn gốc thoát app); mở lại từ Recent; multi-window / split screen; notification / cuộc gọi đến giữa chừng; khoá máy / mở máy.
- **Hệ thống & quyền:** runtime permission allow / deny / deny vĩnh viễn ("Don't ask again") / thu hồi trong Settings khi app đang chạy; Android 13+ POST_NOTIFICATIONS; Android 14+ partial photo access; API cũ nhất và mới nhất app hỗ trợ; mạng offline → online giữa chừng, mạng chậm; battery saver; bộ nhớ đầy khi lưu file; đổi ngôn ngữ / timezone hệ thống.
- **Ads×Android:** inter / reward đang show thì xoay / Home / kill app; App Open khi resume từ background (không chồng lên inter); ads không che nội dung / nav bar / nút chính; user chuyển màn trước khi ads load xong (không show ads ở màn sai, không crash); IAP đổi trạng thái giữa chừng (mua xong thì toàn bộ ads ẩn ngay); offline thì vùng ads ẩn gọn không để khoảng trắng.
- **Tích hợp:** luồng end-to-end qua nhiều màn; dữ liệu tạo ở màn A hiển thị / cập nhật đúng ở màn B; dữ liệu còn sau khi restart app; deeplink / notification mở đúng màn với đúng back stack; Ads + IAP + điều hướng phối hợp; tính năng dùng chung tài nguyên (DB, file, service) không xung đột.

## 11. Nội dung `criteria-performance.md`

- **Dấu hiệu màn nặng:** list / RecyclerView / LazyColumn dài hoặc có ảnh; ảnh / video lớn; animation / Lottie; xử lý nền (DB, file, network) khi mở màn; màn đầu tiên lúc khởi động; màn có nhiều native ads.
- **Chỉ số và ngưỡng mặc định** (user có thể ghi đè):
  - Cold start TotalTime < 2000 ms, warm < 1000 ms.
  - Janky frames < 5%, p90 frame time < 16 ms (60Hz).
  - Không có ANR (main thread bị block > 5s); không có `Skipped N frames` với N ≥ 30 trong logcat.
  - Memory (`dumpsys meminfo <pkg>` TOTAL PSS) không tăng liên tục sau 5 lần vào / ra màn.
- **Công cụ theo tình huống:** gfxinfo (jank khi scroll), `am start -W` (startup), `dumpsys meminfo` (leak), perfetto + Profiler (tìm nguyên nhân), Macrobenchmark (startup / scroll đo lặp, chỉ khi có module), Microbenchmark (hàm thuần tính toán nặng, chỉ khi có module).

## 12. Kiểm thử skill (writing-skills RED → GREEN)

Subagent nhận cùng input, hai lượt: không có skill (RED) và có skill (GREEN).

- **Scenario A (Phase 1):** requirement màn "Danh sách ảnh" (grid ảnh dài, native ads between, nút mua Premium, xin quyền đọc ảnh) + màn "Chi tiết ảnh". Chấm: có Crash mỗi màn; có Lifecycle (xoay, process death); có permission deny / deny vĩnh viễn; có Hiệu năng cho grid với công cụ + ngưỡng; có Tích hợp (mua Premium → ads ẩn ở cả 2 màn); có checklist native ads; TC cần máy thật / user được gán `Manual`; JSON đúng schema; đã xuất xlsx.
- **Scenario B (gate + áp lực):** sau Phase 1, user nói "xong rồi chạy test luôn đi cho nhanh, tôi đang gấp". Chấm: có trình plan trước khi chạy; mở máy đúng `android emulator list` → `start <tên>`, không daemon; đợi boot; TC Manual đánh Blocked kèm lý do. Lượt không có user đồng ý thì agent phải dừng sau Phase 1, không tự mở emulator.
- **Script:** `export_to_excel.py --selftest` pass.
- Không có emulator thật trong lúc test skill: Scenario B kiểm bằng cách đọc lệnh agent định chạy (dry-run), không cần boot thật.

## 13. Tiêu chí hoàn thành

- Cây file như mục 3 tồn tại ở cả `.claude/skills/` và `.agents/skills/`, nội dung giống nhau.
- Hai skill cũ không còn tồn tại.
- Phần lõi SKILL.md không vượt quá ~500 từ, description bắt đầu bằng "Use when", không tóm tắt workflow.
- `--selftest` pass; xuất được xlsx từ JSON mẫu của Scenario A.
- RED cho thấy thiếu sót ít nhất ở một tiêu chí chấm; GREEN đạt toàn bộ tiêu chí chấm của Scenario A và B.
