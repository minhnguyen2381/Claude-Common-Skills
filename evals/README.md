# Khung đánh giá hành vi skill

Chạy đánh giá hành vi lặp lại được cho một skill. Mỗi model nhận một tình huống độc lập trong mỗi request; bộ chấm so các quyết định có cấu trúc với assertion đã định trước khi chạy đợt xác nhận.

Chỉ dành cho maintainer repo này. Cài và dùng bộ Common Skills **không** cần Python.

## Mức đánh giá

| Mức | Dùng khi | Bằng chứng cần có |
|---|---|---|
| Quick pressure | Tìm lỗi hoặc lý do biện hộ có khả năng xảy ra | 1 tình huống đối nghịch; review thủ công |
| Comparative pilot | Kiểm tra cases, schema và tách control/treatment | 1 lần lặp mỗi arm/case; audit mọi lỗi |
| Confirmatory | Đo hành vi có ổn định không | Input đã khoá; ít nhất 5 lần lặp mới mỗi arm/case |

Kết quả pilot chỉ mang tính thăm dò. Nếu audit pilot làm đổi assertion, alias, schema, prompt template, arm hoặc skill thì tạo output directory mới và khoá hash mới trước khi chạy confirmatory.

## Gói đánh giá

Tạo `evals/<ten-skill>/` gồm:

- `cases.json`: mảng tình huống, decision ID và assertion.
- `response.schema.json`: JSON schema truyền cho model runtime.
- `prompt-template.md`: prompt chứa `{{POLICY}}`, `{{SCENARIO}}`, `{{CASE_ID}}` và `{{DECISION_IDS}}`.
- `README.md`: lệnh chạy, giới hạn diễn giải, ghi chú audit thủ công.

Assertion hỗ trợ `eq`, `in`, `gte`, `lte`. Ưu tiên quyết định quan sát được hơn so khớp văn bản. Có cả case mà skill **không** được kích hoạt.

## Runtime

Cần Python 3, không cần thư viện ngoài. Mọi wrapper gọi chung `scripts/skill_eval.py`.

- Windows (`.ps1`): thử `python`, `python3`, rồi `py -3`; bỏ qua stub Microsoft Store bằng cách chạy thử `--version`.
- macOS/Linux/Git Bash (`.sh`): thử `python3`, rồi `python`, cũng chạy thử `--version`.
- `--dry-run` chỉ sinh prompt nên chạy được cả khi máy chưa có Codex CLI (`run-config.json` ghi `"codex_path": "dry-run"`). Chạy thật cần Codex CLI.

## Chạy chuẩn

Chạy dry-run trước; bước này chỉ tạo prompt, không gọi model:

Windows:

```powershell
powershell -NoProfile -File scripts/run-skill-eval.ps1 `
  -SkillPath skills/<ten-skill>/SKILL.md `
  -CasesPath evals/<ten-skill>/cases.json `
  -SchemaPath evals/<ten-skill>/response.schema.json `
  -PromptTemplatePath evals/<ten-skill>/prompt-template.md `
  -CheapModel <model-tiet-kiem> `
  -StrongModel <model-manh> `
  -Repetitions 1 `
  -OutputDir .artifacts/<ten-skill>/pilot `
  -DryRun
```

macOS/Linux:

```bash
bash scripts/run-skill-eval.sh \
  --skill-path skills/<ten-skill>/SKILL.md \
  --cases-path evals/<ten-skill>/cases.json \
  --schema-path evals/<ten-skill>/response.schema.json \
  --prompt-template-path evals/<ten-skill>/prompt-template.md \
  --cheap-model <model-tiet-kiem> \
  --strong-model <model-manh> \
  --repetitions 1 \
  --output-dir .artifacts/<ten-skill>/pilot \
  --dry-run
```

Bỏ `-DryRun` / `--dry-run` chỉ khi thực sự muốn gọi model. Arm chuẩn: model tiết kiệm không skill (control), model tiết kiệm có skill (treatment), model mạnh không skill. Muốn arm tuỳ chỉnh thì truyền `-ArmsPath` / `--arms-path`; mỗi phần tử JSON cần `name`, `model`, `include_skill`.

- **Pilot:** `-Repetitions 1` / `--repetitions 1`.
- **Confirmatory:** `-Repetitions 5` / `--repetitions 5`, output directory mới.

Chấm điểm response đã có:

```powershell
powershell -NoProfile -File scripts/score-skill-eval.ps1 `
  -ResultsDir .artifacts/<ten-skill>/pilot `
  -CasesPath evals/<ten-skill>/cases.json `
  -Title '<Ten skill> evaluation summary'
```

```bash
bash scripts/score-skill-eval.sh \
  --results-dir .artifacts/<ten-skill>/pilot \
  --cases-path evals/<ten-skill>/cases.json \
  --title '<Ten skill> evaluation summary'
```

Bộ chấm ghi `summary.json` và `summary.md` vào results directory. `.artifacts/` đã được gitignore.

## Quy tắc bằng chứng

- Prompt control và treatment giống hệt nhau, chỉ khác phần chèn skill.
- Mỗi lần lặp dùng context mới, không lưu lại.
- Ghi version CLI, arm, tên model, thời gian, token và hash.
- Audit thủ công mọi lỗi máy chấm và một phần mẫu đạt.
- Không sửa rubric confirmatory đã khoá sau khi xem response.
- Báo điểm máy chấm và diễn giải thủ công tách riêng.
- Mô phỏng hành vi chỉ chứng minh được discovery/compliance, không chứng minh chất lượng production hay hiệu quả kinh tế.
- Không quy đổi token ra tiền nếu không có bảng giá có ngày và đã khoá.

Gói mẫu đầy đủ: [expert-consultation](expert-consultation/README.md), [self-evolve](self-evolve/README.md).
