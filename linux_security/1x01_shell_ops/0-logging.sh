#!/bin/bash
log_file="$1"; exec > "${log_file:-execution.log}" 2>&1 && { echo "Starting Task"; echo "Doing Work"; echo "Error: Work Failed" >&2; }
