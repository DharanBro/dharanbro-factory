#!/usr/bin/env bash
# cr-enabled.sh <repo> [task]   prints true|false: whether repos.yml has `coderabbit: true` for the repo (default off), with the task's factory.override.yml `repos:` block applied when a task is given.
. "$(dirname "$0")/lib.sh"
repos_json "${2:-}" | jq -r --arg r "${1:?repo}" '.repos[$r].coderabbit == true'
