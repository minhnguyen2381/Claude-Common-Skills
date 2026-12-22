# Phase 2 Runbook: chạy test case bằng Android CLI

**REQUIRED SUB-SKILL:** `android-cli` (lệnh `android layout`, `android screen capture`, `android input`, cách verify Journey). Ưu tiên lệnh `android`; `adb` chỉ dùng cho việc CLI chưa có (logcat, `settings`, `dumpsys`, `am`, `pm`, `svc`, `cmd`). File này chỉ mô tả **quy trình QA** quanh các lệnh đó.

Chỉ vào đây khi user đã đồng ý ở Gate.

## 1. Plan (trình user duyệt trước khi chạy)

```markdown
| # | ID | Màn | Nhóm | Cách chạy (tóm tắt lệnh/công cụ) |
|---|----|-----|------|----------------------------------|
| 1 | HOME_CRASH_001 | Home | Crash | mở app → scroll → back, kiểm logcat crash |
| … | … | … | … | … |

Không chạy (giữ nguyên lý do): N TC Manual → Blocked; M TC Benchmark → <chạy được / Cần setup>
Cần từ bạn: APK/package, AVD (nếu có nhiều máy)
```

Thứ tự: gom theo màn → trong mỗi màn chạy `Crash` trước → `Tích hợp` cuối cùng → `Hiệu năng` chạy riêng sau cùng (đo trên app vừa cold start).

## 2. Mở máy ảo (KHÔNG dùng daemon)

1. `android emulator list`
2. `android emulator start <tên AVD>`: lấy tên từ bước 1. Có nhiều AVD và user chưa chỉ định thì hỏi user.
3. Đợi boot xong: lặp `adb shell getprop sys.boot_completed` tới khi trả `1` (mỗi lần cách vài giây, tối đa ~3 phút).

Không dùng lệnh hay tuỳ chọn daemon nào. Nếu đã có emulator đang chạy (`adb devices` có `emulator-xxxx device`) thì dùng luôn, không start thêm.

Windows + Git Bash: đặt `export MSYS_NO_PATHCONV=1;` trước lệnh adb có đường dẫn `/sdcard/...`, `/data/...`, nếu không chúng bị đổi thành đường dẫn Windows.

Trước khi đổi bất kỳ setting nào ở mục 5, đọc và ghi lại giá trị gốc (`adb shell settings get ...`). Cuối Phase 2 khôi phục đúng giá trị gốc đó.

## 3. Cài và mở app

- Có APK: `android install <apk>` (hoặc `android run --apks=<apk>` để cài và mở luôn)
- Chỉ có package, mở: `adb shell monkey -p <pkg> -c android.intent.category.LAUNCHER 1`
- Lấy activity launcher (để đo startup): `adb shell cmd package resolve-activity --brief <pkg> | tail -1`

## 4. Vòng chạy 1 TC

1. `adb logcat -c`
2. Thiết lập tiền điều kiện (bảng lệnh mục 5).
3. Thực hiện từng bước: `android layout` lấy selector (`text=…`, `id=…`, `desc=…`), rồi `android input tap "<selector>"` / `android input text "<chuỗi>" "<selector>"` / `android input scroll "<selector>" --dir=down [--until="<selector>"]`. Phần tử không có text/id/desc (WebView, ảnh): `android screen capture --annotate -o <file>` → `adb shell input $(android screen resolve --screenshot <file> --string "tap #N")`.
4. Verify expected bằng `android layout` + `android screen capture -o qa-evidence/<id>.png`, rồi **xem ảnh**.
5. Kiểm crash/ANR: `adb logcat -b crash -d` và `adb logcat -d | grep -E "FATAL EXCEPTION|ANR in"`; có kết quả thì lưu vào `qa-evidence/<id>.log` và đánh Fail.
6. Hoàn tác mọi cài đặt hệ thống đã đổi (cột "Hoàn tác" mục 5).
7. Ghi `status` / `actual` / `evidence` vào `test_cases.json` ngay, không dồn tới cuối.

## 5. Lệnh thiết lập Lifecycle / Hệ thống

| Mục đích | Lệnh | Hoàn tác |
|---|---|---|
| Xoay ngang | `adb shell settings put system accelerometer_rotation 0` rồi `adb shell settings put system user_rotation 1` | `user_rotation 0`, `accelerometer_rotation 1` |
| Home / Back / Recent | `android input key home` / `back` / `recents` | — |
| Process death | Home → `adb shell am kill <pkg>` → mở lại từ Recent | — |
| Don't keep activities | `adb shell settings put global always_finish_activities 1` | `... 0` |
| Cấp / thu hồi quyền | `adb shell pm grant <pkg> <perm>` / `adb shell pm revoke <pkg> <perm>` | trả về trạng thái ban đầu |
| Reset quyền về "chưa hỏi" | `adb shell pm clear-permission-flags <pkg> <perm> user-set user-fixed` + revoke | — |
| Tắt / bật mạng | `adb shell svc wifi disable` + `adb shell svc data disable` | `enable` |
| Dark mode | `adb shell cmd uimode night yes` | `night no` |
| Font scale | `adb shell settings put system font_scale 1.3` (hoặc `2.0`) | `1.0` |
| Ngôn ngữ app (Android 13+) | `adb shell cmd locale set-app-locales <pkg> --locales ar` | `--locales ""` |
| Battery saver | `adb shell settings put global low_power 1` | `0` |
| Multi-window | `adb shell am start --windowingMode 3 -n <pkg>/<activity>` (hoặc qua Recent → Split) | đóng split |
| Khoá / mở màn | `android input key power` (2 lần) + `android input key 82` | — |
| Notification shade | `adb shell cmd statusbar expand-notifications` | `collapse` |
| Clear dữ liệu (cài mới) | `adb shell pm clear <pkg>` | — |

