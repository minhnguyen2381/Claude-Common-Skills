# Reviewing Skill Effectiveness — Recipes

## Report template (required)

```markdown
### Skill effectiveness review

**Target:** [path to SKILL.md]
**Evidence:** session | session+pressure | hygiene-only

**Scorecard:**
- Discovery: Pass|Weak|Fail|Unknown — [one line why]
- Compliance: Pass|Weak|Fail|Unknown — [one line why]
- Outcome: Pass|Weak|Fail|Unknown — [one line why]
- Hygiene: Pass|Weak|Fail|Unknown — [one line why]

**Verdict:** Keep | Tune | Rewrite | Retire

**What can be optimized:**
- [path] — [one-line change]

**Applied small fixes:** [bullets or none]

**Needs approval (large):** [bullets or none — ask to approve before doing]
```

## Suggest blurb (after self-evolve)

When a weakness signal implicates skill `S`:

> Weakness signal on `S` (e.g. skipped / useless / repeated failure). Want me to run `reviewing-skill-effectiveness` on it?

Do not start the full review until the partner agrees (unless they already named the skill / `/review-skill`).

## Pressure sketch (optional)

Partner asks for a hard check — pick **one** scenario that tempts skipping the target skill:

1. State the pressure (time, sunk cost, "just this once").
2. Ask what the agent would do next (or run a short subagent trial if available).
3. Record: complied / partial / violated + any new rationalization.
4. Fold into Compliance (and Red Flags proposal if a new excuse appeared).

Keep pressure runs short. Full RED-GREEN skill TDD remains `writing-skills`.

## Comparative and confirmatory recipe

Use [the generic evaluation harness](../../../evals/README.md) when one pressure scenario is not enough:

1. Package cases, response schema and prompt template under `evals/<skill-name>/`.
2. Run a dry-run, then a one-repetition control/treatment pilot.
3. Read every failure; fix rubric aliases only during this exploratory phase.
4. Start a separate confirmatory output directory with unchanged hashes and at least five repetitions.
5. Report machine score, manually audited false positives, token/duration totals and claim limits separately.

Real model campaigns consume usage. Do not start one merely because the harness exists; the partner must be asking for comparative or confirmatory evidence.

## Example (abbreviated)

```markdown
### Skill effectiveness review

**Target:** skills/debug-with-log/SKILL.md
**Evidence:** session

**Scorecard:**
- Discovery: Weak — partner had to invoke manually; no post-task suggest
- Compliance: Pass — hypotheses logged before any fix when invoked
- Outcome: Pass — root cause found from real reproduction logs
- Hygiene: Pass — SDO OK after recent tune

**Verdict:** Tune

**What can be optimized:**
- SKILL.md — add mandatory Announce line (already present — reinforce in Red Flags)

**Applied small fixes:** none

**Needs approval (large):** none
```

## self-evolve handoff

| Signal in self-evolve | Action |
|-----------------------|--------|
| Skill skipped / useless / repeat miss | Suggest this skill for that path |
| New pattern, no skill yet | `self-evolve` Level 1 — not this skill |
| Task not done / no skill angle | Stay in self-evolve only |
