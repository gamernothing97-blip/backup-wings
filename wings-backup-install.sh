# ===== First detect whether auto backup is already running; if it is, stop it completely =====
# (we do not rely on the old version's stop, so this has its own reliable kill)
BRAND="Created by lord_diablo"
# Short loading animation with the author tag (about 5 seconds; one plain line when there is no terminal)
loading() {
  local msg="${1:-Loading}" i frames='|/-\'
  if [[ ! -t 1 ]]; then echo "$msg ...  [$BRAND]"; return 0; fi
  for ((i = 0; i < 25; i++)); do printf '\r  %s  %s  -  %s ' "${frames:i%4:1}" "$msg" "$BRAND"; sleep 0.2; done
  printf '\r\033[K'; echo "  $msg - $BRAND"
}
loading "Starting Wings Backup installer"
WAS_ON=0
LOOP_RE='^(/usr/bin/)?bash /usr/local/bin/wings-backup\.sh loop$'
tree_pids() { local c; echo "$1"; for c in $(pgrep -P "$1" 2>/dev/null); do tree_pids "$c"; done; }
if command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; then
  { systemctl is-active --quiet wings-autobackup || systemctl is-enabled --quiet wings-autobackup; } 2>/dev/null && WAS_ON=1
  systemctl disable --now wings-autobackup >/dev/null 2>&1 || true
fi
OLD_PIDS="$( { [ -f /run/wings-backup.pid ] && cat /run/wings-backup.pid; pgrep -f "$LOOP_RE"; } 2>/dev/null | sort -u )"
ALL=""
for p in $OLD_PIDS; do
  kill -0 "$p" 2>/dev/null || continue
  WAS_ON=1; ALL="$ALL $(tree_pids "$p" | tr '\n' ' ')"
done
if [ -n "$ALL" ]; then
  echo "Auto backup was already running -> stopping it..."
  kill -TERM $ALL 2>/dev/null
  for i in 1 2 3 4 5; do sleep 1; kill -0 $ALL 2>/dev/null || break; done
  kill -KILL $ALL 2>/dev/null
fi
rm -f /run/wings-backup.pid /run/wings-backup.loop.lock /etc/wings-backup.conf
sed -i '/^NEXT=/d;/^RUNNING=/d' /var/lib/wings-backup.state 2>/dev/null || true   # clear the timer: pressing ON later starts a fresh timer
[ "$WAS_ON" = 1 ] && echo "Old auto backup stopped." || echo "Auto backup was not running."
for c in curl python3 zstd; do command -v "$c" >/dev/null 2>&1 || { apt-get update && apt-get install -y "$c"; }; done

cat > /usr/local/bin/wings-backup.sh.new <<'EOF'
#!/usr/bin/env bash
set -uo pipefail

# ====== SETTINGS ======
# The Discord webhook and the Gofile API token are asked for when you run the installer.
# Channel Settings -> Integrations -> Webhooks -> New Webhook -> Copy Webhook URL
DISCORD_WEBHOOK_URL=""   # asked when you run the installer (saved: /etc/wings-backup.webhook)
# If the channel is a thread/forum post, put its ID here, otherwise leave it empty
DISCORD_THREAD_ID=""
GOFILE_TOKEN=""   # asked when you run the installer (saved: /etc/wings-backup.gofile)
INTERVAL="${WB_INTERVAL:-}"                 # empty = the value chosen in the menu (saved) or the default 15 min
GOFILE_UPLOAD_URL="${WB_GOFILE_UPLOAD_URL:-https://upload.gofile.io/uploadfile}"
BACKUP_DIR="/var/backups/wings-backup"     # only archive files are created here
BACKUP_PATHS="/etc/pterodactyl /var/lib/pterodactyl /usr/local/bin/wings /etc/systemd/system/wings.service"
# ================================================
BRAND="Created by lord_diablo"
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

