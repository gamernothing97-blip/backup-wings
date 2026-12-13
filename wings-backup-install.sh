#!/usr/bin/env bash
# =====================================================================
#  Wings Backup & Setup Tool - installer
#  Created & Developed by lord_diablo
#  Run as root:  sudo bash wings-backup-install.sh
#  Afterwards open the tool with:  wingsbackup
# =====================================================================
[ "$(id -u)" = 0 ] || { echo "Run as root: sudo bash wings-backup-install.sh"; exit 1; }
BRAND="Created & Developed by lord_diablo"

# ---------------- DIABLO ANIMATION LIBRARY (logo intro + live progress panel) ----------------
# Installed once, used by this installer and by the wingsbackup tool.
mkdir -p /usr/local/lib
cat > /usr/local/lib/diablo-loader.sh.new <<'EOF_LIB'
#!/usr/bin/env bash
# =====================================================================
#  DIABLO LOADER library - logo intro + live progress panel
#  Created & Developed by lord_diablo
#  Used by: wingsbackup (sourced). Demo: bash /usr/local/lib/diablo-loader.sh
# =====================================================================
BRAND="${BRAND:-Created & Developed by lord_diablo}"

# ---------------- helpers ----------------
# hb VAR BYTES -> "4.53 GB" / "12.00 MB" / "800.00 KB" / "12 B"
hb() {
  local b=${2:-0}
  if   ((b >= 1073741824)); then printf -v "$1" '%d.%02d GB' $((b / 1073741824)) $((b % 1073741824 * 100 / 1073741824))
  elif ((b >= 1048576));    then printf -v "$1" '%d.%02d MB' $((b / 1048576)) $((b % 1048576 * 100 / 1048576))
  elif ((b >= 1024));       then printf -v "$1" '%d.%02d KB' $((b / 1024)) $((b % 1024 * 100 / 1024))
  else printf -v "$1" '%d B' "$b"; fi
}
# ht VAR SECONDS -> "1h 02m 03s" / "04m 12s" / "12s" (negative = unknown)
ht() {
  local s=${2:-0}
  if   ((s < 0));     then printf -v "$1" 'calculating...'
  elif ((s >= 3600)); then printf -v "$1" '%dh %02dm %02ds' $((s / 3600)) $((s % 3600 / 60)) $((s % 60))
  elif ((s >= 60));   then printf -v "$1" '%02dm %02ds' $((s / 60)) $((s % 60))
  else printf -v "$1" '%ds' "$s"; fi
}
_now() { NOW=${EPOCHREALTIME/[.,]/}; }        # microseconds
# _probe MODE PID -> sets CUR (bytes done so far)
#   io = bytes the process has read | file:/p = size of a growing file
#   dir:/p = size of a growing folder | fd:N = read position of this shell's fd N
_probe() {
  local v=""
  case "$1" in
    io)     v="$(awk '/^rchar:/{print $2}' "/proc/$2/io" 2>/dev/null)" ;;
    file:*) v="$(stat -c%s "${1#file:}" 2>/dev/null)" ;;
    dir:*)  v="$(du -sb "${1#dir:}" 2>/dev/null | cut -f1)" ;;
    fd:*)   v="$(awk '/^pos:/{print $2}' "/proc/$$/fdinfo/${1#fd:}" 2>/dev/null)" ;;
  esac
  [[ "$v" =~ ^[0-9]+$ ]] && CUR=$v
  return 0
}

# ---------------- small spinner (fixed 3 seconds) ----------------
loading() {
  local msg="${1:-Loading}" i
  local -a sp=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  local -a dots=("   " ".  " ".. " "...")
  if [[ ! -t 1 ]]; then echo "$msg ...  [$BRAND]"; return 0; fi
  printf '\033[?25l'
  for ((i = 0; i < 30; i++)); do
    printf '\r  \033[1;38;5;%sm%s\033[0m  %s%s \033[2m-  %s\033[0m ' $((196 + (i % 6) * 5)) "${sp[i % 10]}" "$msg" "${dots[i % 4]}" "$BRAND"
    sleep 0.1
  done
  printf '\r\033[K\033[?25h'; echo -e "  \033[32m✔\033[0m $msg - $BRAND"
}

