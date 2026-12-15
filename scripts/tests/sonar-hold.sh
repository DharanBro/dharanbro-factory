#!/usr/bin/env bash
# sonar_hold: factory-sonar starts for the first holder and stops when the last one exits; a server that was
# already up (started by hand) is never stopped; a holder that died without releasing does not keep it up.
. "$(dirname "$0")/lib.sh"
R=$(fake_root); B="$R/fakebin"; H="$R/sonar/.hold"; mkdir -p "$B"
printf '#!/usr/bin/env bash\necho "$1" >> "$FAKE/docker.log"; if [ "$1" = start ]; then touch "$FAKE/up"; else rm -f "$FAKE/up"; fi\n' > "$B/docker"
printf '#!/usr/bin/env bash\n[ -f "$FAKE/up" ] && echo %s || exit 7\n' "'{\"status\":\"UP\"}'" > "$B/curl"
chmod +x "$B"/*
export FAKE="$R" PATH="$B:$PATH" FACTORY_ROOT="$R"
# hold <name>: a factory script that holds the server until $R/go-<name> exists
hold() { bash -c '. "$FACTORY_ROOT/scripts/lib.sh"; sonar_hold; until [ -f "$FAKE/go-$1" ]; do sleep 0.1; done' _ "$1"; }
holders() { for _ in $(seq 50); do [ "$(ls "$H" 2>/dev/null | wc -l | tr -d ' ')" = "$1" ] && return; sleep 0.1; done; }
log() { cat "$R/docker.log" 2>/dev/null | tr '\n' ' ' | sed 's/ $//'; rm -f "$R/docker.log"; }

touch "$R/go-a"; hold a
ok single-run "$(log)" "start stop"

touch "$R/up"; hold a
ok started-by-hand "$(log)" ""
rm -f "$R/up"

hold b & pb=$!; holders 1
hold c & pc=$!; holders 2
touch "$R/go-b"; wait $pb
ok overlap-first-exits "$(log)" "start"
touch "$R/go-c"; wait $pc
ok overlap-last-exits "$(log)" "stop"

bash -c 'exit 0' & dead=$!; wait $dead; touch "$H/$dead"
touch "$R/go-d"; hold d
ok dead-holder-ignored "$(log)" "start stop"
rm -rf "$R"
finish
