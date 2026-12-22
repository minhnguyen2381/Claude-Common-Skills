# Hướng dẫn cho agent khi làm việc trên repo này

Repo này là **nguồn** của bộ Common Skills. File cài cho dev nằm ở `skills/`, `rules/`, `agents/` và `hooks/`; phần còn lại (`.agents/`, `evals/`, `scripts/`, `tests/`) chỉ dùng nội bộ cho maintainer.

## Quy ước

1. Mọi skill phân phối cho dev nằm ở `skills/` (hiện có 22 skill). Tên thư mục phải khớp `name:` trong frontmatter `SKILL.md`.
2. `rules/android-rule.md` không có UTF-8 BOM, không trộn LF/CRLF và luôn `< 2000` bytes. Rule chỉ chứa mục `android-coding-style` và mục `Android CLI`; các skill khác tự kích hoạt qua `description`.
3. File PowerShell `.ps1` có tiếng Việt (`install.ps1`, `check.ps1`, test `.ps1`) phải lưu **UTF-8 có BOM** để Windows PowerShell 5.1 đọc đúng. File `.md`, `.json`, `.py`, `.sh` lưu UTF-8 không BOM; `.sh` dùng LF.
4. Khi được yêu cầu đánh giá sức khoẻ/hiệu quả của một skill trong `skills/`, đọc `.agents/skills/reviewing-skill-effectiveness/SKILL.md`; cần đo đối chứng nhiều lần thì dùng khung `evals/` (xem `evals/README.md`).
5. Trước khi báo hoàn tất thay đổi trên repo này, chạy đủ các lệnh trong mục `## Phát triển` của `README.md`.
6. Không chạy `install.*` vào chính repo này: bộ cài sẽ ghi skill vào `.agents/skills/` và chèn khối `common-skills` vào `AGENTS.md`/`CLAUDE.md` của repo.
7. `agents/skill-*` là nguồn 3 subagent Claude Code; `install.*` chép vào `.claude/agents/` khi chọn Claude Code.
8. `docs/superpowers/` là tài liệu thiết kế cục bộ, đã gitignore; không commit.
9. `hooks/ktfmt-format/` là nguồn hook format Kotlin cho Claude Code. `install.*` không cài nó; agent cài qua Bước 6 của `INSTALL-FOR-AGENTS.md` bằng `install_hook.py`. Kiểm bằng `tests/check-ktfmt-hook.sh`.
