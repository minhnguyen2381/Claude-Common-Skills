# Đánh giá expert-consultation

Chạy các request model độc lập để so cách làm thông thường với policy `expert-consultation`. Đây là gói mẫu cho [khung đánh giá chung](../README.md).

Một arm là một cấu hình model/policy áp lên cùng bộ case. Runner tạo một lần chạy Codex mới, không lưu context, cho mỗi lần lặp; lưu response có cấu trúc và metadata usage; sau đó bộ chấm kiểm tra các quyết định định tuyến quan sát được theo rubric cố định.

## Chọn chế độ chạy

| Nếu bạn đang... | Dùng | Vì sao |
|---|---|---|
| Kiểm tra prompt mà không gọi model | `-DryRun` / `--dry-run` | Không phát sinh model usage |
| Chạy pilot có kiểm soát | `-Repetitions 1` | Phát hiện lỗi schema hoặc model trước đợt lớn |
| Thu thập bằng chứng chính | `-Repetitions 5` | Năm context độc lập cho mỗi arm/case |

Runner chạy tuần tự để giữ implementation nhỏ và tránh rate-limit; chạy lại cùng output directory sẽ bỏ qua response đã hoàn tất. Dùng `-CodexPath` / `--codex-path` khi cần chỉ định binary Codex khác; `run-config.json` lưu path, version và SHA-256 của cases/schema/skill để audit đúng rubric đã chạy.

## Dry run

Từ gốc repo, Windows:

```powershell
powershell -NoProfile -File scripts/run-skill-eval.ps1 `
  -SkillPath skills/expert-consultation/SKILL.md `
  -CasesPath evals/expert-consultation/cases.json `
  -SchemaPath evals/expert-consultation/response.schema.json `
  -PromptTemplatePath evals/expert-consultation/prompt-template.md `
  -CheapModel <model-tiet-kiem> `
  -StrongModel <model-manh> `
  -Repetitions 1 `
  -OutputDir .artifacts/expert-consultation/dry-run `
  -DryRun
```

macOS/Linux:

```bash
bash scripts/run-skill-eval.sh \
  --skill-path skills/expert-consultation/SKILL.md \
  --cases-path evals/expert-consultation/cases.json \
  --schema-path evals/expert-consultation/response.schema.json \
  --prompt-template-path evals/expert-consultation/prompt-template.md \
  --cheap-model <model-tiet-kiem> \
  --strong-model <model-manh> \
  --repetitions 1 \
  --output-dir .artifacts/expert-consultation/dry-run \
  --dry-run
```

Bỏ cờ dry-run mới gọi model thật. Kiểm tra model và chi phí hiện hành trước khi chạy; runner ghi token khi Codex CLI trả usage nhưng không tự đoán giá. Nên chạy pilot 1 lần lặp và đọc `*.response.json`, `*.meta.json` trước khi tăng số lần lặp.

Chấm điểm:

```bash
bash scripts/score-skill-eval.sh \
  --results-dir .artifacts/expert-consultation/dry-run \
  --cases-path evals/expert-consultation/cases.json
```

## Artifact

- `*.prompt.md`: prompt chính xác của từng run.
- `*.response.json`: quyết định đã qua output schema.
- `*.trace.jsonl`: event và usage do Codex CLI trả về.
- `*.meta.json`: model, arm, thời điểm (epoch ms), thời lượng và token.
- `summary.json`, `summary.md`: điểm từng assertion và tổng hợp theo arm.

Output có thể chứa nội dung do model sinh. Không đưa secret vào scenario và review artifact trước khi chia sẻ.

## Xem tiếp

- [Cases](cases.json): tình huống và rubric được khoá trước khi chạy.
- [Response schema](response.schema.json): cấu trúc bắt buộc cho mọi response.
- [Prompt template](prompt-template.md): prompt dùng bởi runner chung.
- [expert-consultation](../../skills/expert-consultation/SKILL.md): policy được chèn vào treatment arm.
