#!/bin/bash
for i in {0..3}; do bits=$(($1 - i * 8)); if [ "$bits" -ge 8 ]; then echo -n 255; elif [ "$bits" -le 0 ]; then echo -n 0; else echo "256-2^(8-$bits)" | bc | tr -d '\n'; fi; if [ "$i" -lt 3 ]; then printf "."; fi; done; echo
