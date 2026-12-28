# Shared by the four steps. Uses only tools that come with macOS.
emulate zsh
setopt NO_NOMATCH PIPE_FAIL
umask 077

DATA="$HOME/Library/Application Support/bluebubbles-server"
DB="$DATA/config.db"
AGENT="$HOME/Library/LaunchAgents/com.bluebubbles.server.plist"
APP="${BB_APP:-/Applications/BlueBubbles.app}"
LABEL="com.bluebubbles.server"

say_step() { print -r -- ""; print -r -- "==> $*" }
ok()       { print -r -- "  OK   $*" }
warn()     { print -r -- "  !    $*" }
die()      { print -r -- ""; print -r -- "STOPPED: $*"; exit 1 }
ask()      { local a; read -r "a?$1 [y/n] " || return 1; [[ "$a" == [yY]* ]] }

# Values are passed on stdin, so secrets never appear in the process list.
q()        { print -r -- "${1//\'/''}" }
cfg_get()  { print -r -- "SELECT value FROM config WHERE name='$(q "$2")';" | sqlite3 "$1" }
cfg_set()  {
  local n v; n="$(q "$2")"; v="$(q "$3")"
  print -r -- "INSERT OR REPLACE INTO config(name,value) VALUES('$n','$v');" | sqlite3 "$1" || die "Couldn't save the setting $2."
}
running()  { pgrep -f "BlueBubbles.app/Contents/MacOS/" >/dev/null }
