<#
Kiểm tra trạng thái cài đặt & cập nhật của Common Skills cho Claude Code, Codex, Antigravity, Cursor, Grok Build.

Chạy mặc định (readiness + uptodate): .\check.cmd
Kiểm tra dự án:                     .\check.cmd -Mode readiness -TargetPath "D:\duong\dan\project"
Kiểm tra up-to-date:                .\check.cmd -Mode uptodate

Tham số:
  -Mode        readiness | uptodate | all (mặc định: all)
  -TargetPath  thư mục gốc project cần kiểm tra (mặc định: thư mục hiện tại)
  -Tools       claude,codex,antigravity,cursor,grok | all (mặc định: all)
  -NoFetch     bỏ qua git fetch origin, chỉ đối chiếu với bản nguồn cục bộ
  -Help        in hướng dẫn sử dụng

Mã thoát:
  0 = đạt (readiness sẵn sàng và/hoặc bản đã cài khớp bản mới nhất)
  1 = chưa cài, cài thiếu/hỏng, hoặc đã lỗi thời
  2 = sai hoặc thiếu tham số
File này phải lưu UTF-8 có BOM để Windows PowerShell 5.1 đọc đúng tiếng Việt.
#>
[CmdletBinding()]
param(
    [string]$Mode = 'all',
    [string]$TargetPath = '',
    [string]$Tools = 'all',
    [switch]$NoFetch,
    [switch]$Help
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

if ($Help) {
    Write-Output 'Cách dùng: .\check.cmd [-Mode readiness|uptodate|all] [-TargetPath "<thư-mục-project>"] [-Tools claude,codex,antigravity,cursor,grok|all] [-NoFetch]'
    exit 0
}

$SkillsSrc = Join-Path $PSScriptRoot 'skills'
$RuleSrc = Join-Path $PSScriptRoot 'rules\android-rule.md'
$BeginPrefix = '<!-- BEGIN common-skills'
$EndMark = '<!-- END common-skills -->'
$Utf8NoBom = New-Object Text.UTF8Encoding $false
$Utf8Strict = New-Object Text.UTF8Encoding($false, $true)

$ToolKeys = @('claude', 'codex', 'antigravity', 'cursor', 'grok')
$ToolNames = @{
    claude      = 'Claude Code'
    codex       = 'Codex'
    antigravity = 'Antigravity'
    cursor      = 'Cursor'
    grok        = 'Grok Build'
}
$OldNames = @('kotlin-naming-kdoc')

function Write-Line([string]$Text) { [Console]::Out.WriteLine($Text) }

function Exit-UsageError([string]$Message) {
    [Console]::Error.WriteLine("Lỗi: $Message")
    [Console]::Error.WriteLine('Ví dụ: .\check.cmd -Mode all -TargetPath "D:\duong\dan\project"')
    exit 2
}

function Resolve-ToolList([string]$Value) {
    $result = New-Object Collections.Generic.List[string]
    foreach ($raw in $Value.Split(',')) {
        $item = $raw.Trim().ToLowerInvariant()
        if ($item -eq '') { continue }
        $candidates = if ($item -eq 'all') { $ToolKeys } elseif ($ToolKeys -contains $item) { @($item) } else {
            Exit-UsageError "tool không hợp lệ: $item (chọn trong: $($ToolKeys -join ' '), all)"
        }
        foreach ($key in $candidates) { if (-not $result.Contains($key)) { $result.Add($key) } }
    }
    if ($result.Count -eq 0) { Exit-UsageError 'chưa chọn tool nào' }
    , $result.ToArray()
}

function Get-SkillsDir([string]$Key, [string]$Scope) {
    if ($Scope -eq 'project') {
        $sub = @{ claude = '.claude\skills'; codex = '.agents\skills'; antigravity = '.agents\skills'; cursor = '.agents\skills'; grok = '.grok\skills' }[$Key]
        return Join-Path $script:TargetPath $sub
    }
    $sub = @{ claude = '.claude\skills'; codex = '.agents\skills'; antigravity = '.gemini\config\skills'; cursor = '.cursor\skills'; grok = '.grok\skills' }[$Key]
    Join-Path $env:USERPROFILE $sub
}

function Get-RuleFile([string]$Key, [string]$Scope) {
    if ($Scope -eq 'project') {
        $name = if ($Key -eq 'claude') { 'CLAUDE.md' } else { 'AGENTS.md' }
        return Join-Path $script:TargetPath $name
    }
    $sub = @{ claude = '.claude\CLAUDE.md'; codex = '.codex\AGENTS.md'; antigravity = '.gemini\AGENTS.md'; cursor = ''; grok = '.grok\AGENTS.md' }[$Key]
    if ($sub -eq '') { return '' }
    Join-Path $env:USERPROFILE $sub
}

function Find-Markers([string]$Text) {
    $begin = [regex]::Match($Text, '(?m)^' + [regex]::Escape($BeginPrefix) + '[^\n]*')
    $end = $null
    if ($begin.Success) {
        $end = ([regex]'(?m)^<!-- END common-skills -->\r?$').Match($Text, $begin.Index + $begin.Length)
    }
    @{ Begin = $begin; End = $end }
}

function Read-Utf8TextSafe([string]$File) {
    $bytes = [IO.File]::ReadAllBytes($File)
    $offset = 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $offset = 3 }
    try { $text = $Utf8Strict.GetString($bytes, $offset, $bytes.Length - $offset) } catch { return $null }
    if ($null -eq $text -or $text.Contains([string][char]0)) { return $null }
    $text
}

