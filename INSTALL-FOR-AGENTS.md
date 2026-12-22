# Hướng dẫn cài đặt dành cho AI agent

Bạn là AI agent (Claude Code, Codex, Antigravity, Cursor, Grok Build, …) và người dùng vừa gửi link repo này kèm yêu cầu:
- **"Cài đặt"**: làm **đúng thứ tự** các bước từ Bước 1 → Bước 7 bên dưới.
- **"Kiểm tra dự án đã chạy được bộ Common Skills chưa"** hoặc **"Kiểm tra bộ skill đã up-to-date với mới nhất chưa"**: làm theo mục **[Quy trình kiểm tra (Readiness & Up-to-date)](#quy-trình-kiểm-tra-readiness--up-to-date)** ở cuối tài liệu này.

## Quy tắc bắt buộc

- **Không tự chọn thay người dùng.** Phải hỏi cả 2 câu ở Bước 2 và Bước 3, kể cả khi bạn đoán được câu trả lời.
- **Không chạy script mà thiếu tham số.** Shell của bạn không gõ phím được; thiếu tham số thì script thoát với mã 2.
- Hỏi người dùng bằng tiếng Việt, dùng đúng câu hỏi bên dưới.
- Mã thoát `2` = sai hoặc thiếu tham số, script **chưa ghi gì**. Đưa thông báo lỗi cho người dùng xem rồi hỏi lại.
- **Không tự ý cài thư viện thứ 3.** Ở Bước 6 phải hỏi người dùng trước; nếu người dùng chọn **Bỏ qua** thì sang thẳng Bước 7.
- **Cô lập lỗi bên thứ 3.** Lỗi khi cài thư viện ở Bước 6 (mất mạng, máy chưa có Node.js/`npx`, thiếu CLI…) chỉ báo riêng cho thư viện đó, **không** ảnh hưởng kết quả cài Common Skills đã xong ở Bước 4 và vẫn phải chạy Bước 7.

## Bước 1: Tải repo về thư mục tạm

```bash
git clone --depth 1 https://github.com/minhnguyen2381/Claude-Common-Skills <thư-mục-tạm>/Claude-Common-Skills
```

Repo private mà clone lỗi vì quyền truy cập: báo người dùng đăng nhập git (ví dụ `gh auth login`) rồi thử lại.

## Bước 2: Hỏi cài cho tool nào (chọn nhiều)

Nếu bạn có công cụ hỏi dạng checkbox, hãy dùng nó, ví dụ Claude Code dùng `AskUserQuestion` với `multiSelect: true`. Nếu không có, hiện danh sách đánh số và chờ người dùng trả lời.

> **Bạn muốn cài Common Skills cho tool nào? (chọn được nhiều)**
> 1. Claude Code
> 2. Codex
> 3. Antigravity
> 4. Cursor
> 5. Grok Build

Đổi câu trả lời sang giá trị `--tools`, nối các giá trị bằng dấu phẩy, không có dấu cách:

| Tool | Giá trị |
|---|---|
| Claude Code | `claude` |
| Codex | `codex` |
| Antigravity | `antigravity` |
| Cursor | `cursor` |
| Grok Build | `grok` |
| Cả 5 tool | `all` |

## Bước 3: Hỏi cài Global hay Project

> **Cài vào đâu?**
> 1. **Global**: dùng cho mọi project trên máy này. Rule bắt buộc `android-coding-style` chỉ tự kích hoạt trên dự án **Android** và **Jetpack Compose Multiplatform**, không ảnh hưởng các loại dự án khác.
> 2. **Project**: chỉ cài vào project này. Skill và rule nằm trong repo nên commit được cho cả team.

Nếu chọn **Project**: xác nhận thư mục gốc project với người dùng. Mặc định là thư mục bạn đang làm việc; ví dụ hỏi: "Cài vào `<đường-dẫn>` đúng không?".

## Bước 4: Chạy script với đủ tham số

Windows, shell là CMD:

```bat
"<thư-mục-tạm>\Claude-Common-Skills\install.cmd" -Tools <giá-trị> -Scope <global|project> -TargetPath "<thư-mục-project>"
```

Windows, shell là PowerShell (bắt buộc có `&` phía trước):

```powershell
& "<thư-mục-tạm>\Claude-Common-Skills\install.cmd" -Tools <giá-trị> -Scope <global|project> -TargetPath "<thư-mục-project>"
```

**Không để dấu `\` ở cuối `-TargetPath`.** Viết `"D:\MyApp"`, không viết `"D:\MyApp\"`: Windows hiểu `\"` là ký tự `"` và làm hỏng các tham số phía sau.

macOS / Linux / Git Bash:

```bash
bash <thư-mục-tạm>/Claude-Common-Skills/install.sh --tools <giá-trị> --scope <global|project> --target "<thư-mục-project>"
```

Chọn Global thì bỏ `-TargetPath` / `--target`. Ví dụ: `& "<thư-mục-tạm>\Claude-Common-Skills\install.cmd" -Tools claude,cursor -Scope global`.

**Skill trùng tên:** bộ này có các tên phổ biến như `docx`, `pdf`, `git-workflow`. Skill cùng tên ở nơi cài sẽ bị thay hẳn, không có bản sao lưu. Vì vậy chạy lệnh trên với `-DryRun` / `--dry-run` trước; nếu có dòng `replaced ->`, đưa danh sách cho người dùng và **chờ đồng ý** rồi mới chạy thật (khi cập nhật bản cũ của bộ này thì các dòng đó là bình thường).

Mã thoát `1` (lỗi không lường trước, kèm thông báo tiếng Anh) nghĩa là có thể đã ghi được một phần. Báo nguyên văn lỗi cho người dùng, rồi chạy lại cùng lệnh sau khi đã xử lý xong nguyên nhân.

## Bước 5: Báo kết quả cho người dùng

- Đưa người dùng xem phần tóm tắt script in ra: các dòng `skills ->`, `agents ->` (chỉ khi chọn Claude Code, ghi vào `.claude/agents/`), `rule ->`, `removed ->`, `replaced ->`.
- **Có Cursor và chọn Global:** Cursor không có file rule toàn cục. Đưa người dùng đoạn rule script in ra giữa hai dòng `----`, kèm hướng dẫn: *Mở Cursor Settings → Rules → User Rules → dán đoạn này vào*.
- Nhắc người dùng **mở lại tool** (hoặc mở phiên chat mới) để tool nạp skill và rule mới.
- Nếu chọn Project, gợi ý commit các file mới tạo (`.claude/`, `.agents/`, `.grok/`, `AGENTS.md`, `CLAUDE.md`) để cả team dùng chung.

## Bước 6: Đề xuất & cài thêm thư viện thứ 3 (tuỳ chọn)

Tái sử dụng đúng danh sách `Tools` (Bước 2), `Scope` (`global` / `project`) + `TargetPath` (Bước 3), `<thư-mục-tạm>` (Bước 1) và các đường dẫn `skills  -> <thư-mục-skills-đích>` vừa in ở Bước 4 — **không hỏi lại** người dùng tool hay phạm vi.

Nếu bạn có công cụ hỏi dạng checkbox (ví dụ `AskUserQuestion` với `multiSelect: true`), hãy dùng nó; nếu không, hiện danh sách đánh số bên dưới và chờ người dùng trả lời:

> **Bạn có muốn cài thêm các thư viện thứ 3 dưới đây để Agent làm việc hiệu quả hơn không? (chọn được nhiều, hoặc chọn Bỏ qua)**
> 1. **obra/superpowers** — Quy trình chuẩn cho Agent: tự động brainstorming, lập kế hoạch, TDD, chia subagent và review code.
> 2. **Graphify-Labs/graphify** — Knowledge Graph cho codebase (tree-sitter, khoảng 40 ngôn ngữ; giấy phép Apache-2.0), giúp Agent nắm rõ call chain và phạm vi ảnh hưởng trước khi sửa *(cần Python 3.11+ và `uv` hoặc `pipx`)*.
> 3. **multica-ai/andrej-karpathy-skills** — 4 nguyên tắc của Andrej Karpathy: suy nghĩ trước khi code, ưu tiên đơn giản, sửa đúng chỗ (surgical changes), bám sát mục tiêu.
> 4. **DietrichGebert/ponytail** — Thang tối giản *Simplicity Ladder* chống over-engineering: ưu tiên YAGNI, tái sử dụng code/stdlib sẵn có, viết tối thiểu code mới.
> 5. **ktfmt-format hook** *(chỉ hiện khi Bước 2 có Claude Code)* — Tự ngắt dòng dài và căn lại **chỉ các dòng Kotlin agent vừa viết** trong dự án Android/CMP (ktfmt; độ rộng theo `.editorconfig`, không có thì 100). Cài Global vào `~/.claude/` *(cần Python 3)*.
> 6. **Android CLI (Google)** — Lệnh `android` chính chủ: lái emulator/máy (`install`, `run`, `layout`, `screen`, `input`) và tra tài liệu Android (`android docs`). Rule Android bảo agent ưu tiên nó khi test máy và tra docs.
> 7. **Bỏ qua** — Không cài thêm, kết thúc ngay.

Claude Code: `AskUserQuestion` nhận tối đa 4 lựa chọn mỗi câu, nên hỏi thành 2 câu trong cùng một lần gọi: câu 1 chọn nhiều trong mục 1–4, câu 2 chọn nhiều giữa mục 6 và mục 5 (mục 5 chỉ khi có Claude Code). Chọn không mục nào ở cả 2 câu = **Bỏ qua**.

Nếu người dùng chỉ chọn **Bỏ qua**, sang thẳng Bước 7. Nếu chọn lẫn **Bỏ qua** cùng mục khác, hỏi xác nhận lại trước khi chạy. Với các mục được chọn, thực hiện đúng hướng dẫn tương ứng dưới đây:

### Nếu chọn 1: `obra/superpowers`

`Superpowers` hoạt động tốt nhất khi cài dạng plugin gốc (để kích hoạt `session-start` hook). Xử lý theo từng tool người dùng đã chọn ở Bước 2:

- **Antigravity:** Chạy lệnh:
  ```bash
  agy plugin install https://github.com/obra/superpowers
  ```
  Nếu `agy` chưa có trong `PATH`, in lại lệnh trên để người dùng tự chạy hoặc cài qua Plugins Manager.
- **Claude Code / Cursor / Codex:** Đây là các lệnh slash-command nội bộ trong khung chat của từng IDE; hãy in đúng lệnh 1 dòng tương ứng với các tool người dùng đã chọn để họ dán và chạy ngay:
  - Claude Code: `/plugin install superpowers@claude-plugins-official`
  - Cursor: `/add-plugin superpowers`
  - Codex: gõ `/plugins` → tìm `superpowers` → chọn **Install Plugin** (hoặc bật trong mục **Plugins** của Codex App)
- **Grok Build:** Clone tạm repo và copy toàn bộ các thư mục con trong `skills/` sang thư mục skills của Grok (`.grok/skills` hoặc `~/.grok/skills`), kèm lưu ý cho người dùng là trên Grok Build các skill này không tự kích hoạt qua `session-start` hook.

### Nếu chọn 2: `Graphify-Labs/graphify`

1. Kiểm tra `uv --version` (hoặc `pipx --version`). Nếu chưa có cả hai, báo người dùng cần cài Python 3.11+ và `uv` (Windows: `winget install astral-sh.uv`) rồi tự chạy lại các lệnh mẫu dưới đây, và bỏ qua phần chạy lệnh graphify.
2. Cài CLI graphify (tên gói trên PyPI có 2 chữ `y`):
   ```bash
   uv tool install graphifyy
   ```
   *(Không có `uv` thì dùng `pipx install graphifyy`.)*
3. Ánh xạ danh sách `Tools` từ Bước 2 sang tên platform của graphify:
   - `claude` → `claude`
   - `codex` → `codex`
   - `antigravity` → `antigravity`
   - `cursor` → `cursor`
   - `grok` → bỏ qua (và báo người dùng rằng graphify chưa hỗ trợ tự động cấu hình Grok Build).
4. Với mỗi platform hợp lệ sau ánh xạ, chạy lệnh không tương tác để cài skill `/graphify`:
   ```bash
   graphify install --platform <platform>
   ```
5. Nếu `Scope` ở Bước 3 là `project`, chạy tiếp trong `<thư-mục-project>`: `graphify <platform> install` cho từng platform (để agent tự tra đồ thị khi hỏi về codebase), rồi dựng đồ thị chỉ từ code, không tốn token LLM:
   ```bash
   graphify update .
   ```
   *(Nếu `Scope` là `global`, nhắc người dùng chạy `graphify <platform> install` và `graphify update .` bên trong từng project cần lập chỉ mục).*
6. **Kiểm tra an toàn sau `graphify <platform> install`:**
   - Kiểm tra lại `CLAUDE.md` / `AGENTS.md` trong `<thư-mục-project>` để xác nhận khối `<!-- BEGIN common-skills` … `<!-- END common-skills -->` vẫn còn nguyên vẹn.
   - Nhắc người dùng thêm `graphify-out/` vào `.gitignore` để không commit dữ liệu đồ thị cục bộ lên git (**không** tự ý sửa `.gitignore`).

### Nếu chọn 3 (`multica-ai/andrej-karpathy-skills`) và/hoặc 4 (`DietrichGebert/ponytail`)

Clone nông (`--depth 1`) vào `<thư-mục-tạm>`, sau đó copy đúng thư mục skill vào **mọi `<thư-mục-skills-đích>`** đã được in ở dòng `skills  -> ...` của Bước 4 (xoá thư mục cũ cùng tên ở đích nếu đã tồn tại trước khi copy mới):

- **Mục 3 (`multica-ai/andrej-karpathy-skills`):**
  ```bash
  git clone --depth 1 https://github.com/multica-ai/andrej-karpathy-skills <thư-mục-tạm>/andrej-karpathy-skills
  ```
  Nguồn skill: `<thư-mục-tạm>/andrej-karpathy-skills/skills/karpathy-guidelines` → copy thành `<thư-mục-skills-đích>/karpathy-guidelines`.
- **Mục 4 (`DietrichGebert/ponytail`):**
  ```bash
  git clone --depth 1 https://github.com/DietrichGebert/ponytail <thư-mục-tạm>/ponytail
  ```
  Nguồn skill: `<thư-mục-tạm>/ponytail/skills/ponytail` → copy thành `<thư-mục-skills-đích>/ponytail`.

Ví dụ lệnh copy an toàn cho từng `<thư-mục-skills-đích>` (với `<tên-skill>` là `karpathy-guidelines` hoặc `ponytail`):

- Windows (PowerShell):
  ```powershell
  Remove-Item -LiteralPath "<thư-mục-skills-đích>\<tên-skill>" -Recurse -Force -ErrorAction SilentlyContinue
  Copy-Item -LiteralPath "<nguồn-skill>" -Destination "<thư-mục-skills-đích>\<tên-skill>" -Recurse
  ```
- macOS / Linux / Git Bash:
  ```bash
  rm -rf "<thư-mục-skills-đích>/<tên-skill>" && cp -R "<nguồn-skill>" "<thư-mục-skills-đích>/<tên-skill>"
  ```

**Lưu ý:** Cài 2 thư viện này dưới dạng thư mục skill độc lập; **không** ghi đè hay nối thêm vào `CLAUDE.md` / `AGENTS.md`. Cách này không cần Node.js và hoạt động đồng nhất trên cả 5 tool (bao gồm Grok Build).

### Nếu chọn 5: ktfmt-format hook (chỉ Claude Code)

Hook luôn cài **Global** vào `~/.claude/` (hoặc thư mục trong biến `CLAUDE_CONFIG_DIR`), kể cả khi Bước 3 chọn Project: file ktfmt nặng và khác nhau theo hệ điều hành nên không commit vào project.

1. Tìm Python 3: chạy `python3 --version`, không được thì `python --version`; dùng lệnh đầu tiên in ra `Python 3.`. Trên Windows, `python3`/`python` có thể chỉ là lối tắt Microsoft Store không in ra phiên bản: coi như không có. Không có Python 3 thì báo người dùng hook cần Python 3 và bỏ qua mục này.
2. Chạy script cài (không có tham số, không hỏi thêm), thay `python`/`python3` bằng lệnh tìm được ở bước 1:
   - Windows (PowerShell / CMD):
     ```powershell
     python "<thư-mục-tạm>\Claude-Common-Skills\hooks\ktfmt-format\install_hook.py"
     ```
   - macOS / Linux / Git Bash:
     ```bash
     python3 "<thư-mục-tạm>/Claude-Common-Skills/hooks/ktfmt-format/install_hook.py"
     ```
3. Mã thoát `0`: đưa người dùng xem các dòng `ktfmt ->`, `hook ->`, `backup ->` script in ra và nhắc **mở phiên Claude Code mới** (hoặc gõ `/hooks`) để hook có hiệu lực. Mã thoát khác `0`: báo nguyên văn dòng `Lỗi:`; script chưa ghi gì vào `settings.json`. Lỗi này không ảnh hưởng các mục khác của Bước 6 và vẫn phải chạy Bước 7.
4. Hook chỉ chạy với file `.kt`/`.kts` thuộc dự án Android/CMP và chỉ format các dòng agent vừa viết trong mỗi lần sửa; không đụng code cũ, thứ tự import hay file của dự án khác. Script đã chép hook ra ngoài `<thư-mục-tạm>` nên Bước 7 xoá thư mục tạm không ảnh hưởng.

### Nếu chọn 6: Android CLI (Google)

1. Chạy `android --version`. Chạy được → báo đã có, chạy `android update` rồi sang bước 3 (để tool mới chọn cũng có skill `android-cli`).
2. Cài theo hệ điều hành:
   - Windows, shell là CMD:
     ```bat
     curl -fsSL https://dl.google.com/android/cli/latest/windows_x86_64/install.cmd -o "%TEMP%\i.cmd" && "%TEMP%\i.cmd"
     ```
     Shell là PowerShell (bọc bằng nháy đơn):
     ```powershell
     cmd /c 'curl -fsSL https://dl.google.com/android/cli/latest/windows_x86_64/install.cmd -o "%TEMP%\i.cmd" && "%TEMP%\i.cmd"'
     ```
   - macOS Apple Silicon: `curl -fsSL https://dl.google.com/android/cli/latest/darwin_arm64/install.sh | bash`
   - macOS Intel: `curl -fsSL https://dl.google.com/android/cli/latest/darwin_x86_64/install.sh | bash`
   - Linux x86-64: `curl -fsSL https://dl.google.com/android/cli/latest/linux_x86_64/install.sh | bash`
   - Linux ARM64: `curl -fsSL https://dl.google.com/android/cli/latest/linux_arm64/install.sh | bash`
3. Chạy `android init` để cài skill `android-cli` (có hướng dẫn `android docs search` / `android docs fetch`). Lệnh `android` chưa có trong `PATH` thì nhắc người dùng mở terminal mới rồi chạy lại.
4. Lỗi (mất mạng, thiếu quyền, chưa có Android SDK…): báo nguyên văn lỗi, không ảnh hưởng các mục khác và vẫn chạy Bước 7. Không tự cài SDK hay tạo AVD.

## Bước 7: Dọn dẹp

Xoá toàn bộ `<thư-mục-tạm>` (bao gồm `Claude-Common-Skills` đã clone ở Bước 1 và các repo thứ 3 đã clone tạm ở Bước 6).

---

## Quy trình kiểm tra (Readiness & Up-to-date)

- **Luôn chạy bằng script** (`check.cmd` / `check.sh`), không tự đoán trạng thái bằng mắt.
- **Không tự ý cài đặt hay cập nhật** khi người dùng chỉ yêu cầu kiểm tra và chưa xác nhận đồng ý.

### Bước K1: Tải repo về thư mục tạm

```bash
git clone --depth 1 https://github.com/minhnguyen2381/Claude-Common-Skills <thư-mục-tạm>/Claude-Common-Skills
```

### Bước K2: Chạy script kiểm tra đúng chế độ

Chọn `-Mode` / `--mode`:
- Người dùng hỏi *dự án đã chạy được bộ Common Skills chưa*: dùng `readiness`.
- Người dùng hỏi *bộ skill đã up-to-date với mới nhất chưa*: dùng `uptodate`.
- Người dùng hỏi cả hai: dùng `all`.

Windows, shell là CMD:

```bat
"<thư-mục-tạm>\Claude-Common-Skills\check.cmd" -Mode <readiness|uptodate|all> -TargetPath "<thư-mục-project>"
```

Windows, shell là PowerShell (bắt buộc có `&` phía trước, không để dấu `\` ở cuối `-TargetPath`):

```powershell
& "<thư-mục-tạm>\Claude-Common-Skills\check.cmd" -Mode <readiness|uptodate|all> -TargetPath "<thư-mục-project>"
```

macOS / Linux / Git Bash:

```bash
bash <thư-mục-tạm>/Claude-Common-Skills/check.sh --mode <readiness|uptodate|all> --target "<thư-mục-project>"
```

### Bước K3: Trình bày báo cáo cho người dùng

Tóm tắt rõ bằng tiếng Việt kết quả script trả về: loại dự án nhận diện được (`Android` / `Jetpack Compose Multiplatform` / `Khác`), trạng thái từng tool ở `Project` và `Global`, phiên bản chuẩn mới nhất, và danh sách cụ thể skill/rule bị thiếu, hỏng hoặc lỗi thời (nếu có).

### Bước K4: Đề xuất cài đặt / cập nhật khi script trả mã thoát `1`

- Nếu đã có bản cài nhưng bị **lỗi thời (`OUTDATED`)** hoặc **cài thiếu/hỏng (`BROKEN`)**: hỏi xác nhận người dùng: *"Bạn có muốn cập nhật/sửa lại ngay bộ Common Skills cho `<các-tool>` ở phạm vi `<global/project>` không?"*. Chỉ khi người dùng đồng ý mới chạy `install.cmd` / `install.sh` (Bước 4) với đúng các tham số đó rồi báo kết quả (Bước 5).
- Nếu chưa cài đặt trên bất kỳ tool nào (`NOT INSTALLED`): hỏi người dùng có muốn cài đặt mới không; nếu đồng ý thì thực hiện từ **Bước 2 → Bước 6** của luồng cài đặt (tái sử dụng `<thư-mục-tạm>` ở Bước K1).

### Bước K5: Dọn dẹp

Xoá toàn bộ `<thư-mục-tạm>` sau khi hoàn tất.
