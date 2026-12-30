#!/bin/bash
# Roda DENTRO do chroot (chamado pelo build.sh). Instala e configura o sistema.
set -Eeuo pipefail
trap 'echo "[chroot] falhou na linha $LINENO" >&2' ERR

D=/tmp/rkdxos
# shellcheck disable=SC1090
source <(sed 's/\r$//' "$D/rkdxos.conf")
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8

log()  { printf '\n\033[1;35m[chroot] %s\033[0m\n' "$*"; }
list() { sed -e 's/\r$//' -e 's/#.*//' "$1" | tr -s ' \t' '\n' | sed '/^$/d'; }
install_pkgs() {
  apt-get install -y --no-install-recommends \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# "apt-cache show" aceita nomes virtuais ou substituídos; o madison só lista os instaláveis
available() { [ -n "$(apt-cache madison "$1" 2>/dev/null)" ]; }

# ------------------------------------------------------------------
log "Configuração básica"
# Impede que serviços sejam iniciados dentro do chroot
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d
chmod 755 /usr/sbin/policy-rc.d

echo "$HOSTNAME_DEFAULT" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1 localhost
127.0.1.1 $HOSTNAME_DEFAULT
::1       localhost ip6-localhost ip6-loopback
ff02::1   ip6-allnodes
ff02::2   ip6-allrouters
EOF

echo "# Repositórios em /etc/apt/sources.list.d/ubuntu.sources" > /etc/apt/sources.list
cat > /etc/apt/sources.list.d/ubuntu.sources <<EOF
Types: deb
URIs: $MIRROR
Suites: $CODENAME $CODENAME-updates $CODENAME-backports
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg

Types: deb
URIs: http://security.ubuntu.com/ubuntu
Suites: $CODENAME-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
EOF

apt-get update
apt-get -y -o Dpkg::Options::=--force-confold upgrade
install_pkgs apt-utils ca-certificates locales tzdata gnupg wget debconf-utils

# ------------------------------------------------------------------
log "Idioma, fuso e teclado"
locale-gen "$LOCALE" en_US.UTF-8
update-locale LANG="$LOCALE"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
echo "$TIMEZONE" > /etc/timezone
echo "keyboard-configuration keyboard-configuration/layoutcode string $KEYBOARD_LAYOUT" | debconf-set-selections

# ------------------------------------------------------------------
log "Kernel"
install_pkgs "$KERNEL_PKG"

log "Pacotes do sistema (base.list)"
mapfile -t PKGS < <(list "$D/base.list")
install_pkgs "${PKGS[@]}"

if [ "$DESKTOP" = trinity ]; then
  log "Repositório do Trinity (TDE)"
  # O pacote trinity-keyring põe a chave em /etc/apt/trusted.gpg.d e a mantém
  # atualizada. Antes de instalar o .deb baixado, confere a impressão digital.
  k=/tmp/rkdxos/trinity-keyring
  install -d "$k"
  wget -qO "$k/keyring.deb" "$TRINITY_KEYRING_URL"
  dpkg-deb -x "$k/keyring.deb" "$k/x"
  if ! gpg --show-keys --with-colons "$k"/x/etc/apt/trusted.gpg.d/*.gpg 2>/dev/null \
       | grep -q "^fpr:::::::::$TRINITY_KEY_FPR:"; then
    echo "[chroot] trinity-keyring.deb não contém a chave $TRINITY_KEY_FPR — abortando" >&2
    exit 1
  fi
  dpkg -i "$k/keyring.deb"
  cat > /etc/apt/sources.list.d/trinity.sources <<EOF
Types: deb
URIs: $TRINITY_REPO
Suites: $CODENAME
Components: main deps
Signed-By: /etc/apt/trusted.gpg.d/trinity-archive-keyring.gpg
EOF
  apt-get update

  log "Interface Trinity (pacotes do veredas-tde + desktop-trinity.list)"
  mapfile -t PKGS < <(list "$D/desktop-trinity.list")
  install_pkgs "$D"/debs/*.deb "${PKGS[@]}"
else
  log "Interface $DESKTOP (desktop-$DESKTOP.list)"
  mapfile -t PKGS < <(list "$D/desktop-$DESKTOP.list")
  # Pacotes .deb na GNOME Software: plugin separado nas versões novas do Ubuntu
  if [[ " ${PKGS[*]} " == *" gnome-software "* ]] && available gnome-software-plugin-deb; then
    PKGS+=(gnome-software-plugin-deb)
  fi
  # LXQt: as traduções vêm em pacotes separados, e nem todos existem em toda versão
  if [ "$DESKTOP" = lxqt ]; then
    for p in "${PKGS[@]}" lxqt-globalkeys libfm-qt libfm-qt6 qt6-translations; do
      if available "$p-l10n"; then PKGS+=("$p-l10n"); fi
    done
  fi
  install_pkgs "${PKGS[@]}"
fi

log "Pacotes da sessão live (live.list)"
mapfile -t PKGS < <(list "$D/live.list")
install_pkgs "${PKGS[@]}"

if [ -n "${EXTRA_PACKAGES:-}" ]; then
  log "Pacotes extras (EXTRA_PACKAGES)"
  read -ra PKGS <<< "$EXTRA_PACKAGES"
  install_pkgs "${PKGS[@]}"
fi

# ------------------------------------------------------------------
if [ "${INCLUDE_FIREFOX:-1}" = 1 ]; then
  log "Firefox (repositório da Mozilla, sem snap)"
  install -d -m 0755 /etc/apt/keyrings
  wget -qO /etc/apt/keyrings/packages.mozilla.org.asc https://packages.mozilla.org/apt/repo-signing-key.gpg
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
    > /etc/apt/sources.list.d/mozilla.list
  cat > /etc/apt/preferences.d/mozilla <<EOF
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF
  apt-get update
  install_pkgs firefox "firefox-l10n-${FIREFOX_L10N}"
fi

if [ "${ENABLE_FLATHUB:-1}" = 1 ]; then
  log "Flathub"
  flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
fi

# ------------------------------------------------------------------
log "Atalho do Calamares no menu → lançador do Veredas"
# O calamares.desktop do pacote usa "sudo -E calamares", mas o sudo-rs do Ubuntu
# 26.04 ignora o -E e o Calamares não abre (sem DISPLAY/XAUTHORITY).
# O pacote é removido no sistema instalado, então editar o arquivo basta.
f=/usr/share/applications/calamares.desktop
if [ -f "$f" ]; then
  sed -i 's|^Exec=.*|Exec=/usr/libexec/rkdxos/install-launcher.sh|' "$f"
fi

log "Pacotes GRUB guardados para o instalador (EFI ou BIOS)"
install -d /opt/rkdxos/debs
chown _apt /opt/rkdxos/debs 2>/dev/null || true
( cd /opt/rkdxos/debs && apt-get download grub-pc grub-gfxpayload-lists grub-efi-amd64 )
chown -R root:root /opt/rkdxos/debs

log "os-prober sem detecção de macOS"
# O 30_os-prober do GRUB cria 2 entradas "macOS" (32/64-bit, via xnu) para cada
# partição Apple que o os-prober acha, e elas não dão boot no macOS atual (APFS).
# Desviar o teste do macOS (dpkg-divert sobrevive a upgrades) mantém a detecção
# de Windows/outros Linux. No Mac, o macOS continua acessível segurando Option (⌥).
# O arquivo desviado PRECISA sair da pasta: o 50mounted-tests executa todo arquivo
# executável em mounted/* (um "20macosx.disabled" ali continuaria rodando).
off=/usr/lib/os-probes.disabled
install -d "$off"
for f in /usr/lib/os-probes/mounted/*macosx* /usr/lib/os-probes/*macosx*; do
  [ -e "$f" ] || continue
  case "$f" in
    *.disabled)  # desvio antigo (mesma pasta) de builds anteriores → desfaz
      dpkg-divert --quiet --local --rename --remove "${f%.disabled}" ;;
  esac
done
for f in /usr/lib/os-probes/mounted/*macosx /usr/lib/os-probes/*macosx; do
  [ -e "$f" ] || continue
  dpkg-divert --quiet --local --rename --divert "$off/$(basename "$f")" --add "$f"
done
if ls /usr/lib/os-probes/mounted/ /usr/lib/os-probes/ 2>/dev/null | grep -q macosx; then
  echo "[chroot] teste macosx do os-prober ainda presente" >&2; exit 1
fi

# ------------------------------------------------------------------
log "Identidade da distro"
divert() { dpkg-divert --quiet --local --rename --add "$1"; }
divert /usr/lib/os-release
cat > /usr/lib/os-release <<EOF
PRETTY_NAME="$DISTRO_NAME $DISTRO_VERSION"
NAME="$DISTRO_NAME"
VERSION_ID="$DISTRO_VERSION"
VERSION="$DISTRO_VERSION"
VERSION_CODENAME=$CODENAME
ID=$DISTRO_ID
ID_LIKE="ubuntu debian"
HOME_URL="$HOME_URL"
SUPPORT_URL="$SUPPORT_URL"
VENDOR_NAME="$DISTRO_AUTHOR"
UBUNTU_CODENAME=$CODENAME
LOGO=rkdxos
EOF
install -d /usr/share/doc/$DISTRO_ID
cat > /usr/share/doc/$DISTRO_ID/AUTHORS <<EOF
$DISTRO_NAME $DISTRO_VERSION
Criado por $DISTRO_AUTHOR <$DISTRO_AUTHOR_EMAIL>
Baseado no Ubuntu ($CODENAME).
EOF
divert /etc/issue
printf '%s %s \\n \\l\n\n' "$DISTRO_NAME" "$DISTRO_VERSION" > /etc/issue
divert /etc/issue.net
echo "$DISTRO_NAME $DISTRO_VERSION" > /etc/issue.net

# Mensagem após o login no TTY (pam_motd): /etc/legal + /etc/update-motd.d/*.
# O 00-header original usa lsb_release (que continua "Ubuntu" de propósito), então
# ele é trocado por um que lê o os-release acima. Scripts com links/propaganda do
# Ubuntu são desviados para FORA da pasta (o pam_motd roda tudo que fica lá).
# Avisos úteis (atualizações, reboot necessário, fsck) continuam.
divert /etc/legal
cat > /etc/legal <<EOF

O $DISTRO_NAME é baseado no Ubuntu. Os programas incluídos são software livre;
os termos de cada um estão em /usr/share/doc/*/copyright.

O $DISTRO_NAME é fornecido SEM QUALQUER GARANTIA, na extensão permitida pela lei.

EOF
motd_off=/usr/lib/rkdxos/motd.disabled
install -d "$motd_off"
for f in 00-header 10-help-text 50-motd-news 88-esm-announce \
         91-contract-ua-esm-status 91-release-upgrade; do
  [ -e "/etc/update-motd.d/$f" ] || continue
  dpkg-divert --quiet --local --rename --divert "$motd_off/$f" --add "/etc/update-motd.d/$f"
done
cat > /etc/update-motd.d/00-header <<'EOF'
#!/bin/sh
# Cabeçalho do MOTD do Veredas (gerado por scripts/chroot-setup.sh).
. /etc/os-release
printf 'Bem-vindo ao %s (%s %s %s)\n' "$PRETTY_NAME" "$(uname -o)" "$(uname -r)" "$(uname -m)"
printf '\n * Site:  %s\n * Ajuda: %s\n' "$HOME_URL" "$SUPPORT_URL"
EOF
chmod 755 /etc/update-motd.d/00-header
[ -f /etc/default/motd-news ] && sed -i 's/^ENABLED=.*/ENABLED=0/' /etc/default/motd-news
for f in 10-help-text 50-motd-news 88-esm-announce 91-contract-ua-esm-status 91-release-upgrade; do
  if [ -e "/etc/update-motd.d/$f" ]; then
    echo "[chroot] motd do Ubuntu ainda presente: $f" >&2; exit 1
  fi
done
if grep -qi ubuntu /etc/update-motd.d/00-header; then
  echo "[chroot] 00-header do motd ainda cita Ubuntu" >&2; exit 1
fi

# Papel de parede padrão do Plasma (área de trabalho e tela de bloqueio):
# vem de [Wallpaper] Image= no "defaults" de cada tema global. Desviado com
# dpkg-divert para sobreviver a atualizações do plasma-workspace.
#  (No Trinity o papel de parede padrão vem do veredas-tde-settings.)
wp_pkg="$(cat /usr/share/rkdxos/default-wallpaper-package 2>/dev/null)"
if [ "$DESKTOP" = plasma ] && [ -n "$wp_pkg" ] && [ -d "/usr/share/wallpapers/$wp_pkg" ]; then
  for d in /usr/share/plasma/look-and-feel/*/contents/defaults; do
    [ -e "$d" ] || continue
    divert "$d"
    sed "s|^Image=.*|Image=$wp_pkg|" "$d.distrib" > "$d"
  done
fi

# Sessão de cada interface: usada na tela de login e no login automático da ISO
# live (lida pelo 99rkdxos_autologin)
session="$DESKTOP"
if [ "$DESKTOP" = budgie ]; then session=budgie-desktop; fi
install -d /usr/share/rkdxos
echo "$session" > /usr/share/rkdxos/session

# XFCE, Cinnamon, LXQt e Budgie: papel de parede do Veredas na tela de login
# (theme.conf.user prevalece sobre o theme.conf do pacote) e sessão já escolhida nela.
wp="$(cat /usr/share/rkdxos/default-wallpaper)"
case "$DESKTOP" in xfce|cinnamon|lxqt|budgie)
  sf="/usr/share/xsessions/$session.desktop"
  [ -f "$sf" ] || sf="/usr/share/wayland-sessions/$session.desktop"
  [ -f "$sf" ] || { echo "[chroot] sessão $session não encontrada" >&2; exit 1; }
  sed -i 's/^Current=.*/Current=maldives/' /etc/sddm.conf.d/kde_settings.conf
  printf '[General]\nbackground=%s\n' "$wp" > /usr/share/sddm/themes/maldives/theme.conf.user
  install -d -o sddm -g sddm /var/lib/sddm
  printf '[Last]\nSession=%s\n' "$sf" > /var/lib/sddm/state.conf
  chown sddm:sddm /var/lib/sddm/state.conf ;;
esac

# Papel de parede da área de trabalho e ícones. O do XFCE depende do monitor:
# é aplicado no first-login.sh.
case "$DESKTOP" in
  cinnamon|budgie|gnome)
    uri="$(python3 -c 'import sys, urllib.parse as u; print("file://" + u.quote(sys.argv[1]))' "$wp")"
    if [ "$DESKTOP" = cinnamon ]; then
      cat <<EOF
