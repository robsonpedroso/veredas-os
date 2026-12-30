#!/bin/sh
# Abre o Calamares (como root) a partir da sessão live.
#
# O sudo do Ubuntu 26.04 é o sudo-rs: ele IGNORA o "sudo -E" e zera o ambiente.
# Sem DISPLAY/XAUTHORITY o Calamares não conecta no X e morre calado — no TDM
# o cookie do X fica no home do usuário, então no Trinity o instalador não abria.
# Aqui as variáveis da sessão gráfica vão explícitas (--preserve-env=lista).

log="${XDG_CACHE_HOME:-$HOME/.cache}/rkdxos-installer.log"
mkdir -p "$(dirname "$log")" 2>/dev/null || log=/tmp/rkdxos-installer.log

if [ -z "$XAUTHORITY" ] && [ -r "$HOME/.Xauthority" ]; then
  XAUTHORITY="$HOME/.Xauthority"
  export XAUTHORITY
fi

# Reserva: libera o X para o root local caso o cookie não sirva
if [ -n "$DISPLAY" ] && command -v xhost >/dev/null 2>&1; then
  xhost +si:localuser:root >/dev/null 2>&1 || true
fi

vars=DISPLAY,XAUTHORITY,WAYLAND_DISPLAY,XDG_RUNTIME_DIR,XDG_SESSION_TYPE,XDG_CURRENT_DESKTOP,LANG,LANGUAGE,LC_ALL,LC_MESSAGES

{
  echo "== $(date) =="
  echo "DISPLAY=$DISPLAY XAUTHORITY=$XAUTHORITY WAYLAND_DISPLAY=$WAYLAND_DISPLAY"
} >>"$log" 2>/dev/null

sudo -n --preserve-env="$vars" calamares "$@" >>"$log" 2>&1
rc=$?

if [ $rc -ne 0 ]; then
  msg="O instalador fechou com erro (código $rc). Detalhes em: $log"
  if command -v kdialog >/dev/null 2>&1; then
    kdialog --error "$msg" >/dev/null 2>&1
  elif [ -x /opt/trinity/bin/kdialog ]; then
    /opt/trinity/bin/kdialog --error "$msg" >/dev/null 2>&1
  elif command -v zenity >/dev/null 2>&1; then
    zenity --error --text="$msg" >/dev/null 2>&1
  fi
fi
exit $rc
