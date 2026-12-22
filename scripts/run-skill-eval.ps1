param(
  [Parameter(Mandatory=$true)][string]$SkillPath,
  [Parameter(Mandatory=$true)][string]$CasesPath,
  [Parameter(Mandatory=$true)][string]$SchemaPath,
  [Parameter(Mandatory=$true)][string]$PromptTemplatePath,
  [string]$CheapModel,
  [string]$StrongModel,
  [string]$ArmsPath,
  [ValidateRange(1,100)][int]$Repetitions = 5,
  [string]$OutputDir = '.artifacts/skill-eval',
  [string]$CodexPath,
  [switch]$DryRun
)
$ErrorActionPreference = 'Stop'

function Resolve-PythonCommand {
  # Probe with --version: "python"/"python3" may be a Microsoft Store stub that cannot run.
  foreach ($name in @('python', 'python3')) {
    $command = Get-Command $name -ErrorAction SilentlyContinue
    if ($command) {
      try { & $command.Source --version *> $null } catch { continue }
      if ($LASTEXITCODE -eq 0) { return @{ Path=$command.Source; Prefix=@() } }
    }
  }
  $launcher = Get-Command py -ErrorAction SilentlyContinue
  if ($launcher) { return @{ Path=$launcher.Source; Prefix=@('-3') } }
  throw 'Python 3 is required for skill evaluation tooling'
}

$python = Resolve-PythonCommand
$arguments = @($python.Prefix) + @(
  (Join-Path $PSScriptRoot 'skill_eval.py'), 'run',
  '--skill-path', $SkillPath, '--cases-path', $CasesPath,
  '--schema-path', $SchemaPath, '--prompt-template-path', $PromptTemplatePath,
  '--repetitions', $Repetitions, '--output-dir', $OutputDir
)
if ($ArmsPath) { $arguments += @('--arms-path', $ArmsPath) }
if (-not $ArmsPath) { $arguments += @('--cheap-model', $CheapModel, '--strong-model', $StrongModel) }
if ($CodexPath) { $arguments += @('--codex-path', $CodexPath) }
if ($DryRun) { $arguments += '--dry-run' }
& $python.Path @arguments
if ($LASTEXITCODE -ne 0) { throw "skill evaluation failed with exit code $LASTEXITCODE" }
