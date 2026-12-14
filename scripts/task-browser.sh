#!/usr/bin/env bash
# task-browser.sh <task> start|stop|endpoint
# One long-lived headless Chrome for Testing per task, on the task's profile (tasks/<task>/.browser-profile).
# UI workers attach to it over CDP instead of launching their own Chrome, so a login survives between stages.
# Apps behind Auth0 keep a short access token and a refresh token that expires after a few idle hours; a keep-alive
# opens the task's app URL (work/browser.url; extra Chrome args in work/browser.args, both written by ui-login.sh)
# every KEEPALIVE_SECS, and that page load renews the tokens, so one manual login lasts the whole task.
#   start     start it if not running (idempotent); prints the CDP endpoint
#   endpoint  print the CDP endpoint, exit 1 if not running
#   stop      stop Chrome and the keep-alive
set -euo pipefail
ROOT="${FACTORY_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
task="${1:?task}"; cmd="${2:?start|stop|endpoint}"
td="$ROOT/tasks/$task"; [ -d "$td" ] || { echo "no task dir tasks/$task" >&2; exit 2; }
prof="${FACTORY_BROWSER_PROFILE:-$td/.browser-profile}"; w="$td/work"; mkdir -p "$prof" "$w"
KEEPALIVE_SECS="${KEEPALIVE_SECS:-1200}"

endpoint() {   # Chrome writes its chosen port to DevToolsActivePort when started with --remote-debugging-port=0
  local port; port=$(head -1 "$prof/DevToolsActivePort" 2>/dev/null) || return 1
  curl -sf -m 3 "http://127.0.0.1:$port/json/version" >/dev/null || return 1
  echo "http://127.0.0.1:$port"
}
stop() {
  [ -f "$w/browser-keepalive.pid" ] && kill "$(cat "$w/browser-keepalive.pid")" 2>/dev/null || true
  [ -f "$w/browser.pid" ] && kill "$(cat "$w/browser.pid")" 2>/dev/null || true
  pkill -f -- "--user-data-dir=$prof( |$)" 2>/dev/null || true   # any other Chrome on this profile (a visible login window too)
  for _ in $(seq 1 20); do pgrep -f -- "--user-data-dir=$prof( |$)" >/dev/null || break; sleep 0.5; done
  rm -f "$w/browser.pid" "$w/browser-keepalive.pid" "$prof/DevToolsActivePort"
}

case "$cmd" in
  endpoint) endpoint ;;
  stop) stop ;;
  start)
    endpoint && exit 0
    stop   # stale or visible Chrome holds the profile lock
    chrome=$(bash "$(dirname "$0")/chrome-path.sh")
    # No --use-mock-keychain: cookies saved by ui-login.sh are encrypted with the real macOS keychain.
    extra=(); [ -s "$w/browser.args" ] && while IFS= read -r a; do [ -n "$a" ] && extra+=("$a"); done < "$w/browser.args"
    nohup "$chrome" --headless=new --user-data-dir="$prof" --remote-debugging-port=0 \
      --no-first-run --no-default-browser-check ${extra[@]+"${extra[@]}"} about:blank > "$w/browser.log" 2>&1 &
    echo $! > "$w/browser.pid"
    for _ in $(seq 1 40); do ep=$(endpoint) && break; sleep 0.5; done
    [ -n "${ep:-}" ] || { echo "task browser did not start; see $w/browser.log" >&2; exit 1; }
    # Keep-alive: open the app URL in a throwaway tab, give silent auth time to run, close it.
    nohup bash -c '
      while kill -0 "$1" 2>/dev/null; do
        sleep "$2"
        url=$(cat "$3" 2>/dev/null) || continue
        id=$(curl -sf -m 5 -X PUT "$4/json/new?$url" | jq -r .id) || continue
        sleep 45; curl -sf -m 5 "$4/json/close/$id" >/dev/null || true
      done' _ "$(cat "$w/browser.pid")" "$KEEPALIVE_SECS" "$w/browser.url" "$ep" >/dev/null 2>&1 &
    echo $! > "$w/browser-keepalive.pid"
    echo "$ep" ;;
  *) echo "usage: task-browser.sh <task> start|stop|endpoint" >&2; exit 2 ;;
esac
