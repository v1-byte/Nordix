#!/bin/sh
# OpenSSH di port 8022. Port 22 (<1024) tidak bisa dibuka aplikasi Android, root semu tidak membantu.
# Login hanya dengan kunci: taruh kunci publik Anda di /root/.ssh/authorized_keys.
set -e
PORT=8022

[ -x /usr/sbin/sshd ] || { echo "PAKET_KURANG: openssh (jalankan: nordix-setup)"; exit 1; }

mkdir -p /run/sshd /root/.ssh
chmod 700 /root/.ssh
touch /root/.ssh/authorized_keys
chmod 600 /root/.ssh/authorized_keys
ssh-keygen -A >/dev/null

# Opsi di baris perintah mengalahkan sshd_config.
/usr/sbin/sshd -p "$PORT" -o PermitRootLogin=prohibit-password -o PidFile=/run/sshd/nordix.pid
echo "SSH berjalan di port $PORT (login root hanya dengan kunci)."