[org.cinnamon.desktop.background]
picture-uri='$uri'

[org.cinnamon.desktop.interface]
icon-theme='Mint-Y'
EOF
    elif [ "$DESKTOP" = gnome ]; then
      # O GNOME não tem ícones na área de trabalho: o instalador da ISO live vai para
      # os favoritos (no sistema instalado o atalho não existe e o GNOME o ignora)
      cat <<EOF
[org.gnome.desktop.background:GNOME]
picture-uri='$uri'
picture-uri-dark='$uri'

[org.gnome.desktop.screensaver:GNOME]
picture-uri='$uri'

[org.gnome.shell:GNOME]
favorite-apps=['rkdxos-install.desktop', 'firefox.desktop', 'org.gnome.Nautilus.desktop', 'org.gnome.Terminal.desktop', 'org.gnome.Software.desktop']
EOF
    else
      cat <<EOF
[org.gnome.desktop.background:Budgie]
picture-uri='$uri'
picture-uri-dark='$uri'

[org.gnome.desktop.screensaver:Budgie]
picture-uri='$uri'

[org.gnome.desktop.interface:Budgie]
icon-theme='Papirus'
EOF
    fi > /usr/share/glib-2.0/schemas/90_rkdxos.gschema.override
    glib-compile-schemas /usr/share/glib-2.0/schemas ;;
  lxqt)
    # só as chaves que mudam: o resto vem de /usr/share/lxqt e /usr/share/pcmanfm-qt
    install -d /etc/xdg/lxqt /etc/xdg/pcmanfm-qt/lxqt
    printf '[General]\nwindow_manager=openbox\n' > /etc/xdg/lxqt/session.conf
    printf '[General]\nicon_theme=Papirus\n' > /etc/xdg/lxqt/lxqt.conf
    printf '[Desktop]\nWallpaper=%s\nWallpaperMode=zoom\n' "$wp" > /etc/xdg/pcmanfm-qt/lxqt/settings.conf ;;