type_line() {
  local c="$1" s="$2" i
  printf '  \033[1;38;5;%sm' "$c"
  for ((i = 0; i < ${#s}; i++)); do printf '%s' "${s:i:1}"; sleep 0.02; done
  printf '\033[0m\n'
}

logo_paint() {
  local up=$(( $3 - $1 ))
  printf '\033[%dA\r\033[1;38;5;%sm  %s\033[0m\033[K\033[%dB\r' "$up" "$2" "$4" "$up"
}

# ---------------- BIG LOGO INTRO ----------------
big_loading() {
  local msg="${1:-Loading}" i r pass n w=50 pct t bar stage line H
  local -a art=(
'██████╗ ██╗ █████╗ ██████╗ ██╗      ██████╗ '
'██╔══██╗██║██╔══██╗██╔══██╗██║     ██╔═══██╗'
'██║  ██║██║███████║██████╔╝██║     ██║   ██║'
'██║  ██║██║██╔══██║██╔══██╗██║     ██║   ██║'
'██████╔╝██║██║  ██║██████╔╝███████╗╚██████╔╝'
'╚═════╝ ╚═╝╚═╝  ╚═╝╚═════╝ ╚══════╝ ╚═════╝ '
  )
  local -a fire=(220 214 208 202 196 160)
  local -a barcol=(160 196 202 208 214 220 226)
  local -a spins=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  local -a stages=("Igniting the flames" "Checking system" "Checking Wings" "Preparing tools" "Almost ready")
  H=${#art[@]}
  printf -v line '%*s' 44 ''; line="${line// /═}"
  echo ""
  if [[ ! -t 1 ]]; then
    printf '  %s\n' "${art[@]}"; echo "  WINGS BACKUP & SETUP TOOL - $BRAND"; echo "  $msg ..."; return 0
  fi
  trap 'printf "\033[?25h\n"; exit 130' INT
  printf '\033[?25l'
  for ((r = 0; r < H; r++)); do printf '\033[38;5;52m  %s\033[0m\n' "${art[r]}"; sleep 0.12; done
  for ((r = H - 1; r >= 0; r--)); do logo_paint "$r" "${fire[r]}" "$H" "${art[r]}"; sleep 0.12; done
  for pass in 1 2; do
    for ((r = 0; r < H; r++)); do
      logo_paint "$r" 231 "$H" "${art[r]}"; sleep 0.05
      logo_paint "$r" "${fire[r]}" "$H" "${art[r]}"
    done
  done
  printf '\033[38;5;196m  %s\033[0m\n' "$line"
  type_line 255 "W I N G S   B A C K U P   &   S E T U P   T O O L"
  type_line 214 "$BRAND"
  printf '\033[38;5;196m  %s\033[0m\n\n' "$line"
  for ((n = 0; n <= w; n++)); do
    pct=$((n * 100 / w))
    # status text by percent - "Almost ready" only appears above 90%, together with the percentage
    if   ((pct > 90)); then stage="${stages[4]} - ${pct}%"
    elif ((pct >= 65)); then stage="${stages[3]}"
    elif ((pct >= 45)); then stage="${stages[2]}"
    elif ((pct >= 20)); then stage="${stages[1]}"
    else stage="${stages[0]}"; fi
    bar=""
    for ((i = 0; i < w; i++)); do
      if ((i < n)); then printf -v t '\033[38;5;%sm█' "${barcol[$((i * ${#barcol[@]} / w))]}"; bar+="$t"
      else bar+=$'\033[38;5;238m░'; fi
    done
    printf '\r  \033[38;5;208m%s\033[0m %s\033[0m \033[1m%3d%%\033[0m  \033[2m%-20s\033[0m' "${spins[n % 10]}" "$bar" "$pct" "$stage"
    sleep 0.07
  done
  printf '\r\033[K  \033[1;32m✔ %s - ready!\033[0m\n\n' "$msg"
  printf '\033[?25h'; trap - INT
}

# ---------------- LIVE PROGRESS PANEL ----------------
# progress_monitor PID TOTAL_BYTES LABEL PROBE [OK_MAX_EXIT_CODE]
#   PID   = background job started with & in THIS shell (the function waits for it)
#   TOTAL = total bytes (0 = unknown -> bouncing fire bar)
#   PROBE = io | file:/path | dir:/path | fd:N | none
#   probe none => compact 3-line fire spinner with elapsed time (for jobs with no size)
# Drawn on stderr. In a service / no terminal it writes a plain line to the log every 10 s.
# Returns the exit code of PID.
progress_monitor() {
  local pid=$1 total=${2:-0} label=${3:-Working} probe=${4:-none} okmax=${5:-0}
  local w=44 N=9 frame=0 CUR=0 lastB=0 speed=0 inst=0 alive=1 rc=0 dt NOW=0 ok=0
  local start lastS lastPrint tty=0 compact=0 tick=0.1 nb pos per
  local i j k c h p10=0 filled=0 left=0 eta=-1 avg el buf bar em1 em2 lab gr mx line
  local SP="" AV="" D="" T="" L="" E="" EL="" ETXT=""
  local -a hist=()
  local -a barcol=(52 88 124 160 196 202 208 214 220 226 220 214 208 202 196 160 124 88)
  local -a emch=(' ' ' ' '.' ':' '*' '^' '*')
  local -a emc=(0 0 124 160 196 208 226)
  local -a spk=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)
  local -a spc=(238 124 160 196 202 208 214 226)
  local -a spins=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  nb=${#barcol[@]}
  [[ -t 2 ]] && tty=1
  ((tty)) || tick=1
  if [[ "$probe" == none ]]; then compact=1; N=3; fi
  label="${label:0:50}"
  _now; start=$NOW; lastS=$NOW; lastPrint=$NOW
  if ((tty)); then
    printf '\033[?25l' >&2
    for ((i = 0; i < N; i++)); do echo >&2; done
    trap 'kill "$pid" 2>/dev/null; printf "\033[?25h\n" >&2; exit 130' INT
  fi
  while :; do
    kill -0 "$pid" 2>/dev/null || alive=0
    _now
    if ((alive)); then
      if ((NOW - lastS >= 500000)); then
        _probe "$probe" "$pid"
        dt=$((NOW - lastS)); ((dt < 1)) && dt=1
        inst=$(( (CUR - lastB) * 1000000 / dt )); ((inst < 0)) && inst=0
        if ((speed == 0)); then speed=$inst; else speed=$(( (speed * 7 + inst * 3) / 10 )); fi
        lastB=$CUR; lastS=$NOW
        hist+=("$speed"); ((${#hist[@]} > 40)) && hist=("${hist[@]:1}")
      fi
    else
      wait "$pid" 2>/dev/null; rc=$?
      ((rc <= okmax)) && ok=1
      ((ok && total > 0)) && CUR=$total
    fi
    el=$(( (NOW - start) / 1000000 )); avg=$(( CUR * 1000000 / (NOW - start + 1) ))
    if ((total > 0)); then
      ((CUR > total)) && CUR=$total
      p10=$((CUR * 1000 / total)); filled=$((p10 * w / 1000)); left=$((total - CUR))
      if ((speed > 0)); then eta=$((left / speed)); else eta=-1; fi
    fi
    hb SP "$speed"; hb AV "$avg"; hb D "$CUR"; ht EL "$el"
    if ((total > 0)); then hb T "$total"; hb L "$left"; ht E "$eta"; printf -v ETXT '%d.%d%%' $((p10 / 10)) $((p10 % 10)); fi

    # ---- plain log line (service / no terminal / log file) ----
    if ((NOW - lastPrint >= 10000000 || !alive)) && { ((!tty)) || [[ -n "${PM_LOGFILE:-}" ]]; }; then
      if ((total > 0)); then line="$label: $ETXT ($D / $T) speed $SP/s ETA $E"
      else line="$label: $D done, speed $SP/s, elapsed $EL"; fi
      if [[ -n "${PM_LOGFILE:-}" ]]; then echo "[$(date '+%F %T')] $line" >> "$PM_LOGFILE"
      elif ((!tty)); then echo "$line" >&2; fi
      lastPrint=$NOW
    fi

    if ((tty)); then
      # ---- title with a white shine sweeping over the label ----
      lab=""; pos=$(( frame % (${#label} + 10) - 5 ))
      for ((i = 0; i < ${#label}; i++)); do
        if ((i >= pos && i < pos + 3)); then lab+=$'\033[1;38;5;231m'"${label:i:1}"
        else lab+=$'\033[1;38;5;214m'"${label:i:1}"; fi
      done
      # ---- flowing fire bar ----
      bar=""
      if ((total > 0)); then
        for ((i = 0; i < w; i++)); do
          if ((i < filled)); then
            if ((i == filled - 1 && alive)); then c=$(( frame % 2 ? 231 : 226 )); bar+=$'\033[1;38;5;'"$c"$'m▓'
            else c=${barcol[(i + frame) % nb]}; bar+=$'\033[38;5;'"$c"$'m█'; fi
          else bar+=$'\033[38;5;238m░'; fi
        done
      else
        per=$((2 * (w - 6))); pos=$((frame % per)); ((pos > w - 6)) && pos=$((per - pos))
        for ((i = 0; i < w; i++)); do
          if ((i >= pos && i < pos + 6)); then c=${barcol[(i + frame) % nb]}; bar+=$'\033[38;5;'"$c"$'m█'
          else bar+=$'\033[38;5;238m░'; fi
        done
      fi
      # ---- two rows of rising embers ----
      em1=""; em2=""
      for ((i = 0; i < w; i++)); do
        h=$(( (i * 37 + frame * 11 + (i * frame) % 13) % 7 ))
        if ((emc[h] == 0)); then em1+=' '; else em1+=$'\033[38;5;'"${emc[h]}"'m'"${emch[h]}"; fi
        h=$(( (i * 53 + frame * 7 + (i * frame) % 11 + 3) % 7 ))
        if ((emc[h] == 0)); then em2+=' '; else em2+=$'\033[38;5;'"${emc[h]}"'m'"${emch[h]}"; fi
      done
      buf=$'\033['"$N"$'A'
      buf+=$'\r\033[K  \033[1;38;5;'"${barcol[frame % nb]}"'m'"${spins[frame % 10]}"$'\033[0m '"$lab"$'\033[0m'
      if ((compact)); then buf+=$'  \033[2m'"$EL"$'\033[0m'; fi
      buf+=$'\n\r\033[K  '"$bar"$'\033[0m'
      if ((total > 0)); then buf+=$'  \033[1;97m'"$ETXT"$'\033[0m'; fi
      buf+=$'\n'
      if ((compact)); then
        buf+=$'\r\033[K  '"$em1"$'\033[0m\n'
      else
        # ---- speed sparkline ----
        gr=""; mx=1
        for k in "${hist[@]}"; do ((k > mx)) && mx=$k; done
        for k in "${hist[@]}"; do j=$((k * 7 / mx)); gr+=$'\033[38;5;'"${spc[j]}"'m'"${spk[j]}"; done
        if ((total > 0)); then
          buf+=$'\r\033[K  \033[38;5;214mDone  \033[0m: '"$D / $T"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mLeft  \033[0m: '"$L"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mSpeed \033[0m: '"$SP/s  (avg $AV/s)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mTime  \033[0m: ETA '"$E  |  elapsed $EL"$'\n'
        else
          buf+=$'\r\033[K  \033[38;5;214mDone  \033[0m: '"$D (total size unknown)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mLeft  \033[0m: -\n'
          buf+=$'\r\033[K  \033[38;5;214mSpeed \033[0m: '"$SP/s  (avg $AV/s)"$'\n'
          buf+=$'\r\033[K  \033[38;5;214mTime  \033[0m: elapsed '"$EL"$'\n'
        fi
        buf+=$'\r\033[K  \033[38;5;214mGraph \033[0m: '"$gr"$'\033[0m\n'
        buf+=$'\r\033[K  '"$em1"$'\033[0m\n'
        buf+=$'\r\033[K  '"$em2"$'\033[0m\n'
      fi
      printf '%s' "$buf" >&2
    fi
    ((alive)) || break
    frame=$((frame + 1)); sleep "$tick"
  done
  if ((tty)); then printf '\033[?25h' >&2; trap - INT; fi
  hb D "$CUR"; ht EL "$el"; hb AV "$avg"
  if ((ok)); then
    printf '  \033[1;32m✔ %s - finished: %s in %s (avg %s/s)\033[0m\n' "$label" "$D" "$EL" "$AV" >&2
    [[ -n "${PM_LOGFILE:-}" ]] && echo "[$(date '+%F %T')] $label: finished, $D in $EL" >> "$PM_LOGFILE"
  else
    printf '  \033[1;31m✘ %s - FAILED (exit code %s)\033[0m\n' "$label" "$rc" >&2
    [[ -n "${PM_LOGFILE:-}" ]] && echo "[$(date '+%F %T')] $label: FAILED (exit code $rc)" >> "$PM_LOGFILE"
  fi
  return $rc
}

# run_spin "Label" command args...   -> runs the command (output goes to the log) with the fire spinner
run_spin() {
  local label="$1" pid rc; shift
  "$@" >> "${DL_CMDLOG:-/var/log/wings-backup.log}" 2>&1 < /dev/null &
  pid=$!
  progress_monitor "$pid" 0 "$label" none; rc=$?
  return $rc
}

# download_tracked URL DEST -> curl download with size / % / speed / ETA
download_tracked() {
  local url="$1" dest="$2" size pid
  size="$(curl -sIL -A 'Mozilla/5.0' "$url" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="content-length:"{s=$2} END{print s+0}')"
  curl -fsSL -A 'Mozilla/5.0' -o "$dest" "$url" &
  pid=$!
  progress_monitor "$pid" "${size:-0}" "Downloading $(basename "$dest")" "file:$dest"
}

# demo: bash diablo-loader.sh
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  big_loading "Diablo loader demo"
  f="$(mktemp)"
  ( for _ in $(seq 1 120); do head -c 4194304 /dev/zero >> "$f"; sleep 0.1; done ) &
  progress_monitor $! $((120 * 4194304)) "Demo upload (simulated)" "file:$f"
  rm -f "$f"
  sleep 4 &
  progress_monitor $! 0 "Working (no size)" none
fi
EOF_LIB
if bash -n /usr/local/lib/diablo-loader.sh.new; then
  mv -f /usr/local/lib/diablo-loader.sh.new /usr/local/lib/diablo-loader.sh
else
  echo "Animation library is broken - installer stopped."; exit 1
fi
# shellcheck disable=SC1091
source /usr/local/lib/diablo-loader.sh
touch /var/log/wings-backup.log; DL_CMDLOG=/var/log/wings-backup.log

big_loading "Starting Wings Backup installer"

# ===== Detect whether auto backup is already running. If it is, it is KEPT running (timer is not touched) =====
WAS_ON=0; BUSY=0
LOOP_RE='^(/usr/bin/)?bash /usr/local/bin/wings-backup\.sh loop$'
if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  systemctl is-active --quiet wings-autobackup 2>/dev/null && WAS_ON=1
fi
if [ -f /run/wings-backup.pid ] && kill -0 "$(cat /run/wings-backup.pid 2>/dev/null)" 2>/dev/null; then WAS_ON=1; fi
pgrep -f "$LOOP_RE" >/dev/null 2>&1 && WAS_ON=1
grep -q '^RUNNING=1' /var/lib/wings-backup.state 2>/dev/null && [ "$WAS_ON" = 1 ] && BUSY=1
rm -f /etc/wings-backup.conf
if [ "$WAS_ON" = 1 ]; then echo "Auto backup is running ✅ - it will stay ON (the timer is not reset)."; else echo "Auto backup is not running."; fi
for c in curl python3 zstd; do
  command -v "$c" >/dev/null 2>&1 || run_spin "Installing $c" bash -c "apt-get update && apt-get install -y $c"
done

cat > /usr/local/bin/wings-backup.sh.new <<'EOF_TOOL'
#!/usr/bin/env bash
set -uo pipefail

# ====== SETTINGS ======
# The Discord webhook and the Gofile API token are asked when you turn Auto Backup ON (menu 1).
# Channel Settings -> Integrations -> Webhooks -> New Webhook -> Copy Webhook URL
DISCORD_WEBHOOK_URL=""   # saved in /etc/wings-backup.webhook
# If the channel is a thread/forum post, put its ID here, otherwise leave it empty
DISCORD_THREAD_ID=""
GOFILE_TOKEN=""          # saved in /etc/wings-backup.gofile
INTERVAL="${WB_INTERVAL:-}"                 # empty = the value chosen in the menu (saved) or the default 15 min
GOFILE_UPLOAD_URL="${WB_GOFILE_UPLOAD_URL:-https://upload.gofile.io/uploadfile}"
BACKUP_DIR="/var/backups/wings-backup"     # only archive files are created here
BACKUP_PATHS="/etc/pterodactyl /var/lib/pterodactyl /usr/local/bin/wings /etc/systemd/system/wings.service"
# ================================================
BRAND="Created & Developed by lord_diablo"
WEBHOOK_FILE="/etc/wings-backup.webhook"
[[ -s "$WEBHOOK_FILE" ]] && DISCORD_WEBHOOK_URL="$(head -n1 "$WEBHOOK_FILE" | tr -d '\r\n ')"
GOFILE_FILE="/etc/wings-backup.gofile"
[[ -s "$GOFILE_FILE" ]] && GOFILE_TOKEN="$(head -n1 "$GOFILE_FILE" | tr -d '\r\n ')"

LOG_FILE="/var/log/wings-backup.log"
PID_FILE="/run/wings-backup.pid"
LOCK_FILE="/run/wings-backup.lock"
UNIT="wings-autobackup"
STATE_FILE="/var/lib/wings-backup.state"   # timer + counter are saved here (resumes after a reboot/reinstall)
HOST="$(hostname)"
SELF="$(readlink -f "$0")"
DATA_DIR="/var/lib/pterodactyl/volumes"

mkdir -p "$BACKUP_DIR"; touch "$LOG_FILE"

# Diablo animation + live progress library (logo, fire bar, % / size / speed / ETA)
DL_LIB="/usr/local/lib/diablo-loader.sh"
[[ -r "$DL_LIB" ]] || { echo "Missing $DL_LIB - run the installer again (sudo bash wings-backup-install.sh)"; exit 1; }
PM_LOGFILE="$LOG_FILE"; DL_CMDLOG="$LOG_FILE"
# shellcheck disable=SC1090
source "$DL_LIB"

log() {
  local line="[$(date '+%F %T')] $*"
  echo "$line" >> "$LOG_FILE"
  [[ -t 2 ]] && echo "$line" >&2
  return 0
}

# ---------------- STATE (for resuming) ----------------
state_get() { [[ -f "$STATE_FILE" ]] && sed -n "s/^$1=//p" "$STATE_FILE" | tail -1; }
state_set() {
  local tmp; tmp="$(mktemp)"
  { [[ -f "$STATE_FILE" ]] && grep -v "^$1=" "$STATE_FILE"; echo "$1=$2"; } > "$tmp" 2>/dev/null
  mv -f "$tmp" "$STATE_FILE"; chmod 600 "$STATE_FILE" 2>/dev/null; return 0
}
state_del() { [[ -f "$STATE_FILE" ]] && sed -i "/^$1=/d" "$STATE_FILE"; return 0; }

# Interval (seconds): WB_INTERVAL > saved (chosen in the menu) > default 900 (15 min)
if [[ ! "$INTERVAL" =~ ^[0-9]+$ ]]; then
  INTERVAL="$(state_get INTERVAL)"
  [[ "$INTERVAL" =~ ^[0-9]+$ ]] || INTERVAL=900
fi
((INTERVAL > 0)) || INTERVAL=900
iv_txt() { if ((INTERVAL % 60 == 0)); then echo "$((INTERVAL / 60)) min"; else echo "${INTERVAL}s"; fi; }

have_systemd() { command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; }

discord_send() {
  local payload code url="$DISCORD_WEBHOOK_URL"
  if [[ "$url" == PASTE_* || -z "$url" ]]; then log "Discord webhook is not set (run: wingsbackup webhook)"; return 1; fi
  [[ -n "$DISCORD_THREAD_ID" ]] && url="${url}?thread_id=${DISCORD_THREAD_ID}"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"content": sys.argv[1][:1900]}))' "$1")
  code=$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' \
    -H "Content-Type: application/json" -d "$payload" "$url") || code=000
  if [[ "$code" == "200" || "$code" == "204" ]]; then log "Discord message sent"; return 0; fi
  log "Discord send FAILED (HTTP $code)"; return 1
}

# ---------------- DISCORD WEBHOOK (register + verify first) ----------------
# Sends a test message. Success = HTTP 200/204. The code is left in WH_CODE.
webhook_probe() {
  local url="$1" payload
  [[ -n "$DISCORD_THREAD_ID" ]] && url="${url}?thread_id=${DISCORD_THREAD_ID}"
  payload=$(python3 -c 'import json,sys; print(json.dumps({"content": sys.argv[1]}))' "✅ Wings backup: webhook test from \`$HOST\` ($(date '+%F %T'))")
  WH_CODE=$(curl -sS --max-time 20 -o /dev/null -w '%{http_code}' -H "Content-Type: application/json" -d "$payload" "$url" 2>/dev/null) || WH_CODE=000
  [[ "$WH_CODE" == "200" || "$WH_CODE" == "204" ]]
}

# Ask for the webhook link -> verify with a test message -> save only then. Asks again if it is wrong.
webhook_setup() {
  local url cur="$DISCORD_WEBHOOK_URL" n ok why
  while true; do
    echo ""; echo "=========== Discord Webhook ==========="
    if [[ -n "$cur" ]]; then
      echo "Saved webhook: ${cur:0:45}...${cur: -6}"
      read -r -p "Paste webhook link (Enter = keep saved): " url || return 1
      [[ -z "${url//[[:space:]]/}" ]] && url="$cur"
    else
      read -r -p "Paste your Discord webhook link: " url || return 1
    fi
    url="${url//[[:space:]]/}"
    if [[ -z "$url" ]]; then echo "Webhook link is required."; continue; fi
    if [[ ! "$url" =~ ^https://(discord|discordapp)\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$ ]]; then
      echo "❌ This is not a Discord webhook link (it must look like https://discord.com/api/webhooks/<id>/<token>). Check it and paste again."
      continue
    fi
    ok=0
    for n in 1 2; do
      echo "Verifying webhook (try $n/2): sending a test message...  [$BRAND]"
      if webhook_probe "$url"; then log "Webhook verify try $n/2: OK (HTTP $WH_CODE)"; ok=1; break; fi
      log "Webhook verify try $n/2: FAILED (HTTP $WH_CODE)"
      echo "   test message did not go (HTTP $WH_CODE)"
      ((n < 2)) && sleep 3
    done
    if ((ok)); then
      printf '%s\n' "$url" > "$WEBHOOK_FILE"; chmod 600 "$WEBHOOK_FILE"
      DISCORD_WEBHOOK_URL="$url"; cur="$url"
      echo "✅ Webhook verified - the test message was delivered to your channel (check Discord). Webhook saved."
      return 0
    fi
    case "$WH_CODE" in
      404) why="the webhook does not exist (deleted or wrong link)." ;;
      401|403) why="the webhook token is wrong or no longer valid." ;;
      429) why="Discord is rate-limiting right now - wait a minute." ;;
      000) why="no connection to Discord from this VPS." ;;
      *) why="Discord refused it." ;;
    esac
    echo "❌ Webhook is NOT working: $why"
    echo "   Please check the link and paste it again."
    cur=""
  done
}

# ---------------- GOFILE API TOKEN (register + verify) ----------------
# Asks Gofile who owns the token. rc 0 = valid, 1 = rejected, 2 = no connection. Info in GF_MSG / GF_ID.
gofile_probe() {
  local t="$1" resp
  GF_MSG=""; GF_ID=""
  resp="$(curl -sS --max-time 20 -H "Authorization: Bearer $t" "https://api.gofile.io/accounts/getid" 2>&1)" \
    || { GF_MSG="no connection to Gofile (${resp:0:120})"; return 2; }
  GF_ID="$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; print(d["data"]["id"])' 2>/dev/null)"
  [[ -n "$GF_ID" ]] && return 0
  GF_MSG="${resp:0:160}"; return 1
}

gofile_setup() {
  local tok cur="$GOFILE_TOKEN" n rc
  while true; do
    echo ""; echo "=========== Gofile API Token ==========="
    echo "Backups are uploaded to YOUR Gofile account. How to get the API token:"
    echo "  1) Open https://gofile.io in your browser and log in (\"Sign in with Google\" works)."
    echo "  2) Open your profile / account page (top-right corner)."
    echo "  3) The API token is shown on that page (side of the page) - copy it."
    echo "  4) Paste it here."
    if [[ -n "$cur" ]]; then
      echo "Saved token: ${cur:0:6}...${cur: -4}"
      read -r -p "Paste API token (Enter = keep saved): " tok || return 1
      [[ -z "${tok//[[:space:]]/}" ]] && tok="$cur"
    else
      read -r -p "Paste your Gofile API token: " tok || return 1
    fi
    tok="${tok//[[:space:]]/}"
    if [[ -z "$tok" ]]; then echo "API token is required."; continue; fi
    if [[ ! "$tok" =~ ^[A-Za-z0-9]{16,64}$ ]]; then
      echo "❌ This does not look like a Gofile API token (letters and numbers only, no spaces). Check it and paste again."; cur=""; continue
    fi
    rc=1
    for n in 1 2; do
      echo "Verifying API token (try $n/2)...  [$BRAND]"
      gofile_probe "$tok"; rc=$?
      log "Gofile token verify try $n/2: rc=$rc ${GF_MSG:+($GF_MSG)}"
      ((rc == 0)) && break
      echo "   not accepted: ${GF_MSG:-unknown error}"
      ((n < 2)) && sleep 3
    done
    if ((rc == 0)); then
      printf '%s\n' "$tok" > "$GOFILE_FILE"; chmod 600 "$GOFILE_FILE"
      GOFILE_TOKEN="$tok"; cur="$tok"
      echo "✅ Gofile API token verified (account id: $GF_ID). Token saved."
      return 0
    fi
    if ((rc == 2)); then echo "❌ Could not reach Gofile from this VPS. Check the VPS internet connection and try again."
    else echo "❌ Gofile rejected this API token (wrong or expired). Copy it again from your Gofile profile page and paste it again."; fi
    cur=""
  done
}

# Asked when Auto Backup is turned ON (menu 1) and before a test backup (menu 9):
# big loading animation, then the Discord webhook and the Gofile token (only if not saved yet).
ensure_credentials() {
  big_loading "Loading verification"
  if [[ -n "$DISCORD_WEBHOOK_URL" && "$DISCORD_WEBHOOK_URL" != PASTE_* ]]; then
    echo "✅ Discord webhook: saved (change it later with: w)"
  else
    if [[ ! -t 0 ]]; then echo "❌ Discord webhook is not set. Run: wingsbackup webhook"; return 1; fi
    echo "Step 1/2 - Discord webhook verification"
    webhook_setup || return 1
  fi
  if [[ -n "$GOFILE_TOKEN" ]]; then
    echo "✅ Gofile API token: saved (change it later with: g)"
  else
    if [[ ! -t 0 ]]; then echo "❌ Gofile API token is not set. Run: wingsbackup gofile"; return 1; fi
    echo "Step 2/2 - Gofile API token verification"
    gofile_setup || return 1
  fi
  return 0
}

# Gofile upload: 3 tries, LIVE progress panel (% / size / speed / ETA), the real error in the log
upload_gofile() {
  local f="$1" resp link n tmp prog pid rc total
  if [[ -z "$GOFILE_TOKEN" ]]; then log "Gofile API token is not set (run: wingsbackup gofile)"; return 1; fi
  tmp="$(mktemp)"; prog="$(mktemp)"; total="$(stat -c%s "$f" 2>/dev/null || echo 0)"
  for n in 1 2 3; do
    : > "$prog"; : > "$tmp"
    curl -sS --connect-timeout 30 --speed-limit 1024 --speed-time 300 \
      -H "Authorization: Bearer $GOFILE_TOKEN" \
      -F "file=@$f" -o "$tmp" "$GOFILE_UPLOAD_URL" 2> "$prog" 9>&- &
    pid=$!
    progress_monitor "$pid" "$total" "Uploading to Gofile (try $n/3)" io; rc=$?
    resp="$(cat "$tmp")"
    link=$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; print(d["data"]["downloadPage"])' 2>/dev/null)
    if ((rc == 0)) && [[ -n "$link" ]]; then rm -f "$tmp" "$prog"; echo "$link"; return 0; fi
    log "Gofile upload try $n failed: ${resp:0:200} $(tail -c 200 "$prog")"
    sleep 15
  done
  rm -f "$tmp" "$prog"
  return 1
}

# Deletes only the old archives in the backup folder. It never touches the main Wings data.
cleanup_zips() {
  [[ -n "$BACKUP_DIR" && "$BACKUP_DIR" != "/" && -d "$BACKUP_DIR" ]] || return 0
  find "$BACKUP_DIR" -maxdepth 1 -type f \( -name '*-wings-*.tar.zst' -o -name '*-wings-*.tar.gz' \) -delete 2>/dev/null
}

# ---------------- WINGS CHECK ----------------
wings_check() {
  local svc servers size p
  if [[ -f /etc/pterodactyl/config.yml ]]; then
    p="$(awk '/^[[:space:]]*data:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r")"
    [[ -n "$p" && -d "$p" ]] && DATA_DIR="$p"
  fi
  if [[ ! -d "$DATA_DIR" ]]; then
    WCHECK_MSG="❌ Wings data not found ($DATA_DIR) on \`$HOST\`"; return 1
  fi
  servers="$(ls -1 "$DATA_DIR" 2>/dev/null | wc -l)"
  size="$(du -sh "$DATA_DIR" 2>/dev/null | awk '{print $1}')"
  if have_systemd && systemctl is-active --quiet wings 2>/dev/null; then svc="running ✅ (systemd)"
  elif pgrep -x wings >/dev/null 2>&1; then svc="running ✅ (process)"
  else svc="NOT running ⚠️ (no service/process found, but the backup will still be made since the data exists)"; fi
  WCHECK_MSG="🔎 **Wings check** — \`$HOST\`
**Wings service:** $svc
**Servers:** $servers  |  **Data size:** $size  |  **Path:** \`$DATA_DIR\`"
  return 0
}

# ---------------- BACKUP ----------------
# Prints the size (bytes) the archive will read: given paths minus the excluded folders. Shows a fire spinner.
measure_size() {
  local tmp pid t n ex p
  tmp="$(mktemp)"
  ( du -sb "$@" 2>/dev/null | awk '{s+=$1} END{print s+0}' > "$tmp" ) 9>&- &
  pid=$!
  progress_monitor "$pid" 0 "Measuring Wings data size" none >&2
  t="$(cat "$tmp" 2>/dev/null)"; rm -f "$tmp"; t="${t:-0}"
  for ex in /var/lib/pterodactyl/backups /var/lib/pterodactyl/archives "$BACKUP_DIR"; do
    [[ -d "$ex" ]] || continue
    for p in "$@"; do
      if [[ "$ex" == "$p"/* ]]; then n="$(du -sb "$ex" 2>/dev/null | cut -f1)"; t=$((t - ${n:-0})); break; fi
    done
  done
  ((t < 0)) && t=0
  echo "$t"
}

run_backup() {
  exec 9>"$LOCK_FILE"
  flock -n 9 || { log "A backup is already running, skipping"; return 2; }

  local ts out ext paths=() p rc size link comp cnt total tsz asz t_start ttot
  ts="$(date -u +%Y%m%d-%H%M%S)"; t_start=$SECONDS
  cnt="$(state_get COUNT)"; cnt=$(( ${cnt:-0} + 1 ))   # the number of this backup

  if compgen -G "$BACKUP_DIR/*-wings-*.tar.*" >/dev/null; then log "An old archive was found in $BACKUP_DIR -> deleting it before the new backup"; fi
  cleanup_zips   # remove leftover incomplete/failed archives (to save storage)

  wings_check >/dev/null 2>&1
  for p in $BACKUP_PATHS "$DATA_DIR"; do
    [[ -e "$p" ]] || continue
    case " ${paths[*]:-} " in *" $p "*) continue ;; esac
    # if DATA_DIR is inside /var/lib/pterodactyl, do not add it again
    if [[ "$p" == "$DATA_DIR" && "$DATA_DIR" == /var/lib/pterodactyl/* ]]; then continue; fi
    paths+=("$p")
  done
  if ((${#paths[@]} == 0)); then
    log "No Wings files found"; flock -u 9; return 1
  fi

  if command -v zstd >/dev/null 2>&1; then comp=(-I zstd); ext="tar.zst"; else comp=(-z); ext="tar.gz"; fi
  out="$BACKUP_DIR/${HOST}-wings-$ts.$ext"
  log "=== Backup #$cnt start -> $out ==="
  total="$(measure_size "${paths[@]}")"
  hb tsz "${total:-0}"
  log "Creating archive (compressing Wings files, about $tsz to read)..."

  tar "${comp[@]}" -cpf "$out" \
    --exclude="/var/lib/pterodactyl/backups" \
    --exclude="/var/lib/pterodactyl/archives" \
    --exclude="$BACKUP_DIR" \
    "${paths[@]}" >> "$LOG_FILE" 2>&1 9>&- &
  progress_monitor $! "${total:-0}" "Compressing Wings files ($ext)" io 1; rc=$?
  if ((rc > 1)) || [[ ! -s "$out" ]]; then
    log "tar FAILED (rc=$rc)"; discord_send "❌ Wings backup failed on \`$HOST\` ($ts) — tar error, see log: $LOG_FILE"
    rm -f -- "$out"; flock -u 9; return 1
  fi
  size="$(du -h "$out" | awk '{print $1}')"; asz="$(stat -c%s "$out" 2>/dev/null)"
  log "Archive ready: $out ($size). Starting Gofile upload..."

  if link="$(upload_gofile "$out")"; then
    log "Uploaded: $link"
    state_set COUNT "$cnt"; state_set LAST "$(date +%s)"; state_set LASTLINK "$link"; state_set LASTSIZE "${asz:-0}"
    rm -f -- "$out"      # only the archive we created is deleted, never the Wings data
    log "Local archive deleted (Wings data is safe)"
    if [[ -t 1 ]]; then
      ht ttot $((SECONDS - t_start))
      echo ""
      echo "=========== Backup #$cnt finished ==========="
      echo "  🔗 Gofile link : $link"
      echo "  📦 Size        : $size"
      echo "  ⏱️  Total time  : $ttot"
      echo "  💬 The same link was sent to Discord."
      echo "  🔍 To test this backup: menu v (downloads it and checks it, nothing is restored)."
    fi
    discord_send "✅ **Wings backup #$cnt ready** — \`$HOST\`
**Size:** $size  |  **Time (UTC):** $ts
**Gofile link:** $link
🗑️ Archive deleted from the VPS (Wings data is safe)."
  else
    log "Upload failed - archive kept: $out"
    if [[ -t 1 ]]; then ht ttot $((SECONDS - t_start)); echo ""; echo "❌ Upload failed after $ttot. The archive is kept at $out (see the log: menu 8)."; fi
    discord_send "❌ Gofile upload failed on \`$HOST\` ($ts, $size). Archive is kept on the VPS: \`$out\` (it is deleted before the next backup). Log: $LOG_FILE"
  fi

  flock -u 9
  log "=== Backup #$cnt end ==="
  [[ -n "${link:-}" ]]
}

loop() {
  exec 7>"/run/wings-backup.loop.lock"
  flock -w 20 7 || { log "Auto backup loop is already running, closing the new one"; exit 0; }
  echo $$ > "$PID_FILE"
  trap 'rm -f "$PID_FILE"; exit 0' TERM INT
  local next now saved running sv iv sl shown
  now=$(date +%s)
  saved="$(state_get NEXT)"; running="$(state_get RUNNING)"
  log "Auto backup loop started (every ${INTERVAL}s)"
  # ---- DETECT: where it stopped last time ----
  if [[ "$running" == "1" ]]; then
    log "The last backup was interrupted -> restarting it now"; next=$now
  elif [[ "$saved" =~ ^[0-9]+$ ]]; then
    next=$saved
    if ((next <= now)); then log "The saved timer time has already passed -> backing up now"; next=$now
    else log "Timer resumed: next backup at $(date -d "@$next" '+%F %T')"; fi
  else
    next=$(( now + INTERVAL ))     # brand-new start: the first backup comes AFTER one interval
    log "New timer started"
  fi
  state_set NEXT "$next"
  while true; do
    # wait until the next backup time. The saved timer and interval are re-read every few seconds,
    # so changing the time (menu i) works while auto backup keeps running - no restart needed.
    shown=0
    while :; do
      now=$(date +%s)
      sv="$(state_get NEXT)"; [[ "$sv" =~ ^[0-9]+$ ]] && next=$sv
      iv="$(state_get INTERVAL)"; [[ "$iv" =~ ^[0-9]+$ ]] && ((iv > 0)) && INTERVAL=$iv
      ((next <= now)) && break
      if ((next != shown)); then log "Next backup at $(date -d "@$next" '+%F %T') (interval ${INTERVAL}s)"; shown=$next; fi
      sl=$((next - now)); ((sl > 15)) && sl=15
      sleep "$sl" 7>&- & wait $!
    done
    next=$((next + INTERVAL))
    state_set NEXT "$next"; state_set RUNNING 1
    run_backup || log "This backup did not complete, will try again next time (auto backup is still ON)"
    state_set RUNNING 0
    iv="$(state_get INTERVAL)"; [[ "$iv" =~ ^[0-9]+$ ]] && ((iv > 0)) && INTERVAL=$iv
    now=$(date +%s)
    if [[ "$(state_get RESCHED)" == "1" ]]; then
      state_del RESCHED; next=$((now + INTERVAL))
      log "Backup time was changed -> the new interval (${INTERVAL}s) starts now"
    else
      ((next < now)) && next=$now
    fi
    state_set NEXT "$next"
  done
}


# ---------------- KILL HELPERS ----------------
LOOP_RE='^(/usr/bin/)?bash /usr/local/bin/wings-backup\.sh loop$'
tree_pids() { local c; echo "$1"; for c in $(pgrep -P "$1" 2>/dev/null); do tree_pids "$c"; done; }

# Stops the running loop together with its curl/tar/sleep children (even in the middle of an upload).
# Return 0 = something was running and was stopped, 1 = nothing was running
kill_loops() {
  local pids p all="" i
  pids="$( { [[ -f "$PID_FILE" ]] && cat "$PID_FILE"; pgrep -f "$LOOP_RE"; } 2>/dev/null | sort -u )"
  for p in $pids; do
    [[ "$p" == "$$" ]] && continue
    kill -0 "$p" 2>/dev/null || continue
    all="$all $(tree_pids "$p" | tr '\n' ' ')"
  done
  if [[ -n "${all// /}" ]]; then
    kill -TERM $all 2>/dev/null
    for i in 1 2 3 4 5; do sleep 1; kill -0 $all 2>/dev/null || break; done
    kill -KILL $all 2>/dev/null
    rm -f "$PID_FILE" /run/wings-backup.loop.lock
    return 0
  fi
  rm -f "$PID_FILE" /run/wings-backup.loop.lock
  return 1
}

auto_alive() {
  if have_systemd && systemctl is-active --quiet "$UNIT" 2>/dev/null; then return 0; fi
  [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null
}

follow_logs() {
  echo ""
  echo "---- Live logs (press Ctrl+C to leave; the backup keeps running in the background) ----"
  trap 'echo; echo "You left the logs. Auto backup keeps running in the background (to stop it: wingsbackup stop)."; exit 0' INT
  tail -n 15 -f "$LOG_FILE"
}

# $1 = minutes. Saved (stays the same after a reboot/service restart)
set_interval() {
  local new=$(( $1 * 60 ))
  ((new != INTERVAL)) && state_del NEXT     # interval changed -> the timer starts fresh with the new minutes
  INTERVAL=$new; state_set INTERVAL "$new"
  echo "✅ Auto backup will run every $1 minutes."
}

# When turning auto backup ON, asks how many minutes between backups (Enter = previous/default)
ask_interval() {
  local cur m
  cur=$(( INTERVAL / 60 )); ((cur < 1)) && cur=1
  while true; do
    read -r -p "Auto backup every how many minutes? (Enter = ${cur} min): " m || return 1
    m="${m//[[:space:]]/}"; [[ -z "$m" ]] && m="$cur"
    if [[ "$m" =~ ^[0-9]+$ ]] && ((m >= 1 && m <= 10080)); then break; fi
    echo "Enter a number only (between 1 and 10080 minutes)."
  done
  set_interval "$m"
}

start_auto() {
  local follow=1; [[ "${1:-}" == "nofollow" ]] && follow=0
  if auto_alive || pgrep -f "$LOOP_RE" >/dev/null 2>&1; then
    echo "Auto backup was already running -> restarting it (the timer continues from where it was)..."
    stop_auto keep >/dev/null
  fi
  echo "Checking Wings..."
  if ! wings_check; then
    echo "$WCHECK_MSG"; discord_send "$WCHECK_MSG"; echo "Auto backup did not start."; return 1
  fi
  echo "$WCHECK_MSG"
  discord_send "$WCHECK_MSG
⏱️ Auto backup ON - a backup every $(iv_txt)."
  if ((follow)); then for i in 5 4 3 2 1; do printf "Timer start in %s...\r" "$i"; sleep 1; done; echo ""; fi

  if have_systemd; then
    cat > "/etc/systemd/system/$UNIT.service" <<UNITEOF
[Unit]
Description=Wings auto backup (every ${INTERVAL}s)
After=network-online.target
StartLimitIntervalSec=0

[Service]
ExecStart=$SELF loop
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
UNITEOF
    systemctl daemon-reload
    systemctl enable "$UNIT" >/dev/null 2>&1
    systemctl restart "$UNIT" >/dev/null 2>&1
    echo "Background service started (it also survives a reboot)..."
  else
    setsid nohup "$SELF" loop >/dev/null 2>&1 &
    echo "Started in the background..."
  fi
  sleep 3
  if ! auto_alive; then
    echo "❌ Auto backup did NOT start. Log: $LOG_FILE"; tail -n 10 "$LOG_FILE"
    discord_send "❌ Auto backup did not start on \`$HOST\`"; return 1
  fi
  echo "✅ Auto backup is running in the background (every $(iv_txt), also after a reboot)."
  ((follow)) && follow_logs
  return 0
}

stop_auto() {
  local was=0
  if have_systemd && [[ -f "/etc/systemd/system/$UNIT.service" ]]; then
    systemctl is-active --quiet "$UNIT" 2>/dev/null && was=1
    systemctl disable --now "$UNIT" >/dev/null 2>&1
  fi
  kill_loops && was=1          # also clean up any leftover loop / running upload
  [[ "${1:-}" == "keep" ]] || { state_del NEXT; state_del RUNNING; state_del RESCHED; }   # real OFF: timer reset; use keep if the timer must resume on restart
  if ((was)); then echo "Auto backup OFF."; else echo "Auto backup was not running."; fi
}

status_auto() {
  wings_check; echo "$WCHECK_MSG"
  if auto_alive; then echo "Auto backup: RUNNING ✅"; else echo "Auto backup: NOT running ❌"; fi
  local n; n="$(state_get NEXT)"
  echo "Backup interval: every $(iv_txt)"
  [[ "$n" =~ ^[0-9]+$ ]] && echo "Next backup: $(date -d "@$n" '+%F %T')  |  Successful backups so far: $(state_get COUNT | grep . || echo 0)"
  echo "--- last log ---"; tail -n 15 "$LOG_FILE"
}

# ---------------- RESTORE ----------------
# Gofile download: github.com/ltsdw/gofile-downloader (one pinned commit), in its own venv
GF_DIR="/opt/wings-backup"
GF_COMMIT="48349ba3d017d4531bc3bc3d150e365bdd98f0d6"
setup_downloader() {
  mkdir -p "$GF_DIR"
  if ! "$GF_DIR/venv/bin/python" -c 'import requests' 2>/dev/null; then
    echo "Setting up the downloader (first time only)..."
    if ! run_spin "Creating Python environment" python3 -m venv --clear "$GF_DIR/venv"; then
      run_spin "Installing python3-venv" bash -c 'apt-get update && apt-get install -y python3-venv'
      run_spin "Creating Python environment" python3 -m venv --clear "$GF_DIR/venv" || return 1
    fi
    run_spin "Installing downloader libraries" "$GF_DIR/venv/bin/pip" install -q requests || return 1
  fi
  if [[ ! -s "$GF_DIR/gofile-downloader.py" ]]; then
    curl -fsSL -o "$GF_DIR/gofile-downloader.py" "https://raw.githubusercontent.com/ltsdw/gofile-downloader/$GF_COMMIT/gofile-downloader.py" \
      || { rm -f "$GF_DIR/gofile-downloader.py"; return 1; }
  fi
}

# Best effort: asks Gofile how big the shared files are (so the panel can show % and ETA). Prints bytes or 0.
gofile_total_size() {
  local code="$1" tok="$GOFILE_TOKEN" r
  if [[ -z "$tok" ]]; then
    tok="$(curl -sS --max-time 15 -X POST https://api.gofile.io/accounts 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["data"]["token"])' 2>/dev/null)"
  fi
  [[ -n "$tok" ]] || { echo 0; return 0; }
  r="$(curl -sS --max-time 20 -H "Authorization: Bearer $tok" "https://api.gofile.io/contents/$code?wt=4fd6sg89d7s6" 2>/dev/null \
    | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; c=d["data"].get("children",{}); print(sum(int(v.get("size",0)) for v in c.values() if v.get("type")=="file"))' 2>/dev/null)"
  [[ "$r" =~ ^[0-9]+$ ]] && echo "$r" || echo 0
}

# $1 = gofile link, $2 = where to put the archive
gofile_download() {
  local code="${1%/}" dir found pid total rc
  code="${code##*/}"; dir="$(dirname "$2")/gofile"
  setup_downloader || { echo "Downloader setup failed (log: $LOG_FILE)"; return 1; }
  mkdir -p "$dir"
  total="$(gofile_total_size "$code")"
  GF_DOWNLOAD_DIR="$dir" "$GF_DIR/venv/bin/python" "$GF_DIR/gofile-downloader.py" "https://gofile.io/d/$code" >> "$LOG_FILE" 2>&1 < /dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" "${total:-0}" "Downloading backup from Gofile" "dir:$dir"; rc=$?
  ((rc == 0)) || { echo "Downloader error. Last log lines:"; tail -n 6 "$LOG_FILE"; return 1; }
  found="$(find "$dir/$code" -type f \( -name '*.tar.zst' -o -name '*.tar.gz' \) -printf '%f\t%p\n' 2>/dev/null | sort | tail -1 | cut -f2)"
  [[ -n "$found" ]] || return 1
  mv -f "$found" "$2"; rm -rf "$dir"
}

# Before restoring, shows what currently exists at each Wings location
show_targets() {
  local data p
  data="$(tar -xOf "$1" etc/pterodactyl/config.yml 2>/dev/null | awk '/^[[:space:]]*data:/{print $2; exit}')"
  echo "Wings will be restored to these places:"
  for p in /etc/pterodactyl /usr/local/bin/wings /etc/systemd/system/wings.service "${data:-/var/lib/pterodactyl/volumes}"; do
    if [[ -e "$p" ]]; then echo "  $p  -> exists (will be overwritten)"; else echo "  $p  -> does not exist (will be created)"; fi
  done
}

valid_archive() { [[ -s "$1" ]] && [[ "$(stat -c%s "$1")" -gt 1024 ]] && tar -tf "$1" >/dev/null 2>&1; }

install_docker() { run_spin "Installing Docker" bash -c 'curl -fsSL https://get.docker.com | sh'; }

# ---------------- VPS TYPE (KVM / LXC / OpenVZ / Docker ...) + DOCKER CHECK ----------------
# Sets VIRT (kvm, lxc, openvz, docker, none ...) and VIRT_KIND (full | container | unknown)
detect_virt() {
  VIRT="$(systemd-detect-virt 2>/dev/null)"
  if [[ -z "$VIRT" || "$VIRT" == none ]]; then
    if [[ -f /.dockerenv ]]; then VIRT=docker
    elif grep -qaE 'container=lxc' /proc/1/environ 2>/dev/null; then VIRT=lxc
    elif [[ -d /proc/vz && ! -d /proc/bc ]]; then VIRT=openvz
    else VIRT="${VIRT:-none}"; fi
  fi
  case "$VIRT" in
    kvm|qemu|vmware|microsoft|xen|oracle|parallels|bochs|bhyve|amazon|google|zvm|acrn|none) VIRT_KIND=full ;;
    lxc|lxc-libvirt|openvz|docker|podman|systemd-nspawn|wsl|proot|rkt) VIRT_KIND=container ;;
    *) VIRT_KIND=unknown ;;
  esac
}

virt_report() {
  local arch wb
  detect_virt
  arch="$(uname -m)"; [[ "$arch" == "x86_64" ]] && wb=amd64 || wb=arm64
  echo "=========== VPS type ==========="
  echo "  Virtualization : $VIRT ($VIRT_KIND)"
  echo "  CPU / Wings    : $arch -> Wings build linux_$wb (picked automatically)"
  if have_systemd; then echo "  systemd        : yes (Wings runs as a service)"; else echo "  systemd        : no (Wings runs as a background process)"; fi
  case "$VIRT_KIND" in
    full)      echo "  ✅ Full virtual machine / server - Docker and Wings work normally." ;;
    container) echo "  ⚠️  Container-type VPS ($VIRT) - Docker only works if the provider allowed it (nesting / privileged mode)." ;;
    *)         echo "  ⚠️  Unknown VPS type - the tool will test whether Docker really works." ;;
  esac
}

docker_advice() {
  case "$VIRT" in
    lxc|lxc-libvirt) echo "  LXC container: ask your provider to enable container nesting (Proxmox: Options -> Features -> Nesting; LXD: security.nesting=true), or choose a KVM VPS." ;;
    openvz)          echo "  OpenVZ normally cannot run Docker, and Wings needs Docker. You need a KVM (full virtual machine) VPS." ;;
    docker|podman)   echo "  You are inside a Docker/Podman container. Wings needs a Docker engine: run this container with --privileged (Docker-in-Docker), or install Wings on a KVM VPS / the host itself." ;;
    *)               echo "  Check: journalctl -u docker -n 50  and that the kernel supports overlay + cgroups." ;;
  esac
}

docker_start() {
  if have_systemd; then systemctl enable --now docker >/dev/null 2>&1 || true
  elif ! pgrep -x dockerd >/dev/null 2>&1; then ( setsid nohup dockerd >> /var/log/dockerd.log 2>&1 < /dev/null & ); fi
}
docker_restart() {
  if have_systemd; then systemctl restart docker >/dev/null 2>&1 || true
  else pkill -x dockerd 2>/dev/null; sleep 2; docker_start; fi
}
# waits up to 30 s until the Docker engine really answers
docker_ready() {
  local i
  for i in $(seq 1 15); do docker info >/dev/null 2>&1 && return 0; sleep 2; done
  return 1
}
# container VPS: Docker often cannot use overlay2 -> try fuse-overlayfs (the old daemon.json is backed up)
docker_fix_container() {
  run_spin "Installing fuse-overlayfs" apt-get install -y fuse-overlayfs || return 1
  mkdir -p /etc/docker
  [[ -f /etc/docker/daemon.json ]] && cp -p /etc/docker/daemon.json "/etc/docker/daemon.json.bak-$(date +%s)"
  echo '{"storage-driver":"fuse-overlayfs"}' > /etc/docker/daemon.json
  docker_restart
}

# Makes sure Docker is installed AND really working (quiet when it already works)
docker_setup() {
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then return 0; fi
  virt_report
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found, installing..."
    install_docker || command -v docker >/dev/null 2>&1 || { echo "❌ Docker install failed (log: $LOG_FILE)"; docker_advice; return 1; }
  fi
  docker_start
  if docker_ready; then echo "✅ Docker is working."; return 0; fi
  if [[ "$VIRT_KIND" == "container" ]]; then
    echo "Docker did not start in this container VPS -> trying the container-friendly storage driver (fuse-overlayfs)..."
    if docker_fix_container && docker_ready; then echo "✅ Docker is working (fuse-overlayfs)."; return 0; fi
  fi
  echo "❌ Docker is not working on this VPS."
  docker_advice
  have_systemd && journalctl -u docker -n 8 --no-pager 2>/dev/null
  return 1
}

# Menu d: shows the VPS type and whether Docker works
vps_check() {
  virt_report
  echo ""
  if ! command -v docker >/dev/null 2>&1; then echo "  ℹ️  Docker is not installed yet (it is installed automatically by menu a or 4)."
  elif docker info >/dev/null 2>&1; then echo "  ✅ Docker is installed and working ($(docker --version 2>/dev/null | cut -d, -f1))."
  else echo "  ❌ Docker is installed but NOT working."; docker_advice; fi
}

restore_wings() {
  local src="$1" tmp="/root/wings-restore" f url tok res code alt ans port
  mkdir -p "$tmp"; f="$tmp/wings-backup.archive"; rm -f "$f"

  if [[ -f "$src" ]]; then
    cp -f "$src" "$f"
  elif [[ "$src" =~ ^https?:// && ! "$src" =~ gofile\.io/d/ ]]; then
    download_tracked "$src" "$f" || { echo "Download failed."; rm -f "$f"; return 1; }
  else
    echo "[1/7] Setting up download from the Gofile link..."
    echo "[2/7] Downloading the latest backup..."
    if ! gofile_download "$src" "$f"; then
      echo "Download from Gofile failed."
      read -r -p "Enter a direct .tar.zst/.tar.gz URL or a local file path (empty = cancel): " alt
      [[ -z "$alt" ]] && return 1
      if [[ -f "$alt" ]]; then cp -f "$alt" "$f"; else download_tracked "$alt" "$f" || { rm -f "$f"; return 1; }; fi
    fi
  fi

  command -v zstd >/dev/null 2>&1 || apt-get install -y zstd >/dev/null 2>&1 || true
  valid_archive "$f" || { echo "This is not a valid backup archive (an HTML page or an incomplete file)."; rm -f "$f"; return 1; }
  echo "Archive OK ($(du -h "$f" | awk '{print $1}'))."

  show_targets "$f"
  echo "This will overwrite the current Wings data on this VPS."
  read -r -p "Type 'yes' to continue: " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled."; rm -f "$f"; return 1; }

  exec 9>"$LOCK_FILE"; flock -n 9 || { echo "A backup is running, waiting for it to finish..."; flock 9; }
  echo "[3/7] Stopping Wings + saving a safety copy of the old config..."
  systemctl stop wings >/dev/null 2>&1 || true
  [[ -d /etc/pterodactyl ]] && tar -czf "/root/wings-pre-restore-$(date +%s).tar.gz" /etc/pterodactyl 2>/dev/null

  echo "[4/7] Extracting the Wings files to their original places..."
  local comp=(-I zstd) total xrc
  [[ "$(head -c2 "$f" | od -An -tx1 | tr -d ' ')" == "1f8b" ]] && comp=(-z)
  total="$(stat -c%s "$f")"
  exec 8<"$f"
  tar "${comp[@]}" -xpf - -C / <&8 9>&- &
  progress_monitor $! "$total" "Extracting Wings files" fd:8; xrc=$?
  exec 8<&-
  ((xrc == 0)) || { echo ""; echo "Extract failed."; flock -u 9; return 1; }
  rm -f "$f"; rmdir "$tmp" 2>/dev/null
  echo "Archive file deleted (Wings files are in place)."

  flock -u 9
  echo "[5/7] Docker check..."
  docker_setup || return 1
  systemctl enable --now docker >/dev/null 2>&1 || true

  echo "[6/7] Checking Wings binary + service..."
  ensure_wings_bin || return 1
  ensure_wings_unit
  chmod 600 /etc/pterodactyl/config.yml 2>/dev/null || true
  systemctl daemon-reload
  systemctl enable --now wings >/dev/null 2>&1

  echo "[7/7] Testing Wings..."
  sleep 8
  port="$(grep -m1 -E '^[[:space:]]+port:' /etc/pterodactyl/config.yml 2>/dev/null | awk '{print $2}')"; port="${port:-8080}"
  if systemctl is-active --quiet wings; then
    echo "✅ Wings service is running."
    ss -ltn 2>/dev/null | grep -q ":$port " && echo "✅ Port $port is listening." || echo "⚠️ Port $port is not listening yet."
    discord_send "♻️ Wings restore complete on \`$HOST\` — Wings running ✅" >/dev/null
  else
    echo "❌ Wings did not start. Last logs:"; journalctl -u wings -n 20 --no-pager
    discord_send "♻️ Wings restore on \`$HOST\` finished, but Wings did not start ❌" >/dev/null
    return 1
  fi
  echo ""
  wings_check; echo "$WCHECK_MSG"
  if [[ -f "$src" ]]; then rm -f -- "$src" && echo "The archive you gave was also deleted: $src"; fi
  echo "Restore + setup done."
  echo "(If this is a new VPS/IP, update the node address in the Panel.)"
  echo ""
  read -r -p "Start auto backup now? (yes/no): " ans
  case "${ans,,}" in
    y|yes) ensure_credentials && { ask_interval || true; start_auto; } ;;
    *) echo "OK, auto backup not started. Later: wingsbackup auto" ;;
  esac
}

# ---------------- WINGS UP / CERTIFICATE / LOCAL ----------------
ensure_wings_bin() {
  [[ -x /usr/local/bin/wings ]] && return 0
  local arch; [[ "$(uname -m)" == "x86_64" ]] && arch="amd64" || arch="arm64"
  echo "Wings binary not found, downloading..."
  download_tracked "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_$arch" /usr/local/bin/wings || { echo "Wings download failed"; rm -f /usr/local/bin/wings; return 1; }
  chmod u+x /usr/local/bin/wings
}

ensure_wings_unit() {
  have_systemd || return 0
  [[ -f /etc/systemd/system/wings.service ]] && return 0
  cat > /etc/systemd/system/wings.service <<'WEOF'
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096000
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=always
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
WEOF
}

# Reads values from config.yml: api port / ssl enabled|cert|key / remote
cfg_api_port() { awk '/^api:/{f=1;next} f&&/^[^[:space:]#]/{f=0} f&&/^[[:space:]]+port:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"; }
cfg_remote()   { awk '/^remote:/{print $2; exit}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"; }
cfg_ssl() {   # prints: enabled cert key  ("-" = not found)
  awk '/^[[:space:]]*ssl:/{f=1;next}
       f&&/^[[:space:]]*enabled:/&&!e{e=$2}
       f&&/^[[:space:]]*cert:/&&!c{c=$2}
       f&&/^[[:space:]]*key:/&&!k{k=$2}
       END{print (e?e:"-"), (c?c:"-"), (k?k:"-")}' /etc/pterodactyl/config.yml 2>/dev/null | tr -d "\"'\r"
}

# Bring Wings UP + show live logs below (Ctrl+C = only stops the logs, Wings keeps running)
wings_up() {
  local cfg=/etc/pterodactyl/config.yml port en cert key scheme code i
  [[ -f "$cfg" ]] || { echo "❌ $cfg does not exist. Use menu 6 (Local Wings) or 2 (restore) first."; return 1; }
  grep -qE '^[[:space:]]*token:' "$cfg" || { echo "❌ config.yml has no token (empty/incomplete). Use menu 6 to paste the config from the Panel."; return 1; }
  ensure_wings_bin || return 1
  docker_setup || { echo "❌ Docker is not usable on this VPS - Wings cannot run game servers without it (menu d shows the details)."; return 1; }
  if have_systemd; then
    systemctl enable --now docker >/dev/null 2>&1 || true
    ensure_wings_unit
    chmod 600 "$cfg" 2>/dev/null || true
    systemctl daemon-reload
    systemctl enable wings >/dev/null 2>&1
    echo "Starting Wings (systemd)..."
    systemctl restart wings
  else
    pkill -x wings 2>/dev/null; sleep 1
    echo "Starting Wings (background process)..."
    ( cd /etc/pterodactyl && setsid nohup /usr/local/bin/wings >> /var/log/wings-run.log 2>&1 < /dev/null & )
  fi

  port="$(cfg_api_port)"; port="${port:-8080}"
  read -r en cert key <<< "$(cfg_ssl)"
  scheme=http; [[ "$en" == "true" ]] && scheme=https
  code=000
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 2
    code="$(curl -sk --max-time 4 -o /dev/null -w '%{http_code}' "$scheme://127.0.0.1:$port/api/system" 2>/dev/null)"
    [[ "$code" != "000" ]] && break
  done
  echo ""
  if [[ "$code" != "000" ]]; then
    echo "✅ Wings is UP - API port $port is answering ($scheme, HTTP $code; 401 is normal, the token comes from the Panel)."
    echo "   In the Panel the node heart (heartbeat) should turn green, this can take 1-2 minutes."
  else
    echo "❌ Wings is not answering on port $port. Creating a problem report..."
    issue_report
  fi
  echo ""
  echo "---- Wings live logs (Ctrl+C = stop watching logs, Wings keeps running) ----"
  trap 'true' INT
  if have_systemd; then journalctl -u wings -n 40 -f --no-pager; else tail -n 40 -f /var/log/wings-run.log; fi
  trap - INT
  echo ""; echo "Stopped watching logs. Wings keeps running in the background."
  [[ "$code" != "000" ]]
}

# Verify the Wings certificate (and the TLS link to the Panel)
cert_check() {
  local cfg=/etc/pterodactyl/config.yml en cert key port remote a b out rc live want
  [[ -f "$cfg" ]] || { echo "❌ $cfg not found."; return 1; }
  command -v openssl >/dev/null 2>&1 || apt-get install -y openssl >/dev/null 2>&1
  read -r en cert key <<< "$(cfg_ssl)"
  port="$(cfg_api_port)"; port="${port:-8080}"; remote="$(cfg_remote)"
  echo "=========== Wings Certificate Check ==========="
  echo "Config: api port=$port | ssl enabled=$en"
  if [[ "$en" != "true" ]]; then
    echo "ℹ️  Wings SSL is OFF (api.ssl.enabled: false) -> no certificate is connected (fine for local/http)."
  else
    echo "cert: $cert"; echo "key : $key"
    if [[ ! -r "$cert" ]]; then echo "❌ Certificate file is missing or unreadable: $cert"
    elif [[ ! -r "$key" ]]; then echo "❌ Key file is missing or unreadable: $key"
    else
      echo "✅ Certificate and key files found."
      openssl x509 -in "$cert" -noout -subject -issuer -startdate -enddate 2>/dev/null | sed 's/^/   /'
      openssl x509 -in "$cert" -noout -ext subjectAltName 2>/dev/null | sed 's/^/   /'
      if openssl x509 -in "$cert" -noout -checkend 0 >/dev/null 2>&1; then
        if openssl x509 -in "$cert" -noout -checkend 604800 >/dev/null 2>&1; then echo "✅ Certificate is valid (more than 7 days left)."
        else echo "⚠️  Certificate expires within 7 days - renew it (menu c)."; fi
      else echo "❌ Certificate has EXPIRED - get a new one (menu c)."; fi
      a="$(openssl x509 -in "$cert" -noout -pubkey 2>/dev/null | openssl md5 2>/dev/null)"
      b="$(openssl pkey -in "$key" -pubout 2>/dev/null | openssl md5 2>/dev/null)"
      if [[ -n "$a" && "$a" == "$b" ]]; then echo "✅ Key matches the certificate."
      else echo "❌ Key does NOT match the certificate (or the key could not be read)."; fi
    fi
    live="$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)"
    want="$(openssl x509 -in "$cert" -noout -fingerprint -sha256 2>/dev/null)"
    if [[ -z "$live" ]]; then echo "ℹ️  No TLS answer on port $port right now (Wings may be stopped)."
    elif [[ "$live" == "$want" ]]; then echo "✅ Wings is live on port $port and serving THIS certificate."
    else echo "❌ Wings on port $port is serving a DIFFERENT certificate (restart Wings: menu 4)."; fi
  fi
  if [[ "$remote" == https://* ]]; then
    out="$(curl -sS --max-time 10 -o /dev/null -w '%{http_code}' "$remote" 2>&1)"; rc=$?
    if ((rc == 0)); then echo "✅ Wings can verify the Panel's SSL certificate ($remote, HTTP $out)."
    else echo "❌ TLS verification of the Panel ($remote) failed: ${out:0:200}"; fi
  elif [[ -n "$remote" ]]; then
    echo "ℹ️  Panel remote is plain http ($remote) -> no TLS verification needed."
  fi
  echo "================================================"
}

# ---------------- CERTIFICATE MANAGER (status / remove / connect new / verify) ----------------
CERT_DIR="/etc/pterodactyl/certs"
ISSUE_FILE="/root/wings-issue-report.txt"

# Short info about one certificate file: name, SAN (IP/domain), expiry
cert_info() {
  local f="$1" subj san end
  subj="$(openssl x509 -in "$f" -noout -subject 2>/dev/null | sed 's/^subject= *//')"
  san="$(openssl x509 -in "$f" -noout -ext subjectAltName 2>/dev/null | tail -n +2 | sed 's/^ *//' | tr '\n' ' ')"
  end="$(openssl x509 -in "$f" -noout -enddate 2>/dev/null | cut -d= -f2)"
  echo "     Name           : ${subj:--}"
  echo "     IP/Domain (SAN): ${san:--}"
  echo "     Expires        : ${end:--}"
}

# Reads what Wings config.yml points to -> CERT_EN, CERT_PATH, CERT_KEY ("" = nothing set)
cert_state() {
  local en c k
  CERT_EN="-"; CERT_PATH=""; CERT_KEY=""
  [[ -f /etc/pterodactyl/config.yml ]] || return 1
  read -r en c k <<< "$(cfg_ssl)"
  CERT_EN="$en"; [[ "$c" != "-" ]] && CERT_PATH="$c"; [[ "$k" != "-" ]] && CERT_KEY="$k"
  return 0
}
# true only if config points to a certificate file that really exists
cert_connected() { cert_state; [[ -n "$CERT_PATH" && -e "$CERT_PATH" ]]; }

# Changes enabled/cert/key in the api.ssl block of config.yml. $1=enabled $2=cert $3=key
cfg_set_ssl() {
  local cfg=/etc/pterodactyl/config.yml tmp; tmp="$(mktemp)"
  awk -v en="$1" -v c="$2" -v k="$3" '
    /^[[:space:]]*ssl:[[:space:]]*$/ { f=1; hit=1; match($0,/^[[:space:]]*/); ind=RLENGTH; print; next }
    f && $0 !~ /^[[:space:]]*$/ { match($0,/^[[:space:]]*/); if (RLENGTH<=ind) f=0 }
    f && /^[[:space:]]*enabled:/ { sub(/enabled:.*/,"enabled: " en); print; next }
    f && /^[[:space:]]*cert:/    { sub(/cert:.*/,"cert: " c); print; next }
    f && /^[[:space:]]*key:/     { sub(/key:.*/,"key: " k); print; next }
    { print }
    END { exit hit ? 0 : 1 }' "$cfg" > "$tmp" || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$cfg"; rm -f "$tmp"; chmod 600 "$cfg"
}

# Permanently deletes given cert/key files (+ any *.pem/*.crt/*.key left in CERT_DIR)
cert_wipe() {
  local f
  for f in "$@"; do
    [[ -n "$f" && "$f" != "/" ]] || continue
    case "$f" in /etc/letsencrypt/*) continue ;; esac     # never delete Let's Encrypt files (certbot owns them)
    if [[ -L "$f" ]]; then rm -f -- "$f"; else shred -u -- "$f" 2>/dev/null || rm -f -- "$f"; fi
  done
  if [[ -d "$CERT_DIR" ]]; then
    find "$CERT_DIR" -maxdepth 1 -type f \( -name '*.pem' -o -name '*.crt' -o -name '*.key' \) -exec shred -u {} + 2>/dev/null
    find "$CERT_DIR" -maxdepth 1 \( -type f -o -type l \) \( -name '*.pem' -o -name '*.crt' -o -name '*.key' \) -delete 2>/dev/null
  fi
}

# Remove the connected certificate for good, then DETECT that it is really gone
cert_remove() {
  local cfg=/etc/pterodactyl/config.yml ans bak oc ok try left port i code
  cert_state; oc="$CERT_PATH"; ok="$CERT_KEY"
  bak="/root/wings-cert-old-$(date +%s)"
  echo ""
  echo "This will REMOVE the certificate connected to Wings:"
  echo "  - delete file: $oc"
  [[ -n "$ok" ]] && echo "  - delete file: $ok"
  echo "  - any other .pem/.crt/.key files inside $CERT_DIR are deleted too"
  echo "  - Wings config: api.ssl.enabled -> false (a copy of config.yml is saved first)"
  echo "  (Let's Encrypt files in /etc/letsencrypt are never deleted, only disconnected from Wings)"
  read -r -p "Type 'yes' to continue: " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled. Nothing was deleted."; return 1; }
  mkdir -p "$bak"; chmod 700 "$bak"; cp -p "$cfg" "$bak/config.yml"
  echo "Config copy saved: $bak/config.yml"
  echo "Deleting certificate files..."
  for try in 1 2 3; do
    cert_wipe "$oc" "$ok"; left=0
    case "$oc" in /etc/letsencrypt/*) ;; *) [[ -e "$oc" || -L "$oc" ]] && left=1 ;; esac
    case "$ok" in /etc/letsencrypt/*) ;; *) [[ -n "$ok" && ( -e "$ok" || -L "$ok" ) ]] && left=1 ;; esac
    ((left == 0)) && break
    echo "Check: files are still there (try $try/3) -> deleting again..."
  done
  echo "Verifying that it is really gone..."
  if ((left)); then
    echo "❌ Could not delete the files (permissions or immutable flag? try: chattr -i). config.yml was NOT changed - fix it and try again."
    return 1
  fi
  echo "✅ Removed/disconnected: $oc"; [[ -n "$ok" ]] && echo "✅ Removed/disconnected: $ok"
  if cfg_set_ssl false "" ""; then
    cert_state
    if [[ -z "$CERT_PATH" ]]; then echo "✅ Wings config: no certificate connected."
    else echo "❌ config.yml still points to a certificate: $CERT_PATH"; return 1; fi
  else
    echo "⚠️  Could not edit the api.ssl block in config.yml (check it manually)."
  fi
  if { have_systemd && systemctl is-active --quiet wings 2>/dev/null; } || pgrep -x wings >/dev/null 2>&1; then
    echo "Restarting Wings so the old certificate is no longer served..."
    wings_restart_quiet >/dev/null 2>&1
    port="$(cfg_api_port)"; port="${port:-8080}"; code=000
    for i in 1 2 3 4 5 6 7 8 9 10; do
      sleep 2
      code="$(curl -sk --max-time 4 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/api/system" 2>/dev/null)"
      [[ "$code" != "000" ]] && break
    done
    if [[ -n "$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint 2>/dev/null)" ]]; then
      echo "❌ Wings on port $port is STILL serving a certificate."; return 1
    fi
    if [[ "$code" == "000" ]]; then echo "⚠️  Wings did not answer after restart (check menu 4 / wingsbackup report)."
    else echo "✅ Wings port $port is no longer serving a certificate."; fi
  else
    echo "ℹ️  Wings is not running, nothing to restart."
  fi
  echo "✅ Certificate removed. Going back..."
  return 0
}

# Restart Wings without tailing logs
wings_restart_quiet() {
  ensure_wings_bin || return 1
  if have_systemd; then
    ensure_wings_unit; systemctl daemon-reload; systemctl restart wings
  else
    pkill -x wings 2>/dev/null; sleep 1
    ( cd /etc/pterodactyl && setsid nohup /usr/local/bin/wings >> /var/log/wings-run.log 2>&1 < /dev/null & )
  fi
}

# Proves the link: the certificate Wings serves on its port == the certificate file in config
cert_link_test() {
  local port want got i
  cert_state; port="$(cfg_api_port)"; port="${port:-8080}"
  want="$(openssl x509 -in "$CERT_PATH" -noout -fingerprint -sha256 2>/dev/null)"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 2
    got="$(echo | timeout 8 openssl s_client -connect "127.0.0.1:$port" 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null)"
    [[ -n "$got" ]] && break
  done
  if [[ -z "$got" ]]; then echo "❌ Wings is not answering TLS on port $port (check: wingsbackup report)."; return 1; fi
  if [[ "$got" == "$want" ]]; then echo "✅ LINKED: Wings on this VPS is serving the new certificate (port $port)."; return 0; fi
  echo "❌ Wings is serving a DIFFERENT certificate on port $port."; return 1
}

# Connect a new certificate (only when none is connected)
cert_connect() {
  local cfg=/etc/pterodactyl/config.yml m host days san a b ans tc tk newc newk
  [[ -f "$cfg" ]] || { echo "❌ $cfg not found. Use menu 6 (Local Wings) or 2 (restore) first."; return 1; }
  command -v openssl >/dev/null 2>&1 || apt-get install -y openssl >/dev/null 2>&1
  if cert_connected; then echo "A certificate is still connected. Remove it first."; return 1; fi
  newc="$CERT_DIR/fullchain.pem"; newk="$CERT_DIR/privkey.pem"
  echo ""
  echo "How do you want to connect a new certificate?"
  echo "  1) Create a new self-signed certificate (enter IP or domain)"
  echo "  2) Paste my own certificate + key (nano)"
  echo "  3) Get a real Let's Encrypt certificate for my domain (automatic)"
  echo "  0) Cancel"
  read -r -p "Choose a number: " m || return 1
  if [[ "$m" == "3" ]]; then cert_auto; return $?; fi
  [[ "$m" == "1" || "$m" == "2" ]] || { echo "Cancelled. Nothing changed."; return 1; }
  mkdir -p "$CERT_DIR"; chmod 700 "$CERT_DIR"
  tc="$CERT_DIR/.new-cert.pem"; tk="$CERT_DIR/.new-key.pem"; rm -f "$tc" "$tk"
  if [[ "$m" == "1" ]]; then
    read -r -p "IP or domain Wings will run on (e.g. 1.2.3.4 or node.example.com): " host || return 1
    host="${host//[[:space:]]/}"; [[ -n "$host" ]] || { echo "Empty, cancelled."; return 1; }
    if [[ "$host" =~ ^[0-9.]+$ || "$host" == *:* ]]; then san="IP:$host"; else san="DNS:$host"; fi
    read -r -p "Valid for how many days? (Enter = 365): " days || return 1
    if [[ ! "$days" =~ ^[0-9]+$ ]] || ((days < 1)); then days=365; fi
    openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days "$days" -keyout "$tk" -out "$tc" \
      -subj "/CN=$host" -addext "subjectAltName=$san" >/dev/null 2>&1 \
      || { echo "❌ Could not create the certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1; }
  else
    command -v nano >/dev/null 2>&1 || apt-get install -y nano >/dev/null 2>&1
    : > "$tc"; : > "$tk"
    echo "First paste the CERTIFICATE (fullchain, -----BEGIN CERTIFICATE-----)."
    echo "Save: Ctrl+O, Enter  |  Exit: Ctrl+X.  Then nano opens again for the KEY."
    sleep 2; nano "$tc"
    echo "Now paste the KEY (-----BEGIN PRIVATE KEY-----)."
    sleep 1; nano "$tk"
  fi
  if ! openssl x509 -in "$tc" -noout >/dev/null 2>&1; then
    echo "❌ This is not a valid certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1
  fi
  a="$(openssl x509 -in "$tc" -noout -pubkey 2>/dev/null | openssl md5 2>/dev/null)"
  b="$(openssl pkey -in "$tk" -pubout 2>/dev/null | openssl md5 2>/dev/null)"
  if [[ -z "$a" || "$a" != "$b" ]]; then
    echo "❌ The key does not match this certificate. Nothing changed."; rm -f "$tc" "$tk"; return 1
  fi
  mv -f "$tc" "$newc"; mv -f "$tk" "$newk"; chmod 644 "$newc"; chmod 600 "$newk"
  if ! cfg_set_ssl true "$newc" "$newk"; then
    rm -f "$newc" "$newk"
    echo "❌ No api.ssl block found in config.yml, so the certificate could not be connected."
    echo "   Use menu 6 to paste the full Panel config, then try again."; return 1
  fi
  if cert_connected && [[ "$CERT_EN" == "true" && "$CERT_PATH" == "$newc" && "$CERT_KEY" == "$newk" && -s "$newk" ]]; then
    echo ""; echo "✅ Checked: new certificate is connected to Wings:"; cert_info "$newc"
  else
    echo "❌ Check failed: config.yml does not point to the new certificate."; return 1
  fi
  echo "⚠️  In the Panel the node FQDN/IP must match this certificate and 'Communicate Over SSL' must be ON."
  echo "   A self-signed certificate is not trusted by browsers (use a domain + Let's Encrypt: menu c)."
  read -r -p "Restart Wings now and test the connection? (yes/no): " ans
  case "${ans,,}" in
    y|yes) echo "Restarting Wings..."; wings_restart_quiet && cert_link_test ;;
    *) echo "OK. Restart Wings later (menu 4) so it loads the new certificate." ;;
  esac
}

cert_menu() {
  local c2
  while true; do
    echo ""
    echo "=========== Wings Certificate ==========="
    if cert_connected; then
      if [[ "$CERT_EN" == "true" ]]; then echo "STATUS: CONNECTED to Wings (SSL enabled)"
      else echo "STATUS: Certificate file exists but Wings SSL is OFF (api.ssl.enabled: $CERT_EN)"; fi
      echo "  Certificate: $CERT_PATH"; echo "  Key        : ${CERT_KEY:--}"
      cert_info "$CERT_PATH"
      echo "-----------------------------------------"
      echo "  1) Remove this certificate"
      echo "  2) Verify certificate (full check)"
      echo "  3) Get a new Let's Encrypt certificate (automatic)"
      echo "  0) Back"
      read -r -p "Choose a number: " c2 || return 0
      case "$c2" in
        1) cert_remove ;;
        2) cert_check ;;
        3) cert_auto ;;
        0) return 0 ;;
        *) echo "Wrong choice, choose 0-3." ;;
      esac
    else
      echo "STATUS: No connection - no certificate is connected to Wings."
      [[ -n "$CERT_PATH" ]] && echo "  (config.yml still points to a missing file: $CERT_PATH)"
      echo "-----------------------------------------"
      echo "  1) Connect new certificate"
      echo "  0) Back"
      read -r -p "Choose a number: " c2 || return 0
      case "$c2" in
        1) cert_connect ;;
        0) return 0 ;;
        *) echo "Wrong choice, choose 0-1." ;;
      esac
    fi
  done
}

# If Wings has a problem, collects all the information in one file (token hidden) - send this file to get help
issue_report() {
  local cfg=/etc/pterodactyl/config.yml en cert key port pl
  {
    echo "===== Wings issue report — $(date '+%F %T') — $HOST ====="
    echo "--- Basic ---"
    detect_virt; echo "VPS type: $VIRT ($VIRT_KIND) | arch: $(uname -m)"
    if [[ -x /usr/local/bin/wings ]]; then echo "Wings binary: $(/usr/local/bin/wings --version 2>&1 | head -1)"; else echo "Wings binary: NOT FOUND"; fi
    if command -v docker >/dev/null 2>&1; then echo "Docker: $(systemctl is-active docker 2>&1)"; else echo "Docker: NOT FOUND"; fi
    if have_systemd; then echo "Wings service: $(systemctl is-active wings 2>&1)"; else echo "Wings service: (no systemd)"; fi
    if [[ -f "$cfg" ]]; then
      read -r en cert key <<< "$(cfg_ssl)"; port="$(cfg_api_port)"; port="${port:-8080}"
      echo "config.yml: present | api port=$port | ssl enabled=$en | remote=$(cfg_remote)"
      if grep -qE '^[[:space:]]*token:' "$cfg"; then echo "token line: present"; else echo "token line: MISSING (config incomplete/empty)"; fi
      echo "cert=$cert | key=$key"
    else
      port=8080; echo "config.yml: MISSING ($cfg)"
    fi
    pl="$(ss -ltn 2>/dev/null | grep ":$port " | head -1)"; echo "Port $port listen: ${pl:-nothing is listening}"
    if [[ -f "$cfg" ]]; then echo ""; echo "--- Certificate check ---"; cert_check 2>&1; fi
    echo ""
    echo "--- Last Wings logs ---"
    if have_systemd; then journalctl -u wings -n 80 --no-pager 2>&1; else tail -n 80 /var/log/wings-run.log 2>&1; fi
    echo ""
    echo "--- Error lines ---"
    { if have_systemd; then journalctl -u wings -n 300 --no-pager 2>&1; else tail -n 300 /var/log/wings-run.log 2>&1; fi; } \
      | grep -iE 'error|fatal|panic|fail|denied' | tail -n 15
    echo "===== end of report ====="
  } 2>&1 | sed -E 's/(token[A-Za-z_]*:).*/\1 ***hidden***/I' | tee "$ISSUE_FILE"
  chmod 600 "$ISSUE_FILE" 2>/dev/null
  echo ""
  echo "📄 The full report is saved here: $ISSUE_FILE"
  echo "   (the token is hidden). Send its content to get help with the fix."
}

# Local Wings: delete the old config.yml -> create a new one and open it in nano
local_wings() {
  local cfg=/etc/pterodactyl/config.yml bak ans
  command -v nano >/dev/null 2>&1 || apt-get install -y nano >/dev/null 2>&1
  mkdir -p /etc/pterodactyl
  if [[ -f "$cfg" ]]; then
    echo "The old $cfg will be deleted and Wings will be stopped."
    read -r -p "Type 'yes' to continue: " ans
    [[ "$ans" == "yes" ]] || { echo "Cancelled."; return 1; }
    have_systemd && systemctl stop wings >/dev/null 2>&1
    pkill -x wings 2>/dev/null
    bak="/root/wings-config-old-$(date +%s).yml"
    cp -p "$cfg" "$bak" && echo "(Safety copy of the old config: $bak)"
    rm -f "$cfg"
  fi
  cat > "$cfg" <<'CFGEOF'
# ===== LOCAL WINGS CONFIG =====
# 1) Remove all these # lines and paste the config from the Panel here
#    (Panel -> Admin -> Nodes -> your node -> Configuration).
# 2) For local use: keep the Panel's local URL in remote and api ssl enabled: false.
# 3) Save: Ctrl+O, Enter  |  Exit: Ctrl+X
CFGEOF
  chmod 600 "$cfg"
  echo "Created a new empty config.yml, opening it in nano..."
  sleep 1
  nano "$cfg"
  echo ""
  echo "Config saved. Now press 4 (Wings UP) in the menu."
}

# ---------------- FULL AUTO SETUP / AUTO CERTIFICATE / FIREWALL ----------------
SETUP_ISSUES=""
note_issue() { SETUP_ISSUES="${SETUP_ISSUES}  - $1"$'\n'; }

# apt install with automatic fixing (dpkg lock wait, broken packages, update + retry) - shows the fire spinner
apt_fix_install() {
  local i
  export DEBIAN_FRONTEND=noninteractive
  for i in $(seq 1 30); do fuser /var/lib/dpkg/lock-frontend >/dev/null 2>&1 || break; sleep 2; done
  run_spin "Installing: $*" apt-get install -y "$@" && return 0
  echo "   apt failed -> trying to fix it automatically..."
  run_spin "Repairing packages" bash -c 'dpkg --configure -a; apt-get -f install -y'
  run_spin "Updating package lists" apt-get update
  run_spin "Installing again: $*" apt-get install -y "$@" && return 0
  echo "❌ apt install $* failed. Last log lines:"; tail -n 8 "$LOG_FILE"
  return 1
}

# Firewall: enable it automatically (no questions) and allow ALL ports 1-65535 TCP+UDP.
# The SSH port is always allowed first, so you can never lock yourself out.
firewall_open_all() {
  local sshp
  echo "=========== Firewall ==========="
  command -v ufw >/dev/null 2>&1 || apt_fix_install ufw || { note_issue "ufw could not be installed"; return 1; }
  sshp="$(ss -tlnp 2>/dev/null | awk '/sshd/{n=split($4,a,":"); print a[n]; exit}')"; sshp="${sshp:-22}"
  ufw allow "$sshp"/tcp >/dev/null 2>&1
  ufw default allow outgoing >/dev/null 2>&1
  ufw allow 1:65535/tcp >/dev/null 2>&1
  ufw allow 1:65535/udp >/dev/null 2>&1
  ufw --force enable >/dev/null 2>&1
  if ufw status 2>/dev/null | grep -q "Status: active"; then
    echo "✅ Firewall is ON and ports 1-65535 (TCP+UDP) are open. SSH port $sshp kept open."
    echo "   Note: with every port open, the firewall does not block anything."
  else
    echo "❌ Firewall could not be enabled."; note_issue "firewall not enabled"; return 1
  fi
}

# Certificate for Wings via Let's Encrypt (installs certbot, fixes problems, links it in config.yml)
cert_auto() {
  local cfg=/etc/pterodactyl/config.yml domain pubip dnsip ans s stopped="" rc lc lk
  [[ -f "$cfg" ]] || { echo "❌ $cfg does not exist. Use menu 6 first."; note_issue "config.yml missing, certificate skipped"; return 1; }
  echo "=========== Auto Certificate (Let's Encrypt) ==========="
  apt_fix_install certbot openssl curl || { note_issue "certbot install failed"; return 1; }
  read -r -p "Domain of this node (e.g. in.example.com): " domain || return 1
  domain="${domain//[[:space:]]/}"
  [[ -n "$domain" ]] || { echo "No domain, skipped."; return 1; }
  pubip="$(curl -4 -s --max-time 8 ifconfig.me 2>/dev/null)"
  dnsip="$(getent ahostsv4 "$domain" 2>/dev/null | awk '{print $1; exit}')"
  echo "This VPS IP: ${pubip:-unknown}  |  $domain points to: ${dnsip:-nothing}"
  if [[ -n "$pubip" && "$pubip" != "$dnsip" ]]; then
    echo "⚠️  DNS does not match this VPS (if you use Cloudflare, set the record to DNS only / grey cloud)."
    read -r -p "Continue anyway? (yes/no): " ans
    [[ "${ans,,}" == y* ]] || { note_issue "certificate skipped: DNS mismatch"; return 1; }
  fi
  if ss -tln 2>/dev/null | grep -q ':80 '; then
    echo "Port 80 is busy:"; ss -tlnp 2>/dev/null | grep ':80 '
    for s in nginx apache2 caddy; do
      if systemctl is-active --quiet "$s" 2>/dev/null; then systemctl stop "$s" && stopped="$stopped $s"; fi
    done
    [[ -n "$stopped" ]] && echo "Temporarily stopped:$stopped (they start again after the certificate)."
  fi
  command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q active && ufw allow 80/tcp >/dev/null 2>&1
  run_spin "Requesting Let's Encrypt certificate" certbot certonly --standalone -d "$domain" --agree-tos --register-unsafely-without-email --non-interactive; rc=$?
  for s in $stopped; do systemctl start "$s" 2>/dev/null; done
  if ((rc != 0)); then
    echo "❌ certbot failed. Last lines of its log:"; tail -n 12 /var/log/letsencrypt/letsencrypt.log 2>/dev/null
    echo "   Common causes: DNS not pointing here, port 80 closed/blocked, Cloudflare proxy ON, rate limit."
    note_issue "certificate failed for $domain (see /var/log/letsencrypt/letsencrypt.log)"; return 1
  fi
  lc="/etc/letsencrypt/live/$domain/fullchain.pem"; lk="/etc/letsencrypt/live/$domain/privkey.pem"
  [[ -s "$lc" && -s "$lk" ]] || { echo "❌ Certificate files not found after certbot."; note_issue "certificate files missing"; return 1; }
  if ! cfg_set_ssl true "$lc" "$lk"; then
    echo "❌ No api.ssl block in config.yml. Paste the full Panel config (menu 6) and run this again."
    note_issue "config.yml has no ssl block"; return 1
  fi
  echo "✅ Certificate linked in config.yml: $lc"
  mkdir -p /etc/letsencrypt/renewal-hooks/deploy
  printf '#!/bin/bash\nsystemctl restart wings\n' > /etc/letsencrypt/renewal-hooks/deploy/wings.sh
  chmod +x /etc/letsencrypt/renewal-hooks/deploy/wings.sh
  if run_spin "Testing auto-renew" certbot renew --dry-run; then echo "✅ Auto-renew works (Wings restarts after each renewal)."
  else echo "⚠️  Auto-renew dry-run failed, check: certbot renew --dry-run"; fi
  echo "Restarting Wings to load the certificate..."
  wings_restart_quiet && cert_link_test || note_issue "Wings did not serve the new certificate"
  echo "⚠️  In the Panel: node FQDN = $domain and 'Communicate Over SSL' = ON."
}

# Everything in one go: packages -> docker -> wings -> config -> certificate -> firewall -> Wings UP
full_setup() {
  local cfg=/etc/pterodactyl/config.yml ans
  SETUP_ISSUES=""
  big_loading "Full auto setup"
  echo "=========== FULL AUTO SETUP ==========="
  echo "[1/6] Packages (apt, auto-fix on error)..."
  run_spin "Updating package lists" apt-get update || {
    run_spin "Repairing packages" bash -c 'dpkg --configure -a; apt-get -f install -y'
    run_spin "Updating package lists" apt-get update; }
  apt_fix_install curl ca-certificates openssl certbot ufw tar zstd python3 nano || note_issue "some packages could not be installed"
  echo "[2/6] Docker..."
  docker_setup || note_issue "Docker is not working on this VPS type ($VIRT) - see the advice above"
  echo "[3/6] Wings binary + service..."
  ensure_wings_bin || note_issue "Wings binary download failed"
  ensure_wings_unit; systemctl daemon-reload 2>/dev/null
  [[ -x /usr/local/bin/wings ]] && echo "✅ Wings binary present."
  echo "[4/6] Wings config.yml..."
  if [[ -f "$cfg" ]] && grep -qE '^[[:space:]]*token:' "$cfg"; then
    echo "config.yml found with a token."
    read -r -p "Delete it and paste a NEW one from the Panel? (yes/no, Enter = no): " ans
    [[ "${ans,,}" == y* ]] && local_wings
  else
    echo "No usable config.yml -> opening it so you can paste the Panel config."
    local_wings
  fi
  echo "[5/6] Certificate..."
  read -r -p "Get a Let's Encrypt certificate now? (yes/no): " ans
  if [[ "${ans,,}" == y* ]]; then cert_auto; else echo "Skipped (menu c later)."; fi
  echo "[6/6] Firewall..."
  firewall_open_all
  echo ""
  echo "=========== SETUP SUMMARY ==========="
  if [[ -n "$SETUP_ISSUES" ]]; then echo "⚠️  Problems found:"; printf '%s' "$SETUP_ISSUES"; else echo "✅ No problems found."; fi
  echo "Starting Wings and showing logs..."
  wings_up
}

# Change the backup time (minutes) - works while auto backup is running, no need to turn it OFF/ON
change_interval() {
  local m="${1:-}" old="$INTERVAL" now
  echo "=========== Change backup time ==========="
  echo "Current interval: $(iv_txt)"
  if [[ "$m" =~ ^[0-9]+$ ]] && ((m >= 1 && m <= 10080)); then set_interval "$m"; else ask_interval || return 1; fi
  if ((INTERVAL == old)); then echo "The interval did not change."; return 0; fi
  now=$(date +%s)
  if auto_alive; then
    if [[ "$(state_get RUNNING)" == "1" ]]; then
      state_set RESCHED 1
      echo "A backup is running right now - it is NOT interrupted."
      echo "The new interval ($(iv_txt)) starts counting when this backup finishes."
    else
      state_set NEXT $((now + INTERVAL))
      echo "✅ Next backup at $(date -d "@$((now + INTERVAL))" '+%F %T'), then every $(iv_txt). Auto backup keeps running."
    fi
  else
    echo "Auto backup is OFF - the new interval is saved and used when you turn it ON (menu 1)."
  fi
}

# ---------------- NETWORK TEST + AUTO BACKUP HEALTH TEST ----------------
# Fills the BPATHS array with the same paths a real backup would archive
build_paths() {
  local p; BPATHS=()
  wings_check >/dev/null 2>&1
  for p in $BACKUP_PATHS "$DATA_DIR"; do
    [[ -e "$p" ]] || continue
    case " ${BPATHS[*]:-} " in *" $p "*) continue ;; esac
    if [[ "$p" == "$DATA_DIR" && "$DATA_DIR" == /var/lib/pterodactyl/* ]]; then continue; fi
    BPATHS+=("$p")
  done
}

# Measures the internet speed of this VPS and tells how long one backup upload will take
net_test() {
  local tmp res pid dl=0 ul=0 gf gfok=0 bytes est secs ratio=80 s1 s2 s3 s4 s5 s6 s7 sug lastsz
  echo "=========== Network test ==========="
  echo "Checking Gofile..."
  gf="$(curl -sS --max-time 10 -o /dev/null -w '%{time_connect}' https://api.gofile.io/ 2>/dev/null)" && gfok=1
  if ((gfok)); then
    gf="$(awk -v t="$gf" 'BEGIN{printf "%d", t*1000}')"; echo "  ✅ Gofile is reachable (connect time ${gf} ms)"
  else echo "  ❌ Gofile is NOT reachable from this VPS - uploads will fail until this is fixed."; fi
  tmp="$(mktemp)"; res="$(mktemp)"
  curl -sS --max-time 120 -o "$tmp" -w '%{speed_download}' "https://speed.cloudflare.com/__down?bytes=25000000" > "$res" 2>/dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" 25000000 "Download speed test (25 MB)" "file:$tmp"
  dl="$(cat "$res")"; dl="${dl%.*}"; [[ "$dl" =~ ^[0-9]+$ ]] || dl=0
  head -c 20000000 /dev/zero > "$tmp"
  curl -sS --max-time 180 -F "file=@$tmp" -o /dev/null -w '%{speed_upload}' "https://speed.cloudflare.com/__up" > "$res" 2>/dev/null 9>&- &
  pid=$!
  progress_monitor "$pid" 20000000 "Upload speed test (20 MB)" io
  ul="$(cat "$res")"; ul="${ul%.*}"; [[ "$ul" =~ ^[0-9]+$ ]] || ul=0
  rm -f "$tmp" "$res"
  hb s1 "$dl"; hb s2 "$ul"
  echo ""
  echo "  Download speed : $s1/s  (about $((dl * 8 / 1000000)) Mbit/s)"
  echo "  Upload speed   : $s2/s  (about $((ul * 8 / 1000000)) Mbit/s)   <- this decides how fast backups are uploaded"
  if ((ul == 0)); then
    echo "  ❌ The speed test could not finish (no internet, or the test server is blocked). Try again in a minute."; return 1
  fi
  build_paths
  if ((${#BPATHS[@]} == 0)); then echo "  ⚠️  No Wings files found, so the backup time cannot be estimated."; return 0; fi
  bytes="$(measure_size "${BPATHS[@]}")"
  est=$((bytes * ratio / 100)); secs=$((est / ul))
  hb s3 "$bytes"; hb s4 "$est"; ht s5 "$secs"
  echo ""
  echo "  Wings data to back up    : $s3"
  echo "  Archive size (estimated) : about $s4  (backups of game data usually shrink to ~80%)"
  echo "  Upload time (estimated)  : about $s5   (plus a few minutes to compress)"
  if ((secs + 300 > INTERVAL)); then
    sug=$(( (secs * 13 / 10 + 600 + 59) / 60 ))
    echo "  ⚠️  Your auto backup interval is $(iv_txt), but one backup needs about $s5 - backups would run back to back."
    echo "      Suggested interval: at least $sug minutes   ->   wingsbackup auto $sug"
  else
    echo "  ✅ Your interval ($(iv_txt)) is long enough for one backup to finish."
  fi
  lastsz="$(state_get LASTSIZE)"
  if [[ "$lastsz" =~ ^[0-9]+$ ]] && ((lastsz > 0 && dl > 0)); then
    hb s6 "$lastsz"; ht s7 $((lastsz / dl))
    echo "  📥 Downloading your last backup ($s6) for a restore would take about $s7 at this download speed."
  elif ((dl > 0)); then
    ht s7 $((est / dl)); echo "  📥 Downloading a backup for a restore would take about $s7 at this download speed."
  fi
}

# Downloads a backup from Gofile, tests the archive and shows what is inside. Nothing is restored.
verify_backup() {
  local link ans dir f code total avail t0 el size speed comp list rc files servers s1 s2 s3 s4 ok=1 summary
  echo "=========== Backup download + check test ==========="
  echo "This downloads a backup from Gofile and checks it. Nothing is restored - your live Wings data is NOT touched."
  link="$(state_get LASTLINK)"
  if [[ -n "$link" ]]; then
    read -r -p "Gofile link (Enter = your last backup: $link): " ans || return 1
    [[ -n "${ans//[[:space:]]/}" ]] && link="${ans//[[:space:]]/}"
  else
    read -r -p "Paste the Gofile link of a backup: " link || return 1
    link="${link//[[:space:]]/}"
  fi
  [[ -n "$link" ]] || { echo "No link, cancelled."; return 1; }
  dir="/root/wings-verify"; rm -rf "$dir"; mkdir -p "$dir"; f="$dir/backup.archive"
  command -v zstd >/dev/null 2>&1 || apt-get install -y zstd >/dev/null 2>&1 || true
  if [[ "$link" =~ gofile\.io/d/ ]]; then
    code="${link%/}"; code="${code##*/}"; total="$(gofile_total_size "$code")"
  else total=0; fi
  avail="$(df -B1 --output=avail /root 2>/dev/null | tail -1 | tr -d ' ')"; avail="${avail:-0}"
  if ((total > 0)); then
    hb s1 "$total"; hb s2 "$avail"
    echo "Backup size: $s1  |  free disk space: $s2"
    if ((avail < total + total / 10)); then echo "❌ Not enough free disk space to download this backup."; rm -rf "$dir"; return 1; fi
    read -r -p "Download it now? (yes/no): " ans || return 1
    [[ "${ans,,}" == y* ]] || { echo "Cancelled."; rm -rf "$dir"; return 1; }
  fi
  t0=$SECONDS
  if [[ "$link" =~ gofile\.io/d/ ]]; then gofile_download "$link" "$f"; else download_tracked "$link" "$f"; fi
  rc=$?
  if ((rc != 0)) || [[ ! -s "$f" ]]; then echo "❌ Download failed."; rm -rf "$dir"; return 1; fi
  el=$((SECONDS - t0)); ((el < 1)) && el=1
  size="$(stat -c%s "$f")"; speed=$((size / el))
  comp=(-I zstd); [[ "$(head -c2 "$f" | od -An -tx1 | tr -d ' ')" == "1f8b" ]] && comp=(-z)
  list="$dir/list.txt"
  exec 8<"$f"
  tar "${comp[@]}" -tf - <&8 > "$list" 2>> "$LOG_FILE" 9>&- &
  progress_monitor $! "$size" "Testing the archive (reading every file)" fd:8; rc=$?
  exec 8<&-
  echo ""
  hb s1 "$size"; ht s2 "$el"; hb s3 "$speed"
  echo "  📥 Downloaded $s1 in $s2 (average $s3/s)"
  if ((rc != 0)); then
    echo "  ❌ The archive is DAMAGED or incomplete - a restore from this backup would fail."
    ok=0; summary="❌ Backup check FAILED on \`$HOST\` - the archive is damaged or incomplete."
  else
    files="$(wc -l < "$list")"
    servers="$(awk -F/ '$4=="volumes" && $5!=""{s[$5]=1} END{n=0; for(k in s) n++; print n}' "$list")"
    echo "  ✅ Archive is complete and readable ($files files)"
    echo "  ✅ Server folders inside: $servers"
    if grep -qx 'etc/pterodactyl/config.yml' "$list"; then echo "  ✅ Wings config.yml is inside"; else echo "  ⚠️  Wings config.yml is NOT inside"; ok=0; fi
    if grep -qx 'usr/local/bin/wings' "$list"; then echo "  ✅ Wings binary is inside"; else echo "  ⚠️  Wings binary is NOT inside"; fi
    ht s4 "$el"
    echo "  ⏱️  A restore from this backup needs about $s4 for the download, plus the extract time."
    summary="🔍 Backup check OK on \`$HOST\` — $files files, $servers server folders. Downloaded $s1 in $s2 (avg $s3/s)."
    ((ok)) || summary="⚠️ Backup check on \`$HOST\`: archive readable, but config.yml is missing. Downloaded $s1 in $s2."
  fi
  discord_send "$summary" >/dev/null
  rm -rf "$dir"
  echo "  🗑️  The downloaded test file was deleted."
  ((ok))
}

BAD=0
chk() { case "$1" in ok) echo "  ✅ $2" ;; warn) echo "  ⚠️  $2" ;; *) echo "  ❌ $2"; BAD=$((BAD + 1)) ;; esac; }

# Checks that everything the auto backup needs is really working
health_test() {
  local nx last cnt now rc bytes need avail s1 s2 left probs
  BAD=0; now=$(date +%s)
  echo "=========== Auto backup health test ==========="
  if auto_alive; then chk ok "Auto backup is running in the background (every $(iv_txt))"
  else chk bad "Auto backup is NOT running - press 1 in the menu to turn it ON"; fi
  nx="$(state_get NEXT)"
  if ! auto_alive; then :
  elif [[ "$nx" =~ ^[0-9]+$ ]]; then
    left=$((nx - now))
    if ((left >= 0)); then ht s1 "$left"; chk ok "Next backup at $(date -d "@$nx" '+%F %T') (in $s1)"
    else chk warn "The timer time has passed - the next backup starts as soon as the running one ends"; fi
  else chk warn "No timer saved yet (it is created when auto backup is turned ON)"; fi
  last="$(state_get LAST)"; cnt="$(state_get COUNT)"
  if [[ "$last" =~ ^[0-9]+$ ]]; then ht s1 $((now - last)); chk ok "Last successful backup: $s1 ago (total successful: ${cnt:-0})"
  else chk warn "No successful backup yet"; fi
  if wings_check; then chk ok "Wings data found ($DATA_DIR)"; else chk bad "Wings data NOT found ($DATA_DIR)"; fi
  if [[ -n "$DISCORD_WEBHOOK_URL" ]]; then
    if webhook_probe "$DISCORD_WEBHOOK_URL"; then chk ok "Discord webhook works (a test message was sent to your channel)"
    else chk bad "Discord webhook FAILED (HTTP $WH_CODE) - fix it with w"; fi
  else chk bad "Discord webhook is not set - set it with w"; fi
  if [[ -n "$GOFILE_TOKEN" ]]; then
    gofile_probe "$GOFILE_TOKEN"; rc=$?
    if ((rc == 0)); then chk ok "Gofile API token is valid (account $GF_ID)"
    elif ((rc == 2)); then chk bad "Cannot reach Gofile from this VPS"
    else chk bad "Gofile rejected the API token - fix it with g"; fi
  else chk bad "Gofile API token is not set - set it with g"; fi
  build_paths
  if ((${#BPATHS[@]} > 0)); then
    bytes="$(measure_size "${BPATHS[@]}")"; need=$((bytes * 80 / 100))
    avail="$(df -B1 --output=avail "$BACKUP_DIR" 2>/dev/null | tail -1 | tr -d ' ')"; avail="${avail:-0}"
    hb s1 "$avail"; hb s2 "$need"
    if ((avail > need)); then chk ok "Free disk space for the archive: $s1 (needed about $s2)"
    else chk bad "Not enough free disk space for the archive: $s1 free, about $s2 needed"; fi
  fi
  if compgen -G "$BACKUP_DIR/*-wings-*.tar.*" >/dev/null; then chk warn "A leftover archive is in $BACKUP_DIR (from a failed upload; it is deleted before the next backup)"; fi
  probs="$(tail -n 300 "$LOG_FILE" 2>/dev/null | grep -iE 'failed|error' | tail -n 3)"
  if [[ -n "$probs" ]]; then chk warn "Recent problems in the log:"; echo "$probs" | sed 's/^/        /'; fi
  echo ""
  if ((BAD == 0)); then echo "  ✅ Everything needed for auto backup is working."
  else echo "  ❌ $BAD problem(s) found - fix the ❌ lines above."; fi
}

# ---------------- MENU ----------------
# Clears the whole screen (and the scrollback) so the menu always opens fresh at the top
clear_screen() { [[ -t 1 ]] && printf '\033[2J\033[3J\033[H'; return 0; }
# After an option finishes: wait for Enter, then the screen is cleared and the menu comes back once
pause() { [[ -t 0 ]] && read -r -p $'\nPress Enter to go back to the menu... ' _; return 0; }

menu() {
  local nx
  while true; do
    clear_screen
    echo ""
    echo "=========================================="
    echo "   Wings Backup & Setup Tool  ($HOST)"
    echo "   $BRAND"
    echo "=========================================="
    if auto_alive; then
      echo "   Auto backup now: ON ✅  (every $(iv_txt))"
      nx="$(state_get NEXT)"
      [[ "$nx" =~ ^[0-9]+$ ]] && echo "   Next backup at: $(date -d "@$nx" '+%F %T')"
    else echo "   Auto backup now: OFF ❌"; fi
    echo "------------------------------------------"
    echo "  1) Auto backup ON      (choose the minutes yourself, runs in the background)"
    echo "  2) Restore from backup (enter a Gofile link)"
    echo "  3) Auto backup OFF"
    echo "  4) Wings UP            (start + live logs)"
    echo "  5) Wings certificate   (check / remove / connect new)"
    echo "  6) Local Wings         (delete config.yml -> new one in nano)"
    echo "  7) Show status"
    echo "  8) Show logs          (Ctrl+C to stop)"
    echo "  9) Run a test backup now"
    echo "  a) FULL AUTO SETUP     (docker + wings + certificate + firewall)"
    echo "  c) Auto certificate    (Let's Encrypt for Wings)"
    echo "  f) Firewall            (enable + open all ports TCP/UDP)"
    echo "  d) VPS type + Docker   (KVM / LXC / OpenVZ / Docker - is Docker working?)"
    echo "  i) Change backup time  (minutes - works while auto backup is running)"
    echo "  n) Network test        (VPS speed + how long a backup upload takes)"
    echo "  t) Auto backup test    (is everything working?)"
    echo "  v) Backup download test (download a backup + check it, nothing is restored)"
    echo "  w) Discord webhook     (change / verify)"
    echo "  g) Gofile API token    (change / verify)"
    echo "  0) Exit"
    echo "------------------------------------------"
    read -r -p "Choose: " c || exit 0
    case "$c" in [2-8]|c|C|f|F|w|W|g|G|n|N|t|T|v|V|i|I|d|D) loading "Running option $c" ;; esac
    case "$c" in
      1) ensure_credentials || { pause; continue; }; ask_interval || exit 0; start_auto nofollow; pause ;;
      2) read -r -p "Enter a Gofile link or direct URL: " l || exit 0
         if [[ -n "$l" ]]; then restore_wings "$l"; else echo "No link given, back to the menu."; fi; pause ;;
      3) stop_auto; pause ;;
      4) wings_up; pause ;;
      5) cert_menu ;;
      6) local_wings; pause ;;
      7) status_auto; pause ;;
      8) trap ':' INT; tail -n 40 -f "$LOG_FILE"; trap - INT; echo; pause ;;
      9) ensure_credentials || { pause; continue; }; run_backup; pause ;;
      a|A) full_setup; pause ;;
      c|C) cert_auto; pause ;;
      f|F) firewall_open_all; pause ;;
      d|D) vps_check; pause ;;
      i|I) change_interval; pause ;;
      n|N) net_test; pause ;;
      t|T) health_test; pause ;;
      v|V) verify_backup; pause ;;
      w|W) webhook_setup; pause ;;
      g|G) gofile_setup; pause ;;
      0) exit 0 ;;
      *) echo "Wrong choice. Use 0-9, a, c, d, f, i, n, t, v, w or g."; sleep 1 ;;
    esac
  done
}

case "${1:-}" in
  "")      menu ;;
  auto)    ensure_credentials || exit 1
           if [[ "${2:-}" =~ ^[0-9]+$ ]] && (( ${2} >= 1 )); then set_interval "$2"
           elif [[ -t 0 ]]; then ask_interval || exit 0; fi
           start_auto ;;
  auto-bg) ensure_credentials || exit 1; start_auto nofollow ;;
  stop)    stop_auto ;;
  status)  status_auto ;;
  logs)    tail -n 40 -f "$LOG_FILE" ;;
  test)    ensure_credentials || exit 1; wings_check >/dev/null 2>&1; run_backup ;;
  restore) restore_wings "${2:-}" ;;
  wings-up) wings_up ;;
  setup)   full_setup ;;
  cert-auto) cert_auto ;;
  firewall) firewall_open_all ;;
  interval) change_interval "${2:-}" ;;
  virt)    vps_check ;;
  net-test) net_test ;;
  health)  health_test ;;
  verify)  verify_backup ;;
  webhook) webhook_setup ;;
  gofile)  gofile_setup ;;
  cert)    cert_menu ;;
  cert-check) cert_check ;;
  report)  issue_report ;;
  local)   local_wings ;;
  loop)    loop ;;
  *) echo "Usage: wingsbackup [setup|auto [minutes]|stop|status|logs|test|restore <link>|wings-up|cert|cert-auto|cert-check|firewall|virt|interval [minutes]|net-test|health|verify|webhook|gofile|local|report]"; exit 1 ;;
esac
EOF_TOOL
if chmod 755 /usr/local/bin/wings-backup.sh.new && bash -n /usr/local/bin/wings-backup.sh.new \
   && mv -f /usr/local/bin/wings-backup.sh.new /usr/local/bin/wings-backup.sh \
   && ln -sf /usr/local/bin/wings-backup.sh /usr/local/bin/wingsbackup; then
  echo "Installed. (To open the menu again run: wingsbackup)"
  if [ "$WAS_ON" = 1 ]; then
    if [ "$BUSY" = 1 ]; then
      echo "Auto backup is ON ✅ and a backup is running right now - it was left untouched (the new version is used from the next restart)."
    elif command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ] && systemctl is-active --quiet wings-autobackup 2>/dev/null; then
      systemctl restart wings-autobackup >/dev/null 2>&1 && echo "Auto backup is ON ✅ - restarted with the new version, the saved timer continues."
    else
      echo "Auto backup is ON ✅ - left running (the new version is used from the next restart)."
    fi
  else echo "Auto backup is OFF. Press 1 in the menu to turn it ON."; fi
  echo "The Discord webhook and the Gofile token are asked when you press 1 (Auto backup ON)."
  echo "Tip: press 'a' in the menu for FULL AUTO SETUP (docker + wings + certificate + firewall)."
  if ( : </dev/tty ) 2>/dev/null; then
    wingsbackup </dev/tty
  else
    echo "No terminal found. Open the menu with: wingsbackup"
  fi
else
  rm -f /usr/local/bin/wings-backup.sh.new
  echo "Install FAILED. Run as root: sudo bash wings-backup-install.sh"
fi
