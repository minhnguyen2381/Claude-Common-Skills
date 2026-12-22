# Test cho install.ps1 / install.cmd. Cùng 13 case với tests/test-install.sh.
# Mỗi case chạy installer trong một process con, USERPROFILE trỏ vào thư mục tạm.
# Chạy: powershell -NoProfile -ExecutionPolicy Bypass -File tests\test-install.ps1
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$Repo = Split-Path -Parent $PSScriptRoot
$Ps1 = Join-Path $Repo 'install.ps1'
$Cmd = Join-Path $Repo 'install.cmd'
$Begin = '<!-- BEGIN common-skills (managed by Claude-Common-Skills installer) -->'
$script:Pass = 0; $script:Fail = 0; $script:Case = ''

function New-TestEnv {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('skill-' + [Guid]::NewGuid().ToString('N'))
    $homeDir = Join-Path $root 'home'
    $proj = Join-Path $root 'proj with space'
    New-Item -ItemType Directory -Force -Path $homeDir, $proj | Out-Null
    [pscustomobject]@{ Root = $root; Home = $homeDir; Proj = $proj; Out = ''; Err = ''; Rc = $null }
}

# Chạy installer. $Stdin = $null nghĩa là đóng stdin ngay (không có TTY).
function Invoke-Installer($E, [string]$ArgLine, [string]$Stdin = $null, [string]$Cwd = $null, [switch]$UseCmd, [switch]$AssumeTty) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    if ($UseCmd) {
        $psi.FileName = 'cmd.exe'
        $psi.Arguments = "/c `"`"$Cmd`" $ArgLine`""
    } else {
        $psi.FileName = 'powershell.exe'
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$Ps1`" $ArgLine"
    }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $psi.WorkingDirectory = $(if ($Cwd) { $Cwd } else { $E.Root })
    $psi.EnvironmentVariables['USERPROFILE'] = $E.Home
    if ($AssumeTty) { $psi.EnvironmentVariables['SKILLS_ASSUME_TTY'] = '1' } else { $psi.EnvironmentVariables.Remove('SKILLS_ASSUME_TTY') }
    $p = [Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    if ($Stdin) { $p.StandardInput.Write($Stdin) }
    $p.StandardInput.Close()
    if (-not $p.WaitForExit(15000)) { $p.Kill(); $E.Rc = -1 } else { $E.Rc = $p.ExitCode }
    $E.Out = $outTask.Result; $E.Err = $errTask.Result
}

function Assert-True($E, [string]$Name, [scriptblock]$Check) {
    $ok = $false
    try { $ok = [bool](& $Check) } catch { $ok = $false }
    if ($ok) { $script:Pass++ } else {
        $script:Fail++
        Write-Output "FAIL [$script:Case] $Name"
        Write-Output ("    rc: " + $E.Rc)
        ($E.Out -split "`n" | Select-Object -First 15) | ForEach-Object { Write-Output "    out: $_" }
        ($E.Err -split "`n" | Select-Object -First 5) | ForEach-Object { Write-Output "    err: $_" }
    }
}

