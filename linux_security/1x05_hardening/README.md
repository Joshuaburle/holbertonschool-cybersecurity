# Linux Capstone — Hardening Automation

## Task 0 — Engineering Standards & Architecture

This project targets Ubuntu 22.04 LTS. The entry point checks root
privileges, initializes timestamped logging, loads the configuration
and modules, and validates the SSH settings.

## Project layout

- `harden.sh` is the entry point and defines `log()`.
- `config/harden.cfg` holds the SSH port and allowed users.
- `lib/network.sh` is reserved for networking and firewall functions.
- `lib/ssh.sh` validates the SSH settings.
- `lib/identity.sh` is reserved for account management and PAM functions.
- `lib/system.sh` is reserved for system hardening functions.

The configuration uses port `22` and the lab account `student`.
Update the port if the lab assigns a different one. Task 0 validates
these values. Applying SSH settings belongs to Task 1.

## Verification

Run the following from the project directory on Ubuntu 22.04.

```bash
chmod +x harden.sh lib/*.sh

for file in harden.sh config/harden.cfg lib/*.sh; do
    bash -n "$file" || break
done

./harden.sh
printf 'Non-root exit status: %s\n' "$?"

sudo ./harden.sh && sudo ./harden.sh && sudo tail -n 16 /var/log/hardening.log
```

The non-root run should print an error and return status `1`. Each
successful run as root should begin its timestamped log entries with
`Hardening framework initialized`.

On M1-Capstone, the run without root returned status `1`. The two
root runs and the log check are pending.
