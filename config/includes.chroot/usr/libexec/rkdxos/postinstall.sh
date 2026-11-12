#!/bin/bash
# Executado pelo Calamares DENTRO do sistema recém-instalado,
# antes de criar o usuário. Remove o que só serve na ISO live.
export DEBIAN_FRONTEND=noninteractive

# 0) /proc, /sys, /dev montados (vale também para as etapas seguintes do Calamares)
/usr/libexec/rkdxos/ensure-mounts.sh

# 1) Pacote GRUB "completo" certo para o firmware (mantém o boot atualizável)
if [ -d /sys/firmware/efi ]; then
  pkgs="grub-efi-amd64"
else
  pkgs="grub-pc grub-gfxpayload-lists"
fi
debs=()
for p in $pkgs; do
  dpkg -s "$p" 2>/dev/null | grep -q '^Status: install ok installed' && continue
  d="$(ls /opt/rkdxos/debs/"${p}"_*.deb 2>/dev/null | head -n1)"
  [ -n "$d" ] && debs+=("$d")
done
if [ ${#debs[@]} -gt 0 ]; then
  apt-get install -y --no-install-recommends "${debs[@]}" || echo "aviso: falha ao instalar: $pkgs"
fi

# 2) Remove instalador e ferramentas live
apt-get -y purge calamares casper || true
apt-get -y autoremove --purge || true

rm -rf /etc/calamares /opt/rkdxos /etc/casper.conf \
       /etc/xdg/autostart/rkdxos-live.desktop \
       /usr/libexec/rkdxos/live-session.sh \
       /usr/libexec/rkdxos/install-launcher.sh \
       /usr/share/applications/rkdxos-install.desktop \
       /etc/initramfs-tools/scripts/casper-bottom/99rkdxos_autologin

# 3) Edição Trinity: TDM como tela de login, sem login automático
#    (o autologin da sessão live é escrito só na memória pelo casper,
#     mas garante caso alguém tenha mudado o tdmrc da imagem)
if [ -x /opt/trinity/bin/tdm ]; then
  echo /opt/trinity/bin/tdm > /etc/X11/default-display-manager
  if [ -f /etc/trinity/tdm/tdmrc ] && [ -x /usr/lib/veredas/veredas-ini-set ]; then
    /usr/lib/veredas/veredas-ini-set /etc/trinity/tdm/tdmrc "X-:0-Core" AutoLoginEnable false
  fi
fi

rm -f "$0"
exit 0
