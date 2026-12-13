<div align="center">

<img src="https://capsule-render.vercel.app/api?type=waving&color=0:0f0c29,50:302b63,100:b31217&height=170&section=header&text=Wings%20Backup%20Tool&fontSize=48&fontColor=ffffff&animation=fadeIn&fontAlignY=36&desc=Backup%20%C2%B7%20Restore%20%C2%B7%20Wings%20Control%20%C2%B7%20Certificate%20Manager&descSize=16&descAlignY=58" alt="Wings Backup Tool" width="100%" />

<br/>

<img src="lord_diablo.gif" alt="lord_diablo" width="760" />

<!-- Fallback (works without uploading any file): delete the img line above and remove the comment markers around the line below.
<img src="https://readme-typing-svg.demolab.com?font=JetBrains+Mono&weight=500&size=52&duration=3500&pause=100000&repeat=false&color=3CF0C8&background=06131A&center=true&vCenter=true&width=760&height=120&lines=CREATED+BY+LORD_DIABLO" alt="Created by lord_diablo" />
-->

<br/>

<img src="diablo-logo.svg" alt="DIABLO - Wings Backup &amp; Setup Tool, created by lord_diablo" width="760" />

<br/>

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
<img src="https://img.shields.io/badge/VPS-KVM%20%C2%B7%20LXC%20%C2%B7%20Docker-2496ED?style=flat-square&logo=docker&logoColor=white" alt="KVM, LXC, Docker" />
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

**Created and developed by lord_diablo**

A single-file tool for a Pterodactyl Wings VPS. It backs up the Wings data to Gofile, reports every backup to Discord, restores a backup on any VPS, tests the connection, and manages the Wings service and its SSL certificate from one menu. Every transfer shows a live progress panel with percentage, size, speed and time left.

---

## What's new

