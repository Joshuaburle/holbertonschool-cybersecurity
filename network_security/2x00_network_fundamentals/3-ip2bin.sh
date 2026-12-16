#!/bin/bash
IFS='.' read -ra ip <<< "$1"; for i in {0..3}; do printf "%08d" "$(echo "obase=2; ${ip[$i]}" | bc)"; if [ "$i" -lt 3 ]; then printf "."; fi; done; echo
