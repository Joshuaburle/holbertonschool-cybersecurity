#!/bin/bash
set -eu

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

install -d -m 0755 /opt/sentinel
install -m 0755 sentinel.sh /opt/sentinel/sentinel.sh
install -m 0644 sentinel.conf /opt/sentinel/sentinel.conf

cp sentinel.service /etc/systemd/system/
cp sentinel.timer /etc/systemd/system/

systemctl daemon-reload
systemctl enable sentinel.timer
systemctl start sentinel.timer
