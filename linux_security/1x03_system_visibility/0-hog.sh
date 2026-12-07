#!/bin/bash
ps -eo pid=,comm= --sort=-pcpu | awk 'NR == 1 { print $1, $2; exit }'
