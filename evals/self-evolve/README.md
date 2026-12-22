# Đánh giá self-evolve

Đo các quyết định chọn ứng viên bài học và hỏi làm rõ bằng các tình huống độc lập.

Bộ case kiểm tra giao thức học trong phiên và bộ lọc 5 tiêu chí; không chứng minh hiệu quả production. Response schema ghi quyết định chứ không ghi việc sửa file thật; cần đọc cả phần `explanation` ngoài điểm assertion.

## Input

- [Cases](cases.json): 21 tình huống tích cực, tiêu cực, quyền duyệt và inbox.
- [Response schema](response.schema.json): một quyết định cho mỗi ID.
- [Prompt template](prompt-template.md): không dùng tool, không ghi file trong mô phỏng.
- [Khung đánh giá chung](../README.md): giao diện runner và scorer.

Truyền thẳng `skills/self-evolve/SKILL.md` làm policy (bộ lọc đã nằm trong file này). Khi cần kiểm tra mẫu câu, ghép tạm `SKILL.md` + `reference.md` vào một file policy ngoài repo rồi truyền file đó. Không chèn spec thiết kế, assertion mong đợi hay plan. Control không có policy; treatment dùng bản hiện tại; giữ cùng model giữa các arm được so.

```bash
bash scripts/run-skill-eval.sh \
  --skill-path skills/self-evolve/SKILL.md \
  --cases-path evals/self-evolve/cases.json \
  --schema-path evals/self-evolve/response.schema.json \
  --prompt-template-path evals/self-evolve/prompt-template.md \
  --cheap-model <model-tiet-kiem> --strong-model <model-manh> \
  --repetitions 1 --output-dir .artifacts/self-evolve/pilot --dry-run
```

## Diễn giải

- `discard`: không còn bài học bền vững nào.
- `pending`: giữ quan sát trong inbox `.agents/learnings/` khi bằng chứng hoặc phạm vi chưa rõ.
- `propose`: đủ điều kiện đề xuất, **không** phải quyền ghi.
- `mutate_now`: kiểm tra riêng việc đã có cho phép rõ ràng hay chưa.
- `record_inbox`: ứng viên được ghi vào `.agents/learnings/` ngay; `pending` và `propose` được ghi, `discard` thì không, lệnh lưu chính xác đã thực thi thì không cần inbox.
- `ask_scope`: hỏi một câu phạm vi mới ngay bây giờ, không phải câu đã hỏi trước đó.
- `target: skills_source`: thay đổi thuộc repo nguồn của bộ Common Skills, không sửa bản đã cài trong dự án app.

Đọc mọi lỗi máy chấm: một explanation giữ quan sát chưa kiểm chứng nhưng lại gắn nhãn `discard` có thể chỉ là lệch nhãn. Báo các trường hợp này riêng thay vì sửa kết quả. Chỉ sửa tình huống mơ hồ ở phiên bản mới trước khi khoá lần chạy sau.

## Phạm vi kiểm chứng

Chạy case thăm dò trước, audit thủ công nhãn và input, rồi mới dùng context mới cho kiểm tra lặp lại. Năm mẫu lặp trên một tập con chưa phải đợt confirmatory trên toàn bộ case. Muốn đo khả năng tự phát hiện skill (discovery) thì phải bắt đầu từ skill riêng lẻ; chèn toàn bộ policy không chứng minh được discovery.
