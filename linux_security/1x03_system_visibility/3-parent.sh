#!/bin/bash
ps -p "$1" -o ppid= | awk '{ print $1 }'
