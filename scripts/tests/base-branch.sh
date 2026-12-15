#!/usr/bin/env bash
# base-branch.sh / repos_json: a task's factory.override.yml `repos:` block overrides repos.yml for that task only.
. "$(dirname "$0")/lib.sh"
R=$(fake_root base-branch.sh)
printf 'repos:\n  r:\n    branch: master\n    remote: x\n' > "$R/repos.yml"
mkdir -p "$R/tasks/stacked" "$R/tasks/plain"
printf 'repos:\n  r:\n    branch: feat-parent\n' > "$R/tasks/stacked/factory.override.yml"
ok stacked "$(FACTORY_ROOT="$R" bash "$R/scripts/base-branch.sh" stacked r)" feat-parent
ok plain "$(FACTORY_ROOT="$R" bash "$R/scripts/base-branch.sh" plain r)" master
ok keeps-other-fields "$(FACTORY_ROOT="$R" bash -c '. "$0/scripts/lib.sh"; task=stacked; repos_json | jq -r .repos.r.remote' "$R")" x
rm -rf "$R"; finish
