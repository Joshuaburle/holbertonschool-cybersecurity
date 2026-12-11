# Linux Capstone — Hardening Automation

This project automates the hardening of an Ubuntu 22.04 LTS server
according to the lab policy. `harden.sh` requires root, writes timestamped
entries to `/var/log/hardening.log`, and generates `audit_report.txt` in
the current working directory.

## Project layout

| File | Purpose |
| --- | --- |
| `harden.sh` | Checks privileges, validates and loads the configuration and modules, and runs the policy and audit checks. |
| `config/harden.cfg` | Defines the SSH settings, network ports, password policy, package lists, and log path. |
| `lib/network.sh` | Saves the firewall policy and persistent kernel settings. |
| `lib/ssh.sh` | Validates and saves the SSH daemon configuration. |
| `lib/identity.sh` | Configures PAM, password aging, account cleanup, and the root password lock. |
| `lib/system.sh` | Manages packages, verifies the saved policy, and generates the audit report. |
| `audit_report.txt` | Contains the report from the first approved run on the fresh M1-Capstone lab. |

## Task 0 — Engineering Standards & Architecture

The entry point checks root privileges before loading the configuration.
It verifies the readability and syntax of the configuration and module
files. The first log message of each run is
`Hardening framework initialized`.

On M1-Capstone, the Task 0 version refused to run as `student` and
returned exit status `1`. Two separate runs with `sudo` returned `0`.
The log showed timestamped initialization, module loading, SSH settings
validation, and completion for both runs.

## Task 1 — The Hardening Policy

- **Network:** Saves a deny-incoming, allow-outgoing firewall policy in
  `/etc/hardening/firewall.rules`. The lab policy permits TCP ports
  `22`, `80`, and `443`. The script saves the IPv4 forwarding and ICMP
  echo settings in `/etc/sysctl.conf`.
- **SSH:** Configures key-only authentication, disables direct root
  login, and sets the lab allowlist to `student` on port `22`. The
  script validates the configuration on disk before saving it.
- **Identity:** Configures a 12-character minimum password length and
  requires uppercase, lowercase, numeric, and special characters.
  PAM is configured to lock accounts after five failed attempts.
  The script sets the default maximum password age to 90 days and
  verifies that the root password is locked.
- **System:** Updates repositories and upgrades packages
  non-interactively. It removes `telnet`, `ftp`, and
  `netcat-traditional` when present, and checks that `auditd`,
  `fail2ban`, and the PAM password-quality dependency are installed.

The lab policy is saved persistently. The script leaves the firewall
service, runtime kernel settings, and SSH daemon reload to the operator.

### Account cleanup and password aging

The script lists local accounts with UID greater than `1000` that are
members of neither `sudo` nor `wheel`. The reserved `nobody` account is
preserved. When candidates are found, the script stops before applying
the policy until the operator explicitly approves the exact list.
Account deletion leaves home directories in place.

Before applying the 90-day limit to an existing account, the script
checks the date of its last password change. If applying the limit
would immediately expire the password, the script leaves that account's
current limit in place and records a warning. On the final lab instance,
this safeguard deferred the limit for `student`.

### Task 1 lab results

- The first approved run and the second run both returned exit status `0`.
- Before cleanup, `guest`, `temp`, and `unknown` had UIDs `1001`, `1002`,
  and `1003`. None belonged to `sudo` or `wheel`.
- After cleanup, `getent passwd guest temp unknown` returned no entries.
  `id student` still reported UID `1000`.
- The saved firewall policy contained the expected defaults and ports.
- The PAM files contained the password-quality module, the configured
  minimum length and character classes, and a lockout threshold of five.
- The second run kept the existing policy files and removed no
  additional accounts.

## Task 2 — Audit & Verification

The report uses `[INFO]`, `[WARN]`, and `[ERROR]`. It separates changes
made during the current run from the final state observed on disk.
It reports updated configuration files, package changes, removed
accounts, and checks of the firewall policy, saved SSH configuration,
and package state.

`COMPLIANCE STATUS: PASS` means the automated checks in the report
passed. Warnings identify deferred controls or tests outside the
automated checks. Each run replaces `audit_report.txt` in its
working directory.

### Final lab results

| Verification | First approved run | Second run |
| --- | ---: | ---: |
| Exit status | `0` | `0` |
| Configuration files updated by the script | 7 | 0 |
| Packages installed during the run | 0 | 0 |
| Packages removed during the run | 0 | 0 |
| Unauthorized accounts removed | 3 | 0 |
| Automated compliance status | `PASS` | `PASS` |

The first run removed `guest`, `temp`, and `unknown` after approval.
Both reports confirmed that the required packages were present and
the unwanted packages were absent. The second run confirmed that
applying the same policy again made no additional changes. The
committed report is from the first run so it shows the changes
made on the fresh lab.

### Verification limits

The persistent network policy and saved SSH settings were checked.
Runtime firewall and kernel behavior and SSH behavior after a daemon
reload were outside the lab test. PAM settings were verified on disk.
Live password rejection, successful password authentication, and
lockout after five failures remain to be tested with a disposable
account. On M1-Capstone, `sudo adduser` did not authorize creating one.

## Run on M1-Capstone

From `~/hardening`, check the script syntax:

```bash
chmod +x harden.sh lib/*.sh

(
    set -e
    for file in harden.sh config/harden.cfg lib/*.sh; do
        bash -n "$file"
    done
)
```

Run the following commands separately:

```bash
sudo ./harden.sh
echo $?
```

If the script displays candidates for deletion, verify their UIDs and
groups. Then approve only the exact list shown by the script. On the
tested instance, the approved command was:

```bash
sudo ./harden.sh --approve-deletion guest temp unknown
```

After the script returns, check the exit status, report, and log:

```bash
echo $?
cat audit_report.txt
tail -n 40 /var/log/hardening.log
```

Save the first report before running the script again without deletion
approval. Request manual QA after submission.
