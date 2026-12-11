# Linux Capstone — Hardening Automation

This project targets Ubuntu 22.04 LTS. `harden.sh` requires root and
writes timestamped entries to `/var/log/hardening.log`.

## Project layout

- `harden.sh` checks privileges, validates and loads the configuration
  and modules, then applies the policy.
- `config/harden.cfg` defines the policy values and log path.
- `lib/network.sh` saves the firewall and kernel policy.
- `lib/ssh.sh` validates and saves the SSH daemon configuration.
- `lib/identity.sh` configures PAM, password aging, and account cleanup.
- `lib/system.sh` manages packages and provides shared helpers.

## Task 0 — Engineering Standards & Architecture

On M1-Capstone, the Task 0 script refused to run as `student` and
returned exit status `1`. Two separate runs with `sudo` returned `0`.
The journal showed timestamped initialization, module loading, SSH
parameter validation, and completion for both runs. Each run began
with `Hardening framework initialized`.

## Task 1 — The Hardening Policy

### Running the script

Use a fresh Ubuntu 22.04 lab or a disposable VM with a working
administrative console. The configuration uses SSH port `22` and
allows `student`. On a VM, adjust the allowlist to include an existing
administrator with working key access.

From the project directory, check the script syntax:

```bash
chmod +x harden.sh lib/*.sh

(
    set -e
    for file in harden.sh config/harden.cfg lib/*.sh; do
        bash -n "$file"
    done
)
```

On M1-Capstone, run these commands separately. Check the exit status
immediately after the script returns.

```bash
sudo ./harden.sh
echo "$?"
tail -n 40 /var/log/hardening.log
```

If the script finds accounts eligible for deletion, it prints the
candidate list and exits before applying the policy. Review the list
before running `sudo ./harden.sh --approve-deletion USER ...` with
the exact usernames in the displayed order. The reserved `nobody`
account is preserved, and account deletion leaves home directories
in place.

### M1-Capstone test results

| Check | Observed result |
| --- | --- |
| Account approval | The script listed `guest`, `temp`, and `unknown` and exited with status `1` before applying the policy. |
| First approved run | The script returned `0` and logged `Hardening framework completed`. |
| Account cleanup | Before the run, the three candidates had UIDs `1001`, `1002`, and `1003` and belonged to neither `sudo` nor `wheel`. After approval and execution, `getent passwd guest temp unknown` returned no entries. `id student` still showed UID `1000`. |
| Firewall policy | `/etc/hardening/firewall.rules` contained `DEFAULT_INPUT=deny`, `DEFAULT_OUTPUT=allow`, and TCP entries for ports `22`, `80`, and `443`. |
| Kernel and SSH | The journal recorded the persistent kernel settings and successful validation of the saved SSH configuration. The lab run left the firewall service, runtime kernel settings, and SSH daemon reload outside its scope. |
| PAM configuration | The saved authentication stack contained `pam_faillock` entries for `preauth`, `authfail`, and `authsucc`. `common-password` included `pam_pwquality`, `pwquality.conf` contained `minlen = 12` and all four complexity credits at `-1`, and `faillock.conf` contained `deny = 5`. |
| Password aging and root | The journal recorded the maximum password age update for `student` and confirmed that the root password was locked. |
| Second run | A run without deletion approval returned `0`. APT reported zero package changes, the journal reported `Already configured:` for the files it checked, and no additional accounts were removed. |

### Pending verification

Live PAM testing still requires a disposable account with a known
password. On M1-Capstone, `sudo adduser` did not authorize account
creation. On a disposable Ubuntu 22.04 VM, test from a non-root session
that an incorrect password is rejected, a correct password succeeds,
and five consecutive failures lock the test account.

If the SSH daemon is reloaded in a separate test environment, keep the
current administrative session open and verify a new key-based
connection before closing it.
  