function Detect-ProjectType([string]$Root) {
    $hasComposeAppCommon = Test-Path -LiteralPath (Join-Path $Root 'composeApp\src\commonMain') -PathType Container
    $hasManifest = $false
    $hasKmp = $false
    $hasCompose = $false
    $hasAndroidPlugin = $false

    $queue = New-Object Collections.Generic.Queue[object]
    $queue.Enqueue(@{ Path = $Root; Depth = 0 })
    while ($queue.Count -gt 0) {
        $cur = $queue.Dequeue()
        $dir = $cur.Path
        $depth = $cur.Depth

        $entries = @()
        try { $entries = Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue } catch { $entries = @() }
        foreach ($entry in $entries) {
            if ($entry.PSIsContainer) {
                if ($depth -lt 3 -and $entry.Name -notin @('.git', 'build', '.gradle', 'node_modules', '.idea')) {
                    $queue.Enqueue(@{ Path = $entry.FullName; Depth = $depth + 1 })
                }
                continue
            }
            if ($entry.Name -eq 'AndroidManifest.xml') {
                $hasManifest = $true
            } elseif ($entry.Name -in @('build.gradle', 'build.gradle.kts', 'settings.gradle', 'settings.gradle.kts', 'libs.versions.toml')) {
                $content = ''
                try { $content = [IO.File]::ReadAllText($entry.FullName) } catch { $content = '' }
                if ($content -match 'kotlin\("multiplatform"\)|kotlin-multiplatform|org\.jetbrains\.kotlin\.multiplatform') { $hasKmp = $true }
                if ($content -match 'org\.jetbrains\.compose|composeMultiplatform|jetbrainsCompose|compose-multiplatform') { $hasCompose = $true }
                if ($content -match 'com\.android\.application|com\.android\.library|androidApplication|androidLibrary') { $hasAndroidPlugin = $true }
            }
        }
    }

    if ($hasComposeAppCommon -or ($hasKmp -and $hasCompose)) { return 'cmp' }
    if ($hasManifest -or $hasAndroidPlugin) { return 'android' }
    'other'
}

# Tên file skill-*.md trong agents/ của repo cục bộ (rỗng nếu không có thư mục).
function Get-ExpectedAgents {
    $dir = Join-Path $PSScriptRoot 'agents'
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return @() }
    @(Get-ChildItem -LiteralPath $dir -Filter 'skill-*.md' -File | Sort-Object Name | ForEach-Object { $_.Name })
}