# Short loading animation with the author tag (about 5 seconds; one plain line when there is no terminal)
loading() {
  local msg="${1:-Loading}" i frames='|/-\'
  if [[ ! -t 1 ]]; then echo "$msg ...  [$BRAND]"; return 0; fi
  for ((i = 0; i < 25; i++)); do printf '\r  %s  %s  -  %s ' "${frames:i%4:1}" "$msg" "$BRAND"; sleep 0.2; done
  printf '\r\033[K'; echo "  $msg - $BRAND"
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

# Gofile upload: 3 tries, progress % in the log, the real error in the log
upload_gofile() {
  local f="$1" resp link n tmp prog watcher
  if [[ -z "$GOFILE_TOKEN" ]]; then log "Gofile API token is not set (run: wingsbackup gofile)"; return 1; fi
  tmp="$(mktemp)"; prog="$(mktemp)"
  for n in 1 2 3; do
    : > "$prog"; : > "$tmp"
    (
      local p
      while sleep 10; do
        p="$(tr '\r' '\n' < "$prog" 2>/dev/null | grep -o '[0-9]\{1,3\}\.[0-9]%' | tail -1)"
        [[ -n "$p" ]] && log "Gofile upload progress: $p"
      done
    ) >/dev/null 9>&- &
    watcher=$!
    curl -S -# --connect-timeout 30 --speed-limit 1024 --speed-time 300 \
      -H "Authorization: Bearer $GOFILE_TOKEN" \
      -F "file=@$f" -o "$tmp" "$GOFILE_UPLOAD_URL" 2> "$prog"
    kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
    resp="$(cat "$tmp")"
    link=$(printf '%s' "$resp" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("status")=="ok"; print(d["data"]["downloadPage"])' 2>/dev/null)
    if [[ -n "$link" ]]; then rm -f "$tmp" "$prog"; echo "$link"; return 0; fi
    log "Gofile upload try $n failed: ${resp:0:200} $(tr '\r' '\n' < "$prog" | tail -c 200)"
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
run_backup() {
  exec 9>"$LOCK_FILE"
  flock -n 9 || { log "A backup is already running, skipping"; return 2; }

  local ts out ext paths=() p rc size link comp zwatch cnt
  ts="$(date -u +%Y%m%d-%H%M%S)"
  cnt="$(state_get COUNT)"; cnt=$(( ${cnt:-0} + 1 ))   # the number of this backup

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
  log "Creating archive (compressing Wings files)..."
  ( while sleep 15; do log "Creating archive... size so far $(du -h "$out" 2>/dev/null | awk '{print $1}')"; done ) >/dev/null 9>&- &
  zwatch=$!

  tar "${comp[@]}" -cpf "$out" \
    --exclude="/var/lib/pterodactyl/backups" \
    --exclude="/var/lib/pterodactyl/archives" \
    --exclude="$BACKUP_DIR" \
    "${paths[@]}" >> "$LOG_FILE" 2>&1
  rc=$?
  kill "$zwatch" 2>/dev/null; wait "$zwatch" 2>/dev/null
  if ((rc > 1)) || [[ ! -s "$out" ]]; then
    log "tar FAILED (rc=$rc)"; discord_send "❌ Wings backup failed on \`$HOST\` ($ts) — tar error, see log: $LOG_FILE"
    rm -f -- "$out"; flock -u 9; return 1
  fi
  size="$(du -h "$out" | awk '{print $1}')"
  log "Archive ready: $out ($size). Starting Gofile upload..."

  if link="$(upload_gofile "$out")"; then
    log "Uploaded: $link"
    state_set COUNT "$cnt"; state_set LAST "$(date +%s)"
    rm -f -- "$out"      # only the archive we created is deleted, never the Wings data
    log "Local archive deleted (Wings data is safe)"
    discord_send "✅ **Wings backup #$cnt ready** — \`$HOST\`
**Size:** $size  |  **Time (UTC):** $ts
**Gofile link:** $link
🗑️ Archive deleted from the VPS (Wings data is safe)."
  else
    log "Upload failed - archive kept: $out"
    discord_send "❌ Gofile upload failed on \`$HOST\` ($ts, $size). Archive is kept on the VPS: \`$out\` (it is deleted before the next backup). Log: $LOG_FILE"
  fi

  flock -u 9
  log "=== Backup #$cnt end ==="
  [[ -n "$link" ]]
}

loop() {
  exec 7>"/run/wings-backup.loop.lock"
  flock -w 20 7 || { log "Auto backup loop is already running, closing the new one"; exit 0; }
  echo $$ > "$PID_FILE"
  trap 'rm -f "$PID_FILE"; exit 0' TERM INT
  local next now saved running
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
    now=$(date +%s)
    ((next > now)) && { log "Next backup at $(date -d "@$next" '+%T')"; sleep $((next - now)) 7>&- & wait $!; }
    next=$((next + INTERVAL))
    state_set NEXT "$next"; state_set RUNNING 1
    run_backup || log "This backup did not complete, will try again next time (auto backup is still ON)"
    state_set RUNNING 0
    now=$(date +%s); ((next < now)) && next=$now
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
  [[ "${1:-}" == "keep" ]] || { state_del NEXT; state_del RUNNING; }   # real OFF: timer reset; use keep if the timer must resume on restart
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
    if ! python3 -m venv --clear "$GF_DIR/venv" >> "$LOG_FILE" 2>&1; then
      { apt-get update && apt-get install -y python3-venv; } >> "$LOG_FILE" 2>&1
      python3 -m venv --clear "$GF_DIR/venv" >> "$LOG_FILE" 2>&1 || return 1
    fi
    "$GF_DIR/venv/bin/pip" install -q requests >> "$LOG_FILE" 2>&1 || return 1
  fi
  if [[ ! -s "$GF_DIR/gofile-downloader.py" ]]; then
    curl -fsSL -o "$GF_DIR/gofile-downloader.py" "https://raw.githubusercontent.com/ltsdw/gofile-downloader/$GF_COMMIT/gofile-downloader.py" \
      || { rm -f "$GF_DIR/gofile-downloader.py"; return 1; }
  fi
}

# $1 = gofile link, $2 = where to put the archive
gofile_download() {
  local code="${1%/}" dir found
  code="${code##*/}"; dir="$(dirname "$2")/gofile"
  setup_downloader || { echo "Downloader setup failed (log: $LOG_FILE)"; return 1; }
  mkdir -p "$dir"
  GF_DOWNLOAD_DIR="$dir" "$GF_DIR/venv/bin/python" "$GF_DIR/gofile-downloader.py" "https://gofile.io/d/$code"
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

restore_wings() {
  local src="$1" tmp="/root/wings-restore" f url tok res code alt ans port
  mkdir -p "$tmp"; f="$tmp/wings-backup.archive"; rm -f "$f"

  if [[ -f "$src" ]]; then
    cp -f "$src" "$f"
  elif [[ "$src" =~ ^https?:// && ! "$src" =~ gofile\.io/d/ ]]; then
    curl -fL -A "Mozilla/5.0" --progress-bar -o "$f" "$src" || { echo "Download failed."; rm -f "$f"; return 1; }
  else
    echo "[1/7] Setting up download from the Gofile link..."
    echo "[2/7] Downloading the latest backup..."
    if ! gofile_download "$src" "$f"; then
      echo "Download from Gofile failed."
      read -r -p "Enter a direct .tar.zst/.tar.gz URL or a local file path (empty = cancel): " alt
      [[ -z "$alt" ]] && return 1
      if [[ -f "$alt" ]]; then cp -f "$alt" "$f"; else curl -fL -A "Mozilla/5.0" --progress-bar -o "$f" "$alt" || { rm -f "$f"; return 1; }; fi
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
  local comp=(-I zstd) total pw xrc
  [[ "$(head -c2 "$f" | od -An -tx1 | tr -d ' ')" == "1f8b" ]] && comp=(-z)
  total="$(stat -c%s "$f")"
  exec 8<"$f"
  ( while sleep 1; do pos="$(awk '/^pos:/{print $2}' /proc/$$/fdinfo/8)"; printf '\rExtract: %s%%' $((pos * 100 / total)); done ) &
  pw=$!
  tar "${comp[@]}" -xpf - -C / <&8; xrc=$?
  kill "$pw" 2>/dev/null; wait "$pw" 2>/dev/null; exec 8<&-
  ((xrc == 0)) || { echo ""; echo "Extract failed."; flock -u 9; return 1; }
  printf '\rExtract: 100%%\n'
  rm -f "$f"; rmdir "$tmp" 2>/dev/null
  echo "Archive file deleted (Wings files are in place)."

  flock -u 9
  echo "[5/7] Docker check..."
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found, installing..."
    curl -fsSL https://get.docker.com | sh >> "$LOG_FILE" 2>&1 || { echo "Docker install failed (log: $LOG_FILE)"; return 1; }
  fi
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
    y|yes) ask_interval || true; start_auto ;;
    *) echo "OK, auto backup not started. Later: wingsbackup auto" ;;
  esac
}

# ---------------- WINGS UP / CERTIFICATE / LOCAL ----------------
ensure_wings_bin() {
  [[ -x /usr/local/bin/wings ]] && return 0
  local arch; [[ "$(uname -m)" == "x86_64" ]] && arch="amd64" || arch="arm64"
  echo "Wings binary not found, downloading..."
  curl -fL -o /usr/local/bin/wings "https://github.com/pterodactyl/wings/releases/latest/download/wings_linux_$arch" || { echo "Wings download failed"; rm -f /usr/local/bin/wings; return 1; }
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
LimitNOFILE=4096
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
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
  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found, installing..."
    curl -fsSL https://get.docker.com | sh >> "$LOG_FILE" 2>&1 || { echo "❌ Docker install faileded (log: $LOG_FILE)"; return 1; }
  fi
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
        else echo "⚠️  Certificate expires within 7 days - replace it (Remove this, then Connect new)."; fi
      else echo "❌ Certificate has EXPIRED - remove it and connect a new one."; fi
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
  echo "This will PERMANENTLY REMOVE the certificate connected to Wings:"
  echo "  - delete file: $oc"
  [[ -n "$ok" ]] && echo "  - delete file: $ok"
  echo "  - any other .pem/.crt/.key files inside $CERT_DIR are deleted too"
  echo "  - Wings config: api.ssl.enabled -> false (a copy of config.yml is saved first)"
  read -r -p "Type 'yes' to delete permanently: " ans
  [[ "$ans" == "yes" ]] || { echo "Cancelled. Nothing was deleted."; return 1; }
  mkdir -p "$bak"; chmod 700 "$bak"; cp -p "$cfg" "$bak/config.yml"
  echo "Config copy saved: $bak/config.yml"
  echo "Deleting certificate files..."
  for try in 1 2 3; do
    cert_wipe "$oc" "$ok"; left=0
    [[ -e "$oc" || -L "$oc" ]] && left=1
    [[ -n "$ok" && ( -e "$ok" || -L "$ok" ) ]] && left=1
    ((left == 0)) && break
    echo "Check: files are still there (try $try/3) -> deleting again..."
  done
  echo "Verifying that it is really gone..."
  if ((left)); then
    echo "❌ Could not delete the files (permissions or immutable flag? try: chattr -i). config.yml was NOT changed - fix it and try again."
    return 1
  fi
  echo "✅ Deleted: $oc"; [[ -n "$ok" ]] && echo "✅ Deleted: $ok"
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
  echo "✅ Certificate removed permanently. Going back..."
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
  echo "  0) Cancel"
  read -r -p "Choose a number: " m || return 1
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
  echo "   A self-signed certificate is not trusted by the Panel by default (use a domain + Let's Encrypt if verify fails)."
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
      echo "  0) Back"
      read -r -p "Choose a number: " c2 || return 0
      case "$c2" in
        1) cert_remove ;;
        2) cert_check ;;
        0) return 0 ;;
        *) echo "Wrong number, choose 0-2." ;;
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
        *) echo "Wrong number, choose 0-1." ;;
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

