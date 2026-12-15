#!/usr/bin/env bash
# task-diff.sh: one entry per worktree, listing committed, uncommitted and untracked changes against origin/<base>;
# folders that are not worktrees (artifacts/) are skipped.
. "$(dirname "$0")/lib.sh"
R=$(fake_root task-diff.sh)
g() { git -c user.name=t -c user.email=t@t "$@" >/dev/null 2>&1; }
printf 'repos:\n  r:\n    branch: main\n' > "$R/repos.yml"
git init -q --bare -b main "$R/origin.git"
g clone "$R/origin.git" "$R/repos/r"; printf 'a\nb\n' > "$R/repos/r/old.txt"
g -C "$R/repos/r" add .; g -C "$R/repos/r" commit -m init; g -C "$R/repos/r" push origin HEAD:main
w="$R/tasks/t/r"; g -C "$R/repos/r" worktree add -b feat "$w" origin/main
printf 'x\n' > "$w/committed.txt"; g -C "$w" add .; g -C "$w" commit -m feat
printf 'a\nc\n' > "$w/old.txt"; printf 'n\n' > "$w/new.txt"; mkdir -p "$R/tasks/t/artifacts"
out=$(FACTORY_ROOT="$R" bash "$R/scripts/task-diff.sh" t)
ok repos "$(jq -c '[.[] | {repo, branch, base, ahead}]' <<<"$out")" '[{"repo":"r","branch":"feat","base":"main","ahead":1}]'
ok files "$(jq -c '[.[0].files[] | [.path, .status, .add, .del, (.untracked // false)]] | sort' <<<"$out")" \
  '[["committed.txt","A",1,0,false],["new.txt","A",0,0,true],["old.txt","M",1,1,false]]'
rm -rf "$R"; finish
