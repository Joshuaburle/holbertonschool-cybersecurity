#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the network module requires root.' >&2
    exit 1
fi

# Network and firewall functions belong here.
