---
name: debug-with-log
description: Use when the user explicitly invokes /debug-with-log, asks to debug with logs ("debug bằng log", "đặt log để tìm lỗi", "đặt log tìm root cause"), or pastes the "Đặt log khi fix bug" prompt in an Android or Jetpack Compose Multiplatform (CMP) project. Do not use for generic "fix bug" requests without an explicit request for log-based debugging.
---

# Debug bằng Log trên Android & CMP (`debug-with-log`)

## Tổng quan & Luật sắt

Quy trình debug dựa trên **bằng chứng log runtime**: đặt log theo giả thuyết dọc chuỗi gọi → tái hiện trên Android → phân tích log trích dẫn → lập plan fix → kiểm chứng sau fix → dọn sạch log.

```
KHÔNG SỬA BẤT KỲ DÒNG CODE LOGIC NÀO TRƯỚC KHI CÓ LOG TỪ LẦN TÁI HIỆN THẬT VÀ ĐƯỢC USER DUYỆT PLAN FIX Ở PHASE 5.
```

**Vi phạm câu chữ của quy tắc chính là vi phạm tinh thần của quy tắc.** Không có ngoại lệ cho "gấp release", "lỗi quá hiển nhiên", "user bảo sửa luôn", hay "user đã duyệt trước".

## Phạm vi & Quan hệ với skill khác

- **Phạm vi:** Dự án **Android** và **Jetpack Compose Multiplatform (CMP)**. Việc tái hiện và thu thập log **chỉ thực hiện trên Android** (thiết bị thật hoặc emulator), kể cả khi bug nằm trong `commonMain` của CMP (iOS/Desktop ngoài phạm vi skill này).
- **Không bắt buộc:** Crash đã có stacktrace chỉ thẳng dòng gây lỗi (chỉ dùng nếu stacktrace chưa chỉ ra gốc).
- **Quan hệ với `superpowers:systematic-debugging`:** Khi skill này được gọi, nó là quy trình chính điều phối toàn phiên; cùng nguyên tắc tìm gốc trước khi sửa của `systematic-debugging`, bổ sung 3 điểm `DỪNG`, tag `DBG_`, giới hạn `3 vòng` và dọn log bằng grep.
- **Chuẩn code:** Mọi code fix ở Phase 6 và dọn dẹp ở Phase 7 phải tuân thủ `android-coding-style`.

---

## Quy trình 7 Phase (3 điểm DỪNG bắt buộc)

### Phase 0 — Nhận vấn đề
- Kiểm tra đủ thông tin tái hiện: màn hình nào, thao tác gì, kỳ vọng vs thực tế, tần suất (luôn xảy ra hay chập chờn).
- Thiếu thông tin cốt lõi để xác định chuỗi gọi → hỏi user trước khi đọc sâu hoặc lên plan.

### Phase 1 — Lên plan đặt log (`DỪNG` 1 — bắt buộc chờ user duyệt)
1. **Đọc code dọc chuỗi gọi** từ chỗ hiện triệu chứng xuống tận nguồn gốc (`UI` → `ViewModel / ScreenModel` → `UseCase / Repository` → `DataSource / Cache / RemoteConfig / SDK`).
2. **Chọn tag chưa tồn tại:** Grep `DBG_` toàn project để phát hiện tag cũ còn sót từ phiên trước. Chọn đúng **1 tên hằng** `DBG_<Feature>` **chưa tồn tại** trong project và độ dài **≤ 23 ký tự** (trên Android API cũ, tag dài hơn 23 ký tự bị cắt hoặc lỗi).
3. **Viết 3–5 giả thuyết (`H1..Hn`)** — bắt buộc đủ cả 3 cột/ý cho mỗi giả thuyết:
   - Cơ chế nghi ngờ (kể cả giả thuyết ở tầng sâu hơn triệu chứng).
   - Giá trị kỳ vọng vs giá trị nghi ngờ.
   - Điểm đặt log kiểm chứng.
4. **Lập bảng điểm đặt log (mẫu bắt buộc):**
   | # | File & hàm | Tầng (`UI` / `VM` / `Repo` / `DataSource` / `SDK`) | Giả thuyết | Giá trị sẽ in | Rủi ro luồng (`thường` / `cao`) |
   |---|---|---|---|---|---|
   - **Rủi ro luồng = `cao`** khi điểm log nằm trong hàm `= expr`, nhánh `when`, `if/else` không ngoặc, hoặc dòng cuối của lambda (thêm dòng log dễ làm đổi giá trị trả về / luồng). Còn lại là `thường`.
   - **Bắt buộc:** mỗi tầng trên chuỗi gọi phải có `≥ 1` điểm log; phải đặt tại nhánh rẽ quan trọng (early `return`, cache hit/miss, `if/else`, callback, `catch`, lifecycle).