function Inspect-ScopeTool([string]$ToolKey, [string]$Scope, [string[]]$ExpectedSkills) {
    $skillsDir = Get-SkillsDir $ToolKey $Scope
    $ruleFile = Get-RuleFile $ToolKey $Scope

    $present = New-Object Collections.Generic.List[string]
    $missing = New-Object Collections.Generic.List[string]
    $leftoverOld = New-Object Collections.Generic.List[string]

    if (Test-Path -LiteralPath $skillsDir -PathType Container) {
        foreach ($sk in $ExpectedSkills) {
            $skillMd = Join-Path (Join-Path $skillsDir $sk) 'SKILL.md'
            if ((Test-Path -LiteralPath $skillMd -PathType Leaf) -and ((Get-Item -LiteralPath $skillMd).Length -gt 0)) {
                $present.Add($sk)
            } else {
                $missing.Add($sk)
            }
        }
        foreach ($old in $OldNames) {
            if (Test-Path -LiteralPath (Join-Path $skillsDir $old) -PathType Container) {
                $leftoverOld.Add($old)
            }
        }
    } else {
        foreach ($sk in $ExpectedSkills) { $missing.Add($sk) }
    }

    # Tên như docx, pdf dễ trùng skill riêng của người dùng: không có skill android-* nào thì coi như chưa cài bộ này.
    $ownCount = @($present | Where-Object { $_ -like 'android-*' }).Count
    $skillsState = if ($ownCount -eq 0 -and $leftoverOld.Count -eq 0) {
        'none'
    } elseif ($present.Count -eq $ExpectedSkills.Count -and $leftoverOld.Count -eq 0) {
        'ok'
    } else {
        'incomplete'
    }

    $ruleState = 'none'
    $ruleInner = $null
    if ($ToolKey -eq 'cursor' -and $Scope -eq 'global') {
        $ruleState = 'manual_cursor'
    } elseif (Test-Path -LiteralPath $ruleFile -PathType Leaf) {
        $txt = Read-Utf8TextSafe $ruleFile
        if ($null -eq $txt) {
            $ruleState = 'broken_encoding'
        } else {
            $m = Find-Markers $txt
            if (-not $m.Begin.Success) {
                $ruleState = 'none'
            } elseif (-not $m.End.Success) {
                $ruleState = 'broken_marker'
            } else {
                $ruleState = 'ok'
                $afterBegin = $m.Begin.Index + $m.Begin.Length
                $rawBetween = $txt.Substring($afterBegin, $m.End.Index - $afterBegin)
                $rawBetween = $rawBetween.Replace("`r`n", "`n").TrimStart("`n")
                $ruleInner = $rawBetween
            }
        }
    }

    $sharedAgentsRuleOwnedElsewhere = $false
    if ($Scope -eq 'project' -and $ToolKey -ne 'claude' -and $skillsState -eq 'none' -and $ruleState -eq 'ok') {
        if ((Test-Path -LiteralPath (Join-Path $script:TargetPath '.agents\skills') -PathType Container) -or
            (Test-Path -LiteralPath (Join-Path $script:TargetPath '.grok\skills') -PathType Container)) {
            $sharedAgentsRuleOwnedElsewhere = $true
        }
    }

    $reasons = New-Object Collections.Generic.List[string]
    if ($skillsState -eq 'incomplete') {
        if ($missing.Count -gt 0) { $reasons.Add("thiếu $($missing.Count)/$($ExpectedSkills.Count) skill ($($missing -join ', '))") }
        if ($leftoverOld.Count -gt 0) { $reasons.Add("còn skill tên cũ ($($leftoverOld -join ', '))") }
    }
    if ($ruleState -eq 'broken_encoding') {
        $reasons.Add("file rule không phải UTF-8 ($ruleFile)")
    } elseif ($ruleState -eq 'broken_marker') {
        $reasons.Add("thiếu <!-- END common-skills --> trong $ruleFile")
    } elseif ($skillsState -ne 'none' -and $ruleState -eq 'none') {
        $reasons.Add("thiếu khối rule common-skills trong $ruleFile")
    } elseif ($skillsState -eq 'none' -and $ruleState -eq 'ok' -and -not $sharedAgentsRuleOwnedElsewhere) {
        $reasons.Add("có khối rule trong $ruleFile nhưng chưa có thư mục skills")
    }

    # Subagent chỉ áp dụng cho Claude Code; skillsState=none thì bỏ qua (chưa cài khác với hỏng).
    $agentsDir = ''
    $missingAgents = @()
    if ($ToolKey -eq 'claude') {
        $agentsDir = Join-Path (Split-Path $skillsDir) 'agents'
        if ($skillsState -eq 'ok') {
            $missingAgents = @(Get-ExpectedAgents | Where-Object {
                $f = Join-Path $agentsDir $_
                -not ((Test-Path -LiteralPath $f -PathType Leaf) -and ((Get-Item -LiteralPath $f).Length -gt 0))
            } | ForEach-Object { $_ -replace '\.md$', '' })
            if ($missingAgents.Count -gt 0) { $reasons.Add("thiếu agent ($($missingAgents -join ', '))") }
        }
    }

    $status = if ($skillsState -eq 'ok' -and $missingAgents.Count -eq 0 -and ($ruleState -eq 'ok' -or $ruleState -eq 'manual_cursor')) {
        'installed_ok'
    } elseif ($skillsState -eq 'none' -and ($ruleState -eq 'none' -or $ruleState -eq 'manual_cursor' -or $sharedAgentsRuleOwnedElsewhere)) {
        'not_installed'
    } else {
        'broken'
    }

    [pscustomobject]@{
        Tool        = $ToolKey
        Scope       = $Scope
        SkillsDir   = $skillsDir
        RuleFile    = $ruleFile
        SkillsState = $skillsState
        RuleState   = $ruleState
        RuleInner   = $ruleInner
        Status      = $status
        Reasons     = $reasons.ToArray()
        Missing     = $missing.ToArray()
        LeftoverOld = $leftoverOld.ToArray()
        AgentsDir     = $agentsDir
        MissingAgents = $missingAgents
    }
}

