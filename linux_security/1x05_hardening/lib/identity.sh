#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the identity module requires root.' >&2
    exit 1
fi

collect_deletion_candidates() {
    local user uid memberships group protected accounts allowed_user
    candidates=()
    accounts=$(LC_ALL=C sort -t : -k 1,1 /etc/passwd)

    while IFS=: read -r user _ uid _; do
        if (( uid <= 1000 || uid == 65534 )) || [[ $user == nobody ]]; then
            continue
        fi

        memberships=$(id -nG -- "$user")
        protected=no
        for group in "${ADMIN_GROUPS[@]}"; do
            if [[ " $memberships " == *" $group "* ]]; then
                protected=yes
                break
            fi
        done

        if [[ $protected == no ]]; then
            for allowed_user in "${ALLOWED_SSH_USERS[@]}" "${SUDO_USER:-root}"; do
                [[ $user != "$allowed_user" ]] ||
                    die "Cleanup policy conflicts with the administrative account $user"
            done
            candidates+=("$user")
        fi
    done <<< "$accounts"
}

require_deletion_approval() {
    local index matched=yes

    if (( ${#candidates[@]} == ${#approved[@]} )); then
        for index in "${!candidates[@]}"; do
            if [[ ${candidates[index]} != "${approved[index]}" ]]; then
                matched=no
                break
            fi
        done

        if [[ $matched == yes ]]; then
            return
        fi
    fi

    if (( ${#candidates[@]} > 0 )); then
        printf 'Accounts eligible for deletion:\n'
        printf '  %s\n' "${candidates[@]}"
        printf 'To approve, pass --approve-deletion followed by these usernames in order.\n'
    fi

    die 'Approved account list does not match the current candidates'
}

configure_pam() {
    local auth=/etc/pam.d/common-auth password=/etc/pam.d/common-password
    local current stock managed

    stock=$'auth [success=1 default=ignore] pam_unix.so nullok\nauth requisite pam_deny.so\nauth required pam_permit.so'
    managed=$'auth requisite pam_faillock.so preauth\nauth [success=2 default=bad] pam_unix.so\nauth [default=die] pam_faillock.so authfail\nauth requisite pam_deny.so\nauth required pam_faillock.so authsucc\nauth required pam_permit.so'

    current=$(awk '
        $1 == "auth" && $2 != "optional" { $1=$1; print }
        /^[[:space:]]*@include/ { print }
    ' "$auth")

    if [[ $current != "$stock" && $current != "$managed" ]]; then
        die 'Unexpected common-auth layout; review the PAM stack'
    fi

    if ! grep -Eq '^[[:space:]]*password[[:space:]]+requisite[[:space:]]+pam_pwquality[.]so([[:space:]]|$)' "$password"; then
        DEBIAN_FRONTEND=noninteractive pam-auth-update --enable pwquality 2>&1 | log_output
    fi

    awk '
        $1 == "password" && $2 == "requisite" && $3 == "pam_pwquality.so" { quality = NR }
        $1 == "password" && /pam_unix[.]so/ && /(^|[[:space:]])use_authtok([[:space:]]|$)/ { unix = NR }
        END { exit !(quality && unix && quality < unix) }
    ' "$password" || die 'Password stack must validate quality before pam_unix'

    {
        awk '
            !/^[[:space:]]*(minlen|ucredit|lcredit|dcredit|ocredit)[[:space:]]*=/
        ' /etc/security/pwquality.conf

        printf 'minlen = %s\n' "$PASS_MIN_LEN"
        printf '%s\n' 'ucredit = -1' 'lcredit = -1' 'dcredit = -1' 'ocredit = -1'
    } > "$scratch/pwquality.conf"

    save_config "$scratch/pwquality.conf" /etc/security/pwquality.conf

    {
        awk '!/^[[:space:]]*deny[[:space:]]*=/' /etc/security/faillock.conf
        printf 'deny = %s\n' "$FAIL_LOCK_ATTEMPTS"
    } > "$scratch/faillock.conf"

    save_config "$scratch/faillock.conf" /etc/security/faillock.conf

    if [[ $current == "$stock" ]]; then
        awk -v block="$managed" '
            $1 == "auth" && /pam_unix[.]so/ { print block; next }
            $1 == "auth" && /pam_(deny|permit)[.]so/ { next }
            { print }
        ' "$auth" > "$scratch/common-auth"

        save_config "$scratch/common-auth" "$auth"
    fi

    log 'PAM password quality and lockout configuration saved'
}

harden_identity() {
    local user uid last_change prior_age today root_status message

    configure_pam

    {
        awk '$1 != "PASS_MAX_DAYS" && $1 !~ /^PASS_MAX_DAYS=/' /etc/login.defs
        printf 'PASS_MAX_DAYS\t%s\n' "$PASS_MAX_DAYS"
    } > "$scratch/login.defs"

    save_config "$scratch/login.defs" /etc/login.defs

    collect_deletion_candidates
    require_deletion_approval

    for user in "${candidates[@]}"; do
        log "Deleting approved local account: $user"
        userdel -- "$user"
        log "Deleted local account: $user"
    done

    today=$(date -u +%s)
    today=$(( today / 86400 ))

    while IFS=: read -r user _ uid _; do
        if (( uid < 1000 || uid == 65534 )) || [[ $user == nobody ]]; then
            continue
        fi

        read -r last_change prior_age < <(
            awk -F: -v user="$user" '
                $1 == user {
                    print ($3 == "" ? "-" : $3), ($5 == "" ? "-" : $5)
                    exit
                }
            ' /etc/shadow
        ) || die "Unable to read password aging settings for $user"

        if [[ ! $last_change =~ ^[0-9]+$ ]] ||
            (( today - 10#$last_change >= PASS_MAX_DAYS )); then
            message="Password aging for $user requires a password change before enforcing the $PASS_MAX_DAYS-day limit."
            if declare -F audit_note >/dev/null; then
                audit_note WARN "$message"
            else
                log "[WARN] $message"
            fi
            continue
        fi

        if [[ $prior_age != "$PASS_MAX_DAYS" ]]; then
            chage -M "$PASS_MAX_DAYS" "$user"
            log "Set maximum password age for $user"
        fi
    done < /etc/passwd

    root_status=$(LC_ALL=C passwd -S root)
    if [[ $root_status != 'root L '* ]]; then
        passwd -l root 2>&1 | log_output
        root_status=$(LC_ALL=C passwd -S root)
    fi

    [[ $root_status == 'root L '* ]] || die 'Root password is not locked'
    log 'Root password lock verified'
}
