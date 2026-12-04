#!/bin/bash
set -e

useradd -m -p '!' -- "$1"
passwd -l -- "$1"

runuser -u "$1" -- bash -c '
    set -e
    umask 077
    mkdir -p ~/.ssh
    printf "%s\n" "$1" > ~/.ssh/authorized_keys
    chmod 700 ~/.ssh
    chmod 600 ~/.ssh/authorized_keys
    chown -R -h -- "$(id -u):$(id -g)" ~/.ssh
' bash "$2"
