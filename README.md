> Nếu bạn là AI agent được yêu cầu cài đặt repo này, hãy đọc và làm theo [INSTALL-FOR-AGENTS.md](INSTALL-FOR-AGENTS.md).

# Common Skills

Bộ skill dùng chung cho các AI agent lập trình: **Claude Code, Codex, Antigravity, Cursor, Grok Build**.

Bộ cài làm 2 việc:

1. Cài 22 skill bên dưới vào đúng thư mục của từng tool.
2. Ghi một **rule bắt buộc**: với mọi task trên dự án **Android & Jetpack Compose Multiplatform**, agent phải nạp và làm theo skill `android-coding-style` (tự động bỏ qua ở loại dự án khác).

| Skill | Dùng khi |
|---|---|
| `android-coding-style` | Viết, sửa, refactor, review code Kotlin theo base kit của dự án (**bắt buộc mọi task trên dự án Android & Compose Multiplatform**) |
| `android-code-review` | Review code Android (commit, branch, PR hoặc thay đổi chưa commit) |
| `android-yagni-kiss-dry-review` | Review nhanh, chỉ soi YAGNI / KISS / DRY |
| `clean-arch-code-android` | Tra cứu Clean Architecture / Clean Code áp dụng cho Android |
| `android-kotlin-design-patterns` | Chọn, viết, review hoặc giải thích design pattern GoF trong Kotlin/Android |
| `android-qa-testing` | Viết test case QA từ SRS (hoặc `acceptance.json` nếu có), xuất `.xlsx`, chạy thử trên emulator |
| `android-requirement-audit` | Audit SRS + ảnh design (chỉ chạy khi được gọi): đề xuất có phương án/ưu nhược, chốt tiêu chí nghiệm thu (`acceptance.json`) |
| `estimating-from-requirement-doc` | Ước lượng công việc, lập kế hoạch và checklist task từ tài liệu yêu cầu (`.docx`, `.xlsx`, `.md`) |
| `implement-firebase-tracking` | Thêm Firebase event tracking cho màn hình hoặc tính năng |
| `git-commit-multi-mission-push` | Tách thay đổi thành nhiều commit theo từng nhiệm vụ rồi push |
| `git-workflow` | Chiến lược nhánh, Conventional Commits, tạo / review / merge PR |
| `debug-with-log` | Debug bug Android/CMP bằng log: đặt log theo giả thuyết, chờ log, phân tích root cause, fix, dọn log (gọi khi cần) |
| `expert-consultation` | Tham vấn 1–3 advisor chỉ-đọc khi debug/điều tra bế tắc hoặc bằng chứng mâu thuẫn |
| `self-evolve` | Ghi bài học vào `.agents/learnings/`, đề xuất cập nhật rule/skill khi được duyệt (mọi dự án) |
| `skill-inspector` | Thẩm định an toàn skill bên thứ 3 trước khi cài (NVIDIA SkillSpector + review mã nguồn) |
| `skill-creator` | Tạo skill mới hoặc cập nhật skill đang có |
| `docx` | Tạo, sửa, đọc file Word (`.docx`), gồm tracked changes và comment |
| `pdf` | Đọc, tạo, gộp/tách PDF, điền form PDF |
| `pptx` | Tạo, sửa, đọc bài trình chiếu PowerPoint (`.pptx`) |
| `xlsx` | Tạo, sửa, phân tích bảng tính Excel (`.xlsx`), công thức, biểu đồ |
| `github-academic-report` | Sinh báo cáo học thuật và slide từ một dự án phần mềm (repo GitHub) |
| `tu-hoc-thoi-dai-ai` | Tra cứu, áp dụng sách "Tự học trong thời đại AI" (Nguyễn Quốc Trình) |

Có 2 cách cài. Cách nào cũng hỏi đúng 2 bước: **cài cho tool nào** (chọn nhiều), rồi **cài Global hay Project**.

---

## Mode 1: Cài bằng Agent

Mở agent trong thư mục project (hoặc ở bất kỳ đâu nếu muốn cài Global), rồi gửi:

```text
Cài đặt Common Skills từ https://github.com/minhnguyen2381/Claude-Common-Skills
```