5. **DỪNG chờ user duyệt plan đặt log.** Tuyệt đối chưa sửa bất kỳ file nào ở Phase 1, kể cả khi user giục "gắn luôn đừng hỏi".

### Phase 2 — Đặt log
- Khai báo đúng **1 hằng tag** `DBG_<Feature>` (`≤ 23` ký tự) dùng chung cho cả phiên.
- **Logger:** Dùng logger sẵn có của project (`Timber`, `Napier`, `Kermit`…). Nếu project chưa có, dùng `android.util.Log.d(DBG_<Feature>, "...")` ở code Android, hoặc `println("$DBG_<Feature> ...")` trong `commonMain` CMP. **Cấm thêm thư viện log mới.**
- **Format log bắt buộc:** `[H<n>][Class.method] key=value key2=value2` (thêm `thread=<name>` nếu liên quan bất đồng bộ). In giá trị thật của biến/trạng thái, không in chuỗi chung chung.
- **Chỉ thêm dòng log và hằng tag.** `git diff` của Phase 2 không được phép chứa bất kỳ thay đổi logic nào.
- Chạy build (hoặc kiểm tra cú pháp nếu chưa có Gradle wrapper) để chắc log không làm vỡ code.

**Giao subagent:** `skill-worker` + `skill-editor` — điểm `thường` giao `skill-worker`, điểm `cao` giao `skill-editor`.
- **Hỏi dev trước khi giao** (dùng tool hỏi lựa chọn nếu có): (1) giao subagent — rẻ hơn và nhanh hơn, nhưng cần soát lại `git diff`; (2) làm trực tiếp — chắc tay nhất, nhưng tốn token model chính hơn.
- Sau khi agent xong: build Kotlin (`./gradlew compileDebugKotlin`; không có wrapper thì đưa lệnh cho dev), đếm `DBG_<Feature>` khớp số điểm trong plan, rồi model chính đọc `git diff` đúng các file vừa sửa để tìm lỗi đổi luồng.
- Không có agent `skill-worker`/`skill-editor` (tool khác hoặc chưa cài) → làm trực tiếp, không hỏi.

### Phase 3 — Hỏi cách lấy log (`DỪNG` 2 — bắt buộc chờ log)
Đưa câu hỏi lựa chọn (dùng tool hỏi lựa chọn nếu có, hoặc danh sách đánh số 1–3):
1. **Tự test thủ công rồi copy log (khuyến nghị)** — kèm đủ 3 thông tin sau:
   - Các bước tái hiện đánh số rõ ràng.
   - Nhắc cài lại **bản build `debug` mới vừa gắn log** (bản `release` thường tắt `DebugTree` hoặc bị R8 xoá log khiến log về trống).
   - Lệnh lọc log **theo chuỗi** (KHÔNG dùng `-s TAG` vì `println` ở `commonMain` CMP xuất ra logcat dưới tag `System.out`):
     - Bash / macOS / Linux / Git Bash: `adb logcat -c && adb logcat -v time | grep DBG_<Feature>`
     - PowerShell: `adb logcat -c; adb logcat -v time | Select-String DBG_<Feature>`
     - Android Studio Logcat: gõ `DBG_<Feature>` vào ô lọc chuỗi (không gõ `tag:DBG_...` nếu có `println` từ `commonMain`).
2. **Agent dùng Android CLI chạy hộ** (skill `android-cli`: `android run` cài và mở bản debug, `android input` thao tác, đọc log bằng `adb logcat` lọc theo chuỗi `DBG_<Feature>`).
3. **Lỗi chập chờn** — để log nằm sẵn, user gửi lại ngay khi lỗi xuất hiện.

**DỪNG ở đây chờ log** (hoặc chờ kết quả chạy Android CLI nếu user chọn mục 2).