# ---------------- MENU ----------------
menu() {
  while true; do
    echo ""
    echo "=========================================="
    echo "   Wings Backup Tool  ($HOST)"
    echo "   $BRAND"
    echo "=========================================="
    if auto_alive; then echo "   Auto backup now: ON ✅"; else echo "   Auto backup now: OFF ❌"; fi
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
    echo "  w) Discord webhook     (change / verify)"
    echo "  g) Gofile API token    (change / verify)"
    echo "  0) Exit"
    echo "------------------------------------------"
    read -r -p "Choose a number: " c || exit 0
    case "$c" in [1-9]|w|W|g|G) loading "Running option $c" ;; esac
    case "$c" in
      1) ask_interval || exit 0; start_auto nofollow ;;
      2) read -r -p "Enter a Gofile link or direct URL: " l || exit 0
         if [[ -n "$l" ]]; then restore_wings "$l"; else echo "No link given, back to the menu."; fi ;;
      3) stop_auto ;;
      4) wings_up ;;
      5) cert_menu ;;
      6) local_wings ;;
      7) status_auto ;;
      8) tail -n 40 -f "$LOG_FILE" ;;
      9) run_backup ;;
      w|W) webhook_setup ;;
      g|G) gofile_setup ;;
      0) exit 0 ;;
      *) echo "Galat number, 0-9, w or g." ;;
    esac
  done
}