## 6. Hiệu năng

Mặc định dùng công cụ **không sửa code** trong `criteria-performance.md`:

- Startup: `adb shell am start -W -S <pkg>/<activity>`, chạy 5 lần, lấy trung vị `TotalTime`.
- Scroll: `adb shell dumpsys gfxinfo <pkg> reset` → scroll 10 lần (`android input scroll "scrollable=true" --dir=down --match=first`) → `adb shell dumpsys gfxinfo <pkg>`, đọc `Janky frames` và `90th percentile`.
- Leak: `adb shell dumpsys meminfo <pkg>`, so `TOTAL PSS` sau 5 lần vào/ra màn.
- Nguyên nhân: `adb shell perfetto ...` → `adb pull` → `qa-evidence/<id>.pftrace`, ghi vào `actual` là mở bằng Android Studio Profiler / ui.perfetto.dev.

TC `Benchmark` (Jetpack Macro/Microbenchmark):

1. Kiểm tra project app có module: tìm `androidx.benchmark` trong các file `build.gradle(.kts)` / `libs.versions.toml`.
2. **Có module:** chạy `./gradlew :<module>:connectedCheck`, đọc JSON trong `<module>/build/outputs/connected_android_test_additional_output/`, so với ngưỡng → Pass/Fail.
3. **Chưa có module:** `status = "Cần setup"`, `actual` = "Chưa có module macrobenchmark. Cần: thêm module `com.android.test` + `androidx.benchmark:benchmark-macro-junit4`, viết StartupBenchmark / ScrollBenchmark (FrameTimingMetric), build type `benchmark`." **Không tự tạo module.** Chỉ làm khi user đồng ý rõ ràng, và đó là việc sửa code project, tách riêng khỏi Phase 2.

## 7. Phân loại Blocked

| Điều kiện | Status | `actual` |
|---|---|---|
| `method = Manual` vì cần máy thật (camera thật, cảm biến, vân tay, Bluetooth, NFC, cuộc gọi/SMS thật, thanh toán IAP thật, hiệu năng máy yếu thật, foldable) | `Blocked` | `Cần máy thật: <lý do>` |
| `method = Manual` vì cần user (OTP, captcha, đăng nhập tài khoản thật, xác nhận trên Store/trình duyệt, đánh giá thẩm mỹ) | `Blocked` | `Cần user: <lý do>` |
| TC `CLI` nhưng lúc chạy gặp một trong hai điều kiện trên | `Blocked` | lý do cụ thể + bước đã làm được |
| Không thiết lập được tiền điều kiện (thiếu dữ liệu test, thiếu config remote) | `Blocked` | `Thiếu tiền điều kiện: <gì>` |

Không bao giờ đánh `Pass` cho TC chưa thực sự chạy và verify. Có số đo hiệu năng nhưng không có ngưỡng thì để `Untested` và ghi số đo vào `actual`.

**Không bao giờ tự làm, kể cả khi user nói "gấp":**

- Bấm vào nội dung bên thứ ba mở ra ngoài app (banner, nội dung tài trợ, link đối tác). Chỉ bấm khi user xác nhận build dùng dữ liệu test. Ngược lại TC đó → `Blocked`.
- Bấm xác nhận thanh toán IAP. Được mở tới màn thanh toán rồi Back. Mua thành công → `Blocked`.
- Gửi / đăng / share nội dung ra ngoài. Chỉ kiểm tới bảng chọn app và intent.
- Chạy `monkey` ngẫu nhiên (có thể bấm trúng mua hàng, share, nội dung bên thứ ba).

## 8. Ghi kết quả

1. Cập nhật `test_cases.json` (`status`, `actual`, `evidence`).
2. `python <skill-dir>/scripts/export_to_excel.py test_cases.json test_cases.xlsx`
3. Báo user: số Pass / Fail / Blocked / Cần setup, bảng các TC Fail (ID, actual, evidence) và danh sách Blocked kèm lý do.

## 9. Lỗi môi trường

Không có AVD, emulator không boot sau ~3 phút, `android` CLI không chạy được, `android install` thất bại: **dừng, báo user lỗi nguyên văn**. Không tự cài SDK, không tự tạo AVD, không wipe data emulator khi chưa hỏi.
