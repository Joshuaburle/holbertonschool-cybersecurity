#!/bin/bash
host="$1"

until nc -z -w 1 "${host:-localhost}" 80 >/dev/null 2>&1; do
    echo "Waiting..."
    sleep 1
done

echo "Service UP!"
