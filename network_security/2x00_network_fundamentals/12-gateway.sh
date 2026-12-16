#!/bin/bash
ip route | awk '/^default via / {printf "%s", $3; exit}'
