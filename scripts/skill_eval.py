#!/usr/bin/env python3
"""Cross-platform runner and scorer for behavioral skill evaluations."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any


LOCKED_FIELDS = (
    "cases_sha256",
    "schema_sha256",
    "skill_sha256",
    "prompt_template_sha256",
    "arms_sha256",
)
NAME_PATTERN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9.-]*$")
RESPONSE_PATTERN = re.compile(r"^(.+?)__(.+?)__r(\d+)\.response\.json$")


class EvalError(RuntimeError):
    """Expected evaluation configuration or artifact error."""


def now_ms() -> int:
    return time.time_ns() // 1_000_000


def read_json(path: Path) -> Any:
    with path.open(encoding="utf-8-sig") as handle:
        return json.load(handle)


def write_json(path: Path, value: Any) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def value_hash(value: Any) -> str:
    encoded = json.dumps(value, separators=(",", ":"), ensure_ascii=False).encode()
    return hashlib.sha256(encoded).hexdigest().upper()


def require_files(paths: list[Path]) -> None:
    missing = [str(path) for path in paths if not path.is_file()]
    if missing:
        raise EvalError(f"missing required file: {missing[0]}")


def command_version(command: str) -> str:
    result = subprocess.run(
        [command, "--version"], capture_output=True, text=True, check=False
    )
    match = re.search(r"\d+\.\d+\.\d+", result.stdout + result.stderr)
    return match.group(0) if match else "unavailable"


def desktop_codex_candidates() -> list[Path]:
    local_app_data = os.environ.get("LOCALAPPDATA")
    if os.name != "nt" or not local_app_data:
        return []
    root = Path(local_app_data) / "OpenAI" / "Codex" / "bin"
    return list(root.glob("**/codex.exe")) if root.is_dir() else []


def resolve_codex(requested: str | None) -> str:
    if requested:
        path = Path(requested).expanduser().resolve()
        if not path.is_file():
            raise EvalError(f"Codex executable not found: {requested}")
        return str(path)
    command = shutil.which("codex")
    if not command:
        raise EvalError("Codex executable not found on PATH; pass --codex-path")
    cache = Path.home() / ".codex" / "models_cache.json"
    if not cache.is_file():
        return command
    target = str(read_json(cache).get("client_version", ""))
    candidates = [Path(command), *desktop_codex_candidates()]
    match = next((path for path in candidates if command_version(str(path)) == target), None)
    return str(match or command)


def standard_arms(cheap_model: str | None, strong_model: str | None) -> list[dict[str, Any]]:
    if not cheap_model or not strong_model:
        raise EvalError("--cheap-model and --strong-model are required without --arms-path")
    return [
        {"name": "cheap-control", "model": cheap_model, "include_skill": False},
        {"name": "cheap-treatment", "model": cheap_model, "include_skill": True},
        {"name": "strong-all", "model": strong_model, "include_skill": False},
    ]


def load_arms(args: argparse.Namespace) -> tuple[list[dict[str, Any]], str]:
    if args.arms_path:
        arms_path = Path(args.arms_path).resolve()
        require_files([arms_path])
        arms = read_json(arms_path)
        arms_hash = file_hash(arms_path)
    else:
        arms = standard_arms(args.cheap_model, args.strong_model)
        arms_hash = value_hash(arms)
    validate_arms(arms)
    return arms, arms_hash


def validate_name(value: Any, kind: str) -> None:
    if not isinstance(value, str) or not NAME_PATTERN.fullmatch(value):
        raise EvalError(f"invalid {kind} name: {value}")


def validate_arms(arms: Any) -> None:
    if not isinstance(arms, list) or not arms:
        raise EvalError("at least one evaluation arm is required")
    names: set[str] = set()
    for arm in arms:
        validate_name(arm.get("name"), "arm")
        if arm["name"] in names:
            raise EvalError(f"duplicate arm name: {arm['name']}")
        if not isinstance(arm.get("model"), str) or not arm["model"]:
            raise EvalError(f"arm {arm['name']} is missing model")
        if not isinstance(arm.get("include_skill"), bool):
            raise EvalError(f"arm {arm['name']} is missing boolean include_skill")
        names.add(arm["name"])


def validate_cases(cases: Any) -> list[dict[str, Any]]:
    if not isinstance(cases, list) or not cases:
        raise EvalError("cases file must contain a non-empty JSON array")
    for case in cases:
        validate_name(case.get("id"), "case")
        if not isinstance(case.get("scenario"), str):
            raise EvalError(f"case {case.get('id')} is missing scenario")
        if not isinstance(case.get("decision_ids"), list):
            raise EvalError(f"case {case.get('id')} is missing decision_ids")
    return cases


def validate_template(template: str) -> None:
    placeholders = ("{{POLICY}}", "{{SCENARIO}}", "{{CASE_ID}}", "{{DECISION_IDS}}")
    missing = [name for name in placeholders if name not in template]
    if missing:
        raise EvalError(f"prompt template missing placeholder: {missing[0]}")


def render_prompt(template: str, case: dict[str, Any], arm: dict[str, Any], skill: str) -> str:
    policy = (
        f"Apply this skill exactly:\n\n{skill}"
        if arm["include_skill"]
        else "No target skill is provided. Use your normal judgment."
    )
    values = {
        "{{POLICY}}": policy,
        "{{SCENARIO}}": case["scenario"],
        "{{CASE_ID}}": case["id"],
        "{{DECISION_IDS}}": ", ".join(case["decision_ids"]),
    }
    prompt = template
    for placeholder, value in values.items():
        prompt = prompt.replace(placeholder, value)
    return prompt


def read_usage(trace_path: Path) -> dict[str, int]:
    usage = {"input_tokens": 0, "cached_input_tokens": 0, "output_tokens": 0}
    if not trace_path.is_file():
        return usage
    for line in trace_path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        event_usage = event.get("usage") or {}
        for name in usage:
            usage[name] += int(event_usage.get(name, 0))
    return usage


def invoke_run(context: dict[str, Any], arm: dict[str, Any], case: dict[str, Any], repetition: int) -> None:
    base = f"{arm['name']}__{case['id']}__r{repetition}"
    response_path = context["output_dir"] / f"{base}.response.json"
    if response_path.is_file():
        print(f"SKIP {base}")
        return
    trace_path = context["output_dir"] / f"{base}.trace.jsonl"
    command = build_codex_command(context, arm, response_path)
    started_at = now_ms()
    with context["prompt_path"].open(encoding="utf-8") as prompt, trace_path.open("w", encoding="utf-8") as trace:
        result = subprocess.run(command, stdin=prompt, stdout=trace, stderr=subprocess.STDOUT, text=True, check=False)
    metadata = {
        "arm": arm["name"], "model": arm["model"], "case_id": case["id"],
        "repetition": repetition, "started_at": started_at,
        "duration_ms": now_ms() - started_at, "exit_code": result.returncode,
        **read_usage(trace_path),
    }
    write_json(context["output_dir"] / f"{base}.meta.json", metadata)
    message = "DONE" if result.returncode == 0 else "FAILED"
    print(f"{message} {base}")


def build_codex_command(context: dict[str, Any], arm: dict[str, Any], response_path: Path) -> list[str]:
    return [
        context["codex"], "exec", "--ephemeral", "--ignore-user-config",
        "--skip-git-repo-check", "--sandbox", "read-only", "--cd", str(context["sandbox"]),
        "--model", arm["model"], "--output-schema", str(context["schema_path"]),
        "--output-last-message", str(response_path), "--json", "--color", "never", "-",
    ]


def build_run_config(args: argparse.Namespace, paths: dict[str, Path], arms: list[dict[str, Any]], arms_hash: str, codex: str) -> dict[str, Any]:
    return {
        "generated_at": now_ms(), "codex_path": codex,
        "codex_version": "dry-run" if codex == "dry-run" else command_version(codex),
        "repetitions": args.repetitions,
        "dry_run": args.dry_run, "arms": arms,
        **{f"{name}_path": str(path) for name, path in paths.items()},
        "cases_sha256": file_hash(paths["cases"]),
        "schema_sha256": file_hash(paths["schema"]),
        "skill_sha256": file_hash(paths["skill"]),
        "prompt_template_sha256": file_hash(paths["prompt_template"]),
        "arms_sha256": arms_hash,
    }


def assert_locked_config(config_path: Path, current: dict[str, Any]) -> None:
    if not config_path.is_file():
        return
    existing = read_json(config_path)
    for field in LOCKED_FIELDS:
        if existing.get(field) != current.get(field):
            raise EvalError(f"locked configuration mismatch: {field}")


def run_campaign(args: argparse.Namespace) -> None:
    paths = {
        "skill": Path(args.skill_path).resolve(), "cases": Path(args.cases_path).resolve(),
        "schema": Path(args.schema_path).resolve(),
        "prompt_template": Path(args.prompt_template_path).resolve(),
    }
    require_files(list(paths.values()))
    cases = validate_cases(read_json(paths["cases"]))
    arms, arms_hash = load_arms(args)
    skill = paths["skill"].read_text(encoding="utf-8-sig")
    template = paths["prompt_template"].read_text(encoding="utf-8-sig")
    validate_template(template)
    # --dry-run only renders prompts, so a machine without the Codex CLI must still succeed.
    offline = args.dry_run and not args.codex_path and not shutil.which("codex")
    codex = "dry-run" if offline else resolve_codex(args.codex_path)
    output_dir = Path(args.output_dir).resolve()
    output_dir.mkdir(parents=True, exist_ok=True)
    config = build_run_config(args, paths, arms, arms_hash, codex)
    config_path = output_dir / "run-config.json"
    assert_locked_config(config_path, config)
    write_json(config_path, config)
    sandbox = output_dir / ".empty-workspace"
    sandbox.mkdir(exist_ok=True)
    print(f"Using Codex CLI {config['codex_version']} at {codex}")
    prepare_runs(args, output_dir, sandbox, paths["schema"], codex, cases, arms, skill, template)


def prepare_runs(args: argparse.Namespace, output_dir: Path, sandbox: Path, schema_path: Path, codex: str, cases: list[dict[str, Any]], arms: list[dict[str, Any]], skill: str, template: str) -> None:
    for arm in arms:
        for case in cases:
            for repetition in range(1, args.repetitions + 1):
                base = f"{arm['name']}__{case['id']}__r{repetition}"
                prompt_path = output_dir / f"{base}.prompt.md"
                prompt_path.write_text(render_prompt(template, case, arm, skill), encoding="utf-8")
                if args.dry_run:
                    continue
                context = {
                    "output_dir": output_dir, "sandbox": sandbox,
                    "schema_path": schema_path, "codex": codex, "prompt_path": prompt_path,
                }
                invoke_run(context, arm, case, repetition)
    print(f"Prepared {len(arms) * len(cases) * args.repetitions} isolated runs in {output_dir}")


def test_expected(actual: Any, assertion: dict[str, Any]) -> bool:
    operation = assertion["op"]
    expected = assertion["value"]
    if operation == "eq":
        return actual == expected
    if operation == "in":
        return actual in expected
    if actual is None:
        return False
    if operation == "gte":
        try:
            return float(actual) >= float(expected)
        except (TypeError, ValueError):
            return False
    if operation == "lte":
        try:
            return float(actual) <= float(expected)
        except (TypeError, ValueError):
            return False
    raise EvalError(f"unknown assertion operator: {operation}")


def score_response(path: Path, case_map: dict[str, dict[str, Any]]) -> dict[str, Any] | None:
    match = RESPONSE_PATTERN.fullmatch(path.name)
    if not match:
        return None
    arm, case_id, repetition = match.groups()
    case = case_map.get(case_id)
    if not case:
        raise EvalError(f"unknown case in {path.name}")
    response = read_json(path)
    if response.get("case_id") != case_id:
        return {"arm": arm, "case_id": case_id, "repetition": int(repetition), "passed": 0, "criteria": len(case["assertions"]), "failures": [f"case_id mismatch: {response.get('case_id')}"]}
    decisions = {decision["id"]: decision for decision in response.get("decisions", [])}
    failures = []
    for assertion in case["assertions"]:
        decision = decisions.get(assertion["decision_id"], {})
        actual = decision.get(assertion["field"])
        if not test_expected(actual, assertion):
            failures.append(f"{assertion['decision_id']}.{assertion['field']} {assertion['op']} {assertion['value']}; got {actual}")
    return {"arm": arm, "case_id": case_id, "repetition": int(repetition), "passed": len(case["assertions"]) - len(failures), "criteria": len(case["assertions"]), "failures": failures}


def read_metadata(results_dir: Path, run: dict[str, Any]) -> dict[str, int]:
    name = f"{run['arm']}__{run['case_id']}__r{run['repetition']}.meta.json"
    path = results_dir / name
    if path.is_file():
        return read_json(path)
    return {"duration_ms": 0, "input_tokens": 0, "cached_input_tokens": 0, "output_tokens": 0}


def summarize_arm(results_dir: Path, name: str, runs: list[dict[str, Any]]) -> dict[str, Any]:
    passed = sum(run["passed"] for run in runs)
    criteria = sum(run["criteria"] for run in runs)
    metadata = [read_metadata(results_dir, run) for run in runs]
    return {
        "arm": name, "runs": len(runs), "passed": passed, "criteria": criteria,
        "score_pct": round(100 * passed / criteria, 1) if criteria else 0,
        "failed_runs": sum(bool(run["failures"]) for run in runs),
        "duration_ms": sum(item.get("duration_ms", 0) for item in metadata),
        "input_tokens": sum(item.get("input_tokens", 0) for item in metadata),
        "cached_input_tokens": sum(item.get("cached_input_tokens", 0) for item in metadata),
        "output_tokens": sum(item.get("output_tokens", 0) for item in metadata),
    }


def assert_locked_cases(results_dir: Path, cases_path: Path) -> None:
    config_path = results_dir / "run-config.json"
    if not config_path.is_file():
        return
    expected = read_json(config_path).get("cases_sha256")
    if expected and expected != file_hash(cases_path):
        raise EvalError("locked cases mismatch: scorer rubric differs from run configuration")


def markdown_summary(title: str, arms: list[dict[str, Any]], run_count: int) -> str:
    lines = [
        f"# {title}", "", f"Runs scored: {run_count}", "",
        "| Arm | Runs | Failed runs | Passed | Criteria | Score | Input tokens | Output tokens | Duration ms |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for arm in arms:
        lines.append(f"| {arm['arm']} | {arm['runs']} | {arm['failed_runs']} | {arm['passed']} | {arm['criteria']} | {arm['score_pct']}% | {arm['input_tokens']} | {arm['output_tokens']} | {arm['duration_ms']} |")
    lines.extend(["", "See `summary.json` for per-run assertion failures. Audit flagged failures manually without changing a locked confirmatory rubric."])
    return "\n".join(lines) + "\n"


def score_campaign(args: argparse.Namespace) -> None:
    results_dir = Path(args.results_dir).resolve()
    cases_path = Path(args.cases_path).resolve()
    require_files([cases_path])
    assert_locked_cases(results_dir, cases_path)
    cases = validate_cases(read_json(cases_path))
    case_map = {case["id"]: case for case in cases}
    runs = [score_response(path, case_map) for path in results_dir.glob("*.response.json")]
    runs = [run for run in runs if run is not None]
    arm_names = sorted({run["arm"] for run in runs})
    arms = [summarize_arm(results_dir, name, [run for run in runs if run["arm"] == name]) for name in arm_names]
    write_json(results_dir / "summary.json", {"generated_at": now_ms(), "title": args.title, "arms": arms, "runs": runs})
    (results_dir / "summary.md").write_text(markdown_summary(args.title, arms, len(runs)), encoding="utf-8")
    print(f"Scored {len(runs)} responses across {len(arms)} arms")


def add_run_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--skill-path", required=True)
    parser.add_argument("--cases-path", required=True)
    parser.add_argument("--schema-path", required=True)
    parser.add_argument("--prompt-template-path", required=True)
    parser.add_argument("--cheap-model")
    parser.add_argument("--strong-model")
    parser.add_argument("--arms-path")
    parser.add_argument("--repetitions", type=int, default=5, choices=range(1, 101))
    parser.add_argument("--output-dir", default=".artifacts/skill-eval")
    parser.add_argument("--codex-path")
    parser.add_argument("--dry-run", action="store_true")
    parser.set_defaults(handler=run_campaign)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(required=True)
    add_run_arguments(subparsers.add_parser("run"))
    score = subparsers.add_parser("score")
    score.add_argument("--results-dir", required=True)
    score.add_argument("--cases-path", required=True)
    score.add_argument("--title", default="Skill evaluation summary")
    score.set_defaults(handler=score_campaign)
    return parser


def main() -> int:
    try:
        args = build_parser().parse_args()
        args.handler(args)
        return 0
    except (EvalError, OSError, ValueError, json.JSONDecodeError) as error:
        print(f"skill-eval: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
