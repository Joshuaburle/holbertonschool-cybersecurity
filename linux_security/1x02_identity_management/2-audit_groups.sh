#!/bin/bash
awk -F: '$3 >= 1000 { print $1 }' "$1" | while read -r user; do
    for group in $(id -Gn -- "$user"); do
        if [[ "$group" == disk || "$group" == docker || "$group" == shadow ]]; then
            printf '%s:%s\n' "$user" "$group"
        fi
    done
done
