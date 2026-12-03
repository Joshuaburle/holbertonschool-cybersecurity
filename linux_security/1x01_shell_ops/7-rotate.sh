#!/bin/bash
dir="$1"
[[ -d "$dir" ]] || exit 1
mkdir -p -- "$dir/backups" || exit 1

for log in "$dir"/*.log; do
    [[ -f "$log" ]] || continue

    if [[ $(stat -c %s -- "$log") -gt 1024 ]]; then
        gzip -- "$log" && mv -n -- "$log.gz" "$dir/backups/"
    else
        echo "Skipping small file: ${log##*/}"
    fi
done
