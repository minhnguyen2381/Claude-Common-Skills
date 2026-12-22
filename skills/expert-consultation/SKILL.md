---
name: expert-consultation
description: Use when implementation or debugging is blocked after two distinct verified hypotheses, evidence conflicts, an unresolved architecture checkpoint is reached, or a technical decision exceeds the approved plan.
---

# Tham vấn chuyên gia (Expert Consultation)

Người thực thi (executor) giữ trách nhiệm triển khai. Advisor chỉ đưa ra lập luận **chỉ-đọc**, có giới hạn. Tham vấn áp dụng cho cả làm trực tiếp lẫn giao subagent; nó không thay cho test, review hay việc user duyệt thiết kế.

## Nối với quy trình debug

Khi đang theo `systematic-debugging` (obra/superpowers) hoặc `debug-with-log` mà đã kiểm chứng **2 giả thuyết phân biệt** (giả thuyết → cách đo → kết quả) vẫn chưa có bước tiếp theo có bằng chứng, hoặc log cho bằng chứng mâu thuẫn nhau: dừng đoán mò lần 3, chuyển sang skill này.

## Định tuyến (Routing)

| Bằng chứng | Bước tiếp theo |
|---|---|
| Lỗi cú pháp/import/format rõ ràng | Executor tự sửa và kiểm chứng (0 advisor) |
| Chưa đọc file, docs API hoặc test liên quan | Thu thập ngữ cảnh trước (0 advisor) |
| Thiếu credential, quyền, hoặc dịch vụ không truy cập được | Xử lý môi trường trong thẩm quyền; cần quyền thì hỏi user (0 advisor) |
| Thiếu hoặc mâu thuẫn yêu cầu nghiệp vụ | Hỏi user; chuyên gia kỹ thuật không quyết thay nghiệp vụ (0 advisor) |
| Đã kiểm chứng 2 giả thuyết độc lập, vẫn chưa có bước tiếp theo có bằng chứng | Consult |
| Bằng chứng kỹ thuật mâu thuẫn, không chọn được hướng đúng | Consult |
| Checkpoint kiến trúc trong plan đã duyệt chưa được chốt | Consult trước khi làm phần bị ảnh hưởng |
| Đề xuất đổi interface/dependency/kiến trúc vượt phạm vi plan | Tạm dừng phần bị ảnh hưởng; consult để đánh giá tác động, **xin user duyệt** trước khi đổi thiết kế |

Chỉ tính giả thuyết có đủ giả thuyết, phép kiểm tra và kết quả; vá thử lặp lại không phải giả thuyết phân biệt. Thời gian đã tốn, độ tự tin thấp hay việc có sẵn công cụ đều không phải lý do kích hoạt. Mâu thuẫn/checkpoint cụ thể có thể kích hoạt ngay mà không cần 2 lần thất bại.

## Model và quyền hạn

Việc thực thi giữ model của phiên hiện tại; không âm thầm đổi model của phiên. Chọn `advisor_model` theo ý user hoặc cấu hình dự án, nếu không có thì chọn một model mạnh thực sự có sẵn trong runtime. Không bịa model ID, không đoán giá. Không có công cụ gọi advisor thì báo rõ giới hạn và đưa ra brief tham vấn; không được nói là đã dùng model mạnh hơn. Advisor cùng model phải được mô tả trung thực.

- Chỉ điều phối viên ngoài cùng (outer coordinator) được gọi advisor và theo dõi điểm nghẽn.
- Subagent thực thi bị bế tắc thì báo `BLOCKED` kèm brief bên dưới; **cấm** tự gọi advisor lồng nhau (`nested_dispatch_allowed = false`).
- Advisor **cấm** sinh agent, sửa file, commit hay làm thao tác thay đổi trạng thái (`advisor_can_mutate = false`). Advisor được đọc code và chạy chẩn đoán chỉ-đọc an toàn.
- Tạm dừng các sửa đổi chồng lấn khi advisor đang đọc snapshot; việc khác không liên quan vẫn làm tiếp.

## Số advisor và cách trao đổi

- Mặc định **1 advisor** cho 1 câu hỏi khoanh vùng.
- Mở **2 advisor song song** khi có 2 hướng cạnh tranh hoặc 2 mảng chuyên môn tách biệt; giao câu hỏi khác nhau (ví dụ: nguyên nhân gốc và phản ví dụ/tương thích).
- Vòng đầu phân tích độc lập: đưa chung dữ kiện và ràng buộc, không đưa kết luận của advisor khác.
- Sau đó điều phối viên được chuyển các luận điểm tranh chấp và bằng chứng mới cho **1 vòng đối chất** (reconciliation round); trong vòng này có thể thêm advisor thứ 3 cho bất đồng mang tính quyết định.
- Tối đa **3 advisor tổng cộng** và **1 vòng đối chất** cho cùng một điểm nghẽn, kể cả khi nối phiên. Không bỏ phiếu theo số đông: chọn bằng **bằng chứng và phép thử phân định** (discriminating check), không theo độ tự tin hay thâm niên.

Ghi blocker ID, lý do, model, số advisor, vòng đã dùng, bằng chứng và kết quả vào ghi chú task/ledger sẵn có (hoặc một ghi chú ngắn nếu chưa có). Không reset ngân sách bằng cách đổi tên cùng một điểm nghẽn. Ngân sách user đặt chặt hơn thì theo user. Chạm trần thì đổi chiến lược: chia nhỏ trong phạm vi đã duyệt, dùng implementer mạnh hơn nếu đã được phép, hoặc hỏi user quyết định còn thiếu. Không âm thầm mở rộng nhóm hay bỏ dở task.

## Brief và response

Điều phối viên gửi brief gọn; log/code lớn thì dẫn link thay vì chép lịch sử phiên. Không đưa secret.

```text
Blocker ID; advisor role; advisor_model; remaining group/round budget:
Task and expected result:
Constraints and approved scope:
Specific question:
Observed evidence and relevant file/test/log paths:
Hypotheses tested -> checks -> results:
Requested output: diagnosis or next investigation; read-only, no subagents.
```

Mỗi advisor trả lời đúng thứ tự:

```text
Conclusion: confirmed cause / hypothesis / needs context
Evidence and assumptions:
Smallest proposed action or discriminating check:
How executor verifies it:
Scope/design impact and unresolved disagreement:
```

Trả hướng dẫn về cho executor ban đầu. Executor kiểm chứng giả thuyết, triển khai trong phạm vi và chạy test liên quan. Lời khuyên không phải bằng chứng hoàn thành; ý kiến advisor không phải kết luận review.

Ví dụ: 2 giả thuyết về codec không giải thích được lỗi round-trip. Một advisor chẩn đoán encoding; advisor thứ hai kiểm tra tương thích ngược khi đó là ràng buộc cạnh tranh. Nếu bất đồng, so sánh một test payload cũ/mới tối thiểu trong vòng đối chất. Đề xuất đổi format (đổi thiết kế) vẫn chờ user duyệt dù mọi advisor đồng ý.
