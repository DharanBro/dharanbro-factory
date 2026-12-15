#!/usr/bin/env bash
# base-branch.sh <task> <repo>   the repo's base branch for this task: repos.<repo>.branch from
# tasks/<task>/factory.override.yml (e.g. a stacked PR on another PR's branch), else from repos.yml.
. "$(dirname "$0")/lib.sh"
task="${1:?task}"; repo="${2:?repo}"
repos_json "$task" | jq -r --arg r "$repo" '.repos[$r].branch // "main"'
