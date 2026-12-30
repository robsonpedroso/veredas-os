#!/bin/sh
# Só na ISO live: coloca o atalho "Instalar" na área de trabalho.
grep -qw 'boot=casper' /proc/cmdline || exit 0

xdg-user-dirs-update >/dev/null 2>&1 || true
desk="$(xdg-user-dir DESKTOP 2>/dev/null)"
[ -n "$desk" ] || desk="$HOME/Desktop"
mkdir -p "$desk"
cp /usr/share/applications/rkdxos-install.desktop "$desk/"
chmod +x "$desk/rkdxos-install.desktop"

# XFCE e LXQt: marca o atalho como confiável (senão ele pergunta antes de abrir)
case ":${XDG_CURRENT_DESKTOP:-}:" in
  *:XFCE:*)
    sum="$(sha256sum "$desk/rkdxos-install.desktop" | cut -d' ' -f1)"
    gio set -t string "$desk/rkdxos-install.desktop" metadata::xfce-exe-checksum "$sum" || true ;;
  *:LXQt:*)
    gio set -t string "$desk/rkdxos-install.desktop" metadata::trust true || true ;;
esac
