#!/bin/bash
# Garante /proc, /sys, /dev e efivars montados no chroot do sistema instalado.
# Sem isso, grub-install / update-initramfs falham com
#   "cannot find a device for /boot/grub (is /dev mounted?)".
# Usado por postinstall.sh e grub-install-safe. Pode rodar várias vezes.
log="${ENSURE_MOUNTS_LOG:-/var/log/veredas-grub-install.log}"
say() { echo "$*" | tee -a "$log"; }

[ -r /proc/self/mountinfo ] || { say "== montando /proc"; mount -t proc proc /proc; }
[ -d /sys/class ]           || { say "== montando /sys";  mount -t sysfs sysfs /sys; }

rootdev="$(findmnt -no SOURCE / 2>/dev/null)"
rootdev="${rootdev%%[*}"   # btrfs: /dev/sda2[/@] -> /dev/sda2
if [ -z "$rootdev" ] || [ ! -b "$rootdev" ]; then
  say "== dispositivo da raiz '$rootdev' não existe em /dev; montando devtmpfs"
  mount -t devtmpfs devtmpfs /dev 2>&1 | tee -a "$log"
  mkdir -p /dev/pts && mount -t devpts devpts /dev/pts 2>/dev/null
fi

if [ -d /sys/firmware/efi ] && ! mountpoint -q /sys/firmware/efi/efivars; then
  say "== montando efivarfs"
  mount -t efivarfs efivarfs /sys/firmware/efi/efivars 2>&1 | tee -a "$log"
fi
true