function Get-SkillCount([string]$Dir) {
    if (-not (Test-Path -LiteralPath $Dir)) { return 0 }
    @(Get-ChildItem -LiteralPath $Dir -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') }).Count
}
function Get-BlockCount([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return 0 }
    [regex]::Matches([IO.File]::ReadAllText($File), 'BEGIN common-skills').Count
}
function Test-EmptyDir([string]$Dir) { @(Get-ChildItem -LiteralPath $Dir -Force).Count -eq 0 }

$script:Case = 'project_all_twice'; $E = New-TestEnv
Invoke-Installer $E "-Tools all -Scope project -TargetPath `"$($E.Proj)`""
Invoke-Installer $E "-Tools all -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E '.claude/skills có 22' { (Get-SkillCount "$($E.Proj)\.claude\skills") -eq 22 }
Assert-True $E '.agents/skills có 22' { (Get-SkillCount "$($E.Proj)\.agents\skills") -eq 22 }
Assert-True $E '.grok/skills có 22' { (Get-SkillCount "$($E.Proj)\.grok\skills") -eq 22 }
Assert-True $E 'AGENTS.md 1 khối' { (Get-BlockCount "$($E.Proj)\AGENTS.md") -eq 1 }
Assert-True $E 'CLAUDE.md 1 khối' { (Get-BlockCount "$($E.Proj)\CLAUDE.md") -eq 1 }
Assert-True $E 'lần hai không xoá skill vừa cài' { -not $E.Out.Contains('removed ->') }
Assert-True $E 'có nội dung rule' { $t = [IO.File]::ReadAllText("$($E.Proj)\AGENTS.md"); $t.Contains('BẮT BUỘC: android-coding-style') }

$script:Case = 'keeps_user_content'; $E = New-TestEnv
[IO.File]::WriteAllText("$($E.Proj)\CLAUDE.md", "# Mine`r`nkeep me", (New-Object Text.UTF8Encoding $false))
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
$text = [IO.File]::ReadAllText("$($E.Proj)\CLAUDE.md")
Assert-True $E 'giữ nội dung + 1 dòng trống + khối' { $text.StartsWith("# Mine`r`nkeep me`r`n`r`n$Begin") }
Assert-True $E 'mọi dòng đều CRLF' { ([regex]::Matches($text, "`n").Count) -eq ([regex]::Matches($text, "`r`n").Count) }

$script:Case = 'bom_existing_block'; $E = New-TestEnv
[IO.File]::WriteAllText("$($E.Proj)\AGENTS.md", "# Doc`n$Begin`nold`n<!-- END common-skills -->`nafter`n", (New-Object Text.UTF8Encoding $true))
Invoke-Installer $E "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
$file = "$($E.Proj)\AGENTS.md"
Assert-True $E '1 khối' { (Get-BlockCount $file) -eq 1 }
Assert-True $E 'nội dung cũ trong khối bị thay' { -not ([IO.File]::ReadAllLines($file) -contains 'old') }
Assert-True $E 'có rule mới' { [IO.File]::ReadAllText($file).Contains('BẮT BUỘC') }
Assert-True $E 'giữ phần trước và sau khối' { $l = [IO.File]::ReadAllLines($file); ($l -contains '# Doc') -and ($l -contains 'after') }
Assert-True $E 'không còn BOM' { $b = [IO.File]::ReadAllBytes($file); -not ($b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) }

$script:Case = 'old_names_removed'; $E = New-TestEnv
New-Item -ItemType Directory -Force -Path "$($E.Proj)\.claude\skills\kotlin-naming-kdoc", "$($E.Proj)\.claude\skills\my-skill" | Out-Null
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'xoá thư mục tên cũ' { -not (Test-Path -LiteralPath "$($E.Proj)\.claude\skills\kotlin-naming-kdoc") }
Assert-True $E 'giữ skill khác' { Test-Path -LiteralPath "$($E.Proj)\.claude\skills\my-skill" }
Assert-True $E 'báo removed' { $E.Out.Contains('removed ->') }

$script:Case = 'global_claude_cursor'; $E = New-TestEnv
Invoke-Installer $E '-Tools claude,cursor -Scope global'
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E '~/.claude/skills có coding-style' { Test-Path -LiteralPath "$($E.Home)\.claude\skills\android-coding-style\SKILL.md" }
Assert-True $E '~/.claude/CLAUDE.md 1 khối' { (Get-BlockCount "$($E.Home)\.claude\CLAUDE.md") -eq 1 }
Assert-True $E '~/.cursor/skills có 22' { (Get-SkillCount "$($E.Home)\.cursor\skills") -eq 22 }
Assert-True $E 'nhắc dán vào User Rules' { $E.Out.Contains('User Rules') }
Assert-True $E 'không đụng ~/.codex' { -not (Test-Path -LiteralPath "$($E.Home)\.codex") }
Assert-True $E 'không đụng project' { Test-EmptyDir $E.Proj }

$script:Case = 'dedupe'; $E = New-TestEnv
Invoke-Installer $E "-Tools codex,antigravity,cursor,codex -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'chỉ .agents/skills' { ((Get-SkillCount "$($E.Proj)\.agents\skills") -eq 22) -and -not (Test-Path "$($E.Proj)\.claude") -and -not (Test-Path "$($E.Proj)\.grok") }
Assert-True $E 'AGENTS.md 1 khối' { (Get-BlockCount "$($E.Proj)\AGENTS.md") -eq 1 }
Assert-True $E 'không có CLAUDE.md' { -not (Test-Path -LiteralPath "$($E.Proj)\CLAUDE.md") }

# Qua install.cmd (đường agent dùng trên Windows), có dấu phẩy trong -Tools.
$script:Case = 'other_cwd'; $E = New-TestEnv
Invoke-Installer $E '-Tools claude,grok -Scope project' -Cwd $E.Proj -UseCmd
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'cài vào cwd' { ((Get-SkillCount "$($E.Proj)\.claude\skills") -eq 22) -and ((Get-SkillCount "$($E.Proj)\.grok\skills") -eq 22) }

$script:Case = 'dry_run'; $E = New-TestEnv
Invoke-Installer $E "-Tools all -Scope project -TargetPath `"$($E.Proj)`" -DryRun"
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'không ghi gì' { Test-EmptyDir $E.Proj }
Assert-True $E 'in [dry-run]' { $E.Out.Contains('[dry-run]') }

$script:Case = 'bad_tool'; $E = New-TestEnv
Invoke-Installer $E "-Tools claud -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 2' { $E.Rc -eq 2 }
Assert-True $E 'không ghi gì' { Test-EmptyDir $E.Proj }

$script:Case = 'no_tty_missing_flags'; $E = New-TestEnv
Invoke-Installer $E ''
Assert-True $E 'exit 2 (không treo)' { $E.Rc -eq 2 }
Assert-True $E 'in lệnh mẫu có -Tools' { $E.Err.Contains('-Tools') }

$script:Case = 'menu'; $E = New-TestEnv
Invoke-Installer $E '' -Stdin "1`n3`n`n2`n`n" -Cwd $E.Proj -AssumeTty
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'cài claude + antigravity' { (Test-Path "$($E.Proj)\.claude\skills") -and (Test-Path "$($E.Proj)\.agents\skills") }
Assert-True $E 'không cài grok' { -not (Test-Path "$($E.Proj)\.grok") }
Assert-True $E 'menu hiện [x]' { $E.Out.Contains('[x]') }

$script:Case = 'menu_empty_then_pick'; $E = New-TestEnv
Invoke-Installer $E '' -Stdin "`n1`n`n2`n`n" -Cwd $E.Proj -AssumeTty
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'báo chưa chọn tool' { $E.Out.Contains('Chưa chọn tool') }
Assert-True $E 'cài claude' { Test-Path "$($E.Proj)\.claude\skills" }

$script:Case = 'menu_eof'; $E = New-TestEnv
Invoke-Installer $E '' -Stdin "1`n" -Cwd $E.Proj -AssumeTty
Assert-True $E 'exit 2 (không lặp vô hạn)' { $E.Rc -eq 2 }
Assert-True $E 'không ghi gì' { Test-EmptyDir $E.Proj }

$script:Case = 'missing_end_marker'; $E = New-TestEnv
$file = "$($E.Proj)\AGENTS.md"
[IO.File]::WriteAllText($file, "# Mine`n$Begin`nold rule`n`n## My notes`nkeep these`n", (New-Object Text.UTF8Encoding $false))
$orig = [IO.File]::ReadAllBytes($file)
Invoke-Installer $E "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 2' { $E.Rc -eq 2 }
Assert-True $E 'file giữ nguyên' { [Convert]::ToBase64String([IO.File]::ReadAllBytes($file)) -eq [Convert]::ToBase64String($orig) }
Assert-True $E 'chưa cài skill' { -not (Test-Path -LiteralPath "$($E.Proj)\.agents") }
Assert-True $E 'báo thiếu END' { $E.Err.Contains('END') }

$script:Case = 'inline_marker_mention'; $E = New-TestEnv
$file = "$($E.Proj)\AGENTS.md"
$line = 'Note: the block between `<!-- BEGIN common-skills ... -->` and `<!-- END common-skills -->` is managed.'
[IO.File]::WriteAllText($file, "$line`n", (New-Object Text.UTF8Encoding $false))
Invoke-Installer $E "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'giữ nguyên câu của người dùng' { [IO.File]::ReadAllLines($file) -contains $line }
Assert-True $E 'đúng 1 khối (dòng BEGIN)' { @([IO.File]::ReadAllLines($file) | Where-Object { $_.StartsWith('<!-- BEGIN common-skills') }).Count -eq 1 }

# File ANSI (cp1258): "Ghi chú" với byte 0xFA, không phải UTF-8 hợp lệ.
$script:Case = 'ansi_file'; $E = New-TestEnv
$file = "$($E.Proj)\CLAUDE.md"
$orig = [byte[]](0x47, 0x68, 0x69, 0x20, 0x63, 0x68, 0xFA, 0x0D, 0x0A)
[IO.File]::WriteAllBytes($file, $orig)
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 2' { $E.Rc -eq 2 }
Assert-True $E 'file giữ nguyên' { [Convert]::ToBase64String([IO.File]::ReadAllBytes($file)) -eq [Convert]::ToBase64String($orig) }
Assert-True $E 'chưa cài skill' { -not (Test-Path -LiteralPath "$($E.Proj)\.claude") }

$script:Case = 'utf16_file'; $E = New-TestEnv
$file = "$($E.Proj)\AGENTS.md"
[IO.File]::WriteAllText($file, "# Mine`r`n", [Text.Encoding]::Unicode)
$orig = [IO.File]::ReadAllBytes($file)
Invoke-Installer $E "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'exit 2' { $E.Rc -eq 2 }
Assert-True $E 'file giữ nguyên' { [Convert]::ToBase64String([IO.File]::ReadAllBytes($file)) -eq [Convert]::ToBase64String($orig) }

# Dấu \ ở cuối đường dẫn làm hỏng cách Windows tách tham số: phải thoát mã 2, không ghi gì.
$script:Case = 'trailing_backslash_cmd'; $E = New-TestEnv
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)\`" -DryRun" -UseCmd
Assert-True $E 'exit 2' { $E.Rc -eq 2 }
Assert-True $E 'không ghi gì' { Test-EmptyDir $E.Proj }
Assert-True $E 'báo lỗi tiếng Việt về dấu \' { $E.Err.Contains('Lỗi:') }

$script:Case = 'agents_project_claude'; $E = New-TestEnv
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'có 3 agent' { @(Get-ChildItem -LiteralPath (Join-Path $E.Proj '.claude\agents') -Filter 'skill-*.md').Count -eq 3 }
Assert-True $E 'báo agents ->' { $E.Out.Contains('agents  -> ' + (Join-Path $E.Proj '.claude\agents')) }

$script:Case = 'agents_global_claude'; $E = New-TestEnv
Invoke-Installer $E "-Tools claude -Scope global"
Assert-True $E 'global có 3 agent' { @(Get-ChildItem -LiteralPath (Join-Path $E.Home '.claude\agents') -Filter 'skill-*.md').Count -eq 3 }

$script:Case = 'no_agents_without_claude'; $E = New-TestEnv
Invoke-Installer $E "-Tools codex,cursor -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'không tạo .claude\agents' { -not (Test-Path -LiteralPath (Join-Path $E.Proj '.claude\agents')) }

$script:Case = 'keeps_other_agents'; $E = New-TestEnv
$agentDir = Join-Path $E.Proj '.claude\agents'; New-Item -ItemType Directory -Force -Path $agentDir | Out-Null
[IO.File]::WriteAllText((Join-Path $agentDir 'my-agent.md'), 'mine'); [IO.File]::WriteAllText((Join-Path $agentDir 'skill-worker.md'), 'old'); [IO.File]::WriteAllText((Join-Path $agentDir 'worker.md'), 'mine')
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'giữ agent khác' { [IO.File]::ReadAllText((Join-Path $agentDir 'my-agent.md')) -eq 'mine' }
Assert-True $E 'giữ worker.md của người dùng' { [IO.File]::ReadAllText((Join-Path $agentDir 'worker.md')) -eq 'mine' }
Assert-True $E 'chép đè skill-worker' { [IO.File]::ReadAllText((Join-Path $agentDir 'skill-worker.md')) -match '(?m)^model: haiku' }

$script:Case = 'agents_dry_run'; $E = New-TestEnv
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`" -DryRun"
Assert-True $E 'dry-run không ghi' { -not (Test-Path -LiteralPath (Join-Path $E.Proj '.claude\agents')) }
Assert-True $E 'dry-run có báo' { $E.Out.Contains('[dry-run] agents  ->') }

