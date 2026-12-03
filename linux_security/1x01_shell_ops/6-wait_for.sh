#!/bin/bash
host="$1"

until ( : > "/dev/tcp/${host:-localhost}/80" ) 2>/dev/null; do
    echo "Waiting..."
    sleep 1
done

echo "Service UP!"
