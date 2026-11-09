#!/bin/sh
# Só na ISO live: coloca o atalho "Instalar" na área de trabalho.
grep -qw 'boot=casper' /proc/cmdline || exit 0

xdg-user-dirs-update >/dev/null 2>&1 || true
desk="$(xdg-user-dir DESKTOP 2>/dev/null)"
[ -n "$desk" ] || desk="$HOME/Desktop"
mkdir -p "$desk"
cp /usr/share/applications/rkdxos-install.desktop "$desk/"
chmod +x "$desk/rkdxos-install.desktop"
