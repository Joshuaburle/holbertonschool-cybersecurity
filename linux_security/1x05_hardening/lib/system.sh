#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the system module requires root.' >&2
    exit 1
fi

# System hardening functions belong here.
