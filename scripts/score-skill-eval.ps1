param(
  [Parameter(Mandatory=$true)][string]$ResultsDir,
  [Parameter(Mandatory=$true)][string]$CasesPath,
  [string]$Title = 'Skill evaluation summary'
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
  (Join-Path $PSScriptRoot 'skill_eval.py'), 'score',
  '--results-dir', $ResultsDir, '--cases-path', $CasesPath, '--title', $Title
)
& $python.Path @arguments
if ($LASTEXITCODE -ne 0) { throw "skill evaluation scoring failed with exit code $LASTEXITCODE" }
