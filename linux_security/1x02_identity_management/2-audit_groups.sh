#!/bin/bash
awk -F: '$3 >= 1000 { print $1 }' "$1" | while read -r user; do
    id -Gn -- "$user" | tr ' ' '\n' | grep -Ex 'disk|docker|shadow' | while read -r group; do
        printf '%s:%s\n' "$user" "$group"
    done
done