case "${1:-}" in
  "")      menu ;;
  auto)    if [[ "${2:-}" =~ ^[0-9]+$ ]] && (( ${2} >= 1 )); then set_interval "$2"
           elif [[ -t 0 ]]; then ask_interval || exit 0; fi
           start_auto ;;
  auto-bg) start_auto nofollow ;;
  stop)    stop_auto ;;
  status)  status_auto ;;
  logs)    tail -n 40 -f "$LOG_FILE" ;;
  test)    wings_check >/dev/null 2>&1; run_backup ;;
  restore) restore_wings "${2:-}" ;;
  wings-up) wings_up ;;
  webhook) webhook_setup ;;
  gofile)  gofile_setup ;;
  cert)    cert_menu ;;
  cert-check) cert_check ;;
  report)  issue_report ;;
  local)   local_wings ;;
  loop)    loop ;;
  *) echo "Usage: wingsbackup [webhook|gofile|auto [minutes]|stop|status|logs|test|restore <link>|wings-up|cert|cert-check|local|report]"; exit 1 ;;
esac
EOF
if chmod 755 /usr/local/bin/wings-backup.sh.new && bash -n /usr/local/bin/wings-backup.sh.new \
   && mv -f /usr/local/bin/wings-backup.sh.new /usr/local/bin/wings-backup.sh \
   && ln -sf /usr/local/bin/wings-backup.sh /usr/local/bin/wingsbackup; then
  echo "Installed. (To open the menu again run: wingsbackup)"
  if [ "$WAS_ON" = 1 ]; then echo "Auto backup was ON before -> it is now OFF. Press 1 in the menu when you want to turn it ON."
  else echo "Auto backup is OFF. Press 1 in the menu to turn it ON."; fi
  if ( : </dev/tty ) 2>/dev/null; then
    if ! wingsbackup webhook </dev/tty; then echo "Webhook not verified. Run again: wingsbackup webhook"
    elif ! wingsbackup gofile </dev/tty; then echo "Gofile token not verified. Run again: wingsbackup gofile"
    else wingsbackup </dev/tty; fi
  else
    echo "No terminal found. First register: wingsbackup webhook, then: wingsbackup gofile, then open the menu: wingsbackup"
  fi
else
  rm -f /usr/local/bin/wings-backup.sh.new
  echo "Install FAILED. Run as root: sudo bash wings-backup-install.sh"
fi
