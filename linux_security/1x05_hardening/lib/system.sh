#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the system module requires root.' >&2
    exit 1
fi

validate_config() {
    local value user

    for value in "$SSH_PORT" "$HTTP_PORT" "$HTTPS_PORT"; do
        [[ $value =~ ^[1-9][0-9]{0,4}$ ]] && (( value <= 65535 )) ||
            die "Invalid TCP port: $value"
    done

    [[ $ALLOW_HTTP =~ ^(yes|no)$ && $ALLOW_HTTPS =~ ^(yes|no)$ ]] ||
        die 'ALLOW_HTTP and ALLOW_HTTPS must be yes or no'

    for value in "$PASS_MIN_LEN" "$PASS_MAX_DAYS" "$FAIL_LOCK_ATTEMPTS"; do
        [[ $value =~ ^[1-9][0-9]{0,5}$ ]] || die "Invalid identity policy value: $value"
    done

    (( ${#ALLOWED_SSH_USERS[@]} > 0 )) || die 'The SSH allowlist is empty'
    for user in "${ALLOWED_SSH_USERS[@]}"; do
        [[ $user =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ && $user != root ]] ||
            die "Invalid SSH username: $user"
        id -- "$user" >/dev/null 2>&1 || die "SSH account does not exist: $user"
    done
}

save_config() {
    local source=$1 target=$2 staged

    [[ ! -L $target ]] || die "Refusing to replace symbolic link: $target"

    if cmp -s -- "$source" "$target"; then
        log "Already configured: $target"
        return
    fi

    staged=$(mktemp -- "${target}.XXXXXX")
    if ! {
        cat -- "$source" > "$staged" &&
        {
            if [[ -e $target ]]; then
                chown --reference="$target" "$staged" &&
                    chmod --reference="$target" "$staged"
            else
                chmod 0644 "$staged"
            fi
        } &&
        mv -fT -- "$staged" "$target"
    }; then
        rm -f -- "$staged"
        die "Unable to save $target"
    fi

    changed_files+=("$target")
    log "Saved: $target"
}

log_output() {
    local line

    while IFS= read -r line || [[ -n $line ]]; do
        log "$line"
    done
}

run_apt() {
    local line

    log "APT: $*"
    if ! DEBIAN_FRONTEND=noninteractive apt-get "$@" 2>&1 |
        tee "$scratch/apt-output" | log_output; then
        die "APT failed: $*"
    fi

    while IFS= read -r line; do
        if [[ $line == 'W: '* ]]; then
            audit_note WARN "APT: ${line#W: }"
        fi
    done < "$scratch/apt-output"

    log "APT completed: $*"
}

package_installed() {
    [[ $(dpkg-query -W -f='${db:Status-Status}' -- "$1" 2>/dev/null) == installed ]]
}

harden_system() {
    local package remove=() install=()

    run_apt -q update
    run_apt -q -y -o Dpkg::Options::=--force-confold upgrade

    for package in "${REMOVE_PACKAGES[@]}"; do
        if package_installed "$package"; then
            remove+=("$package")
        fi
    done

    if (( ${#remove[@]} > 0 )); then
        run_apt -q -y remove "${remove[@]}"
    fi

    for package in "${required_packages[@]}"; do
        if ! package_installed "$package"; then
            install+=("$package")
        fi
    done

    if (( ${#install[@]} > 0 )); then
        run_apt -q -y install "${install[@]}"
    fi

    for package in "${REMOVE_PACKAGES[@]}"; do
        if package_installed "$package"; then
            die "Package still installed: $package"
        fi
    done

    for package in "${required_packages[@]}"; do
        package_installed "$package" || die "Required package is missing: $package"
    done

    log 'Package state verified'
}

prepare_audit() {
    local package

    audit_error=''
    audit_failed=0
    audit_lines=()
    changed_files=()
    audit_accounts=("${candidates[@]}")
    required_packages=("${SECURITY_PACKAGES[@]}" "${PASSWORD_QUALITY_PACKAGE:-${PAM_PACKAGE:-libpam-pwquality}}")
    declare -gA installed_before=()

    for package in "${required_packages[@]}" "${REMOVE_PACKAGES[@]}"; do
        if package_installed "$package"; then
            installed_before[$package]=1
        fi
    done
}

audit_note() {
    local level=$1 message=$2

    audit_lines+=("[$level] $message")
    log "[$level] $message"

    if [[ $level == ERROR ]]; then
        audit_failed=1
    fi
}

verify_policy() {
    local ports=("$SSH_PORT") effective_port effective_users user

    if [[ $ALLOW_HTTP == yes ]]; then ports+=("$HTTP_PORT"); fi
    if [[ $ALLOW_HTTPS == yes ]]; then ports+=("$HTTPS_PORT"); fi

    {
        printf '%s\n' DEFAULT_INPUT=deny DEFAULT_OUTPUT=allow
        printf 'ALLOW_TCP=%s\n' "${ports[@]}" | awk '!seen[$0]++'
    } > "$scratch/expected-firewall"

    if cmp -s "$scratch/expected-firewall" /etc/hardening/firewall.rules; then
        audit_note INFO "Firewall policy verified at /etc/hardening/firewall.rules. Allowed TCP ports: ${ports[*]}."
    else
        audit_note ERROR 'The saved firewall policy differs from the configuration.'
    fi

    if sshd -T > "$scratch/audit-ssh" 2> "$scratch/audit-ssh-error"; then
        effective_port=$(awk '$1 == "port" { print $2 }' "$scratch/audit-ssh")
        effective_users=$(awk '
            $1 == "allowusers" {
                for (i = 2; i <= NF; i++) print $i
            }
        ' "$scratch/audit-ssh" | paste -sd ' ' -)

        if [[ $effective_port == "$SSH_PORT" &&
            $effective_users == "${ALLOWED_SSH_USERS[*]}" ]]; then
            audit_note INFO "SSH configuration verified on disk: port $effective_port, allowed users $effective_users."
        else
            audit_note ERROR 'The saved SSH port or allowlist differs from the configuration.'
        fi
    else
        log_output < "$scratch/audit-ssh-error"
        audit_note ERROR 'Unable to inspect the saved SSH configuration.'
    fi

    for user in "${audit_accounts[@]}"; do
        if getent passwd "$user" >/dev/null; then
            audit_note ERROR "Approved account still present: $user."
        fi
    done

    audit_note WARN 'Firewall, kernel, and SSH settings are persistent lab configuration. Live network behavior was not tested.'
    audit_note WARN 'Live PAM password rejection and lockout require a separate test account.'
}

write_audit() {
    local run_status=$1 status=PASS draft package user
    local installed=() removed=() deleted=()

    for package in "${required_packages[@]}"; do
        if package_installed "$package"; then
            audit_lines+=("[INFO] Required package present: $package.")
            if [[ ! ${installed_before[$package]+set} ]]; then
                installed+=("$package")
            fi
        else
            audit_lines+=("[ERROR] Required package missing: $package.")
            audit_failed=1
        fi
    done

    for package in "${REMOVE_PACKAGES[@]}"; do
        if package_installed "$package"; then
            audit_lines+=("[ERROR] Unwanted package still installed: $package.")
            audit_failed=1
        else
            audit_lines+=("[INFO] Unwanted package absent: $package.")
            if [[ ${installed_before[$package]+set} ]]; then
                removed+=("$package")
            fi
        fi
    done

    for user in "${audit_accounts[@]}"; do
        if ! getent passwd "$user" >/dev/null; then
            deleted+=("$user")
        fi
    done

    if (( run_status != 0 || audit_failed != 0 )); then
        status=FAIL
    fi

    draft=$(mktemp -- "$PWD/.audit_report.XXXXXX") || return 1

    if ! {
        printf '===============================================\n'
        printf ' HARDENING AUDIT REPORT - %(%Y-%m-%d %H:%M:%S %z)T\n' -1
        printf '===============================================\n\n'

        if [[ $status == PASS ]]; then
            printf '[INFO] Hardening completed and automated checks passed.\n'
        elif [[ -n $audit_error ]]; then
            printf '[ERROR] %s\n' "$audit_error"
        else
            printf '[ERROR] Hardening or verification failed.\n'
        fi

        printf '[INFO] Configuration files updated by the script: %s\n' "${#changed_files[@]}"
        if (( ${#changed_files[@]} )); then printf '[INFO]   %s\n' "${changed_files[@]}"; fi

        printf '[INFO] Packages installed: %s\n' "${#installed[@]}"
        if (( ${#installed[@]} )); then printf '[INFO]   %s\n' "${installed[@]}"; fi

        printf '[INFO] Packages removed: %s\n' "${#removed[@]}"
        if (( ${#removed[@]} )); then printf '[INFO]   %s\n' "${removed[@]}"; fi

        printf '[INFO] %s unauthorized users removed.\n' "${#deleted[@]}"
        if (( ${#deleted[@]} )); then printf '[INFO]   %s\n' "${deleted[@]}"; fi

        if (( ${#audit_lines[@]} )); then printf '%s\n' "${audit_lines[@]}"; fi

        printf '\n===============================================\n'
        printf ' COMPLIANCE STATUS: %s\n' "$status"
        printf '===============================================\n'
    } > "$draft" || ! chmod 0644 "$draft" || ! mv -fT -- "$draft" "$PWD/audit_report.txt"; then
        rm -f -- "$draft"
        return 1
    fi
}

finish_audit() {
    local run_status=$1
    trap - EXIT ERR

    if write_audit "$run_status"; then
        log "[INFO] Audit report written to $PWD/audit_report.txt" || :
    else
        printf 'Error: could not write %s/audit_report.txt\n' "$PWD" >&2
        run_status=1
    fi

    if (( audit_failed != 0 )); then
        run_status=1
    fi

    rm -rf -- "$scratch"
    exit "$run_status"
}
