# Test cho check.ps1 / check.cmd. Cùng 17 case với tests/test-check.sh.
# Chạy: powershell -NoProfile -ExecutionPolicy Bypass -File tests\test-check.ps1
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$Repo = Split-Path -Parent $PSScriptRoot
$InstallPs1 = Join-Path $Repo 'install.ps1'
$CheckPs1 = Join-Path $Repo 'check.ps1'
$CheckCmd = Join-Path $Repo 'check.cmd'
$script:Pass = 0; $script:Fail = 0; $script:Case = ''

function New-TestEnv {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('skill-chk-' + [Guid]::NewGuid().ToString('N'))
    $homeDir = Join-Path $root 'home'
    $proj = Join-Path $root 'proj with space'
    New-Item -ItemType Directory -Force -Path $homeDir, $proj | Out-Null
    [pscustomobject]@{ Root = $root; Home = $homeDir; Proj = $proj; Out = ''; Err = ''; Rc = $null }
}

function Invoke-Script($E, [string]$ScriptPath, [string]$ArgLine, [switch]$UseCmd) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    if ($UseCmd) {
        $psi.FileName = 'cmd.exe'
        $psi.Arguments = "/c `"`"$ScriptPath`" $ArgLine`""
    } else {
        $psi.FileName = 'powershell.exe'
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" $ArgLine"
    }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $psi.WorkingDirectory = $E.Root
    $psi.EnvironmentVariables['USERPROFILE'] = $E.Home
    $p = [Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $p.StandardInput.Close()
    if (-not $p.WaitForExit(20000)) { $p.Kill(); $E.Rc = -1 } else { $E.Rc = $p.ExitCode }
    $E.Out = $outTask.Result; $E.Err = $errTask.Result
}

function Assert-True($E, [string]$Name, [scriptblock]$Check) {
    $ok = $false
    try { $ok = [bool](& $Check) } catch { $ok = $false }
    if ($ok) { $script:Pass++ } else {
        $script:Fail++
        Write-Output "FAIL [$script:Case] $Name"
        Write-Output ("    rc: " + $E.Rc)
        ($E.Out -split "`n" | Select-Object -First 20) | ForEach-Object { Write-Output "    out: $_" }
        ($E.Err -split "`n" | Select-Object -First 5) | ForEach-Object { Write-Output "    err: $_" }
    }
}

# 1. empty_project
$script:Case = 'empty_project'; $E = New-TestEnv
Invoke-Script $E $CheckPs1 "-Mode readiness -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'readiness exit 1' { $E.Rc -eq 1 }
Assert-True $E 'có NOT INSTALLED' { $E.Out.Contains('[NOT INSTALLED]') }
Invoke-Script $E $CheckPs1 "-Mode uptodate -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'uptodate exit 1' { $E.Rc -eq 1 }
Invoke-Script $E $CheckPs1 "-Mode all -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'all exit 1' { $E.Rc -eq 1 }

# 2. detect_android
$script:Case = 'detect_android'; $E = New-TestEnv
[IO.File]::WriteAllText("$($E.Proj)\build.gradle.kts", "plugins { id(`"com.android.application`") }`n", (New-Object Text.UTF8Encoding $false))
Invoke-Script $E $CheckPs1 "-Mode readiness -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'nhận diện Android' { $E.Out.Contains('Loại dự án: Android') }

# 3. detect_cmp
$script:Case = 'detect_cmp'; $E = New-TestEnv
New-Item -ItemType Directory -Force -Path "$($E.Proj)\composeApp\src\commonMain" | Out-Null
[IO.File]::WriteAllText("$($E.Proj)\composeApp\build.gradle.kts", "plugins { kotlin(`"multiplatform`"); id(`"org.jetbrains.compose`") }`n", (New-Object Text.UTF8Encoding $false))
Invoke-Script $E $CheckPs1 "-Mode readiness -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'nhận diện CMP' { $E.Out.Contains('Jetpack Compose Multiplatform') }

# 4. detect_other
$script:Case = 'detect_other'; $E = New-TestEnv
[IO.File]::WriteAllText("$($E.Proj)\package.json", "{}`n", (New-Object Text.UTF8Encoding $false))
Invoke-Script $E $CheckPs1 "-Mode readiness -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'nhận diện Khác và bỏ qua rule' { $E.Out.Contains('Loại dự án: Khác') -and $E.Out.Contains('BỎ QUA') }