| Area | Change |
|---|---|
| **Live progress** | Uploads, downloads, compressing and extracting now show a live panel: percentage, size done and left, current and average speed, time left, a speed graph and an animated fire bar. Installs (Docker, apt, certificates) show an animated spinner with elapsed time. |
| **Menu** | The screen is cleared every time the menu opens. After an option finishes, press Enter and the menu returns once at the top, so the screen never fills with repeated menus. |
| **Auto backup** | Re-running the installer no longer stops a running auto backup, and the saved timer is kept. The menu header shows ON/OFF, the interval and the next backup time. |
| **Change backup time** | New option `i` changes the minutes between backups while auto backup keeps running. A running upload is never interrupted. |
| **Network test** | New option `n` measures download and upload speed, checks that Gofile is reachable, and estimates how long a backup upload and a restore download will take. It warns when the interval is shorter than one backup. |
| **Auto backup test** | New option `t` checks the whole chain: background service, timer, last successful backup, Wings data, Discord webhook, Gofile token, free disk space and recent errors. |
| **Backup download test** | New option `v` downloads a backup from Gofile, checks that the archive is complete, shows how many files and servers are inside, confirms `config.yml` and the Wings binary are present, and reports the result to Discord. Nothing is restored and live data is not touched. |
| **Backup summary** | A test backup ends with a summary: Gofile link, size and total time. |
| **VPS type and Docker** | The tool detects KVM, LXC, OpenVZ and Docker/Podman containers, picks the right Wings build for the CPU, and checks that Docker really works. See [VPS compatibility](#vps-compatibility). |
| **Full auto setup** | Option `a` installs packages, Docker and Wings, then handles the config, Let's Encrypt certificate and firewall in one go. |

---

## Features

### Setup (first run)
- Short logo animation with the author tag when the installer starts.
- Asks for your **Discord webhook**, sends a test message to verify it, retries twice by itself and asks again if it is wrong.
- Asks for your **Gofile API token** with step-by-step instructions, verifies it, retries twice by itself and asks again if it is wrong.
- Webhook and token are saved privately (root only). No secrets are stored inside the script.
- Installing never starts auto backup by itself, and it never stops an auto backup that is already running.

### Auto backup
- Turn ON from the menu and choose the minutes between backups (1 to 10080). Turn OFF any time, or change the minutes while it runs.
- Runs in the background and survives a reboot.
- The timer is remembered, so an interrupted backup resumes instead of being lost.
- Compresses Wings config, service and server data (skips Pterodactyl's own backup and archive folders).
- Uploads to Gofile with a live progress panel, three tries, then reports the link.
- Deletes the local archive after a successful upload. Wings data is never deleted.
- Sends a Discord message for every backup: success or failure, link, size and backup number.
- Status screen with the next backup time and the number of successful backups.

### Restore
- Restore from a Gofile link, a direct URL or a local file.
- Checks that the file is a real backup, shows what will be overwritten and asks for confirmation.
- Saves a safety copy of the old config, extracts with live progress, installs Docker and the Wings binary and service if missing, starts Wings and tests it.
- Offers to start auto backup when the restore is finished.

### Wings control
- **Wings UP:** starts Wings and shows live logs, then checks that the API port answers (http or https as configured).
- **Local Wings:** replaces `config.yml` with a fresh one in nano (the old one is copied first).
- **Problem report:** collects versions, VPS type, ports, certificate check and recent errors into one file with the token hidden.

### Certificate manager
- Shows whether a certificate is connected to Wings, with its name, IP/domain and expiry.
- **Connected:** remove it permanently (confirmation first). The tool then checks that the files are gone, updates the config, restarts Wings and confirms the port no longer serves a certificate.
- **Not connected:** offers to connect a new certificate (self-signed, pasted certificate and key, or an automatic Let's Encrypt certificate).
- Refuses a key that does not match the certificate and changes nothing in that case.
- After connecting, can restart Wings and prove that Wings serves exactly the new certificate.
- **Verify:** certificate validity, 7-day expiry warning, key match, live certificate on the port and the Panel's TLS.

### Safety
- Only one backup runs at a time (lock).
- Failed or incomplete archives are cleaned up automatically. An old leftover archive is deleted before a new backup starts.
- Destructive actions (delete certificate, overwrite on restore, replace config) always ask for `yes`.
- Config is copied before every risky change.

---

## VPS compatibility

Wings is the same program on every VPS. What changes is whether **Docker** can run, because Wings starts game servers inside Docker. The tool detects the VPS type and checks that Docker really works.

| VPS type | Support |
|---|---|
| **KVM, VMware, Xen, dedicated server** | Full support. Docker and Wings work normally. |
| **LXC** | Works when the provider has enabled container nesting (Proxmox: *Options → Features → Nesting*, LXD: `security.nesting=true`). If Docker does not start, the tool tries the container-friendly `fuse-overlayfs` storage driver. |
| **Docker / Podman container** | Needs access to a Docker engine, for example a container started with `--privileged` (Docker-in-Docker). Without it, install Wings on a KVM VPS or on the host. |
| **OpenVZ** | Docker is normally not available. Use a KVM VPS. |

Menu `d` shows the VPS type and whether Docker works. If something blocks Docker, the tool explains what to ask your provider. Container support depends on the provider's settings, so it cannot be guaranteed on every container VPS.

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
| a | Full auto setup (Docker, Wings, certificate, firewall) |
| c | Auto certificate (Let's Encrypt for Wings) |
| f | Firewall (enable and open all ports TCP/UDP, SSH always kept open) |
| d | VPS type and Docker check |
| i | Change backup time (works while auto backup runs) |
| n | Network test (speed and backup time estimate) |
| t | Auto backup test (is everything working?) |
| v | Backup download test (download a backup and check it) |
| w | Discord webhook (change / verify) |
| g | Gofile API token (change / verify) |
| 0 | Exit |

Shortcuts without the menu:

```bash
wingsbackup test            # run a test backup now
wingsbackup auto 180        # auto backup every 180 minutes
wingsbackup interval 240    # change the minutes while it runs
wingsbackup stop            # turn auto backup off
wingsbackup status          # show status
wingsbackup logs            # live logs
wingsbackup net-test        # network speed and time estimate
wingsbackup health          # auto backup test
wingsbackup verify          # download a backup and check it
wingsbackup virt            # VPS type and Docker check
```

---

## Quick start

1. Open `wings-backup-install.sh` in this repository on GitHub, click **Raw** (or the copy button) and **copy the whole code**.
2. On your VPS, create the file and paste the code:
   ```bash
   nano wings-backup-install.sh
   ```
   Paste the code, then save with **Ctrl + O**, press **Enter**, and exit with **Ctrl + X**.
3. Run it as root:
   ```bash
   sudo bash wings-backup-install.sh
   ```
4. Get your credentials ready:
   - **Discord webhook:** open your Discord server, go to *Channel Settings → Integrations → Webhooks → New Webhook*, then copy the webhook URL.
   - **Gofile API token:** log in at [gofile.io](https://gofile.io/) and copy your token from your profile page.
5. In the menu press `1`, enter and verify the Discord webhook and the Gofile token, then choose the minutes between backups.
6. Open the menu any time with:
   ```bash
   wingsbackup
   ```

### Updating

Repeat steps 1 to 3 with the new code. A running auto backup stays ON and keeps its timer. Do not delete the saved webhook or token, they are reused.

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