function Get-NormalizedSha256([string]$File) {
    $bytes = [IO.File]::ReadAllBytes($File)
    $isBinary = $false
    foreach ($b in $bytes) { if ($b -eq 0) { $isBinary = $true; break } }
    if (-not $isBinary) {
        $offset = 0
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $offset = 3 }
        $ms = New-Object IO.MemoryStream
        for ($i = $offset; $i -lt $bytes.Length; $i++) {
            if ($bytes[$i] -ne 0x0D) { $ms.WriteByte($bytes[$i]) }
        }
        $bytes = $ms.ToArray()
        $ms.Dispose()
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash($bytes)
        ([BitConverter]::ToString($hash)).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-RelativeFileMap([string]$RootDir) {
    $map = @{}
    if (-not (Test-Path -LiteralPath $RootDir -PathType Container)) { return $map }
    $baseLen = $RootDir.TrimEnd('\', '/').Length + 1
    foreach ($f in (Get-ChildItem -LiteralPath $RootDir -Recurse -File)) {
        $rel = $f.FullName.Substring($baseLen).Replace('\', '/')
        $map[$rel] = $f.FullName
    }
    $map
}

function Compare-SkillTree([string]$SrcSkillDir, [string]$DestSkillDir) {
    if (-not (Test-Path -LiteralPath $DestSkillDir -PathType Container)) { return 'missing' }
    $srcMap = Get-RelativeFileMap $SrcSkillDir
    $destMap = Get-RelativeFileMap $DestSkillDir
    if ($srcMap.Count -ne $destMap.Count) { return 'changed' }
    foreach ($rel in $srcMap.Keys) {
        if (-not $destMap.ContainsKey($rel)) { return 'changed' }
        if ((Get-NormalizedSha256 $srcMap[$rel]) -ne (Get-NormalizedSha256 $destMap[$rel])) { return 'changed' }
    }
    'match'
}

function Get-NormalizedTextSha256([string]$Text) {
    $norm = $Text.Replace("`r`n", "`n").TrimEnd("`n") + "`n"
    $bytes = $Utf8NoBom.GetBytes($norm)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Resolve-CanonicalSource {
    $srcRoot = $PSScriptRoot
    $tempExtract = $null
    $versionLabel = 'local-working-tree'
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    $hasGit = ($null -ne $gitCmd) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot '.git'))

    if ($hasGit) {
        try {
            $headSha = (& git -C $PSScriptRoot rev-parse --short HEAD 2>$null).Trim()
            $headDate = (& git -C $PSScriptRoot log -1 --format=%cs HEAD 2>$null).Trim()
            if ($headSha) { $versionLabel = "$headSha ($headDate)" }

            if (-not $NoFetch) {
                $hasOrigin = (& git -C $PSScriptRoot remote 2>$null) -contains 'origin'
                if ($hasOrigin) {
                    & git -C $PSScriptRoot fetch --quiet origin 2>$null
                    if ($LASTEXITCODE -eq 0) {
                        $remoteRef = (& git -C $PSScriptRoot symbolic-ref --quiet refs/remotes/origin/HEAD 2>$null)
                        if ($remoteRef) { $remoteRef = $remoteRef.Trim() } else {
                            & git -C $PSScriptRoot show-ref --verify --quiet refs/remotes/origin/master 2>$null
                            if ($LASTEXITCODE -eq 0) { $remoteRef = 'refs/remotes/origin/master' }
                        }
                        if ($remoteRef) {
                            $localFull = (& git -C $PSScriptRoot rev-parse HEAD 2>$null).Trim()
                            $remoteFull = (& git -C $PSScriptRoot rev-parse $remoteRef 2>$null).Trim()
                            $remoteShort = (& git -C $PSScriptRoot rev-parse --short $remoteRef 2>$null).Trim()
                            $remoteDate = (& git -C $PSScriptRoot log -1 --format=%cs $remoteRef 2>$null).Trim()
                            if ($remoteShort) { $versionLabel = "$remoteShort ($remoteDate)" }
                            if ($localFull -ne $remoteFull) {
                                $tempExtract = Join-Path ([IO.Path]::GetTempPath()) ('skill-ref-' + [Guid]::NewGuid().ToString('N'))
                                New-Item -ItemType Directory -Force -Path $tempExtract | Out-Null
                                $tarPath = Join-Path $tempExtract 'ref.tar'
                                & git -C $PSScriptRoot archive --format=tar --output="$tarPath" $remoteRef skills rules 2>$null
                                if ($LASTEXITCODE -eq 0 -and (Get-Command tar -ErrorAction SilentlyContinue)) {
                                    & tar -xf "$tarPath" -C "$tempExtract"
                                    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath (Join-Path $tempExtract 'skills'))) {
                                        $srcRoot = $tempExtract
                                    }
                                }
                            }
                        }
                    } else {
                        Write-Line 'Cảnh báo: không fetch được origin, đối chiếu với bản nguồn cục bộ.'
                    }
                }
            }
        } catch {
            Write-Line 'Cảnh báo: không kiểm tra được git origin, đối chiếu với bản nguồn cục bộ.'
        }
    }

    [pscustomobject]@{
        Root         = $srcRoot
        TempDir      = $tempExtract
        VersionLabel = $versionLabel
    }
}

