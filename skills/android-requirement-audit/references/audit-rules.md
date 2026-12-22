# Quy tắc audit

## Kê inventory

Mỗi màn kê:
- **Phần tử:** nút, text/tiêu đề, input, icon, ảnh, danh sách, vùng ads, điều hướng (back, tab, toolbar).
- **Trạng thái chuẩn (bắt buộc, script kiểm):** đặt tên bắt đầu đúng bằng `Mặc định`, `Rỗng`, `Đang tải`, `Lỗi`, `Mất mạng`. Không áp dụng thì ghi vào `states_na` kèm lý do ngắn.
- **Trạng thái có điều kiện:** quyền bị từ chối, disabled, dialog / bottom sheet, premium / không premium, text dài. Dialog/bottom sheet là trạng thái của màn cha, ảnh để trong `images` của màn cha.
- `source`: thấy ở đâu (SRS / Design / Cả hai); không nguồn nào nói tới → `Không có` (và phải có đề xuất).

## Phân loại đề xuất

| category | Khi nào | Ví dụ |
|---|---|---|
| Thiếu hẳn | Cả SRS và design không nói | Mất mạng hiện gì |
| Mâu thuẫn | Hai nguồn nói khác nhau | SRS "nút Xoá", design icon thùng rác |
| Chỉ có trong SRS | SRS có, design không vẽ | Loading khi tải ảnh; màn không có ảnh |
| Chỉ có trong design | Design có, SRS không nói | Nút Chia sẻ trên toolbar |
| Bổ sung | Agent thấy nên có theo quy ước Android | Back khi đang chọn nhiều thì thoát chế độ chọn |

## Nhận xét `verdict` (ghi căn cứ vào `basis`)

- SRS có rule nghiệp vụ, design không thể hiện → thường **Bất hợp lý** (design thiếu).
- Design thêm affordance chuẩn nền tảng (back, ripple, scrollbar) → **Hợp lý**.
- Design thêm phần tử ngụ ý logic mới (nút, field, giá) → **Bất hợp lý** tới khi BA xác nhận.
- Mâu thuẫn → nêu bên đúng theo quy ước Android / nhất quán màn khác; không chắc thì nói là phỏng đoán.
- Thiếu hẳn / Bổ sung → `verdict` = `""`.
- Không chấm theo sở thích thẩm mỹ.

`blocking: true` khi quyết định đổi luồng, dữ liệu hoặc màn hình; còn lại `false`.

## Phương án

- 1–3 phương án, `key` A/B/C, đúng một `recommended` (lý do ghi trong `basis`).
- `text` một câu ≤ 100 ký tự; `pros`, `cons` một cụm ≤ 60 ký tự, bắt buộc cả hai.
- `problem`, `basis` một câu ≤ 160 ký tự. Không mở bài, không chép lại SRS.

## Viết AC

- Dạng **"Khi … thì …"**, ≤ 160 ký tự, một hành vi mỗi AC. Giao diện tĩnh: "Khi mở màn X thì …".
- Đo được: số, text cụ thể, trạng thái nhìn thấy. Cấm: mượt, nhanh, hợp lý, phù hợp, thân thiện, dễ dùng, đẹp, ổn định, tốt.
- `kind`: Chức năng (hành vi), UI (bố cục, text, trạng thái hiển thị), Phi chức năng (hiệu năng, offline, bảo mật; kèm ngưỡng số).
- Mỗi item inventory phải được ít nhất một AC hoặc một đề xuất trỏ tới qua `items`.