# 5. project_install_ready_and_uptodate
$script:Case = 'project_install_ready_and_uptodate'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude,antigravity -Scope project -TargetPath `"$($E.Proj)`""
Invoke-Script $E $CheckPs1 "-Mode all -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'báo READY project' { $E.Out.Contains('[READY]') -and $E.Out.Contains('project (đủ 22 skill + rule)') }
Assert-True $E 'báo UP-TO-DATE' { $E.Out.Contains('[UP-TO-DATE]') -and $E.Out.Contains('MỚI NHẤT') }

# 6. global_only_makes_project_ready
$script:Case = 'global_only_makes_project_ready'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 '-Tools codex -Scope global'
Invoke-Script $E $CheckPs1 "-Mode all -Tools codex -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'báo READY global' { $E.Out.Contains('[READY]') -and $E.Out.Contains('global (đủ 22 skill + rule)') }
Assert-True $E 'báo UP-TO-DATE' { $E.Out.Contains('[UP-TO-DATE]') }

# 7. crlf_vs_lf_still_uptodate
$script:Case = 'crlf_vs_lf_still_uptodate'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
$skillFile = "$($E.Proj)\.agents\skills\android-code-review\SKILL.md"
$rawSkill = [IO.File]::ReadAllText($skillFile).Replace("`r`n", "`n").Replace("`n", "`r`n")
[IO.File]::WriteAllText($skillFile, $rawSkill, (New-Object Text.UTF8Encoding $true))
$agentsFile = "$($E.Proj)\AGENTS.md"
$rawAgents = [IO.File]::ReadAllText($agentsFile).Replace("`r`n", "`n").Replace("`n", "`r`n")
[IO.File]::WriteAllText($agentsFile, $rawAgents, (New-Object Text.UTF8Encoding $false))
Invoke-Script $E $CheckPs1 "-Mode uptodate -Tools codex -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'CRLF vẫn UP-TO-DATE (exit 0)' { $E.Rc -eq 0 }

# 8. outdated_skill_detected
$script:Case = 'outdated_skill_detected'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
[IO.File]::AppendAllText("$($E.Proj)\.claude\skills\android-code-review\SKILL.md", "`n<!-- modified -->`n", (New-Object Text.UTF8Encoding $false))
Remove-Item -LiteralPath "$($E.Proj)\.claude\skills\android-coding-style\base-kit.md" -Force
Invoke-Script $E $CheckPs1 "-Mode uptodate -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 1' { $E.Rc -eq 1 }
Assert-True $E 'báo OUTDATED đúng 2 skill lệch' { $E.Out.Contains('[OUTDATED]') -and $E.Out.Contains('lệch android-code-review') -and $E.Out.Contains('lệch android-coding-style') }

# 9. outdated_rule_detected
$script:Case = 'outdated_rule_detected'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
$af = "$($E.Proj)\AGENTS.md"
$txt = [IO.File]::ReadAllText($af).Replace('Android & Compose Multiplatform', 'Legacy Only')
[IO.File]::WriteAllText($af, $txt, (New-Object Text.UTF8Encoding $false))
Invoke-Script $E $CheckPs1 "-Mode uptodate -Tools codex -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 1' { $E.Rc -eq 1 }
Assert-True $E 'báo lệch nội dung rule' { $E.Out.Contains('[OUTDATED]') -and $E.Out.Contains('lệch nội dung rule') }

