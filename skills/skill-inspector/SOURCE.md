# Upstream source

- Project: NVIDIA SkillSpector
- Repository: https://github.com/NVIDIA/skillspector
- Source path: `skills/skill-inspector/SKILL.md`
- Revision: `f161b700d83d1e685f501c525d4cf7a8a49bd82e`
- License: Apache License 2.0; see `LICENSE`

## Changes from upstream

`SKILL.md` is based on the revision above with these modifications:

1. Renamed the skill to `skill-inspector` and reworded its `description`.
2. Added consent-based CLI setup guidance: the `skillspector` CLI (and `uv`) is installed only after explicit user confirmation; otherwise the review continues as a manual semantic review.
3. Replaced the hard-coded `/tmp/` report path with a fresh temporary directory created per platform (`mktemp -d` on bash, `[System.IO.Path]::GetTempPath()` on PowerShell).
4. Report language follows the user's language (Vietnamese example instead of Chinese).

The upstream review workflow and the `APPROVE` / `CAUTION` / `REJECT` verdict rubric are otherwise retained.
