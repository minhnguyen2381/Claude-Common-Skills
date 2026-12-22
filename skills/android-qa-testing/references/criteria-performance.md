# Tiêu chí Hiệu năng

Sinh TC `group: Hiệu năng` **chỉ cho màn nặng**. Mỗi TC ghi rõ: công cụ, chỉ số đo, ngưỡng. User có ngưỡng riêng thì dùng ngưỡng của user.

## Dấu hiệu màn nặng

Màn có **ít nhất 1** dấu hiệu sau:

- List / RecyclerView / LazyColumn dài (> ~100 item) hoặc item có ảnh
- Ảnh / video độ phân giải lớn, gallery, zoom
- Animation, Lottie, transition phức tạp
- Xử lý nền khi mở màn: đọc DB, quét file, gọi nhiều API
- Màn đầu tiên khi khởi động (splash, home)
- Nhiều video / view nặng trong list

## Chỉ số & ngưỡng mặc định

| Chỉ số | Ngưỡng | Áp dụng |
|---|---|---|
| Cold start `TotalTime` | < 2000 ms | Màn đầu tiên |
| Warm start `TotalTime` | < 1000 ms | Màn đầu tiên |
| Janky frames | < 5% | Scroll list, animation |
| p90 frame time | < 16 ms (60Hz) | Scroll list, animation |
| ANR | 0 lần (main thread block > 5s) | Mọi màn nặng |
| `Skipped N frames!` trong logcat | Không có N ≥ 30 | Mọi màn nặng |
| Memory (TOTAL PSS) | Không tăng liên tục sau 5 lần vào/ra màn | Màn ảnh/video/list |

## Công cụ theo tình huống

| Tình huống | Công cụ | Lệnh / cách dùng | Đọc số nào | method |
|---|---|---|---|---|
| Khởi động chậm | `am start -W` | `adb shell am start -W -S <pkg>/<activity>` (chạy 5 lần, lấy trung vị) | `TotalTime` | CLI |
| Scroll giật | gfxinfo | `adb shell dumpsys gfxinfo <pkg> reset` → scroll → `adb shell dumpsys gfxinfo <pkg>` | `Janky frames`, `90th percentile` | CLI |
| Nghi leak | meminfo | `adb shell dumpsys meminfo <pkg>` sau mỗi lần vào/ra màn | `TOTAL PSS` | CLI |
| ANR / block main thread | logcat | `adb logcat -d \| grep -E "ANR in\|Skipped [0-9]+ frames"` | Số lần xuất hiện | CLI |
| Tìm nguyên nhân jank/startup | Perfetto + Android Studio Profiler | `adb shell perfetto -o /data/misc/perfetto-traces/trace.pftrace -t 10s sched freq gfx view am wm` → `adb pull` → mở trong Profiler hoặc ui.perfetto.dev | Frame dài, thread bận | CLI |
| Đo lặp lại startup / scroll chính xác | Jetpack **Macrobenchmark** | Cần module `:macrobenchmark` (`StartupBenchmark`, scroll `FrameTimingMetric`) → `./gradlew :macrobenchmark:connectedCheck` | `timeToInitialDisplayMs`, `frameDurationCpuMs` P50/P90 | Benchmark |
| Hàm tính toán nặng (parse, sort, xử lý ảnh) | Jetpack **Microbenchmark** | Cần module `:benchmark` → `./gradlew :benchmark:connectedCheck` | `timeNs` median | Benchmark |

Ghi chú:

- Số đo trên emulator chỉ để so sánh tương đối. Kết luận hiệu năng trên máy yếu thật → thêm TC `Manual`.
- TC `Benchmark` khi project chưa có module → Phase 2 đánh `Cần setup` (xem `phase2-cli-runbook.md`).