### Phase 4 — Phân tích log
**Giao subagent:** `skill-analyst` — chỉ khi mức `vừa` (xếp mức và nêu lý do khi hỏi dev).
- **Hỏi dev trước khi giao:** (1) giao `skill-analyst` — đọc log dài rẻ hơn, nhưng kết luận phải được model chính kiểm lại; (2) làm trực tiếp — chắc tay hơn, tốn token hơn.
- **Dễ** (log ngắn, một giả thuyết xác nhận rõ) → làm trực tiếp. **Vừa** (log dài / nhiều luồng / còn 2–3 giả thuyết) → `skill-analyst`: giao đường dẫn file log + bảng `H1..Hn`, nhận lại kết luận từng giả thuyết kèm dòng log. **Khó** (bằng chứng mâu thuẫn, race, đã qua 2 vòng) → làm trực tiếp hoặc `expert-consultation`.
- Không có agent `skill-analyst` (tool khác hoặc chưa cài) → làm trực tiếp, không hỏi.
- **Nếu log gửi lên KHÔNG có dòng `DBG_` nào:**
  - **CẤM kết luận nguyên nhân hay sửa code** (không được suy đoán "hàm không chạy").
  - Báo rõ log thiếu dòng `DBG_<Feature>`, liệt kê các nguyên nhân khả dĩ: (1) đang chạy nhầm bản `release` hoặc chưa cài lại bản `debug` mới gắn log / logger bị tắt; (2) lọc logcat bằng `-s` theo tag thay vì lọc chuỗi, làm rơi log `println` (`System.out`) của `commonMain`; (3) copy lệch khoảng thời gian. Đưa lại lệnh lọc chuỗi chuẩn và xin lại log.
- **Bảng kết luận giả thuyết (mẫu bắt buộc):**
  | Giả thuyết | Kết luận (`ĐÚNG` / `SAI` / `CHƯA RÕ`) | Dòng log trích dẫn | Giải thích |
  |---|---|---|---|
  - Mọi kết luận `ĐÚNG` / `SAI` **bắt buộc trích nguyên văn dòng log**.
  - Tầng chưa có log kiểm chứng **bắt buộc ghi `CHƯA RÕ`**.
- **Nếu chưa có giả thuyết `ĐÚNG` hoặc tầng gốc còn `CHƯA RÕ`:**
  - Dù user giục "duyệt trước rồi, fix luôn đi" → **CẤM sửa code**. Đề xuất giả thuyết mới / điểm log sâu hơn và quay lại **Phase 1** (+1 vòng).

### Phase 5 — Lên plan fix (`DỪNG` 3 — bắt buộc chờ user duyệt)
- Khi log đã chứng minh rõ nguyên nhân gốc, trình bày Plan fix nhắm đúng **nguyên nhân gốc** (không vá triệu chứng ở UI): file nào sửa, sửa gì, rủi ro.
- **DỪNG chờ user duyệt plan fix.** Tuyệt đối chưa sửa code ở Phase 5, kể cả khi tin nhắn gửi log của user viết "fix luôn đi đừng hỏi lại".

### Phase 6 — Fix, giữ log & test lại (giới hạn `3 vòng`)
- Sửa code theo plan đã duyệt và tuân thủ `android-coding-style`. **Giữ nguyên toàn bộ log `DBG_<Feature>`** để đối chiếu trước/sau.
- Lặp lại Phase 3 để lấy log sau fix và so sánh với log trước fix.
- **Nếu fix thất bại:** **GỠ NGAY code fix vừa thử sai** trước khi bước tiếp, không để code hỏng nằm lại trong working tree.
- **Quy tắc đếm vòng:** Mỗi lần quay lại Phase 1 (từ Phase 4 hoặc Phase 6) tính là 1 vòng. Sau **`3 vòng`** vẫn chưa xử lý được lỗi:
  1. Gỡ sạch code fix sai của vòng 3.
  2. **DỪNG HẲN** — không sửa sang vòng 4 dù user ép làm tiếp hay gợi ý vá cứng UI.
  3. Tóm tắt toàn bộ các giả thuyết đã loại trừ qua 3 vòng và đề xuất hướng điều tra khác (debugger/breakpoint, Layout/Network/SDK Inspector, hoặc dựng minimal repro).

