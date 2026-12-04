#!/bin/bash
set -e

dpkg -s "$1" | grep -q '^Status: install ok installed$' || apt-get install -y "$1"

sed -i \
    -e '1i password requisite pam_pwquality.so retry=3 minlen=12 minclass=3' \
    -e '/^[[:space:]]*password[[:space:]].*pam_pwquality\.so/d' \
    "$2"