# --- Kiểm tra tham số ---
$Mode = $Mode.ToLowerInvariant()
if ($Mode -notin @('readiness', 'uptodate', 'all')) {
    Exit-UsageError "-Mode phải là readiness, uptodate hoặc all (nhận được: $Mode)"
}
$Selected = Resolve-ToolList $Tools
$ExplicitTools = ($Tools.Trim().ToLowerInvariant() -ne 'all')

if ($TargetPath -eq '') { $TargetPath = (Get-Location).ProviderPath }
if ($TargetPath.Contains('"')) {
    Exit-UsageError 'đường dẫn project không được kết thúc bằng dấu \ — bỏ dấu \ ở cuối rồi chạy lại.'
}
$isDir = $false
try { $isDir = Test-Path -LiteralPath $TargetPath -PathType Container } catch { $isDir = $false }
if (-not $isDir) { Exit-UsageError "thư mục project không tồn tại: $TargetPath" }
$TargetPath = (Resolve-Path -LiteralPath $TargetPath).ProviderPath

if (-not (Test-Path -LiteralPath $SkillsSrc -PathType Container) -or -not (Test-Path -LiteralPath $RuleSrc -PathType Leaf)) {
    Exit-UsageError 'không tìm thấy skills\ hoặc rules\ cạnh check.ps1'
}

