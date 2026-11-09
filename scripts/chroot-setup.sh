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

log "Pacotes do sistema (desktop.list)"
mapfile -t PKGS < <(list "$D/desktop.list")
install_pkgs "${PKGS[@]}"

log "Pacotes da sessão live (live.list)"
mapfile -t PKGS < <(list "$D/live.list")
install_pkgs "${PKGS[@]}"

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
for f in /usr/lib/os-probes/mounted/*macosx /usr/lib/os-probes/*macosx; do
  [ -e "$f" ] || continue
  dpkg-divert --quiet --local --rename --divert "$f.disabled" --add "$f"
done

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
UBUNTU_CODENAME=$CODENAME
LOGO=rkdxos
EOF
divert /etc/issue
printf '%s %s \\n \\l\n\n' "$DISTRO_NAME" "$DISTRO_VERSION" > /etc/issue
divert /etc/issue.net
echo "$DISTRO_NAME $DISTRO_VERSION" > /etc/issue.net

# Papel de parede padrão do Plasma (área de trabalho e tela de bloqueio):
# vem de [Wallpaper] Image= no "defaults" de cada tema global. Desviado com
# dpkg-divert para sobreviver a atualizações do plasma-workspace.
wp_pkg="$(cat /usr/share/rkdxos/default-wallpaper-package 2>/dev/null)"
if [ -n "$wp_pkg" ] && [ -d "/usr/share/wallpapers/$wp_pkg" ]; then
  for d in /usr/share/plasma/look-and-feel/*/contents/defaults; do
    [ -e "$d" ] || continue
    divert "$d"
    sed "s|^Image=.*|Image=$wp_pkg|" "$d.distrib" > "$d"
  done
fi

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
systemctl enable NetworkManager.service sddm.service || true
systemctl set-default graphical.target

log "Tema do plymouth (Breeze)"
# O hook do initramfs do Ubuntu só copia plymouthd/plymouth para o initrd se houver
# um tema nas alternativas default.plymouth/text.plymouth. O postinst do
# plymouth-theme-breeze remove essas alternativas, e o plymouth-theme-spinner (que
# as cria) não entra com --no-install-recommends → "plymouthd not found" no boot.
t=/usr/share/plymouth/themes
update-alternatives --install $t/default.plymouth default.plymouth $t/breeze/breeze.plymouth 150
update-alternatives --set default.plymouth $t/breeze/breeze.plymouth
update-alternatives --install $t/text.plymouth text.plymouth $t/breeze-text/breeze-text.plymouth 150
update-alternatives --set text.plymouth $t/breeze-text/breeze-text.plymouth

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
