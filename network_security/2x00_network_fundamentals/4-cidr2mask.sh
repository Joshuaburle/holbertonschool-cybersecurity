#!/bin/bash
for i in {0..3}; do bits=$(($1 - i * 8)); if [ "$bits" -ge 8 ]; then printf "255"; elif [ "$bits" -le 0 ]; then printf "0"; else printf "%d" "$((256 - 2**(8-bits)))"; fi; if [ "$i" -lt 3 ]; then printf "."; fi; done
