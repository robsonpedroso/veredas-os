#!/bin/sh
# Executado no primeiro login de cada usuário:
#  1) copia os papéis de parede de exemplo para ~/Imagens/Papéis de parede
#  2) aplica o papel de parede padrão da distro
flag="${XDG_CONFIG_HOME:-$HOME/.config}/rkdxos-first-login-done"
[ -e "$flag" ] && exit 0

# 1) Exemplos na pasta de imagens do usuário (nome localizado: "Imagens")
src=/usr/share/rkdxos/wallpapers
if [ -n "$(ls -A "$src" 2>/dev/null)" ]; then
  xdg-user-dirs-update >/dev/null 2>&1 || true
  pics="$(xdg-user-dir PICTURES 2>/dev/null)"
  { [ -n "$pics" ] && [ "$pics" != "$HOME" ]; } || pics="$HOME/Pictures"
  dest="$pics/Papéis de parede"
  mkdir -p "$dest"
  cp -n "$src"/* "$dest"/ 2>/dev/null || true
fi

# 2) Papel de parede padrão (espera o plasmashell subir)
#    No Trinity (TDE) o padrão já vem do perfil do Veredas (veredas-tde-settings).
case ":${XDG_CURRENT_DESKTOP:-}:" in
  *:TDE:*|*:Trinity:*)
    mkdir -p "$(dirname "$flag")"
    touch "$flag"
    exit 0 ;;
esac

wp="$(cat /usr/share/rkdxos/default-wallpaper 2>/dev/null)"
[ -n "$wp" ] || wp=/usr/share/wallpapers/rkdxos/contents/images/1920x1080.png

i=0
while [ $i -lt 30 ] && ! pgrep -u "$(id -u)" -x plasmashell >/dev/null; do
  sleep 1; i=$((i + 1))
done
sleep 2

if plasma-apply-wallpaperimage "$wp" >/dev/null 2>&1; then
  mkdir -p "$(dirname "$flag")"
  touch "$flag"
fi
