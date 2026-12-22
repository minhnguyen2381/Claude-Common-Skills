---
name: reviewing-skill-effectiveness
description: >-
  Use when your human partner asks whether a skill is working, to review skill
  effectiveness, /review-skill, audit skill health, or after self-evolve surfaces
  skipped/useless-skill weakness signals for a named skill in skills/. Maintainer-only:
  used inside the Claude-Common-Skills source repository.
---

# Reviewing Skill Effectiveness

Evaluate whether **one** skill works in real use, then list concrete optimizations. Apply small fixes after the report; large changes need approval.

**Core principle:** Effectiveness claims need evidence — session behavior and/or a pressure run — not vibes.

**Violating the letter of these rules is violating the spirit of these rules.**

**Announce:** "Using reviewing-skill-effectiveness to evaluate `<skill-name>`."

Recipes: [reference.md](reference.md)

## Iron Law

```
NO EFFECTIVENESS CLAIM WITHOUT SESSION EVIDENCE OR A PRESSURE RUN
```

## When to Run

**Manual:** review skill X, `/review-skill`, "is this skill effective?", or this skill attached with a named target.

**Suggest after self-evolve** when a weakness signal appears:

- Relevant skill existed and was skipped >=1 time under pressure
- Agent followed description instead of body
- Partner said the skill was useless / wrong / too noisy
- Same failure recurred despite a skill that should have prevented it

**Do not:** run every message; audit the whole skills library by default; replace `self-evolve` task retrospective.

Default: **one skill per review**. If the target is ambiguous, ask one clarifying question.

## Evidence

| Mode | When | Gather |
|------|------|--------|
| **Session** (default) | Always | Invoked? Announced? Steps skipped? Outcome improved because of it? |
| **Quick pressure** (optional) | Partner asks for a hard check | One short adversarial scenario; note compliance + rationalizations |
| **Comparative pilot** | Partner asks to compare behavior or prepare a scored evaluation | Control/treatment, one repetition, structured rubric, manual audit |
| **Confirmatory** | Partner asks to prove stability or the pilot justifies a campaign | Locked rubric and inputs, at least five fresh repetitions per arm/case |

If neither is available: say so; either ask for a recent session / run pressure, or limit to static **Hygiene** and mark Compliance/Outcome **Unknown** — do not claim Pass on those.

## Process

```
1. Select target SKILL.md path
2. Gather evidence (session; +pressure if asked)
3. Scorecard (Pass|Weak|Fail|Unknown)
4. Report + act (small fixes now; large need approval)
```

### Scored behavioral evaluation

For comparative pilot or confirmatory evidence, use the cross-platform generic harness documented in `evals/README.md`. Windows uses the `.ps1` launchers; macOS/Linux uses the matching `.sh` launchers; both delegate to `scripts/skill_eval.py`.

1. Define observable cases, including cases where the skill must not activate.
2. Define the response schema and assertion rubric before running treatment.
3. Dry-run prompts; then run a one-repetition comparative pilot only when model usage is intended.
4. Manually audit every flagged failure and repair semantic aliases before confirmatory work.
5. Lock skill, cases, schema, prompt template and arms by hash.
6. Run confirmatory with at least five fresh repetitions per arm/case in a new output directory.
7. Keep machine score separate from manual interpretation; never edit the locked rubric after seeing confirmatory output.

Simulation can establish Discovery and Compliance. Mark production Outcome Unknown or Weak unless real-task evidence measures completion, defects, rework or cost. Do not infer economic effectiveness from token totals without a dated price table.

### Scorecard

| Dimension | Pass means |
|-----------|------------|
| **Discovery** | Triggered at the right times |
| **Compliance** | Main steps followed under moderate pressure |
| **Outcome** | Prevented failure or steered the correct pattern |
| **Hygiene** | SDO OK, lean body, useful Red Flags, reference split OK |

**Verdict:** Keep | Tune | Rewrite | Retire

### Mutate policy

**Small (apply after report):** 1-2 Red Flags rows; typo/broken link; SDO description fix; tiny clarify that does not change process shape.

**Large (needs approval):** phases / Iron Laws / gates; split-merge / rewrite; retire or merge skills; anything that changes when the skill fires or what "done" means. After approval: **REQUIRED SUB-SKILL:** `writing-skills` for large edits.

## Report recipe

Send **one** message using the template in [reference.md](reference.md). Required sections: Target, Evidence, Scorecard, Verdict, What can be optimized, Applied small fixes, Needs approval (large).

## Checklist

```
- [ ] Target path named
- [ ] Evidence mode stated (session / session+pressure / hygiene-only)
- [ ] Scorecard filled (no Pass without evidence)
- [ ] Optimizations listed as path + one-line change
- [ ] Small fixes applied + listed OR none
- [ ] Large changes proposed only (wait) OR none
```

## Red Flags - STOP

| Thought | Reality |
|---------|---------|
| "Looks well written -> Pass" | Need session or pressure evidence |
| Audit all skills every completion | One target; suggest only on signals |
| Silent large rewrite after review | Large needs approval |
| This replaces self-evolve | Skill health vs task retrospective |
| Pressure every time | Default session; pressure on request |
| One passing sample proves the skill | Use a control and repeated fresh contexts; single samples are exploratory |
| Fix confirmatory labels after seeing output | Keep the machine score; record manual audit separately |
| Suggest = auto-mutate library | Suggest review; do not scan everything |

## Skill Map

| Skill | Role |
|-------|------|
| reviewing-skill-effectiveness | Measure skill health; propose / small-fix |
| self-evolve | Task retrospective and packaging new knowledge (Level 1); may suggest this review |
| writing-skills (obra/superpowers) | Large skill edits / rewrites with TDD + pressure harness |
| `evals/README.md` | Quantitative multi-run evaluation via `scripts/run-skill-eval.*` and `scripts/score-skill-eval.*` |
