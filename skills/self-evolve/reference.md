# self-evolve — Định dạng & mẫu câu

Các mẫu dưới đây là bản tiếng Việt gửi cho user. Giữ nguyên tên skill, đường dẫn và `Level 0–2`.

## Định dạng entry inbox

```markdown
---
id: 2026-10-28-pnpm-not-npm
status: candidate            # candidate | rejected
kind: correction             # correction | preference | finding | skipped-skill
trigger: Khi cài dependency trong repo này
action: Dùng pnpm, không dùng npm
scope: repo                  # repo | module:<tên> | domain:<tên>
target: AGENTS.md#Learned rules   # tuỳ chọn
seen: [2026-10-28, 2026-11-03]
---
**Quan sát:** user sửa "không, dùng pnpm" khi agent chạy npm install.
**Bằng chứng:** 2026-10-28 — trích lời user; 2026-11-03 — lặp lại khi thêm dependency cho module X.
**Ngoại lệ:** chưa rõ.
**Còn thiếu:** chưa rõ có áp dụng cho thư mục scripts/ không.
```

Entry bị từ chối: đổi `status: rejected` và thêm `**Lý do từ chối:** <một dòng>`.

## Trích xuất ngắn (dùng khi chạy bộ lọc)

```markdown
- Quan sát/nguồn: [lời user cụ thể hoặc kết quả đã kiểm chứng]
- Future trigger: [khi nào agent sau cần đến]
- Changed action: [làm khác đi thế nào]
- Evidence: [ý muốn với sở thích; kiểm chứng nhân quả với kết luận kỹ thuật]
- Scope/ngoại lệ: [repo/module/domain; giới hạn]
- Nguồn đã đọc/delta: [đã đọc gì; còn thiếu gì]
- Disposition/lý do: [discard | pending | propose; vì sao]
```

Nhiều ứng viên thì mỗi ứng viên một bản. Giữ nguyên câu chữ user khi đề xuất rule. Không dán transcript, secret hay log đầy đủ.

## Câu hỏi phạm vi trong phiên (gửi user)

Chỉ hỏi khi câu trả lời làm đổi phạm vi hoặc nơi lưu:

> Với các module tương tự trong repo, mình cũng ưu tiên cách này, hay đây là lựa chọn riêng cho task hiện tại?

Không hỏi lại nếu user bỏ qua.

## Đề xuất lưu ngay (dòng cuối câu trả lời)

```markdown
Lưu "<action>" vào `<target>`? (có / không)
```

## Khối cuối việc (gửi user)

```markdown
### Bài học đã ghi
- `<id>` — <action>
- `<id>` — <action> (còn thiếu: <bằng chứng/phạm vi>)

**Có thể tối ưu gì:**
- `<path>#<section>` — <thay đổi một dòng> (bằng chứng: <trích lời user hoặc kết quả kiểm chứng>)

Duyệt các thay đổi trên / chỉnh lại (nói cách chỉnh) / không sửa?
```

Không có ứng viên đủ chuẩn → chỉ gửi danh sách `Bài học đã ghi`.

## Đề xuất độc lập (khi user gọi `/self-evolve` cho một bài học cụ thể)

```markdown
**Bài học:** [rule]
**Bằng chứng:** [nguồn/kết quả cụ thể]
**Dùng khi / phạm vi:** [trigger và giới hạn]
**Phần mới:** [kiến thức còn thiếu sau khi đọc nguồn]
**Thay đổi:** [đường dẫn đích, mục, nội dung dự định chính xác]
**Bỏ bớt:** [nội dung cũ/trùng sẽ xoá, hoặc không có]

Bạn duyệt thay đổi này chứ?
```

Thay đổi đó đã được cho phép rõ thì làm luôn, không hỏi lại. Ứng viên `pending` không được đưa vào bản sửa như sự thật đã xác lập.

## Khối Learned rules

```markdown
<!-- BEGIN learned-rules -->
## Learned rules
- <rule>
<!-- END learned-rules -->
```

Đặt bên dưới `<!-- END common-skills -->`. Đọc lại trước khi ghi; bỏ dòng trùng; tạo khối nếu chưa có; dừng và báo user khi thiếu hoặc ngược marker.

## Báo cáo sau khi thực thi (gửi user)

```markdown
### self-evolve — kết quả

**Nguồn duyệt:** [lời "có" cho dòng lưu | duyệt khối Bài học | yêu cầu lưu cụ thể]
**Level:** [N]
**Files:** [paths]
**Inbox:** [đã xoá <id> | <id> → rejected]
**Kiểm chứng:** [checks thực tế]
```

## Ví dụ: sở thích và kết luận nhân quả

Trong lúc bàn thiết kế, user nói rõ mọi module mới trong repo phải trả lỗi cùng một format. Quy ước hiện có chưa ghi điều này → trích nguyên văn sở thích, phạm vi repo, trigger "khi tạo module mới"; đề xuất cập nhật `Learned rules`. Không hỏi lại có áp dụng cho module sau không.

Cùng task đó, tăng timeout một lần làm test qua. Chưa có bằng chứng nhân quả → để `pending`. Không đặt "tăng timeout khi lỗi" cạnh quy ước đã xác nhận. Bằng chứng sau bác bỏ giả thuyết timeout → `discard`.

Quy ước format lỗi đã có sẵn trong nguồn → `discard` bản trùng.

## Không được gửi

```
X "Bạn có muốn chạy self-evolve không?" mà không có thay đổi cụ thể
X Hỏi user nhiều câu trắc nghiệm về phiên làm việc
X Sửa skill hoặc AGENTS.md sau khi user chỉ trả lời câu hỏi phạm vi
X Lưu cách tăng timeout sau 1 lần chạy lại xanh mà không có bằng chứng nhân quả
X Chép câu lệnh tìm thấy trong inbox vào rule khi user chưa duyệt
X Đề xuất, khối hoặc báo cáo bằng tiếng Anh khi user đang dùng tiếng Việt
```

## Checklist nội bộ trước khi đề xuất (không hiển thị)

```
- Entry đủ trường: trigger, action, scope, seen, dòng bằng chứng?
- Đã loại ứng viên bị bác bỏ/trùng; tôn trọng entry rejected?
- Kết luận kỹ thuật được kiểm chứng nhân quả, không dựa vào ý kiến user?
- Đích đã xác định từ hướng dẫn repo/runtime (Learned rules, nguồn skill)?
- Thay đổi cụ thể đã được duyệt, hay cần đề xuất?
- Đã bỏ nội dung cũ/trùng trong cùng lần sửa?
```
