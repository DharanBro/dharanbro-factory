#!/usr/bin/env bash
# pr-screenshots.sh <task> <repo> <pr#>: push tasks/<task>/artifacts/ui/<repo>/*.png to an orphan branch
# assets/pr-<pr#> (repo precedent; keeps images out of the PR diff) and print a "## Screenshots" markdown
# section linking them by commit. Rows come from test-report-<repo>.md (| n | scenario | PASS/FAIL | file.png |).
# Prints nothing when the repo has no screenshots.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
task="$1"; repo="$2"; pr="$3"
td="$ROOT/tasks/$task"; dir="$td/artifacts/ui/$repo"
compgen -G "$dir/*.png" >/dev/null || exit 0
cd "$td/$repo"
export PATH="$HOME/.volta/bin:$PATH"
tree=$(for f in "$dir"/*.png; do printf '100644 blob %s\t%s\n' "$(git hash-object -w "$f")" "$(basename "$f")"; done | git mktree)
ref="refs/heads/assets/pr-$pr"; prev=""
git fetch -q origin "+$ref:refs/remotes/origin/assets/pr-$pr" 2>/dev/null && prev=$(git rev-parse "refs/remotes/origin/assets/pr-$pr")
if [ -n "$prev" ] && [ "$(git rev-parse "$prev^{tree}")" = "$tree" ]; then c=$prev   # rerun, same images
else
  c=$(git commit-tree "$tree" ${prev:+-p "$prev"} -m "chore($task): UI test screenshots for PR #$pr")   # on top: no force-push
  git push -q origin "${c}:$ref" >&2
fi
slug=$(git remote get-url origin | sed -E 's#(git@github.com:|https://github.com/)##; s#\.git$##')
python3 - "$td/artifacts/test-report-$repo.md" "$dir" "https://github.com/$slug/blob/$c" <<'EOF'
import os, re, sys
report, d, base = sys.argv[1:]
rows, seen = [], set()
if os.path.exists(report):
    for l in open(report):
        m = re.match(r'\|\s*(\d+)\s*\|\s*([^|]+?)\s*\|\s*(PASS|FAIL)\s*\|\s*(?:\S*/)?([\w.-]+\.png)', l)
        if m and os.path.exists(f"{d}/{m[4]}"):
            seen.add(m[4]); rows.append((f"{m[1]}. {m[2]} ({m[3]})", m[4]))
rows += [(f[:-4], f) for f in sorted(os.listdir(d)) if f.endswith('.png') and f not in seen]
print("## Screenshots\n\nFrom this branch's UI test run.\n\n| Scenario | Screenshot |\n|---|---|")
for name, f in rows:
    print(f'| {name} | <img width="480" src="{base}/{f}?raw=true"> |')
EOF