$script:Case = 'same_name_skill_reported'; $E = New-TestEnv
$docx = Join-Path $E.Proj '.claude\skills\docx'; New-Item -ItemType Directory -Force -Path $docx | Out-Null
[IO.File]::WriteAllText((Join-Path $docx 'SKILL.md'), 'mine')
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`" -DryRun"
Assert-True $E 'dry-run báo skill sẽ bị thay' { $E.Out.Contains("[dry-run] replaced -> $docx") }
Assert-True $E 'dry-run không đụng skill' { [IO.File]::ReadAllText((Join-Path $docx 'SKILL.md')) -eq 'mine' }
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'báo đúng 1 skill bị thay' { [regex]::Matches($E.Out, 'replaced ->').Count -eq 1 }
New-Item -ItemType Directory -Force -Path (Join-Path $docx '__pycache__') | Out-Null
[IO.File]::WriteAllText((Join-Path $docx '__pycache__\a.pyc'), 'x')
Invoke-Installer $E "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Assert-True $E 'cài lại bản giống hệt thì không báo' { $E.Rc -eq 0 -and -not $E.Out.Contains('replaced ->') }

Write-Output "PASS=$script:Pass FAIL=$script:Fail"
if ($script:Fail -gt 0) { exit 1 } else { exit 0 }
