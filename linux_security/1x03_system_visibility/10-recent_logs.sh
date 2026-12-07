#!/bin/bash
LC_ALL=C awk 'BEGIN { now=systime(); for (i=0; i<=1800; i++) recent[strftime("%b %d %T", now-i)]=1 } /[[:space:]]sshd(\[[0-9]+\])?:/ && recent[sprintf("%s %02d %s", $1, $2, $3)]' "$1"
