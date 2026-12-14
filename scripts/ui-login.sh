#!/usr/bin/env bash
# ui-login.sh <task> <url> [chrome args...]   open a VISIBLE Chrome for Testing on the task's own profile (tasks/<task>/.browser-profile) so you can log in
# (Auth0 etc). Quit the window (Cmd+Q) when done: the script then starts the task's long-lived headless browser
# (task-browser.sh), which keeps the session alive for later UI stages, so one login lasts the whole task.
set -euo pipefail
ROOT="${FACTORY_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
task="${1:?task}"; url="${2:?url}"; shift 2   # extra args go to Chrome, e.g. --host-resolver-rules for a local port
prof="$ROOT/tasks/$task/.browser-profile"   # same per-task profile run-stage.sh gives ui_test/design_review
[ -d "$ROOT/tasks/$task" ] || { echo "no task dir tasks/$task" >&2; exit 2; }
mkdir -p "$prof" "$ROOT/tasks/$task/work"
echo "$url" > "$ROOT/tasks/$task/work/browser.url"   # keep-alive target
printf '%s\n' "$@" > "$ROOT/tasks/$task/work/browser.args"   # the headless browser gets the same extra args
bash "$(dirname "$0")/task-browser.sh" "$task" stop   # the headless browser holds the profile lock
"$(bash "$(dirname "$0")/chrome-path.sh")" --user-data-dir="$prof" "$@" "$url" || true
bash "$(dirname "$0")/task-browser.sh" "$task" start