# 10. broken_install_missing_skill_or_rule
$script:Case = 'broken_install_missing_skill_or_rule'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
Remove-Item -LiteralPath "$($E.Proj)\.agents\skills\android-code-review" -Recurse -Force
Invoke-Script $E $CheckPs1 "-Mode readiness -Tools codex -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 1 khi thiếu skill' { $E.Rc -eq 1 }
Assert-True $E 'báo BROKEN' { $E.Out.Contains('[BROKEN]') -and $E.Out.Contains('android-code-review') }

# 11. bad_args
$script:Case = 'bad_args'; $E = New-TestEnv
Invoke-Script $E $CheckPs1 "-Mode invalid -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'mode sai -> exit 2' { $E.Rc -eq 2 }
Invoke-Script $E $CheckPs1 "-Mode all -TargetPath `"$($E.Proj)\not-exists`" -NoFetch"
Assert-True $E 'target không tồn tại -> exit 2' { $E.Rc -eq 2 }
Invoke-Script $E $CheckCmd "-Mode readiness -TargetPath `"$($E.Proj)\`" -NoFetch" -UseCmd
Assert-True $E 'trailing backslash cmd -> exit 2' { $E.Rc -eq 2 }

# 12. claude_agents_ok
$script:Case = 'claude_agents_ok'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Invoke-Script $E $CheckPs1 "-Mode all -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 0' { $E.Rc -eq 0 }

# 13. claude_missing_agent
$script:Case = 'claude_missing_agent'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
Remove-Item -LiteralPath "$($E.Proj)\.claude\agents\skill-editor.md" -Force
Invoke-Script $E $CheckPs1 "-Mode readiness -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'readiness exit 1' { $E.Rc -eq 1 }
Assert-True $E 'nêu agent thiếu' { $E.Out.Contains('thiếu agent (skill-editor)') }

# 14. claude_agent_outdated
$script:Case = 'claude_agent_outdated'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
[IO.File]::AppendAllText("$($E.Proj)\.claude\agents\skill-analyst.md", "x`n")
Invoke-Script $E $CheckPs1 "-Mode uptodate -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'uptodate exit 1' { $E.Rc -eq 1 }
Assert-True $E 'nêu lệch agent' { $E.Out.Contains('lệch agent skill-analyst') }

# 15. codex_ignores_agents
$script:Case = 'codex_ignores_agents'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools codex -Scope project -TargetPath `"$($E.Proj)`""
Invoke-Script $E $CheckPs1 "-Mode all -Tools codex -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'codex không cần agent' { $E.Rc -eq 0 }

# 16. canon_without_agents: check chạy từ bản sao repo (không .git) đã bỏ agents\
$script:Case = 'canon_without_agents'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
$copy = Join-Path $E.Root 'repo-copy'
New-Item -ItemType Directory -Force -Path $copy | Out-Null
Copy-Item -LiteralPath (Join-Path $Repo 'skills'), (Join-Path $Repo 'rules'), $CheckPs1 -Destination $copy -Recurse
Invoke-Script $E (Join-Path $copy 'check.ps1') "-Mode all -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'không lỗi thời vì agent' { $E.Rc -eq 0 }

# 17. unrelated_same_name_skill: skill trùng tên của người dùng không phải là bản cài dở
$script:Case = 'unrelated_same_name_skill'; $E = New-TestEnv
Invoke-Script $E $InstallPs1 "-Tools claude -Scope project -TargetPath `"$($E.Proj)`""
New-Item -ItemType Directory -Force -Path "$($E.Home)\.claude\skills\docx" | Out-Null
[IO.File]::WriteAllText("$($E.Home)\.claude\skills\docx\SKILL.md", 'mine')
Invoke-Script $E $CheckPs1 "-Mode all -Tools claude -TargetPath `"$($E.Proj)`" -NoFetch"
Assert-True $E 'exit 0' { $E.Rc -eq 0 }
Assert-True $E 'không báo BROKEN' { -not $E.Out.Contains('[BROKEN]') }

Write-Output "PASS=$script:Pass FAIL=$script:Fail"
if ($script:Fail -gt 0) { exit 1 } else { exit 0 }
