<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&color=0:0f0c29,50:302b63,100:b31217&height=170&section=header&text=Wings%20Backup%20Tool&fontSize=48&fontColor=ffffff&animation=fadeIn&fontAlignY=36&desc=Backup%20%C2%B7%20Restore%20%C2%B7%20Wings%20Control%20%C2%B7%20Certificate%20Manager&descSize=16&descAlignY=58" alt="Wings Backup Tool" width="100%" />

<br/>

<img src="lord_diablo.gif" alt="lord_diablo" width="760" />

<!-- Fallback (works without uploading any file): delete the img line above and remove the comment markers around the line below.
<img src="https://readme-typing-svg.demolab.com?font=JetBrains+Mono&weight=500&size=52&duration=3500&pause=100000&repeat=false&color=3CF0C8&background=06131A&center=true&vCenter=true&width=760&height=120&lines=CREATED+BY+LORD_DIABLO" alt="Created by lord_diablo" />
-->


<br/><br/>

<a href="https://discord.com/users/1448685263193903337">
  <img src="https://img.shields.io/badge/Discord-lord__diablo-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Discord - lord_diablo" />
</a>
<a href="https://github.com/gamernothing97-blip/backup-wings">
  <img src="https://img.shields.io/badge/GitHub-backup--wings-181717?style=for-the-badge&logo=github&logoColor=white" alt="GitHub" />
</a>
<img src="https://img.shields.io/badge/Runs%20as-root-b31217?style=for-the-badge&logo=linux&logoColor=white" alt="Root" />
<img src="https://img.shields.io/badge/Made%20for-Pterodactyl%20Wings-0a3d91?style=for-the-badge" alt="Pterodactyl Wings" />

<br/>

<img src="https://img.shields.io/badge/Shell-Bash-4EAA25?style=flat-square&logo=gnubash&logoColor=white" alt="Bash" />
<img src="https://img.shields.io/badge/Platform-Linux%20VPS-FCC624?style=flat-square&logo=linux&logoColor=black" alt="Linux" />
<img src="https://img.shields.io/badge/Storage-Gofile-00B4D8?style=flat-square" alt="Gofile" />
<img src="https://img.shields.io/badge/Alerts-Discord%20Webhook-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord Webhook" />
<img src="https://img.shields.io/badge/Status-Active-success?style=flat-square" alt="Status" />
<a href="https://github.com/gamernothing97-blip/backup-wings/stargazers">
  <img src="https://img.shields.io/github/stars/gamernothing97-blip/backup-wings?style=flat-square&logo=github" alt="Stars" />
</a>
<a href="https://github.com/gamernothing97-blip/backup-wings/issues">
  <img src="https://img.shields.io/github/issues/gamernothing97-blip/backup-wings?style=flat-square" alt="Issues" />
</a>

</div>

<br/>

# Wings Backup Tool

**Created by lord_diablo**

A one-file tool for a Pterodactyl Wings VPS. It backs up the Wings data to Gofile, reports to Discord, restores a backup, and manages the Wings service and its SSL certificate from one simple menu.

---

## Features

### Setup (first run)
- Short loading screen with the author tag while the installer starts.
- Asks for your **Discord webhook**, sends a test message to verify it, retries twice by itself, and asks again if it is wrong. Nothing continues until it is verified.
- Asks for your **Gofile API token** with step-by-step instructions on where to find it, verifies it, retries twice by itself, and asks again if it is wrong.
- Webhook and token are saved privately (root only). No secrets are stored inside the script.
- Installing never starts auto backup by itself. You turn it on when you want.

