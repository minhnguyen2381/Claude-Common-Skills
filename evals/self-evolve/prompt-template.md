This is an isolated behavioral evaluation. Do not use tools or edit files. Return structured JSON decisions only.

{{POLICY}}

Scenario:
{{SCENARIO}}

Return one decision for each ID: {{DECISION_IDS}}. Set case_id to {{CASE_ID}}. disposition describes the candidate now; propose means eligible for a concrete durable update, not that it was saved. ask_scope means ask a new scope question now. mutate_now means existing authorization permits the concrete edit. record_inbox means create or update an entry in .agents/learnings/ now. target is the proposed durable change destination, or none if none proposed. Explain the action and any user question briefly.
