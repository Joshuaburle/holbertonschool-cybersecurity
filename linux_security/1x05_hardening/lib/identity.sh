#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the identity module requires root.' >&2
    exit 1
fi

# Account management and PAM functions belong here.
