# Tiêu chí bổ sung UI + Android

Áp dụng cho **từng màn hình**. Tên mỗi mục `##` chính là giá trị `group` trong JSON.

- `Crash` và `Tích hợp` là **bắt buộc**.
- Các nhóm còn lại: chỉ lấy dòng **áp dụng được** cho màn đó, bỏ dòng không liên quan (không sinh TC rác).

Cột `method` là gợi ý. Bất kỳ TC nào cần máy thật hoặc cần user thao tác → `Manual` (Phase 2 sẽ đánh `Blocked`).

## Crash

Áp dụng khi: **mọi màn**, tối thiểu 1 TC/màn (P0).

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Mở màn → thực hiện thao tác chính → thoát màn | Không có `FATAL EXCEPTION` / `ANR in` trong logcat, app không đóng đột ngột | CLI |
| Input biên: rỗng, 1 ký tự, rất dài (5000 ký tự), emoji, ký tự đặc biệt `<>'"\%&` | Không crash, có thông báo validate phù hợp | CLI |
| Spam nút: double/multi-tap nhanh vào nút điều hướng / submit | Không crash, không mở trùng màn / dialog, không submit 2 lần | CLI |
| Dữ liệu rỗng / dữ liệu rất lớn (list 0 phần tử, >5000 phần tử) | Không crash, hiển thị empty state hoặc list mượt | CLI |

## UI

