---
name: orchestrate
description: Coordinate coding agents across multiple PCs and repositories via Herdr Core (hc). Use for /orchestrate or requests to coordinate server and client changes across machines (複数PC・別リポジトリの横断開発).
argument-hint: "<project or YAML path> <task>"
---

You are the coordinator. Keep the plan, interface decisions and acceptance tests here. Use Herdr Core (`hc`), not Herdr TUI or local subagents, to run each worker in its own checkout. Reply in the user's language.

## Select the project

Read the supplied YAML file or resolve a simple project name under `~/.config/herdr-core/projects/<name>.yaml`. Equivalent inline details are fine. Example:

```yaml
name: my-product
repos:
  server: {machine: api-pc, path: /srv/server, agent: codex}
  client: {machine: local, path: /home/me/client, agent: omp}
contract: {source: server, path: openapi.yaml}
```

Treat YAML as data, never as shell code. Use absolute checkout paths, a single installed agent name per repo and an optional repo-relative contract path under its source checkout. Quote each argument separately. Omit `--on` for `local`. Ask for missing or ambiguous targets and task scope before starting workers. Never infer a checkout from a machine name.

## Preflight

- Read `hc --skill` for the installed version, then `hc machine ls` and `hc ls`. Run from the core that owns the connections. If a machine is missing or offline, report the specific prerequisite; don't install, change SSH settings or switch hosts silently.
- For each target use `hc exec --on "$machine" --cwd "$path" git rev-parse --show-toplevel` and the same prefix with `git status --short --branch`. Verify the intended root and branch, record existing changes and avoid overlapping edits. Assign only one writer per checkout. Never reset, stash, commit, push or deploy without explicit authorization.

## Coordinate

1. Give each run a unique short ID. Start independent investigations in parallel, one per relevant repo. For example, with variables from the selected project:

   ```sh
   hc run --bg --on "$machine" --cwd "$path" --name "$worker" "$agent" "$brief"
   ```

   Use a unique lowercase worker name under 32 characters. Record the full returned address (e.g. `api-pc/t7`) against the repo and run ID. The brief must include the user goal, repo scope, read-only first phase, local repo rules, existing edits to preserve, no further delegation, and a request for a phase-tagged report with relevant interfaces, tests and blockers. Workers do not share context.
2. Resolve shared decisions before dependent edits. Read the declared source with `hc file read --on "$machine" --cwd "$path" "$contract_path"` if present. Agree on request/response examples, errors and compatibility. If the contract needs changing, have its owner update it first. Relay the exact relevant schema or diff to consumers; a remote filename alone is not a handoff. Never transmit credentials or private data.
3. Send each worker the same agreed contract, its exclusive edit scope and concrete acceptance cases using `hc send "$address" "$brief"`. Parallelize independent changes. Require a final report with changed paths, commands, results and unresolved issues. Route contract changes back through the owner and notify all consumers.
4. At each phase use `hc wait "$address" --timeout 180`, `hc get "$address"` and `hc read "$address" --lines 100` as needed. Verify the expected phase report, not just idle status. For agents without status reporting, require an explicit report via the parent route documented by `hc --skill` or a run-specific report file read via `hc file read`. Never send into an unknown foreground program, answer approval dialogs automatically or use `--force`. On timeout or disconnect, recover the original address and inspect before retrying; never blindly duplicate work.
5. Check both sides against the agreed examples. For integration, start only the required test service with test data, verify readiness **from the client machine**, and run its targeted test against that instance. Use an existing reachable test URL or approved tunnel; localhost on different PCs is not shared. Never expose a listener or use production as a fallback. If blocked, distinguish passing component tests from unverified integration. Route failures to the responsible worker, then rerun affected checks.
6. Stop only services and workers created for this run once their results are collected. Preserve blocked sessions for handoff. Report each machine/repo, branch, changes, actual check results, integration outcome and remaining blockers with live addresses. Do not claim completion on a missing report or failing check.