esac

cat > /etc/default/keyboard <<EOF
XKBMODEL="pc105"
XKBLAYOUT="$KEYBOARD_LAYOUT"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

cat > /etc/casper.conf <<EOF
export USERNAME="$LIVE_USER"
export USERFULLNAME="Sessão live"
export HOST="$HOSTNAME_DEFAULT"
export BUILD_SYSTEM="Ubuntu"
export FLAVOUR="$DISTRO_NAME"
EOF

# ------------------------------------------------------------------
log "Serviços"
if [ "$DESKTOP" = trinity ]; then
  # tdm.service só sobe se este arquivo apontar para o tdm (ExecStartPre do serviço)
  echo /opt/trinity/bin/tdm > /etc/X11/default-display-manager
  systemctl enable NetworkManager.service tdm.service || true
elif [ "$DESKTOP" = gnome ]; then
  echo /usr/sbin/gdm3 > /etc/X11/default-display-manager
  ln -sf /usr/lib/systemd/system/gdm3.service /etc/systemd/system/display-manager.service
  systemctl enable NetworkManager.service || true
  # logo do Veredas na tela de login
  f=/etc/gdm3/greeter.dconf-defaults
  if [ -f "$f" ]; then
    printf "\n[org/gnome/login-screen]\nlogo='/usr/share/rkdxos/plymouth/logo.png'\n" >> "$f"
  fi
