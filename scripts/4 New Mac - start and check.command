#!/bin/zsh
# Starts BlueBubbles, sets auto-start and checks that it works.
source "${0:A:h}/common.zsh" || exit 1
WAIT="${BB_WAIT:-90}"
say_step "Starting BlueBubbles"
[[ -f "$DB" && -d "$APP" ]] || die "Run step 2 on this Mac first."
ask "Is BlueBubbles switched off on the old Mac (step 3)?" || die "Do that first."
ask "Is Messages signed in here, and is BlueBubbles on in Full Disk Access?" || die "Do that first."

EXE="$APP/Contents/MacOS/$(defaults read "$APP/Contents/Info" CFBundleExecutable 2>/dev/null)"
[[ -x "$EXE" ]] || die "The BlueBubbles app looks incomplete."
if [[ ! -f "$AGENT" ]]; then
  running && die "BlueBubbles is already open. Quit it, then run this again."
  mkdir -p "${AGENT:h}"
  # The same file BlueBubbles writes when you choose Launch Agent.
  cat > "$AGENT" <<XML || die "Couldn't set up auto-start."
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>AssociatedBundleIdentifiers</key><array><string>com.BlueBubbles.BlueBubbles-Server</string></array>
  <key>Label</key><string>$LABEL</string>
  <key>Program</key><string>$EXE</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/><key>Crashed</key><true/></dict>
</dict>
</plist>
XML
  chmod 644 "$AGENT"
  cfg_set "$DB" auto_start_method launch-agent
fi
if ! running; then
  launchctl enable "gui/$UID/$LABEL"
  launchctl bootstrap "gui/$UID" "$AGENT" 2>/dev/null || launchctl kickstart "gui/$UID/$LABEL" || die "macOS wouldn't start BlueBubbles."
fi
ok "Started, and it will start again after a login or a crash"
print -r -- "If macOS asks to let BlueBubbles control Messages, allow it."

PORT="$(cfg_get "$DB" socket_port)"; PORT="${PORT:-1234}"
SCHEME=http; [[ "$(cfg_get "$DB" use_custom_certificate)" == 1 ]] && SCHEME=https
BASE="$SCHEME://localhost:$PORT/api/v1"
code() { curl -sk -o /dev/null -m 10 -w '%{http_code}' -H 'ngrok-skip-browser-warning: 1' "$1" </dev/null }
# The password goes in through stdin, and only ever to this Mac.
authed() {
  local pw; pw="$(cfg_get "$DB" password)"; pw="${pw//\\/\\\\}"; pw="${pw//\"/\\\"}"
  printf 'url = "%s"\nget\ndata-urlencode = "password=%s"\n' "$BASE/$1" "$pw" | curl -sk -o /dev/null -m 10 -w '%{http_code}' -K -
}

say_step "Checking"
BAD=0
R=000
for (( i = 0; i < WAIT; i += 3 )); do R="$(authed ping)"; [[ "$R" != 000 ]] && break; sleep 3; done
case "$R" in
  200) ok "The server answers and accepts your password" ;;
  401) warn "The server answers but refused the password. Set it again in BlueBubbles."; BAD=1 ;;
  *)   warn "No answer from the server yet. Look at the BlueBubbles window for a message."; BAD=1 ;;
esac
if [[ "$R" == 200 ]]; then
  [[ "$(authed chat/count)" == 200 ]] && ok "It can read your messages" ||
    { warn "It can't read your messages. Check Full Disk Access, then restart BlueBubbles."; BAD=1 }
  ADDR=""
  for (( i = 0; i < WAIT; i += 3 )); do ADDR="$(cfg_get "$DB" server_address)"; [[ -n "$ADDR" ]] && break; sleep 3; done
  # No password is sent here. A 401 means BlueBubbles itself replied.
  if [[ -n "$ADDR" && "$(code "$ADDR/api/v1/ping")" == 401 ]]; then ok "Reachable at $ADDR"
  else warn "Not reachable at ${ADDR:-any address yet}. Check the connection settings in BlueBubbles."; BAD=1; fi
fi
[[ -f "$DATA/FCM/client.json" && -f "$DATA/FCM/server.json" ]] && ok "Firebase files are here" ||
  { warn "Firebase files are missing. Set up Firebase in BlueBubbles."; BAD=1 }

print -r -- ""
if (( BAD )); then
  print -r -- "Something needs attention. Fix the lines marked ! and run this again."; exit 1
fi
print -r -- "All good. Last test: turn Wi-Fi off on your phone, send and receive a text and a photo,"
print -r -- "then restart this Mac and try once more. Keep the old Mac as it is for a few days."
print -r -- "Then delete 'BlueBubbles settings.dmg' from both Macs."