Agent sẽ:

1. Clone repo về thư mục tạm.
2. Hỏi **cài cho tool nào**. Claude Code hiện ô checkbox; agent khác hiện danh sách đánh số.
3. Hỏi **Global hay Project**. Nếu chọn Project, agent xác nhận thư mục project với bạn.
4. Chạy script cài đặt với lựa chọn của bạn, báo lại những file đã ghi.
5. Đề xuất thêm một số thư viện thứ 3 tuỳ chọn giúp agent làm việc hiệu quả hơn (`superpowers`, `graphify`, `andrej-karpathy-skills`, `ponytail`, Android CLI của Google), cùng hook tự format Kotlin `ktfmt-format` nếu bạn chọn Claude Code, và hỗ trợ cài luôn nếu bạn chọn, trước khi xoá thư mục tạm.

Các bước chi tiết agent làm theo nằm trong [INSTALL-FOR-AGENTS.md](INSTALL-FOR-AGENTS.md).

---

## Mode 2: Cài bằng Script

Clone repo về rồi chạy script từ bất kỳ thư mục nào.

**Windows** (mở CMD hoặc PowerShell trong thư mục repo; dùng file `.cmd` để không bị Execution Policy chặn):

```bat
.\install.cmd
```

**macOS / Linux / Git Bash:**

```bash
bash install.sh
```

Script hỏi lần lượt:

```text
Bước 1/2 — Chọn tool (gõ số để bật/tắt, a = tất cả, Enter = xong):
  1. [x] Claude Code
  2. [ ] Codex
  3. [x] Antigravity
  4. [ ] Cursor
  5. [ ] Grok Build
> 
Bước 2/2 — Cài vào: 1. Global (mọi project)  2. Project (chỉ project này)
> 2
Thư mục gốc project (Enter = D:\AndroidStudioProjects\MyApp):
```

### Chạy không tương tác

Truyền đủ tham số thì script không hỏi gì (agent dùng cách này):

```bat
.\install.cmd -Tools claude,cursor -Scope project -TargetPath "D:\AndroidStudioProjects\MyApp"
.\install.cmd -Tools all -Scope global
```

