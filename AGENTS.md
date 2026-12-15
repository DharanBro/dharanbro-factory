# dharanbro-factory

End-to-end dev pipeline: Jira key or plain-text idea -> research -> plan -> plan review -> grill (human) -> execute -> design review (frontend, senior designer) -> UI and functional test (frontend, senior SDET) -> code review -> CI check -> PRs. Entry point: `skills/factory/SKILL.md`; stage playbooks in `skills/`.

## Rules (all sessions, leads and workers)
- Self-contained: never read or edit anything outside this folder, except the repo checkouts under `repos/` and `tasks/`.
- Handoff is via files in `tasks/<id>/`. Workers keep chat terse, put detail in files, and finish with `scripts/worker-done.sh`. Files, code, commits and PR text are normal prose.
- Invoke helper scripts as `bash <abs>/scripts/<name>.sh` so permissions match.
- Stop processes by PID only (`kill <pid>`, with the PID from a pid file or `lsof -ti :<port>`); never type `pkill` or `killall` in a command (the helper scripts may keep theirs). macOS `pkill` reads everything after the first pattern as more patterns, so `pkill -f "<pattern>" -P 1` matched every process with a `1` in its command line and killed 100+ processes across all sessions.
- Read only the files your stage lists as inputs. Prefer grep/targeted reads over whole files.
- Commits: Conventional Commits, Jira id (or idea slug) as scope, e.g. `feat(DP-1234): add status filter`. Never force-push; never push to the base branch.
- Before every push and on every resume, `git fetch` and merge the base branch (`bash scripts/base-branch.sh <task> <repo>`; a task override can point it at another PR's branch for a stacked PR) into the PR branch (merge, not rebase), resolve conflicts, re-run gates, then push.
- Tokens live in `secrets.env` (gitignored, loaded by `scripts/lib.sh`). Use them only through scripts (e.g. `scripts/jira.sh`); never print, log, or commit them.
- `repos.yml`, `repos/`, `tasks/` (each task keeps its own browser profile in `tasks/<id>/.browser-profile/`) are local and gitignored.
