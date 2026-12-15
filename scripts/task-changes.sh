#!/usr/bin/env bash
# task-changes.sh <task>   New Herdr app only: open the "Task changes" panel (herdr/task-changes) to the right of
# the task's lead: every worktree's branch diff against its base, committed and uncommitted (scripts/task-diff.sh).
# Copies the panel into the app's mods/ first, so edits to herdr/task-changes reach the app on the next launch.
# launch-lead.sh runs it for every new lead; run it by hand for a lead that is already running.
. "$(dirname "$0")/lib.sh"
task="${1:?}"; src="$ROOT/herdr/task-changes"; dst="${HERDR_APP_HOME:-$HOME/.config/herdr-app}/mods/task-changes"
mkdir -p "$dst"
# mod.json first: the app docks a new mod folder by its mod.json ("place": "none" keeps it out of the layout).
for f in mod.json main.js; do cmp -s "$src/$f" "$dst/$f" || cp "$src/$f" "$dst/$f"; done
lead=$(hc ls --json --label "factory.task=$task" --label factory.tab=lead | jq -r '.terminals[0].address // empty')
[ -n "$lead" ] || { echo "no running lead for $task" >&2; exit 1; }
pane=$(herdr-app ls | jq -r --arg t "$lead" 'first(.spaces[].tabs[].terminals[] | select(.terminal == $t) | .pane) // empty')
[ -n "$pane" ] || { echo "lead $lead has no pane in the Herdr window" >&2; exit 1; }
herdr-app "do" pane.split "$(jq -nc --arg p "$pane" --arg t "$task" --arg r "$ROOT" \
  '{direction: "right", pane: $p, mod: "task-changes", props: {task: $t, root: $r}}')" >/dev/null
echo "task changes panel beside $lead"
