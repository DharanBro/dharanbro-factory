#!/usr/bin/env bash
# hc_state: after a reboot herdr-core keeps a dead agent's name on a plain login shell; that must read as finished,
# or launch-lead.sh only focuses the shell and never relaunches the lead.
. "$(dirname "$0")/lib.sh"
R=$(fake_root); mkdir -p "$R/bin"
cat > "$R/bin/hc" <<'EOF'
#!/usr/bin/env bash
case "$2" in
  agent)    echo '{"state":"live","argv":["zsh","-ic","exec \"$@\"","zsh","claude"],"status":null}' ;;
  working)  echo '{"state":"live","argv":["zsh","-ic","exec \"$@\"","zsh","claude"],"status":{"state":"working"}}' ;;
  restored) echo '{"state":"live","pid":7,"argv":["/bin/zsh","-l"],"foreground":{"pid":7},"status":null}' ;;
  resumed)  echo '{"state":"live","pid":7,"argv":["/bin/zsh","-l"],"foreground":{"pid":9},"status":{"state":"idle"}}' ;;
  exited)   echo '{"state":"finished","argv":["zsh","-ic","exec \"$@\"","zsh","claude"],"status":null}' ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$R/bin/hc"
st() { FACTORY_ROOT="$R" bash -c '. "$FACTORY_ROOT/scripts/lib.sh"; hc_state "$1"' _ "$1"; }
ok booting "$(st agent)" starting
ok working "$(st working)" working
ok restored-shell "$(st restored)" finished
ok resumed-in-shell "$(st resumed)" idle
ok exited "$(st exited)" finished
ok missing "$(st nope)" gone
rm -rf "$R"
finish
