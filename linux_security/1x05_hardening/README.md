# Linux Capstone — Hardening Automation

## Task 0 — Engineering Standards & Architecture

This project targets Ubuntu 22.04 LTS. `harden.sh` checks root privileges,
initializes logging, loads the configuration and modules, and validates
the SSH settings when supplied. Task 0 writes to `/var/log/hardening.log`.

## Project layout

- `harden.sh` is the entry point and defines `log()`.
- `config/harden.cfg` holds policy settings. Keep this file under administrator
  control because `harden.sh` sources it as root.
- `lib/network.sh` is reserved for networking and firewall functions.
- `lib/ssh.sh` validates SSH policy settings and will contain SSH functions.
- `lib/identity.sh` is reserved for account management and PAM functions.
- `lib/system.sh` is reserved for system hardening functions.

## Verification

Run the following commands on Ubuntu from `linux_security/1x05_hardening`
using a non-root account with sudo access.

```bash
chmod +x harden.sh lib/*.sh

./harden.sh
printf 'Non-root exit status: %s\n' "$?"

sudo ./harden.sh
sudo ./harden.sh
sudo tail -n 16 /var/log/hardening.log
```

The non-root run should print an error and return status 1. Both runs with sudo
should succeed. Each run should start its set of timestamped log entries with
`Hardening framework initialized`.

## Checks for later tasks

- Confirm the configured SSH port is listening and test a second key-based
  connection before closing the original session.
- Test PAM with both an invalid password and a valid password.
- Review and approve the exact account list before deleting any account.
- Audit the effective system state and verify it again after a second run.
- Request manual QA once the full capstone is complete.
