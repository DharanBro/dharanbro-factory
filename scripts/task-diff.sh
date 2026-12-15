#!/usr/bin/env bash
# task-diff.sh <task>   What the task changed in each of its worktrees (tasks/<task>/<folder>), as one JSON array:
# [{repo, dir, branch, base, mb, ahead, files: [{path, status, add, del, untracked?}]}]. Diffs run against the merge
# base with origin/<base>, so they cover committed and uncommitted work; untracked files count as added (add 0 until
# the panel reads them). Read-only: no fetch, no index refresh. Drawn by the Herdr app panel herdr/task-changes.
. "$(dirname "$0")/lib.sh"
task="${1:?}"; rj=$(repos_json)
g() { git -C "$wt" --no-optional-locks -c core.fsmonitor=false -c core.quotePath=false "$@"; }
for wt in "$ROOT/tasks/$task"/*/; do
  wt="${wt%/}"; [ -e "$wt/.git" ] || continue
  # The clone a worktree belongs to names the repo; the folder may not (e.g. app-release for a second worktree of app).
  repo=$(basename "$(dirname "$(g rev-parse --path-format=absolute --git-common-dir)")")
  base=$(jq -r --arg r "$repo" '.repos[$r].branch // empty' <<<"$rj")
  [ -n "$base" ] || base=$(g symbolic-ref -q --short refs/remotes/origin/HEAD | sed 's#^origin/##') || base=main
  mb=$(g merge-base HEAD "origin/$base" 2>/dev/null || g rev-parse HEAD)
  jq -n --arg repo "$repo" --arg dir "$wt" --arg branch "$(g branch --show-current)" --arg base "$base" --arg mb "$mb" \
    --arg ahead "$(g rev-list --count "$mb..HEAD")" --arg st "$(g diff --name-status --no-renames "$mb")" \
    --arg num "$(g diff --numstat --no-renames "$mb")" --arg new "$(g ls-files --others --exclude-standard)" '
    def rows($s): $s | split("\n") | map(select(length > 0) | split("\t"));
    (rows($num) | map({key: (.[2:] | join("\t")), value: {add: (.[0] | tonumber? // 0), del: (.[1] | tonumber? // 0)}}) | from_entries) as $n
    | {repo: $repo, dir: $dir, branch: $branch, base: $base, mb: $mb, ahead: ($ahead | tonumber),
       files: ((rows($st) | map({path: (.[1:] | join("\t")), status: .[0][0:1]}))
               + (rows($new) | map({path: .[0], status: "A", untracked: true}))
               | map(. + ($n[.path] // {add: 0, del: 0})))}'
done | jq -s .