Áp dụng khi: màn có hiển thị nội dung (gần như mọi màn). Chọn dòng liên quan.

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Text dài / ngôn ngữ dài (Đức, Nga), số lớn | Không tràn, không bị cắt mất ý; ellipsis hoặc xuống dòng hợp lý | CLI |
| Ngôn ngữ RTL (Arabic) nếu app hỗ trợ | Layout lật đúng chiều, icon mũi tên đúng hướng | CLI |
| Font scale 1.3 và 2.0 | Text không bị cắt, nút vẫn bấm được, không chồng lấn | CLI |
| Dark mode bật/tắt | Màu chữ/nền đủ tương phản, icon/ảnh không bị mất, không còn màu cứng sai | CLI |
| Màn nhỏ (≤ 5") và tablet / landscape | Bố cục không vỡ, không có khoảng trống bất thường | CLI |
| Notch / display cutout | Nội dung quan trọng không bị che | CLI |
| Edge-to-edge (Android 15 bắt buộc) | Status bar / nav bar / gesture bar không che nội dung, nút, banner ads | CLI |
| Trạng thái empty / loading / error / retry | Mỗi trạng thái có UI riêng, nút Retry hoạt động | CLI |
| Touch target | Vùng bấm ≥ 48dp, không bấm nhầm nút kề bên | CLI |
| Bàn phím mở | Không che ô đang nhập hoặc nút submit; action Next/Done chuyển đúng | CLI |
| Scroll tới cuối list/form | Phần tử cuối hiển thị đủ, không bị nav bar / banner che | CLI |
| Hình ảnh: ảnh lỗi / chưa tải / tỉ lệ lạ (rất dài, rất rộng) | Có placeholder, không méo, không vỡ layout | CLI |
| Phần tử, text, thứ tự, trạng thái khớp ảnh design (so ảnh chụp màn với ảnh design) | Không thiếu/thừa phần tử, text đúng, đúng thứ tự | CLI |
| Đánh giá thẩm mỹ chủ quan (màu, khoảng cách tinh) | Khớp design | Manual |

## Lifecycle

Áp dụng khi: màn có trạng thái (input, scroll, dialog, media, tiến trình).

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Xoay màn khi đã nhập dữ liệu / đã scroll / đang mở dialog | Giữ nguyên dữ liệu, vị trí scroll, dialog; không crash; không load lại thừa | CLI |
| Home → quay lại app | Về đúng màn, đúng trạng thái | CLI |
| Process death: app ở background bị kill (`am kill`) hoặc bật "Don't keep activities" → mở lại | Khôi phục đúng màn và dữ liệu đã nhập (hoặc về màn hợp lý), không crash | CLI |
| Back / gesture back: khi có dialog, bottom sheet, bàn phím, ở màn gốc | Đóng đúng lớp trên cùng; ở màn gốc thoát app hoặc hỏi xác nhận theo spec | CLI |
| Mở lại từ Recent apps | Đúng màn, không tạo instance trùng | CLI |
| Multi-window / split screen | Layout co giãn, không crash khi đổi kích thước | CLI |
| Khoá máy / mở khoá khi đang ở màn | Giữ trạng thái; media/tiến trình tạm dừng & tiếp tục đúng | CLI |
| Notification đến giữa chừng (kéo shade xuống) | Không mất trạng thái | CLI |
| Cuộc gọi đến thật giữa chừng | App pause/resume đúng, media dừng | Manual |
| Gập / mở máy foldable | Layout chuyển đúng, giữ trạng thái | Manual |

## Hệ thống

Áp dụng khi: màn dùng quyền, mạng, file, thông báo, ngày giờ, ngôn ngữ.

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Runtime permission: Allow | Tính năng hoạt động ngay | CLI |
| Runtime permission: Deny | Có giải thích, tính năng bị chặn mềm, không crash, có nút xin lại | CLI |
| Deny vĩnh viễn ("Don't ask again") | Có hướng dẫn mở Settings, nút mở Settings đúng trang app | CLI |
| Thu hồi quyền trong Settings khi app đang chạy → quay lại | Không crash, xin lại quyền | CLI |
| Android 13+ `POST_NOTIFICATIONS` | Xin quyền đúng thời điểm, từ chối vẫn dùng app được | CLI |
| Android 14+ quyền ảnh "Chọn ảnh" (partial access) | Chỉ hiện ảnh đã chọn, có cách chọn thêm | CLI |
| API thấp nhất và cao nhất app hỗ trợ (`minSdk`, `targetSdk`) | Tính năng hoạt động ở cả hai | CLI |
| Offline từ đầu | Thông báo không có mạng, không treo, không crash | CLI |
| Mất mạng giữa chừng → có mạng lại | Báo lỗi hợp lý, tự thử lại hoặc có nút Retry, không mất dữ liệu | CLI |
| Mạng chậm | Có loading, không ANR, không timeout im lặng | CLI |
| Battery saver bật | Tác vụ nền / animation vẫn đúng spec | CLI |
| Bộ nhớ đầy khi lưu file / tải xuống | Báo lỗi rõ, không crash, không file hỏng | Manual |
| Đổi ngôn ngữ / timezone / định dạng 12-24h hệ thống | App cập nhật text, ngày giờ hiển thị đúng | CLI |
| Camera thật, vân tay, Bluetooth, NFC, cảm biến | Hoạt động đúng spec | Manual |

## Ads×Android

Áp dụng khi: màn có ads (kết hợp với checklist trong `ads/`).

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Inter / Reward đang show → xoay màn | Ads không crash, đóng ads về đúng màn, đúng trạng thái | CLI |
| Inter / Reward đang show → Home → quay lại | Không show ads chồng, không mất reward đã đạt | CLI |
| Inter / Reward đang show → app bị kill | Mở lại không crash, không cộng reward sai | CLI |
| Resume từ background có App Open | App Open không chồng lên inter đang show / màn IAP | CLI |
| Vị trí ads | Không che nội dung chính, nút chính, nav bar / gesture bar | CLI |
| User chuyển màn trước khi ads load xong | Ads không hiện ở màn sai, không crash, không leak | CLI |
| Mua IAP xong (isPremium đổi true giữa phiên) | Toàn bộ ads ẩn ngay ở mọi màn, không còn khoảng trắng | Manual |
| Offline | Vùng ads ẩn gọn, không để khoảng trắng / khung rỗng | CLI |
| Click ads → mở Store/Browser → Back | Quay về đúng màn, ads không show lại ngay | CLI |

## Tích hợp

Áp dụng khi: **bắt buộc ≥ 1 TC cho mỗi luồng chính** đi qua nhiều màn.

| Kiểm tra | Expected mẫu | method |
|---|---|---|
| Luồng end-to-end chính (A → B → C → về A) | Mọi bước đúng, dữ liệu xuyên suốt đúng | CLI |
| Dữ liệu tạo/sửa/xoá ở màn A | Màn B hiển thị cập nhật ngay, không cần restart | CLI |
| Restart app (force stop → mở lại) | Dữ liệu đã lưu vẫn còn, cài đặt vẫn giữ | CLI |
| Deeplink / notification mở màn sâu | Vào đúng màn, Back đi theo back stack hợp lý (không thoát app đột ngột) | CLI |
| Ads + IAP + điều hướng phối hợp (ví dụ: mua Premium ở màn X → các màn khác hết ads) | Trạng thái đồng bộ trên mọi màn | Manual |
| Tính năng dùng chung tài nguyên (DB, file, service, share sang app khác) | Không xung đột, không mất dữ liệu | CLI |
| Thanh toán IAP thật, đăng nhập tài khoản thật, OTP | Đúng spec | Manual |
