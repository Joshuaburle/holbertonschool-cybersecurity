#!/bin/bash
traceroute -n "$1" | awk '/^[[:space:]]*[0-9]+[[:space:]]/ {hops=$1} END {printf "%s", hops}'
