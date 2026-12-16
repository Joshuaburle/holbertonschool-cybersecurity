#!/bin/bash
if ip route get "$1" | grep -qw "via"; then printf "REMOTE"; else printf "LOCAL"; fi