Không để dấu `\` ở cuối đường dẫn (`"D:\MyApp\"`): Windows hiểu `\"` là một ký tự `"`, làm hỏng các tham số phía sau. Gặp trường hợp này, script báo lỗi và thoát với mã 2.

```bash
bash install.sh --tools claude,cursor --scope project --target "/home/me/MyApp"
bash install.sh --tools all --scope global
```

| Windows | macOS / Linux | Giá trị | Ý nghĩa |
|---|---|---|---|
| `-Tools` | `--tools` | `claude,codex,antigravity,cursor,grok` hoặc `all` | Cài cho tool nào, nối bằng dấu phẩy |
| `-Scope` | `--scope` | `global` hoặc `project` | Cài cho mọi project hay chỉ một project |
| `-TargetPath` | `--target` | đường dẫn | Thư mục gốc project (mặc định: thư mục hiện tại) |
| `-DryRun` | `--dry-run` | — | Chỉ in ra những gì sẽ làm, không ghi file |

Mã thoát: `0` = thành công; `2` = sai hoặc thiếu tham số, chưa ghi gì.

---

## Bộ cài ghi những file nào

`~` là thư mục người dùng (`C:\Users\<tên>` trên Windows).

| Tool | Skills: Project | Skills: Global | Rule: Project | Rule: Global |
|---|---|---|---|---|
| Claude Code | `.claude/skills/` | `~/.claude/skills/` | `CLAUDE.md` | `~/.claude/CLAUDE.md` |
| Codex | `.agents/skills/` | `~/.agents/skills/` | `AGENTS.md` | `~/.codex/AGENTS.md` |
| Antigravity | `.agents/skills/` | `~/.gemini/config/skills/` | `AGENTS.md` | `~/.gemini/AGENTS.md` |
| Cursor | `.agents/skills/` | `~/.cursor/skills/` | `AGENTS.md` | Không có file: script in rule ra để bạn dán vào **Cursor Settings → Rules → User Rules** |
| Grok Build | `.grok/skills/` | `~/.grok/skills/` | `AGENTS.md` | `~/.grok/AGENTS.md` |

- Rule được ghi trong một khối giữa `<!-- BEGIN common-skills … -->` và `<!-- END common-skills -->`. Nội dung bạn tự viết trong `CLAUDE.md` / `AGENTS.md` được giữ nguyên, và chạy lại không bị nhân đôi khối rule.
- Mỗi lần cài, 22 thư mục skill của bộ được thay mới hoàn toàn. Các skill khác của bạn không bị đụng tới.
- Skill đã gộp vào skill khác (hiện chỉ có `kotlin-naming-kdoc`) bị xoá để không hiện 2 lần. Skill ở nơi cài **trùng tên** với một skill trong bộ này sẽ bị thay bằng bản của bộ, không có bản sao lưu; script in `replaced -> …` cho từng skill như vậy, chạy với `--dry-run` / `-DryRun` để xem trước.
- Chọn Claude Code thì bộ cài còn chép 3 subagent `skill-*.md` vào `.claude/agents/` (Project) hoặc `~/.claude/agents/` (Global), chép đè đúng 3 file đó và không đụng agent khác của bạn.
- Bộ cài **không** sửa `.gitignore`. Cài theo Project thì nên commit các file mới để cả team dùng chung.

> ℹ️ **Cài Global an toàn cho mọi loại dự án:** Rule bắt buộc dùng `android-coding-style` tự nhận diện và **chỉ kích hoạt trên dự án Android và Jetpack Compose Multiplatform**, tự động bỏ qua trên các loại dự án khác (Web, Backend, Python, iOS thuần…).

## Subagent cho Claude Code

Một số bước máy móc hoặc đọc nhiều của skill được giao cho subagent chạy model rẻ hơn. Skill luôn **hỏi bạn trước khi giao**; tool khác (Codex, Cursor, …) hoặc chưa cài agent thì skill tự làm trực tiếp.

| Agent | Model | Quyền | Dùng ở skill |
|---|---|---|---|
| `skill-worker` | `haiku` | đọc, sửa, chạy lệnh | `debug-with-log` (chèn log điểm thường), `android-qa-testing` (lái máy ảo), `implement-firebase-tracking` |
| `skill-editor` | `sonnet` | đọc, sửa, chạy lệnh | `debug-with-log` (điểm rủi ro cao, dọn log), `implement-firebase-tracking`, `android-code-review` (reviewer theo batch) |
| `skill-analyst` | `sonnet` | chỉ đọc | `debug-with-log` (phân tích log), `android-qa-testing` (chấm TC), `skill-inspector` |

## Hook tự format Kotlin cho Claude Code

Agent hay viết dòng Kotlin quá dài, format cẩu thả. Hook `ktfmt-format` chạy sau mỗi lần Claude Code `Edit`/`Write` file `.kt`/`.kts`:

- Chỉ chạy trong dự án **Android** / **Jetpack Compose Multiplatform** (gốc Gradle có `com.android` hoặc `org.jetbrains.compose`).
- Chỉ format **các dòng agent vừa viết** trong lần sửa đó (ktfmt 0.65.1, `--kotlinlang-style`; độ rộng dòng theo `max_line_length` trong `.editorconfig`, không có thì 100). Code cũ, dòng bạn tự sửa, thứ tự import và chuỗi `"""` ở chỗ khác giữ nguyên. Nếu kết quả ghép có thể thêm/bớt code so với bản agent viết, hook bỏ qua lần đó và không đổi gì; bạn sửa lại đề xuất trước khi nhận (`userModified`) thì hook cũng bỏ qua.
- Chạy trên Windows x64, Linux x64, macOS Apple Silicon bằng bản native; nền tảng khác dùng bản jar (cần Java 11+). Cần Python 3.

Cài bằng Agent (Mode 1, Bước 6, mục **ktfmt-format hook**); script `hooks/ktfmt-format/install_hook.py` ghi vào `~/.claude/hooks/ktfmt-format/` và thêm một mục `PostToolUse` vào `~/.claude/settings.json` (sao lưu bản cũ thành `settings.json.bak-ktfmt-format`). Chạy lại script = cập nhật, không nhân đôi.

Gỡ: xoá mục `PostToolUse` có lệnh chứa `ktfmt-format/format_changed.py` trong `~/.claude/settings.json` và thư mục `~/.claude/hooks/ktfmt-format/`.

## Thư viện thứ 3 khuyên dùng cùng Common Skills

Ở cuối **Mode 1 (Cài bằng Agent)**, agent sẽ gợi ý thêm 4 thư viện mã nguồn mở chính chủ và Android CLI của Google dưới đây để tăng hiệu quả vận hành (bạn có thể chọn cài thêm hoặc bỏ qua). Nếu dùng **Mode 2 (Cài bằng Script)**, bạn có thể tham khảo cài trực tiếp theo bảng sau:

| Thư viện | Tác dụng thực tế | Cài nhanh |
|---|---|---|
| [`obra/superpowers`](https://github.com/obra/superpowers) | Khung quy trình kỹ thuật cho Agent (Brainstorming → Plan → TDD → Subagents → Code Review) | Antigravity: `agy plugin install https://github.com/obra/superpowers` · Claude Code: `/plugin install superpowers@claude-plugins-official` · Cursor: `/add-plugin superpowers` · Codex: `/plugins` → `superpowers` |
| [`Graphify-Labs/graphify`](https://github.com/Graphify-Labs/graphify) | Dựng Knowledge Graph cục bộ cho codebase bằng tree-sitter (khoảng 40 ngôn ngữ; call chain, phạm vi ảnh hưởng, `graphify query` / `path` / `explain`); giấy phép Apache-2.0 | `uv tool install graphifyy` rồi `graphify install --platform <tool>`; trong thư mục project chạy `graphify <tool> install` và `graphify update .` *(nhớ thêm `graphify-out/` vào `.gitignore`)* |
| [`multica-ai/andrej-karpathy-skills`](https://github.com/multica-ai/andrej-karpathy-skills) | 4 nguyên tắc của Andrej Karpathy chống ảo giác, suy đoán ngầm và sửa code lan man (`karpathy-guidelines`) | Copy `skills/karpathy-guidelines` vào thư mục skills của tool, hoặc `npx skills add multica-ai/andrej-karpathy-skills --skill karpathy-guidelines` |
| [`DietrichGebert/ponytail`](https://github.com/DietrichGebert/ponytail) | Thang tối giản *Simplicity Ladder* chống over-engineering: ưu tiên YAGNI, stdlib, tái sử dụng code sẵn có (`ponytail`) | Copy `skills/ponytail` vào thư mục skills của tool, hoặc `npx skills add DietrichGebert/ponytail --skill ponytail` |
| Android CLI (Google) | Lệnh `android` chính chủ: lái emulator/máy (`install`, `run`, `layout`, `screen`, `input`) và tra tài liệu Android (`android docs`). Rule Android bảo agent ưu tiên nó khi test máy và tra docs | Lệnh cài theo hệ điều hành trong `INSTALL-FOR-AGENTS.md` (Bước 6) rồi `android init`; đã có thì `android update` |

## Kiểm tra trạng thái & Cập nhật

### Kiểm tra bằng Agent (2 prompt mẫu)

Mở agent trong thư mục project bạn muốn kiểm tra, rồi gửi 1 trong 2 prompt dưới đây:

1. **Kiểm tra dự án này đã chạy được bộ Common Skills chưa:**

```text
Kiểm tra dự án này đã chạy được bộ Common Skills chưa bằng script từ https://github.com/minhnguyen2381/Claude-Common-Skills
```

2. **Kiểm tra bộ skill đang cài đã up-to-date với mới nhất chưa:**

```text
Kiểm tra bộ Common Skills đang cài đã up-to-date với bản mới nhất tại https://github.com/minhnguyen2381/Claude-Common-Skills chưa
```

Agent sẽ clone repo tạm, chạy script kiểm tra nhận diện loại dự án (Android / Compose Multiplatform / Khác), rà soát đủ 22 skill + khối rule ở cả Project và Global, đối chiếu mã băm SHA-256 với bản mới nhất trên GitHub, báo cáo chi tiết và **hỏi ý kiến bạn trước** nếu cần cài mới hoặc cập nhật.

### Kiểm tra bằng Script

**Windows** (CMD hoặc PowerShell trong thư mục repo):

```bat
.\check.cmd
.\check.cmd -Mode readiness -TargetPath "D:\AndroidStudioProjects\MyApp"
.\check.cmd -Mode uptodate
```

**macOS / Linux / Git Bash:**

```bash
bash check.sh
bash check.sh --mode readiness --target "/home/me/MyApp"
bash check.sh --mode uptodate
```

| Windows | macOS / Linux | Giá trị | Ý nghĩa |
|---|---|---|---|
| `-Mode` | `--mode` | `readiness` \| `uptodate` \| `all` | Chế độ kiểm tra (mặc định: `all`) |
| `-TargetPath` | `--target` | đường dẫn | Thư mục gốc project cần kiểm tra (mặc định: thư mục hiện tại) |
| `-Tools` | `--tools` | `claude,codex,antigravity,cursor,grok` \| `all` | Giới hạn tool muốn kiểm tra (mặc định: `all`) |
| `-NoFetch` | `--no-fetch` | — | Bỏ qua `git fetch origin`, đối chiếu với bản nguồn cục bộ |

Mã thoát: `0` = đạt / mới nhất; `1` = chưa cài đủ, cài hỏng hoặc đã lỗi thời; `2` = sai tham số.

### Cập nhật thủ công

Lấy bản mới của repo (`git pull`) rồi chạy lại bộ cài với cùng lựa chọn. Skill được thay mới, khối rule được cập nhật đúng chỗ cũ.

Sau khi cài hoặc cập nhật, hãy mở lại tool (hoặc mở phiên chat mới) để tool nạp skill và rule mới.

## Xử lý lỗi thường gặp

| Lỗi | Cách xử lý |
|---|---|
| `running scripts is disabled on this system` | Chạy `.\install.cmd` thay vì `install.ps1` |
| `Permission denied` khi chạy `./install.sh` | Chạy `bash install.sh` |
| Clone lỗi vì repo private | Đăng nhập git trước (`gh auth login` hoặc cấu hình SSH key) |
| Script thoát với mã `2` | Thiếu hoặc sai tham số; đọc dòng `Lỗi:` và lệnh mẫu script in ra |
| Chữ tiếng Việt bị lỗi font trong CMD cũ | Dùng Windows Terminal hoặc PowerShell; kết quả cài không bị ảnh hưởng |

## Phát triển

```bash
bash tests/check-agent-docs.sh                                              # kiểm tra INSTALL-FOR-AGENTS.md và README.md
bash tests/check-skills.sh                                                  # đủ 22 skill, name: khớp tên thư mục
bash tests/check-agents.sh                                                  # 3 agent Claude Code + khối giao việc trong SKILL.md
bash tests/check-debug-skill.sh                                             # cấu trúc skill debug-with-log
bash tests/check-coding-style.sh                                            # android-coding-style theo kiến trúc mới
bash tests/check-audit-skill.sh                                             # skill android-requirement-audit + selftest 2 script
bash tests/check-ported-skills.sh                                           # 3 skill mới, công cụ maintainer, evals dry-run
bash tests/check-ktfmt-hook.sh                                              # hook ktfmt-format (test với ktfmt thật SKIP nếu chưa cài)
bash tests/test-install.sh                                                  # test install.sh
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-install.ps1  # test install.ps1 / install.cmd
bash tests/test-check.sh                                                    # test check.sh
powershell -NoProfile -ExecutionPolicy Bypass -File tests/test-check.ps1    # test check.ps1 / check.cmd
```

Sửa skill trong `skills/`, sửa nội dung rule trong `rules/android-rule.md`. Quy ước cho agent làm việc trên repo này nằm ở `AGENTS.md`; công cụ đánh giá skill cho maintainer xem `evals/README.md`. Khi đổi đường dẫn của một tool, sửa cả `install.sh` lẫn `install.ps1` rồi chạy lại cả 2 bộ test.
