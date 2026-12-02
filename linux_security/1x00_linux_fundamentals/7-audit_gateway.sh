#!/bin/bash
cat > /usr/local/bin/audit-read-secret <<'EOF'
#!/bin/bash
[ "$#" -eq 0 ] && exec /bin/cat -- /var/www/html/secret_config.php
EOF
chown root:root /usr/local/bin/audit-read-secret
chmod 755 /usr/local/bin/audit-read-secret
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/audit-read-secret\n' "$1" > /etc/sudoers.d/audit-read-secret
chown root:root /etc/sudoers.d/audit-read-secret
chmod 440 /etc/sudoers.d/audit-read-secret
visudo -cf /etc/sudoers.d/audit-read-secret
