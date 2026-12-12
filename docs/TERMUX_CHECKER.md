# Termux checker (read-only)

This helper checks the latest GitHub Actions build for the public `staging` branch of IndonesiaRoleplay. It does not compile on Android, access Lemehost, upload files, or modify the active server. It only reads GitHub's Actions API.

## Install in Termux

Use Termux and Termux:API from the same trusted distribution source. Then run:

```sh
pkg update
pkg install curl jq termux-api
mkdir -p ~/IndonesiaRoleplay-tools
```

Copy `tools/termux-check.sh` from this repository into `~/IndonesiaRoleplay-tools/termux-check.sh`, then:

```sh
chmod +x ~/IndonesiaRoleplay-tools/termux-check.sh
~/IndonesiaRoleplay-tools/termux-check.sh
```

The repository is public, so this read-only check does not need a GitHub token. Do not put GitHub tokens, SFTP passwords, or database credentials in the script.

## Schedule approximately every 6 hours

Install the Termux:API Android app from the same source as Termux, open it once, and install the Termux package:

```sh
pkg install termux-api
termux-job-scheduler --script ~/IndonesiaRoleplay-tools/termux-check.sh --job-id 142869 --period-ms 21600000 --network any
termux-job-scheduler --pending
```

Android JobScheduler runs approximately, not at an exact minute. Android 7+ enforces a minimum period of 15 minutes. Battery optimization and vendor background restrictions can delay or stop jobs. See the Termux job scheduler documentation.

## What it detects

- GitHub API/network errors.
- Whether the latest staging build is queued, running, successful, or failed.
- The GitHub Actions run URL to open for detailed logs.

This does not inspect the live Lemehost process, live server logs, MySQL health, or in-game behavior. Those require a separate authenticated monitoring endpoint or manual log export. Do not expose SFTP or database credentials to make this public read-only checker work.