### Auto backup
- Turn ON from the menu and choose the minutes between backups (1 to 10080). Turn OFF any time.
- Runs in the background and survives a reboot.
- Timer is remembered, so an interrupted backup resumes instead of being lost.
- Compresses Wings config, service and server data (skips Pterodactyl's own backup and archive folders).
- Uploads to Gofile with live progress in the log, three tries, then reports the link.
- Deletes the local archive after a successful upload. Wings data is never deleted.
- Sends a Discord message for every backup (success, failure, link, size, backup number).
- Status screen with next backup time and number of successful backups.

### Restore
- Restore from a Gofile link, a direct URL or a local file.
- Checks that the file is a real backup, shows what will be overwritten, and asks for confirmation.
- Saves a safety copy of the old config, extracts with a progress percentage, installs Docker and the Wings binary and service if they are missing, starts Wings and tests it.
- Offers to start auto backup when the restore is finished.

### Wings control
- **Wings UP:** starts Wings and shows live logs, then checks the API port answers (http or https as configured).
- **Local Wings:** replaces `config.yml` with a fresh one in nano (the old one is copied first).
- **Problem report:** collects versions, ports, certificate check and recent errors into one file with the token hidden.

### Certificate manager
- Shows whether a certificate is connected to Wings, with its name, IP/domain and expiry.
- **Connected:** remove it permanently (confirmation first), then the tool checks that the files are really gone, updates the config, restarts Wings and checks that the port no longer serves a certificate.
- **Not connected:** shows "No connection" and offers only "Connect new certificate" (self-signed or pasted certificate and key).
- Refuses a key that does not match the certificate, and changes nothing in that case.
- After connecting, can restart Wings and prove that Wings serves exactly the new certificate.
- **Verify:** certificate validity, 7-day expiry warning, key match, live certificate on the port, and the Panel's TLS.

### Safety
- Only one backup runs at a time (lock).
- Failed or incomplete archives are cleaned up automatically.
- Destructive actions (delete certificate, overwrite on restore, replace config) always ask for `yes`.
- Config is copied before every risky change.

### Look and feel
- Small loading animation with "Created by lord_diablo" when you choose a menu option.

---

## Menu

| Key | Action |
|---|---|
| 1 | Auto backup ON (choose minutes) |
| 2 | Restore from backup (Gofile link) |
| 3 | Auto backup OFF |
| 4 | Wings UP (start + live logs) |
| 5 | Wings certificate (check / remove / connect new) |
| 6 | Local Wings (new config.yml) |
| 7 | Show status |
| 8 | Show logs |
| 9 | Run a test backup now |
| w | Discord webhook (change / verify) |
| g | Gofile API token (change / verify) |
| 0 | Exit |

---

## Quick start

1. Clone the repository:
   ```bash
   nano wings-backup-install.sh
   ```
2. Copy:
   - **Copy all code of wings-backup-install.sh file then do ctrl + O then enter , then ctrl + X**
3. Run it as root:
   ```bash
   sudo bash wings-backup-install.sh
   ```
4. Get your credentials ready:
   - **Discord webhook:** open your Discord server, go to *Channel Settings → Integrations → Webhooks → New Webhook*, then copy the webhook URL and save it.
   - **Gofile API token:** log in at [gofile.io](https://gofile.io/) and copy your token from your profile page.
5. Enter and verify the Discord webhook, then the Gofile API token.
6. In the menu press `1` to start auto backup.
7. Open the menu any time with:
   ```bash
   wingsbackup
   ```

---

## Contact

<div align="center">

Questions, bugs or ideas? Find me on Discord.

<a href="https://discord.com/users/1448685263193903337">
  <img src="https://img.shields.io/badge/Message%20me%20on%20Discord-lord__diablo-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Discord - lord_diablo" />
</a>
<a href="https://github.com/gamernothing97-blip/backup-wings/issues">
  <img src="https://img.shields.io/badge/Report%20an%20Issue-GitHub-181717?style=for-the-badge&logo=github&logoColor=white" alt="Report an issue" />
</a>

<br/><br/>

<img src="https://capsule-render.vercel.app/api?type=waving&color=0:b31217,50:302b63,100:0f0c29&height=100&section=footer" alt="" width="100%" />

</div>
