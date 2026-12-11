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

    log "Saved: $target"
}

log_output() {
    local line
    while IFS= read -r line || [[ -n $line ]]; do
        log "$line"
    done
}

run_apt() {
    log "APT: $*"
    if ! DEBIAN_FRONTEND=noninteractive apt-get "$@" 2>&1 | log_output; then
        die "APT failed: $*"
    fi
    log "APT completed: $*"
}

package_installed() {
    [[ $(dpkg-query -W -f='${db:Status-Status}' -- "$1" 2>/dev/null) == installed ]]
}

harden_system() {
    local package remove=() install=()
    local required=("${SECURITY_PACKAGES[@]}" "$PASSWORD_QUALITY_PACKAGE")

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

    for package in "${required[@]}"; do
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

    for package in "${required[@]}"; do
        package_installed "$package" || die "Required package is missing: $package"
    done

    log 'Package state verified'
}
