#!/bin/bash
ps -e -o pid=,comm= --sort=-pcpu | awk 'NR == 1 { print $1, $2; exit }'
