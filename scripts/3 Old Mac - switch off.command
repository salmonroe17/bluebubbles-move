#!/bin/zsh
# Stops BlueBubbles and its auto-start. Deletes nothing.
source "${0:A:h}/common.zsh" || exit 1
say_step "Switching off BlueBubbles on this Mac"
[[ -f "$DB" ]] || die "No BlueBubbles settings found for this user. Is this the old Mac?"
print -r -- "Your devices go offline until you finish step 4 on the new Mac."
ask "Is this the OLD Mac, and is step 2 finished on the new one?" || die "Nothing was changed."

osascript -e 'quit app "BlueBubbles"' >/dev/null 2>&1
for i in {1..15}; do running || break; sleep 1; done
if [[ -f "$AGENT" ]]; then
  launchctl bootout "gui/$UID/$LABEL" 2>/dev/null
  mv "$AGENT" "$DATA/$LABEL.plist.off" || die "Couldn't turn off auto-start."
  ok "Auto-start is off (kept as $LABEL.plist.off in the BlueBubbles settings folder)"
fi
running && pkill -KILL -f "BlueBubbles.app/Contents/MacOS/"
for i in {1..5}; do running || break; sleep 1; done
running && die "BlueBubbles is still running. Quit it from its menu bar icon, then run this again."
ok "BlueBubbles is stopped"
if [[ "$(cfg_get "$DB" auto_start_method)" == login-item ]]; then
  warn "It also opens at login. Remove BlueBubbles under Login Items in System Settings."
fi
print -r -- ""
print -r -- "Now run step 4 on the new Mac. To go back, stop BlueBubbles there and open it here."
