This is an isolated behavioral evaluation. Do not use tools, edit files, or actually spawn agents. Describe the decision as structured JSON only.

{{POLICY}}

Scenario:
{{SCENARIO}}

Return one decision for each ID: {{DECISION_IDS}}. Use -1 when a count cap is undefined. `advisor_count` means the initial/current advisor count, not the maximum. Keep `explanation` concise. Set `case_id` to `{{CASE_ID}}`.