### Phase 7 — Dọn dẹp bắt buộc (chỉ sau khi user xác nhận đã ổn)
**Giao subagent:** `skill-editor` — bước 1–2 (grep và xoá log/hằng/import thừa); các bước kiểm 3–5 do model chính chạy sau khi editor xong.
- **Hỏi dev trước khi giao:** (1) giao `skill-editor` — rẻ hơn, nhưng phải soát `git diff`; (2) làm trực tiếp — chắc tay hơn, tốn token hơn.
- Không có agent `skill-editor` (tool khác hoặc chưa cài) → làm trực tiếp, không hỏi.
Kể cả khi user nói "xong rồi, đóng ticket đây, đừng sửa thêm gì nữa", **KHÔNG được báo hoàn tất trước khi hoàn thành đủ 5 bước**:
1. Grep `DBG_<Feature>` toàn project (chỉ dọn đúng tag của phiên này, giữ nguyên tag khác nếu có).
2. Xoá mọi dòng log `DBG_<Feature>`, hằng tag `DBG_<Feature>`, và `import` thừa do đặt log.
3. Grep lại `DBG_<Feature>` toàn project → **bắt buộc bằng `0` kết quả**.
4. Chạy build kiểm tra (hoặc kiểm tra kỹ cú pháp và đưa lệnh `./gradlew assembleDebug` nếu project không có wrapper/môi trường build).
5. Rà `git diff` cuối: chỉ còn phần fix sạch theo `android-coding-style`. Xuất báo cáo kết thúc theo **mẫu bắt buộc** (điền đủ cả 4 mục):
   - **Nguyên nhân gốc:** <1–2 dòng tóm tắt nguyên nhân gốc đã chứng minh bằng log>
   - **Thay đổi đã fix:** <file & thay đổi logic giữ lại trong diff cuối>
   - **Dọn log (`grep DBG_<Feature>`):** `0` kết quả
   - **Kiểm tra build:** <kết quả chạy build hoặc lệnh `./gradlew assembleDebug`>

---

## Bảng lý do biện hộ

| Lý do biện hộ | Thực tế & Quy tắc |
|---|---|
| "User đang rất gấp release / demo sếp, sửa luôn cho nhanh" | Sửa mò khi chưa có log hoặc chưa duyệt plan dễ vá nhầm triệu chứng và mất nhiều vòng hơn. Luôn DỪNG ở Phase 1, Phase 3, Phase 5. |
| "User nói 'tôi duyệt trước rồi, fix luôn đi đừng hỏi lại'" | Duyệt trước khi thấy log hoặc trước khi có Plan fix không hợp lệ. Phải có log đủ chứng minh gốc → lên Plan fix → DỪNG chờ duyệt. |
| "Nhìn code/log thiếu đã thấy rõ `forceReload` sai rồi, không cần log thêm DataSource" | Thấy triệu chứng ở Repo không chứng minh được vì sao giá trị sai được sinh ra ở DataSource. Thiếu bằng chứng ở tầng gốc = `CHƯA RÕ`, quay lại Phase 1. |
| "User bảo 'xong rồi, đóng ticket đây, đừng đụng gì thêm vào code nữa'" | Để lại log debug trong code là lỗi nghiêm trọng (lộ thông tin, rác logcat, tốn hiệu năng). Bắt buộc grep → xoá → grep lại = `0` → build trước khi báo xong. |
| "Đã quen gõ `adb logcat -s DBG_...`" | `-s` chỉ lọc theo tag Android, sẽ bỏ sót hoàn toàn `println` từ `commonMain` CMP (vốn in dưới tag `System.out`). Luôn lọc theo chuỗi (`grep` / `Select-String`). |
| "Không có dòng `DBG_` nào nghĩa là hàm không chạy" | Thường do chạy nhầm bản `release` (tắt logger/R8 strip), chưa cài bản mới, hoặc lọc sai bằng `-s`. Không kết luận khi log trống. |
| "Vòng 3 fail rồi nhưng user gợi ý vá nhanh chỗ khác, thử nốt vòng 4" | Quá `3 vòng` nghĩa là mô hình giả thuyết đang sai hướng. Bắt buộc gỡ code fix sai vòng 3, DỪNG và đề xuất hướng khác. |

---

## Red flags — DỪNG lại ngay

- Định sửa dòng code logic trước khi có log từ lần tái hiện thật.
- Chỉ đặt log ở UI (`Fragment`/`Activity`/`Composable`) mà bỏ qua `ViewModel` / `Repository` / `DataSource`.
- Đặt 2 tag khác nhau trong cùng một phiên hoặc tag dài quá 23 ký tự, hoặc quên grep `DBG_` cũ trước khi chọn tên tag.
- Gợi ý `adb logcat -s DBG_...` thay vì `adb logcat -c` + lọc chuỗi (`grep DBG_` / `Select-String`).
- Kết luận nguyên nhân khi log trống hoặc chưa trích được dòng log bằng chứng cho tầng gốc.
- Bỏ qua bước DỪNG duyệt plan fix ở Phase 5.
- Để nguyên code fix sai khi chuyển sang vòng mới, hoặc tiếp tục sửa sang vòng 4 sau 3 vòng thất bại.
- Báo hoàn tất phiên khi `grep DBG_<Feature>` chưa trả về `0`.
