#!/bin/bash
set -e

package=${1:-libpam-pwquality}
config=${2:-/etc/pam.d/common-password}

if ! dpkg -s "$package" 2>/dev/null | grep -q '^Status: install ok installed$'; then
    apt-get install -y "$package"
fi

sed -i -e '1i password requisite pam_pwquality.so retry=3 minlen=12 minclass=3' \
       -e '/^[[:space:]]*password[[:space:]].*pam_pwquality\.so/d' "$config"
