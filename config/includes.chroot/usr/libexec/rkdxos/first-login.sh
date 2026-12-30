#!/bin/sh
# Executado no primeiro login de cada usuário:
#  1) copia os papéis de parede de exemplo para ~/Imagens/Papéis de parede
#  1b) importa os livros de exemplo (assets/books/) na biblioteca do Calibre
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

# 1b) Livros de assets/books/ → biblioteca do Calibre (uma vez por usuário, em 2º plano)
# books=/usr/share/rkdxos/books
# cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
# books_flag="$cfg/rkdxos-books-done"
# if [ ! -e "$books_flag" ] && [ -n "$(ls -A "$books" 2>/dev/null)" ] \
#    && command -v calibredb >/dev/null 2>&1; then
#   (
#     lib="$HOME/Biblioteca do Calibre"
#     mkdir -p "$lib" "$cfg/calibre"
#     # aponta o Calibre para essa biblioteca (o assistente de boas-vindas já a sugere)
#     [ -e "$cfg/calibre/global.py.json" ] \
#       || printf '{\n  "library_path": "%s"\n}\n' "$lib" > "$cfg/calibre/global.py.json"
#     if QT_QPA_PLATFORM=offscreen calibredb add --recurse --library-path "$lib" "$books" \
#          >"$cfg/calibre/rkdxos-import.log" 2>&1; then
#       touch "$books_flag"
#     fi
#   ) &
# fi

# 2) Papel de parede padrão (espera o plasmashell subir)
#    No Trinity (TDE) o padrão já vem do perfil do Veredas (veredas-tde-settings);
#    no Cinnamon, no Budgie, no LXQt e no GNOME, dos padrões gravados pelo chroot-setup.sh.
case ":${XDG_CURRENT_DESKTOP:-}:" in
  *:TDE:*|*:Trinity:*|*:X-Cinnamon:*|*:Budgie:*|*:LXQt:*|*:GNOME:*)
    mkdir -p "$(dirname "$flag")"
    touch "$flag"
    exit 0 ;;
esac

wp="$(cat /usr/share/rkdxos/default-wallpaper 2>/dev/null)"
[ -n "$wp" ] || wp=/usr/share/wallpapers/rkdxos/contents/images/1920x1080.png

# XFCE: o papel de parede é guardado por monitor e por área de trabalho
case ":${XDG_CURRENT_DESKTOP:-}:" in
  *:XFCE:*)
    def() { xfconf-query -c "$1" -p "$2" -n -t string -s "$3" 2>/dev/null || xfconf-query -c "$1" -p "$2" -s "$3"; }
    ok=0
    for m in $(xrandr --listactivemonitors 2>/dev/null | awk 'NR > 1 { print $NF }'); do
      for w in 0 1 2 3; do
        def xfce4-desktop "/backdrop/screen0/monitor$m/workspace$w/last-image" "$wp" && ok=1
      done
    done
    def xsettings /Net/ThemeName Greybird
    def xsettings /Net/IconThemeName elementary-xfce
    def xfwm4 /general/theme Greybird
    if [ $ok = 1 ]; then
      mkdir -p "$(dirname "$flag")"
      touch "$flag"
    fi
    exit 0 ;;
esac

i=0
while [ $i -lt 30 ] && ! pgrep -u "$(id -u)" -x plasmashell >/dev/null; do
  sleep 1; i=$((i + 1))
done
sleep 2

if plasma-apply-wallpaperimage "$wp" >/dev/null 2>&1; then
  mkdir -p "$(dirname "$flag")"
  touch "$flag"
fi
