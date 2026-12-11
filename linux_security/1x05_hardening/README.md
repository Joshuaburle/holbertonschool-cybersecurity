# Linux Capstone — Hardening Automation

## Task 0 — Engineering Standards & Architecture

This project targets Ubuntu 22.04 LTS. The entry point checks root
privileges, initializes timestamped logging, checks the configuration
and modules before loading them, and validates the SSH settings.

## Project layout

- `harden.sh` is the entry point and defines `log()`.
- `config/harden.cfg` defines the SSH port, allowed users, and log file.
- `lib/network.sh` is reserved for networking and firewall functions.
- `lib/ssh.sh` validates the SSH settings.
- `lib/identity.sh` is reserved for account management and PAM functions.
- `lib/system.sh` is reserved for system hardening functions.

The configuration uses port `22`, the lab account `student`, and
`/var/log/hardening.log`. Update the port if the lab assigns a different
one. Task 0 validates the SSH settings. Applying them belongs to Task 1.

## Verification

Run the following from the project directory on Ubuntu 22.04.

### Syntax and non-root execution

```bash
chmod +x harden.sh lib/*.sh

for file in harden.sh config/harden.cfg lib/*.sh; do
    bash -n "$file" || break
done

/bin/bash ./harden.sh
printf 'Non-root exit status: %s\n' "$?"
```

The non-root run should print `Error: harden.sh must be run as root.`
and return exit status `1`.

### Root execution and logging

Run these commands from an account with working `sudo` access.

```bash
sudo ./harden.sh && sudo ./harden.sh && sudo tail -n 16 /var/log/hardening.log
```

Both runs should succeed. Each run should start its timestamped log
entries with `Hardening framework initialized` and end with
`Hardening framework completed`.

## M1-Capstone test results

- **Passed:** Running as `student` without root privileges returned exit status `1`.
- **Passed:** Two consecutive runs with `sudo` returned exit status `0`.
- **Passed:** Both runs logged timestamped initialization, module loading,
  SSH settings validation, and completion in `/var/log/hardening.log`.
