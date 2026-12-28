#!/bin/zsh
# Copies BlueBubbles settings into an encrypted file. Leaves BlueBubbles running.
source "${0:A:h}/common.zsh" || exit 1
say_step "Copying BlueBubbles settings from this Mac"
[[ -f "$DB" ]] || die "No BlueBubbles settings found for this user. Run this on the old Mac, signed in as the user that runs BlueBubbles."

OUT="${BB_OUT:-$HOME/Desktop}/BlueBubbles settings.dmg"
[[ -e "$OUT" ]] && die "There's already a file at $OUT. Move it away first."

TMP="$(mktemp -d)" || die "Couldn't make a temporary folder."
trap 'rm -rf "$TMP"' EXIT
trap 'exit 1' INT TERM
mkdir "$TMP/s"
# .backup takes a consistent copy even while the server is using the file.
sqlite3 "$DB" ".backup '$TMP/s/config.db'" </dev/null || die "Couldn't copy the settings."
[[ "$(sqlite3 "$TMP/s/config.db" 'PRAGMA integrity_check;' </dev/null)" == ok ]] || die "The settings file looks damaged."
ok "Settings"
for d in FCM Certs; do
  [[ -d "$DATA/$d" ]] && { cp -R "$DATA/$d" "$TMP/s/$d" || die "Couldn't copy $d." }
done
if [[ -f "$DATA/FCM/client.json" && -f "$DATA/FCM/server.json" ]]; then ok "Firebase files"
else warn "Firebase files not found. You'll need to do the Firebase setup in BlueBubbles on the new Mac."; fi
[[ -f "$HOME/bluebubbles.yml" ]] && warn "You also have a bluebubbles.yml in your home folder. It isn't copied, because it can hold paths that only exist here."

print -r -- ""
print -r -- "Choose a passphrase to lock the file. It holds your server password and a secret Firebase key."
while true; do
  read -rs "P1?Passphrase (12 characters or more): " || die "Cancelled."; print
  (( ${#P1} >= 12 )) || { warn "Too short."; continue }
  read -rs "P2?Same again: " || die "Cancelled."; print
  [[ "$P1" == "$P2" ]] && break
  warn "Those didn't match."
done
printf '%s' "$P1" | hdiutil create -quiet -encryption AES-256 -stdinpass -fs HFS+ -volname "BlueBubbles settings" -srcfolder "$TMP/s" "$OUT" || die "Couldn't make the encrypted file."

say_step "Done"
print -r -- "Made: $OUT"
print -r -- "Connection service here: $(cfg_get "$DB" proxy_service)"
print -r -- "BlueBubbles is still running on this Mac. Move that file and this folder to the new Mac, then run step 2 there."