$ExpectedSkills = @(Get-ChildItem -LiteralPath $SkillsSrc -Directory | Sort-Object Name | ForEach-Object { $_.Name })
$readinessOk = $true
$uptodateOk = $true

$canon = $null
try {
    if ($Mode -in @('uptodate', 'all')) {
        $canon = Resolve-CanonicalSource
        $CanonSkillsDir = Join-Path $canon.Root 'skills'
        $CanonRuleFile = Join-Path $canon.Root 'rules\android-rule.md'
        $CanonSkills = @(Get-ChildItem -LiteralPath $CanonSkillsDir -Directory | Sort-Object Name | ForEach-Object { $_.Name })
        $CanonRuleHash = Get-NormalizedTextSha256 (Read-Utf8TextSafe $CanonRuleFile)
    }

    # --- Quét trạng thái cho tất cả tool được chọn ---
    $inspections = @{}
    foreach ($t in $Selected) {
        $inspections["${t}:project"] = Inspect-ScopeTool $t 'project' $ExpectedSkills
        $inspections["${t}:global"] = Inspect-ScopeTool $t 'global' $ExpectedSkills
    }

    if ($Mode -in @('readiness', 'all')) {
        $projType = Detect-ProjectType $TargetPath
        Write-Line "=== KIỂM TRA DỰ ÁN (READINESS) ==="
        Write-Line "Dự án: $TargetPath"
        switch ($projType) {
            'cmp' { Write-Line 'Loại dự án: Jetpack Compose Multiplatform (ÁP DỤNG rule bắt buộc android-coding-style)' }
            'android' { Write-Line 'Loại dự án: Android (ÁP DỤNG rule bắt buộc android-coding-style)' }
            default { Write-Line 'Loại dự án: Khác — không phải Android / Compose Multiplatform (rule android-coding-style tự động BỎ QUA)' }
        }

        $readyCount = 0
        $brokenCount = 0
        foreach ($t in $Selected) {
            $p = $inspections["${t}:project"]
            $g = $inspections["${t}:global"]
            $label = $ToolNames[$t]
            if ($p.Status -eq 'broken' -or $g.Status -eq 'broken') {
                $brokenCount++
                $details = New-Object Collections.Generic.List[string]
                if ($p.Status -eq 'broken') { $details.Add("project: $($p.Reasons -join '; ')") }
                if ($g.Status -eq 'broken') { $details.Add("global: $($g.Reasons -join '; ')") }
                Write-Line ("  [BROKEN]        {0,-12} — {1}" -f $label, ($details -join ' | '))
            } elseif ($p.Status -eq 'installed_ok' -and $g.Status -eq 'installed_ok') {
                $readyCount++
                Write-Line ("  [READY]         {0,-12} — project + global (đủ {1} skill + rule)" -f $label, $ExpectedSkills.Count)
            } elseif ($p.Status -eq 'installed_ok') {
                $readyCount++
                Write-Line ("  [READY]         {0,-12} — project (đủ {1} skill + rule)" -f $label, $ExpectedSkills.Count)
            } elseif ($g.Status -eq 'installed_ok') {
                $readyCount++
                $extra = if ($t -eq 'cursor') { ' — lưu ý kiểm tra User Rules trong Cursor Settings' } else { '' }
                Write-Line ("  [READY]         {0,-12} — global (đủ {1} skill + rule{2})" -f $label, $ExpectedSkills.Count, $extra)
            } else {
                Write-Line ("  [NOT INSTALLED] {0,-12} — chưa cài ở project hay global" -f $label)
            }
        }

        if ($brokenCount -gt 0 -or $readyCount -eq 0 -or ($ExplicitTools -and $readyCount -lt $Selected.Count)) {
            $readinessOk = $false
            Write-Line 'Kết luận Readiness: CHƯA SẴN SÀNG — cần cài mới hoặc cài lại tool bị thiếu/hỏng.'
        } else {
            $readinessOk = $true
            Write-Line 'Kết luận Readiness: SẴN SÀNG chạy Common Skills.'
        }
    }

    if ($Mode -in @('uptodate', 'all')) {
        if ($Mode -eq 'all') { Write-Line '' }
        Write-Line "=== KIỂM TRA PHIÊN BẢN (UP-TO-DATE) ==="
        Write-Line "Phiên bản chuẩn mới nhất: $($canon.VersionLabel)"

        $installedCount = 0
        $outdatedCount = 0
        foreach ($scope in @('project', 'global')) {
            foreach ($t in $Selected) {
                $ins = $inspections["${t}:$scope"]
                if ($ins.Status -eq 'not_installed') { continue }
                $installedCount++
                $issues = New-Object Collections.Generic.List[string]

                foreach ($sk in $CanonSkills) {
                    $cmp = Compare-SkillTree (Join-Path $CanonSkillsDir $sk) (Join-Path $ins.SkillsDir $sk)
                    if ($cmp -eq 'missing') { $issues.Add("thiếu $sk") }
                    elseif ($cmp -eq 'changed') { $issues.Add("lệch $sk") }
                }
                if ($ins.LeftoverOld.Count -gt 0) {
                    $issues.Add("còn tên cũ: $($ins.LeftoverOld -join ', ')")
                }
                if ($t -eq 'claude' -and (Test-Path -LiteralPath (Join-Path $canon.Root 'agents') -PathType Container)) {
                    foreach ($ag in (Get-ChildItem -LiteralPath (Join-Path $canon.Root 'agents') -Filter 'skill-*.md' -File)) {
                        $dest = Join-Path $ins.AgentsDir $ag.Name
                        $agName = $ag.BaseName
                        if (-not (Test-Path -LiteralPath $dest -PathType Leaf)) { $issues.Add("thiếu agent $agName") }
                        elseif ((Get-NormalizedSha256 $ag.FullName) -ne (Get-NormalizedSha256 $dest)) { $issues.Add("lệch agent $agName") }
                    }
                }
                if ($ins.RuleState -ne 'manual_cursor') {
                    if ($ins.RuleState -ne 'ok') {
                        $issues.Add("thiếu/hỏng rule trong $($ins.RuleFile)")
                    } elseif ((Get-NormalizedTextSha256 $ins.RuleInner) -ne $CanonRuleHash) {
                        $issues.Add("lệch nội dung rule trong $($ins.RuleFile)")
                    }
                }

                $label = "$($ToolNames[$t]) ($scope)"
                if ($issues.Count -eq 0) {
                    Write-Line ("  [UP-TO-DATE]    {0,-22} — khớp 100%" -f $label)
                } else {
                    $outdatedCount++
                    Write-Line ("  [OUTDATED]      {0,-22} — {1}" -f $label, ($issues -join '; '))
                }
            }
        }

        if ($installedCount -eq 0) {
            $uptodateOk = $false
            Write-Line '  [NOT INSTALLED] Chưa phát hiện bản cài Common Skills nào ở Project hay Global.'
            Write-Line 'Kết luận Up-to-date: CHƯA CÀI ĐẶT.'
        } elseif ($outdatedCount -gt 0) {
            $uptodateOk = $false
            Write-Line 'Kết luận Up-to-date: ĐÃ LỖI THỜI — chạy lại install.cmd để cập nhật.'
        } else {
            $uptodateOk = $true
            Write-Line 'Kết luận Up-to-date: MỚI NHẤT.'
        }
    }
} finally {
    if ($null -ne $canon -and $canon.TempDir -and (Test-Path -LiteralPath $canon.TempDir)) {
        Remove-Item -LiteralPath $canon.TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$exitCode = switch ($Mode) {
    'readiness' { if ($readinessOk) { 0 } else { 1 } }
    'uptodate' { if ($uptodateOk) { 0 } else { 1 } }
    default { if ($readinessOk -and $uptodateOk) { 0 } else { 1 } }
}
exit $exitCode
