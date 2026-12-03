#!/bin/bash

list="$1"
status=0

while IFS= read -r username || [[ -n "$username" ]]; do
    username="${username%$'\r'}"
    [[ -z "$username" ]] && continue

    if ! id -- "$username" > /dev/null 2>&1; then
        echo "User $username not found"
    elif usermod -L -- "$username"; then
        echo "User $username locked"
    else
        status=1
    fi
done < "${list:-/opt/hr/to_delete.txt}" || exit 1

exit "$status"
