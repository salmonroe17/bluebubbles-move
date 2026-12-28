#!/bin/zsh
# Installs BlueBubbles and restores the settings. Doesn't start it.
source "${0:A:h}/common.zsh" || exit 1
VERSION="1.9.12"
if [[ "$(uname -m)" == arm64 ]]; then
  FILE="BlueBubbles-$VERSION-arm64.dmg"; SHA="923b562d2c945e7bb587576902f39af1456ec746b041090a397296e0786d5d43"
else
  FILE="BlueBubbles-$VERSION.dmg"; SHA="6858a914e3d2e7fd40b1ecf5d24ea4789ea0e33af6b3ad2bf1a940e090abff57"
fi
URL="https://github.com/BlueBubblesApp/bluebubbles-server/releases/download/v$VERSION/$FILE"
OS="$(sw_vers -productVersion)"; MAJOR="${OS%%.*}"

say_step "Setting up BlueBubbles on this Mac (macOS $OS)"
(( MAJOR >= 11 )) || die "This needs macOS 11 or later."
running && die "BlueBubbles is running here. Quit it, then run this again."

TMP="$(mktemp -d)" || die "Couldn't make a temporary folder."
mkdir "$TMP/set" "$TMP/app"
cleanup() {
  hdiutil detach -quiet "$TMP/set" 2>/dev/null
  hdiutil detach -quiet "$TMP/app" 2>/dev/null
  # Only clear up once nothing is mounted inside.
  mount | grep -qF "$TMP/" || rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

SRC="$1"
if [[ -z "$SRC" ]]; then
  read -r "SRC?Drag 'BlueBubbles settings.dmg' into this window and press Return: " || die "Cancelled."
  SRC="${(Q)SRC}"; SRC="${SRC%% }"
fi
[[ -f "$SRC" ]] || die "Can't find that file: $SRC"
read -rs "P?Passphrase: " || die "Cancelled."; print
printf '%s' "$P" | hdiutil attach -quiet -stdinpass -nobrowse -readonly -mountpoint "$TMP/set" "$SRC" || die "Couldn't open it. Check the passphrase."
cp "$TMP/set/config.db" "$TMP/config.db" || die "That file has no BlueBubbles settings in it."
N="$TMP/config.db"
[[ "$(sqlite3 "$N" 'PRAGMA integrity_check;' </dev/null)" == ok ]] || die "The settings are damaged. Run step 1 again."
ok "Opened the settings"

say_step "Connection service"
PROXY="$(cfg_get "$N" proxy_service)"
print -r -- "The old Mac used: ${PROXY:-none}"
NEED=0
[[ "$PROXY" == cloudflare ]] && NEED=15
[[ "$PROXY" == zrok ]] && NEED=14
if (( MAJOR < NEED )); then
  warn "$PROXY needs macOS $NEED or later, so it can't be used here."
  print -r -- "  1) ngrok: free account needed, 1 GB a month on the free plan"
  print -r -- "  2) Your own address: you already have a domain, port forwarding or similar"
  while true; do
    read -r "C?Choose 1 or 2: " || die "Cancelled."
    [[ "$C" == [12] ]] && break
  done
  if [[ "$C" == 1 ]]; then
    PROXY=ngrok
    cfg_set "$N" server_address ""
    if [[ -z "$(cfg_get "$N" ngrok_key)" ]]; then
      print -r -- "Get your token at https://dashboard.ngrok.com/get-started/your-authtoken"
      read -rs "T?Paste it here (it stays hidden): " || die "Cancelled."; print
      T="${T//[[:space:]]/}"; [[ -n "$T" ]] || die "No token given."
      cfg_set "$N" ngrok_key "$T"
    fi
  else
    PROXY=dynamic-dns
    read -r "A?Full address, such as https://messages.example.com: " || die "Cancelled."
    [[ "$A" == http://* || "$A" == https://* ]] || die "The address has to start with http:// or https://"
    cfg_set "$N" server_address "${A%/}"
  fi
  cfg_set "$N" proxy_service "$PROXY"
fi
ok "Using $PROXY"

# These depend on the Mac, so they start switched off here. Step 4 sets up auto-start.
[[ "$(cfg_get "$N" enable_private_api)" == 1 || "$(cfg_get "$N" enable_ft_private_api)" == 1 ]] &&
  warn "Private API was on. It's off for now, because this Mac has to be prepared for it first."
cfg_set "$N" enable_private_api 0
cfg_set "$N" enable_ft_private_api 0
cfg_set "$N" start_via_terminal 0
cfg_set "$N" auto_start 0
cfg_set "$N" auto_start_method unset

say_step "BlueBubbles app"
if [[ -d "$APP" ]]; then
  ok "Already installed: $(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null)"
else
  ask "Download $FILE (about 300 MB) from BlueBubbles' GitHub page?" || die "Nothing was changed."
  curl -fL --progress-bar -o "$TMP/bb.dmg" "$URL" </dev/null || die "The download failed."
  GOT="$(shasum -a 256 "$TMP/bb.dmg" | cut -d' ' -f1)"
  [[ "$GOT" == "$SHA" ]] || die "The download doesn't match the published file, so it wasn't installed."
  ok "Download matches the published file"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$TMP/app" "$TMP/bb.dmg" </dev/null || die "Couldn't open the download."
  ditto "$TMP/app/BlueBubbles.app" "$APP" || die "Couldn't copy the app to Applications."
  codesign --verify --deep --strict "$APP" 2>/dev/null || die "The installed app failed its signature check. Don't open it."
  ok "Installed"
fi

say_step "Restoring settings"
if [[ -e "$DATA" ]]; then
  KEEP="$DATA.before-move-$(date +%Y%m%d-%H%M%S)"
  mv "$DATA" "$KEEP" || die "Couldn't set aside the settings already here."
  warn "Settings already on this Mac were kept at: $KEEP"
fi
mkdir -p "$DATA" && cp "$N" "$DB" || die "Couldn't write the settings."
for d in FCM Certs; do
  [[ -d "$TMP/set/$d" ]] && { cp -R "$TMP/set/$d" "$DATA/$d" || die "Couldn't restore $d." }
done
chmod -R u+rwX "$DATA"
ok "Settings and Firebase files are in place"

say_step "Staying awake"
print -r -- "This stops the Mac sleeping and restarts it after a power cut. It needs your Mac password."
if ask "Change those now?"; then
  sudo pmset -a sleep 0 && ok "Won't sleep" || warn "Couldn't change the sleep setting."
  sudo pmset -a autorestart 1 && ok "Restarts after a power cut" || warn "This Mac doesn't support restarting after a power cut."
fi
fdesetup status 2>/dev/null | grep -q "FileVault is On" &&
  warn "FileVault is on, so after a restart BlueBubbles stays offline until someone logs in."

say_step "Your part"
cat <<TXT
  1. Messages: sign in with the same Apple Account, turn on Messages in iCloud
     and send a test message.
  2. System Settings > Privacy & Security > Full Disk Access: click +, add BlueBubbles.
  3. On your iPhone, for green bubbles: turn this Mac on under Text Message Forwarding.
  4. Run step 3 on the old Mac, then step 4 here.
Don't open BlueBubbles yet. Two servers at once can overwrite each other's address.
TXT
if ask "Open Messages and the Full Disk Access screen now?"; then
  open -a Messages
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
fi
