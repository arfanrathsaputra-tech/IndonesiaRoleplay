# Termux checker (read-only)

This helper checks recent GitHub Actions builds for the public `staging` branch. It does not compile on Android, access Lemehost, inspect live server logs, upload files, or modify the active server. It reads GitHub's Actions API only.

## Install/update in Termux

Use Termux and Termux:API from the same trusted distribution source. Open the Termux:API Android companion app once, then install the package:

```sh
pkg update
pkg install curl jq termux-api
mkdir -p ~/IndonesiaRoleplay-tools
curl -L "https://raw.githubusercontent.com/arfanrathsaputra-tech/IndonesiaRoleplay/staging/tools/termux-check.sh" -o ~/IndonesiaRoleplay-tools/termux-check.sh
chmod +x ~/IndonesiaRoleplay-tools/termux-check.sh
bash -n ~/IndonesiaRoleplay-tools/termux-check.sh
bash ~/IndonesiaRoleplay-tools/termux-check.sh
```

The repository is public, so this read-only check does not need a GitHub token. Never put GitHub tokens, SFTP passwords, or database credentials in the script.

## Schedule

Example: run approximately every 15 minutes (Android may defer jobs):

```sh
termux-job-scheduler --script ~/IndonesiaRoleplay-tools/termux-check.sh --job-id 142869 --period-ms 900000 --network any
termux-job-scheduler --pending
```

Android JobScheduler enforces a minimum periodic interval and may defer execution because of battery optimization or vendor restrictions. Termux:API Android companion app and notification permission are required for notifications.

## What it detects

- GitHub API/network/HTTP errors and unexpected API response shape.
- Latest staging build status and conclusion.
- Completed failed, cancelled or timed-out runs among the ten latest runs, with one notification per run ID.

It does not inspect live Lemehost process state, live server logs, MySQL health or in-game behavior. Those require a separate authenticated read-only log source. Do not expose SFTP or database credentials to make this public checker work.