else
  systemctl enable NetworkManager.service sddm.service || true
fi
systemctl set-default graphical.target

# O hook do initramfs do Ubuntu só copia plymouthd/plymouth para o initrd se houver
# um tema nas alternativas default.plymouth/text.plymouth. O postinst do
# plymouth-theme-breeze remove essas alternativas, e o plymouth-theme-spinner (que
# as cria) não entra com --no-install-recommends → "plymouthd not found" no boot.
t=/usr/share/plymouth/themes
if [ "$DESKTOP" = trinity ]; then
  log "Tema do plymouth (Veredas)"
  # a alternativa é registrada pelo veredas-tde-artwork; aqui só garante a escolha
  update-alternatives --set default.plymouth $t/veredas/veredas.plymouth
  update-alternatives --install $t/text.plymouth text.plymouth $t/text/text.plymouth 50
  update-alternatives --set text.plymouth $t/text/text.plymouth
else
  log "Tema do plymouth (Breeze)"
  update-alternatives --install $t/default.plymouth default.plymouth $t/breeze/breeze.plymouth 150
  update-alternatives --set default.plymouth $t/breeze/breeze.plymouth
  update-alternatives --install $t/text.plymouth text.plymouth $t/breeze-text/breeze-text.plymouth 150
  update-alternatives --set text.plymouth $t/breeze-text/breeze-text.plymouth
  # O breeze grava no título o PRETTY_NAME da máquina em que o Ubuntu compilou o
  # pacote, que ainda estava em desenvolvimento → "Ubuntu ... (development branch)".
  s=$t/breeze/breeze.script
  divert "$s"
  sed "s|^\([[:space:]]*global\.title\.text[[:space:]]*=\).*|\1 \"$DISTRO_NAME $DISTRO_VERSION\";|" "$s.distrib" > "$s"
  grep -q "\"$DISTRO_NAME $DISTRO_VERSION\"" "$s" || { echo "[chroot] título do breeze.script não foi trocado" >&2; exit 1; }
  # Logo do Plasma → logo da distro (gerado do assets/logo.svg pelo build.sh)
  for img in $t/breeze/images/plasma.logo.png $t/breeze/images/16bit/plasma.logo.png; do
    divert "$img"
    install -m 0644 /usr/share/rkdxos/plymouth/logo.png "$img"
  done
fi

log "initramfs (com casper)"
# -u só atualiza um initrd existente; se o kernel não gerou o dele, é preciso criar (-c)
for kver in $(ls /usr/lib/modules); do
  if [ -e "/boot/initrd.img-$kver" ]; then
    update-initramfs -u -k "$kver"
  else
    update-initramfs -c -k "$kver"
  fi
done
ls /boot/initrd.img-* >/dev/null 2>&1 || { echo "[chroot] initrd não foi gerado" >&2; exit 1; }

# ------------------------------------------------------------------
log "Limpeza"
apt-get -y autoremove --purge
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/*.bin /root/.cache
rm -f /usr/sbin/policy-rc.d
: > /etc/machine-id
rm -f /var/lib/dbus/machine-id
find /var/log -type f -exec truncate -s 0 {} +

log "Pronto"
