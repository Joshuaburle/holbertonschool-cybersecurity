#!/bin/bash
IFS='.' read -ra ip <<< "$1"; IFS='.' read -ra mask <<< "$2"; for i in {0..3}; do printf "%d" "$(((ip[i] & mask[i]) | (~mask[i] & 255)))"; if [ "$i" -lt 3 ]; then printf "."; fi; done; echo
