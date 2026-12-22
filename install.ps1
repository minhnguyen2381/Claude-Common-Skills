<#
Bộ cài Common Skills cho Claude Code, Codex, Antigravity, Cursor, Grok Build.

Chạy tay (có hỏi):    .\install.cmd
Chạy không tương tác: .\install.cmd -Tools claude,cursor -Scope project -TargetPath "D:\duong\dan\project"

Tham số:
  -Tools       claude,codex,antigravity,cursor,grok | all
  -Scope       global | project
  -TargetPath  thư mục gốc project (mặc định: thư mục hiện tại; chỉ dùng khi -Scope project)
  -DryRun      in ra những gì sẽ làm, không ghi file

Mã thoát: 0 = thành công, 2 = sai/thiếu tham số (khi đó không ghi gì).
File này phải lưu UTF-8 có BOM để Windows PowerShell 5.1 đọc đúng tiếng Việt.
#>
[CmdletBinding()]
param(
    [string]$Tools = '',
    [string]$Scope = '',
    [string]$TargetPath = '',
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$SkillsSrc = Join-Path $PSScriptRoot 'skills'
$AgentsSrc = Join-Path $PSScriptRoot 'agents'
$RuleSrc = Join-Path $PSScriptRoot 'rules\android-rule.md'
$BeginMark = '<!-- BEGIN common-skills (managed by Claude-Common-Skills installer) -->'
$BeginPrefix = '<!-- BEGIN common-skills'
$EndMark = '<!-- END common-skills -->'
$Utf8NoBom = New-Object Text.UTF8Encoding $false
$Utf8Strict = New-Object Text.UTF8Encoding($false, $true)   # ném lỗi khi gặp byte không phải UTF-8

$ToolKeys = @('claude', 'codex', 'antigravity', 'cursor', 'grok')
$ToolNames = @('Claude Code', 'Codex', 'Antigravity', 'Cursor', 'Grok Build')
# Tên skill cũ (đã gộp vào skill khác), sẽ bị xoá ở thư mục đích. Không được trùng tên thư mục nào trong skills/.
$OldNames = @('kotlin-naming-kdoc')

function Write-Line([string]$Text) { [Console]::Out.WriteLine($Text) }

function Exit-UsageError([string]$Message) {
    [Console]::Error.WriteLine("Lỗi: $Message")
    [Console]::Error.WriteLine('Ví dụ: .\install.cmd -Tools claude,cursor -Scope project -TargetPath "D:\duong\dan\project"')
    exit 2
}

function Test-HasTty { (-not [Console]::IsInputRedirected) -or ($env:SKILLS_ASSUME_TTY -eq '1') }

function Read-InputLine([string]$Context) {
    $line = [Console]::In.ReadLine()
    if ($null -eq $line) { Exit-UsageError "đầu vào bị đóng khi đang $Context" }
    $line.Trim()
}

#region Hỏi người dùng

function Read-ToolSelection {
    $picked = @($false, $false, $false, $false, $false)
    while ($true) {
        Write-Line 'Bước 1/2 — Chọn tool (gõ số để bật/tắt, a = tất cả, Enter = xong):'
        for ($i = 0; $i -lt 5; $i++) {
            $mark = if ($picked[$i]) { '[x]' } else { '[ ]' }
            Write-Line "  $($i + 1). $mark $($ToolNames[$i])"
        }
        [Console]::Out.Write('> ')
        $line = Read-InputLine 'chọn tool'
        if ($line -eq '') {
            if ($picked -contains $true) { break }
            Write-Line 'Chưa chọn tool nào. Gõ số (1-5) để chọn.'
        } elseif ($line -eq 'a' -or $line -eq 'A') {
            $picked = @($true, $true, $true, $true, $true)
        } elseif ($line -match '^[1-5]$') {
            $i = [int]$line - 1
            $picked[$i] = -not $picked[$i]
        } else {
            Write-Line "Không hiểu `"$line`". Gõ số 1-5, a, hoặc Enter."
        }
    }
    $keys = for ($i = 0; $i -lt 5; $i++) { if ($picked[$i]) { $ToolKeys[$i] } }
    $keys -join ','
}

function Read-ScopeSelection {
    while ($true) {
        Write-Line 'Bước 2/2 — Cài vào: 1. Global (mọi project)  2. Project (chỉ project này)'
        [Console]::Out.Write('> ')
        $line = Read-InputLine 'chọn phạm vi'
        if ($line -eq '1') { return 'global' }
        if ($line -eq '2') { return 'project' }
        Write-Line 'Gõ 1 hoặc 2.'
    }
}

function Read-TargetPath {
    $cwd = (Get-Location).ProviderPath
    [Console]::Out.Write("Thư mục gốc project (Enter = $cwd): ")
    $line = Read-InputLine 'nhập thư mục project'
    if ($line -eq '') { $cwd } else { $line }
}

#endregion

#region Kiểm tra tham số

# Tách -Tools thành danh sách key hợp lệ, bỏ trùng, giữ thứ tự.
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

#endregion

#region Đường dẫn theo tool

function Get-SkillsDir([string]$Key) {
    if ($script:Scope -eq 'project') {
        $sub = @{ claude = '.claude\skills'; codex = '.agents\skills'; antigravity = '.agents\skills'; cursor = '.agents\skills'; grok = '.grok\skills' }[$Key]
        return Join-Path $script:TargetPath $sub
    }
    $sub = @{ claude = '.claude\skills'; codex = '.agents\skills'; antigravity = '.gemini\config\skills'; cursor = '.cursor\skills'; grok = '.grok\skills' }[$Key]
    Join-Path $env:USERPROFILE $sub
}

# Thư mục subagent của Claude Code (cạnh thư mục skills).
function Get-AgentsDir([string]$Key) {
    Join-Path (Split-Path (Get-SkillsDir 'claude')) 'agents'
}

# Trả về '' nếu tool không có file rule (Cursor khi cài global).
function Get-RuleFile([string]$Key) {
    if ($script:Scope -eq 'project') {
        $name = if ($Key -eq 'claude') { 'CLAUDE.md' } else { 'AGENTS.md' }
        return Join-Path $script:TargetPath $name
    }
    $sub = @{ claude = '.claude\CLAUDE.md'; codex = '.codex\AGENTS.md'; antigravity = '.gemini\AGENTS.md'; cursor = ''; grok = '.grok\AGENTS.md' }[$Key]
    if ($sub -eq '') { return '' }
    Join-Path $env:USERPROFILE $sub
}

#endregion

#region Ghi file

# Danh sách "đường dẫn tương đối + SHA-256" của mọi file trong thư mục, bỏ __pycache__.
function Get-DirFingerprint([string]$Dir) {
    $root = (Get-Item -LiteralPath $Dir -Force).FullName
    $sha = [Security.Cryptography.SHA256]::Create()
    $lines = Get-ChildItem -LiteralPath $root -Recurse -File -Force |
        Where-Object { $_.FullName -notmatch '\\__pycache__\\' } |
        ForEach-Object { $_.FullName.Substring($root.Length) + ' ' + [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($_.FullName))) }
    ($lines | Sort-Object) -join "`n"
}

function Install-Skills([string]$Dest) {
    $prefix = if ($DryRun) { '[dry-run] ' } else { '' }
    foreach ($old in $OldNames) {
        $oldDir = Join-Path $Dest $old
        if (Test-Path -LiteralPath $oldDir -PathType Container) {
            if (-not $DryRun) { Remove-Item -LiteralPath $oldDir -Recurse -Force }
            Write-Line "${prefix}removed -> $oldDir"
        }
    }
    if (-not $DryRun) { New-Item -ItemType Directory -Force -Path $Dest | Out-Null }
    foreach ($src in Get-ChildItem -LiteralPath $SkillsSrc -Directory) {
        $target = Join-Path $Dest $src.Name
        $exists = Test-Path -LiteralPath $target
        if ($exists -and (Get-DirFingerprint $src.FullName) -ne (Get-DirFingerprint $target)) {
            Write-Line "${prefix}replaced -> $target"
        }
        if ($DryRun) { continue }
        if ($exists) { Remove-Item -LiteralPath $target -Recurse -Force }
        Copy-Item -LiteralPath $src.FullName -Destination $target -Recurse
    }
    Write-Line "${prefix}skills  -> $Dest"
}

# Chép đè đúng các file skill-*.md, không đụng agent khác của dev.
function Install-Agents([string]$Dest) {
    $prefix = if ($DryRun) { '[dry-run] ' } else { '' }
    if (-not $DryRun) {
        New-Item -ItemType Directory -Force -Path $Dest | Out-Null
        foreach ($src in Get-ChildItem -LiteralPath $AgentsSrc -Filter 'skill-*.md' -File) {
            Copy-Item -LiteralPath $src.FullName -Destination (Join-Path $Dest $src.Name) -Force
        }
    }
    Write-Line "${prefix}agents  -> $Dest"
}

# Khối rule, mỗi dòng kết thúc bằng $Eol (LF hoặc CRLF).
function Get-RuleBlock([string]$Eol) {
    $lines = @($BeginMark) + [IO.File]::ReadAllLines($RuleSrc, $Utf8NoBom) + @($EndMark)
    ($lines -join $Eol) + $Eol
}

# Đọc file rule dạng UTF-8 (bỏ BOM nếu có). File không phải UTF-8 (ANSI, UTF-16) thì dừng, không đụng vào.
function Read-RuleFileText([string]$File) {
    $bytes = [IO.File]::ReadAllBytes($File)
    $offset = 0
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { $offset = 3 }
    try { $text = $Utf8Strict.GetString($bytes, $offset, $bytes.Length - $offset) } catch { $text = $null }
    if ($null -eq $text -or $text.Contains([string][char]0)) {
        Exit-UsageError "$File không phải UTF-8 (có thể là ANSI hoặc UTF-16). Lưu lại file dạng UTF-8 rồi chạy lại."
    }
    $text
}

# Dấu mốc chỉ tính khi đứng đầu dòng: BEGIN là dòng bắt đầu bằng "<!-- BEGIN common-skills",
# END là dòng đúng bằng $EndMark nằm sau BEGIN.
function Find-Markers([string]$Text) {
    $begin = [regex]::Match($Text, '(?m)^' + [regex]::Escape($BeginPrefix) + '[^\n]*')
    $end = $null
    if ($begin.Success) {
        $end = ([regex]'(?m)^<!-- END common-skills -->\r?$').Match($Text, $begin.Index + $begin.Length)
    }
    @{ Begin = $begin; End = $end }
}

# Kiểm tra file rule trước khi ghi bất cứ thứ gì; file hỏng thì dừng (mã 2).
function Test-RuleFile([string]$File) {
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { return }
    $m = Find-Markers (Read-RuleFileText $File)
    if ($m.Begin.Success -and -not $m.End.Success) {
        Exit-UsageError "$File có dòng BEGIN common-skills nhưng thiếu dòng $EndMark ở sau. Sửa tay rồi chạy lại."
    }
}

function Update-RuleFile([string]$File) {
    $prefix = if ($DryRun) { '[dry-run] ' } else { '' }
    $content = ''; $eol = "`n"; $action = 'created'; $m = $null
    if (Test-Path -LiteralPath $File -PathType Leaf) {
        $content = Read-RuleFileText $File
        if ($content.Contains("`r`n")) { $eol = "`r`n" }
        $m = Find-Markers $content
        $action = if ($m.Begin.Success) { 'updated' } else { 'appended' }
    }
    $block = Get-RuleBlock $eol
    switch ($action) {
        'created' { $content = $block }
        'updated' {
            $before = $content.Substring(0, $m.Begin.Index)
            $after = $content.Substring($m.End.Index + $m.End.Length)
            if ($after.StartsWith("`r")) { $after = $after.Substring(1) }
            if ($after.StartsWith("`n")) { $after = $after.Substring(1) }
            $content = $before + $block + $after
        }
        'appended' {
            if (-not $content.EndsWith("`n")) { $content += $eol }
            $content += $eol + $block
        }
    }
    if (-not $DryRun) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $File) | Out-Null
        [IO.File]::WriteAllText($File, $content, $Utf8NoBom)
    }
    Write-Line "${prefix}rule    -> $File ($action)"
}

function Write-CursorNote {
    Write-Line ''
    Write-Line 'Cursor không có file rule toàn cục. Mở Cursor Settings → Rules → User Rules và dán đoạn sau:'
    Write-Line '----'
    foreach ($line in [IO.File]::ReadAllLines($RuleSrc, $Utf8NoBom)) { Write-Line $line }
    Write-Line '----'
}

#endregion

# --- Kiểm tra toàn bộ trước khi ghi ---
if (-not (Test-Path -LiteralPath $SkillsSrc -PathType Container) -or -not (Test-Path -LiteralPath $AgentsSrc -PathType Container) -or -not (Test-Path -LiteralPath $RuleSrc -PathType Leaf)) {
    Exit-UsageError 'không tìm thấy skills\, agents\ hoặc rules\ cạnh install.ps1'
}
if ($Tools -eq '') {
    if (-not (Test-HasTty)) { Exit-UsageError 'thiếu -Tools (không có terminal để hỏi)' }
    $Tools = Read-ToolSelection
}
$Selected = Resolve-ToolList $Tools
if ($Scope -eq '') {
    if (-not (Test-HasTty)) { Exit-UsageError 'thiếu -Scope (không có terminal để hỏi)' }
    $Scope = Read-ScopeSelection
}
$Scope = $Scope.ToLowerInvariant()
if ($Scope -ne 'global' -and $Scope -ne 'project') { Exit-UsageError '-Scope phải là global hoặc project' }
if ($Scope -eq 'project') {
    if ($TargetPath -eq '') {
        $TargetPath = if (Test-HasTty) { Read-TargetPath } else { (Get-Location).ProviderPath }
    }
    # "D:\proj\" qua install.cmd: dấu \" bị Windows hiểu là ký tự ", nuốt luôn các tham số sau.
    if ($TargetPath.Contains('"')) { Exit-UsageError 'đường dẫn project không được kết thúc bằng dấu \ — bỏ dấu \ ở cuối rồi chạy lại.' }
    $isDir = $false
    try { $isDir = Test-Path -LiteralPath $TargetPath -PathType Container } catch { $isDir = $false }
    if (-not $isDir) { Exit-UsageError "thư mục project không tồn tại: $TargetPath" }
    $TargetPath = (Resolve-Path -LiteralPath $TargetPath).ProviderPath
}

# --- Gom đường dẫn, bỏ trùng ---
$skillDirs = New-Object Collections.Generic.List[string]
$ruleFiles = New-Object Collections.Generic.List[string]
$cursorGlobal = $false
foreach ($key in $Selected) {
    $dir = Get-SkillsDir $key
    if (-not $skillDirs.Contains($dir)) { $skillDirs.Add($dir) }
    $file = Get-RuleFile $key
    if ($file -eq '') { $cursorGlobal = $true; continue }
    if (-not $ruleFiles.Contains($file)) { $ruleFiles.Add($file) }
}

foreach ($file in $ruleFiles) { Test-RuleFile $file }

$projectInfo = if ($Scope -eq 'project') { " — project: $TargetPath" } else { '' }
Write-Line "Cài Common Skills — tool: $($Selected -join ' ') — phạm vi: $Scope$projectInfo"
foreach ($dir in $skillDirs) { Install-Skills $dir }
if ($Selected -contains 'claude') { Install-Agents (Get-AgentsDir 'claude') }
foreach ($file in $ruleFiles) { Update-RuleFile $file }
if ($cursorGlobal) { Write-CursorNote }
Write-Line 'Xong.'
exit 0
