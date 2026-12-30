#!/usr/bin/env bash
# =============================================================
#  build.sh — gera a ISO do rkdxOS a partir do Ubuntu
#  Uso:  sudo bash build.sh [build|menu|iso|clean|shell]
#        sudo DESKTOP=trinity bash build.sh   (ou plasma, xfce, cinnamon, lxqt, budgie, gnome)
#  Rodar em Linux (ou WSL2). Precisa de ~15 GB livres em $WORK.
# =============================================================
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck disable=SC1090
source <(sed 's/\r$//' "$ROOT/config/rkdxos.conf")

case "$DESKTOP" in plasma|trinity|xfce|cinnamon|lxqt|budgie|gnome) ;; *) echo "DESKTOP inválido: '$DESKTOP' (use plasma, trinity, xfce, cinnamon, lxqt, budgie ou gnome)" >&2; exit 1 ;; esac

echo "Veredas $DISTRO_VERSION ($DESKTOP) — build.sh"

WORK="${WORK:-/var/tmp/${DISTRO_ID}-build${ISO_EDITION}}"   # NÃO use /mnt/c ou /mnt/d (NTFS quebra permissões)
CHROOT="$WORK/chroot"
IMAGE="$WORK/image"
OUT="${OUT:-$ROOT/out}"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31m[erro] %s\033[0m\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
Uso: sudo bash build.sh [comando]
  build   (padrão) gera a ISO do zero
  menu    escolhe as opções em um menu, salva no rkdxos.conf e gera a ISO
  iso     só refaz a ISO a partir do chroot já construído (rápido)
  clean   apaga a pasta de trabalho ($WORK)
  shell   abre um shell dentro do chroot já construído
EOF
}

# ------------------------------------------------------------------
MOUNTS=(dev dev/pts proc sys run)
mount_chroot() {
  mountpoint -q "$CHROOT/dev"     || mount --bind /dev "$CHROOT/dev"
  mountpoint -q "$CHROOT/dev/pts" || mount --bind /dev/pts "$CHROOT/dev/pts"
  mountpoint -q "$CHROOT/proc"    || mount -t proc proc "$CHROOT/proc"
  mountpoint -q "$CHROOT/sys"     || mount -t sysfs sysfs "$CHROOT/sys"
  mountpoint -q "$CHROOT/run"     || mount -t tmpfs tmpfs "$CHROOT/run"
}
umount_chroot() {
  local i
  for (( i=${#MOUNTS[@]}-1; i>=0; i-- )); do
    if mountpoint -q "$CHROOT/${MOUNTS[i]}" 2>/dev/null; then
      umount -lf "$CHROOT/${MOUNTS[i]}" || true
    fi
  done
}

host_deps() {
  log "Verificando dependências do host"
  local pkgs=(debootstrap squashfs-tools xorriso grub-common grub-pc-bin grub-efi-amd64-bin
              mtools dosfstools librsvg2-bin rsync file)
  # edição Trinity: baixa os .deb da release (curl) ou compila da pasta local (dpkg-dev...)
  if [ "$DESKTOP" = trinity ]; then
    if [ -n "$INTERFACE_REPO" ]; then pkgs+=(curl ca-certificates); else pkgs+=(dpkg-dev debhelper fakeroot); fi
  fi
  local missing=() p
  for p in "${pkgs[@]}"; do dpkg -s "$p" &>/dev/null || missing+=("$p"); done
  if [ ${#missing[@]} -gt 0 ]; then
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${missing[@]}"
  fi
  # debootstrap antigo (ex.: host 22.04) pode não conhecer o codinome
  if [ ! -e "/usr/share/debootstrap/scripts/$CODENAME" ]; then
    ln -s gutsy "/usr/share/debootstrap/scripts/$CODENAME"
  fi
}

bootstrap() {
  log "debootstrap: Ubuntu $CODENAME ($ARCH) mínimo"
  umount_chroot
  rm -rf "$WORK"
  install -d "$CHROOT" "$OUT"
  debootstrap --arch="$ARCH" --variant=minbase \
    --components=main,restricted,universe,multiverse \
    "$CODENAME" "$CHROOT" "$MIRROR"
}

apply_overlay() {
  log "Copiando arquivos personalizados (config/includes.chroot)"
  local src="$ROOT/config/includes.chroot"
  rsync -a --chown=root:root --chmod=D0755,F0644 "$src/" "$CHROOT/"
  # Substitui marcadores e remove CRLF (caso arquivos sejam editados no Windows)
  (cd "$src" && find . -type f -print0) | while IFS= read -r -d '' f; do
    sed -i -e 's/\r$//' \
           -e "s|@DISTRO_NAME@|$DISTRO_NAME|g" \
           -e "s|@DISTRO_VERSION@|$DISTRO_VERSION|g" \
           -e "s|@DISTRO_AUTHOR@|$DISTRO_AUTHOR|g" \
           -e "s|@DISTRO_AUTHOR_EMAIL@|$DISTRO_AUTHOR_EMAIL|g" \
           -e "s|@HOME_URL@|$HOME_URL|g" \
           -e "s|@RELEASE_NOTES_URL@|$RELEASE_NOTES_URL|g" \
           -e "s|@DONATE_URL@|$DONATE_URL|g" \
           -e "s|@SUPPORT_URL@|$SUPPORT_URL|g" "$CHROOT/${f#./}"
  done
  chmod 0755 "$CHROOT"/usr/libexec/rkdxos/*.sh "$CHROOT"/usr/libexec/rkdxos/grub-install-safe \
             "$CHROOT"/etc/initramfs-tools/scripts/casper-bottom/*
  if [ "$DESKTOP" = trinity ] || [ "$DESKTOP" = gnome ]; then
    # Sem SDDM (Trinity usa TDM; GNOME, GDM): tira o módulo displaymanager do Calamares
    # (o gerenciador de login já é o padrão e o sistema instalado não tem autologin)
    sed -i '/^[[:space:]]*- displaymanager[[:space:]]*$/d' "$CHROOT/etc/calamares/settings.conf"
    rm -rf "$CHROOT/etc/sddm.conf.d" "$CHROOT/etc/calamares/modules/displaymanager.conf"
  fi
}

# Edição Trinity: pacotes do veredas-tde (visual + configs + meta-pacote) em $WORK/interface-debs
#   INTERFACE_REPO preenchido → baixa os .deb da release v$INTERFACE_VERSION
#   INTERFACE_REPO vazio      → compila a partir da pasta local INTERFACE_DIR
build_interface_debs() {
  [ "$DESKTOP" = trinity ] || return 0
  rm -rf "$WORK/interface-debs"
  install -d "$WORK/interface-debs"
  if [ -n "$INTERFACE_REPO" ]; then
    fetch_interface_release
  elif [ -n "$INTERFACE_DIR" ]; then
    build_interface_local
  else
    die "edição Trinity: defina INTERFACE_REPO ou INTERFACE_DIR em config/rkdxos.conf"
  fi
  ls "$WORK"/interface-debs/*.deb >/dev/null 2>&1 || die "nenhum .deb em $WORK/interface-debs"
}

fetch_interface_release() {
  local d="$WORK/interface-debs" base f
  base="${INTERFACE_REPO%/}"; base="${base%.git}/releases/download/v$INTERFACE_VERSION"
  log "Baixando os pacotes da interface Trinity (${INTERFACE_REPO##*/} v$INTERFACE_VERSION)"
  curl -fsSL --retry 3 "$base/SHA256SUMS" -o "$d/SHA256SUMS" \
    || die "não consegui baixar $base/SHA256SUMS (confira INTERFACE_REPO e INTERFACE_VERSION)"
  while IFS= read -r f; do
    case "$f" in */*|'') die "nome inválido no SHA256SUMS: '$f'" ;; *.deb) ;; *) continue ;; esac
    echo "    $f"
    curl -fsSL --retry 3 "$base/$f" -o "$d/$f" || die "falha ao baixar $base/$f"
  done < <(awk '{ sub(/^\*/, "", $2); print $2 }' "$d/SHA256SUMS" | sed 's/\r$//')
  (cd "$d" && sha256sum --quiet -c SHA256SUMS) || die "checksum dos pacotes da interface não confere"
  rm -f "$d/SHA256SUMS"
}

build_interface_local() {
  local dir="$INTERFACE_DIR"
  case "$dir" in /*) ;; *) dir="$ROOT/$dir" ;; esac
  [ -f "$dir/build-debs.sh" ] || die "INTERFACE_DIR='$INTERFACE_DIR' não tem build-debs.sh (projeto veredas-tde)"
  log "Gerando os pacotes da interface Trinity a partir da pasta local ($dir)"
  bash "$dir/build-debs.sh" "$WORK/interface-debs"
}

render_artwork() {
  log "Gerando artes (logo, wallpaper, instalador)"
  local a="$ROOT/assets"
  local wp="$CHROOT/usr/share/wallpapers/rkdxos/contents"
  local br="$CHROOT/etc/calamares/branding/rkdxos"
  install -d "$wp/images" "$CHROOT/usr/share/pixmaps" "$br" "$CHROOT/usr/share/rkdxos/plymouth"
  rsvg-convert -w 1920 -h 1080 "$a/wallpaper.svg" -o "$wp/images/1920x1080.png"
  rsvg-convert -w 3840 -h 2160 "$a/wallpaper.svg" -o "$wp/images/3840x2160.png"
  rsvg-convert -w 400  -h 225  "$a/wallpaper.svg" -o "$wp/screenshot.png"
  rsvg-convert -w 256  -h 256  "$a/logo.svg"      -o "$CHROOT/usr/share/pixmaps/rkdxos.png"
  rsvg-convert -w 128  -h 128  "$a/logo.svg"      -o "$br/logo.png"
  # logo da tela de boot do Plasma (o breeze usa 128x128; trocado no chroot-setup.sh)
  rsvg-convert -w 128  -h 128  "$a/logo.svg"      -o "$CHROOT/usr/share/rkdxos/plymouth/logo.png"
  rsvg-convert -w 256  -h 256  "$a/logo.svg"      -o "$br/welcome.png"
  rsvg-convert -w 800  -h 450  "$a/wallpaper.svg" -o "$br/slide1.png"
  install_wallpapers
  # install_books
}

# Livros de assets/books/ → /usr/share/rkdxos/books (importados no Calibre no 1º login)
install_books() {
  local src="$ROOT/assets/books" store="$CHROOT/usr/share/rkdxos/books" f n=0
  install -d "$store"
  shopt -s nullglob nocaseglob
  for f in "$src"/*.{epub,pdf,mobi,azw,azw3,kfx,fb2,djvu,cbz,cbr,txt,rtf,odt,docx,htmlz,lit}; do
    install -m 0644 "$f" "$store/${f##*/}"
    n=$((n + 1))
  done
  shopt -u nullglob nocaseglob
  printf '    %d livro(s) para o Calibre\n' "$n"
}

# Imagens de assets/wallpapers/ → seletor do KDE + cópia para ~/Imagens no 1º login
install_wallpapers() {
  local src="$ROOT/assets/wallpapers" store="$CHROOT/usr/share/rkdxos/wallpapers"
  local default="/usr/share/wallpapers/rkdxos/contents/images/1920x1080.png"
  local default_pkg="rkdxos"   # pacote em /usr/share/wallpapers/ (vira o padrão do Plasma)
  local f base ext title slug res pkg n=0
  install -d "$store"
  shopt -s nullglob nocaseglob
  for f in "$src"/*.jpg "$src"/*.jpeg "$src"/*.png "$src"/*.webp; do
    base="${f##*/}"; ext="${base##*.}"; ext="${ext,,}"; title="${base%.*}"
    slug="$(printf '%s' "$title" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null \
            | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
    [ -n "$slug" ] || slug="wallpaper-$n"
    res="$(file -b "$f" | grep -oE '[0-9]+ ?x ?[0-9]+' | tail -n1 | tr -d ' ')"
    [ -n "$res" ] || res="1920x1080"

    install -m 0644 "$f" "$store/$base"
    pkg="$CHROOT/usr/share/wallpapers/rkdxos-$slug"
    install -d "$pkg/contents/images"
    # cópia real (não symlink): o KPackage recusa arquivos fora do pacote;
    # o mksquashfs deduplica arquivos idênticos, então não pesa na ISO
    install -m 0644 "$f" "$pkg/contents/images/$res.$ext"
    cat > "$pkg/metadata.json" <<EOF
{ "KPlugin": { "Id": "rkdxos-$slug", "Name": "${title//\"/\'}", "License": "CC-BY-SA-4.0",
  "Authors": [ { "Name": "$DISTRO_AUTHOR", "Email": "$DISTRO_AUTHOR_EMAIL" } ] } }
EOF
    if [ "$base" = "${DEFAULT_WALLPAPER:-}" ]; then
      default="/usr/share/rkdxos/wallpapers/$base"; default_pkg="rkdxos-$slug"
    fi
    n=$((n + 1))
  done
  shopt -u nullglob nocaseglob
  [ -z "${DEFAULT_WALLPAPER:-}" ] || [ -e "$store/$DEFAULT_WALLPAPER" ] \
    || die "DEFAULT_WALLPAPER='$DEFAULT_WALLPAPER' não existe em assets/wallpapers/"
  echo "$default" > "$CHROOT/usr/share/rkdxos/default-wallpaper"
  echo "$default_pkg" > "$CHROOT/usr/share/rkdxos/default-wallpaper-package"
  printf '    %d papel(is) de parede de exemplo\n' "$n"
}

run_chroot_setup() {
  log "Instalando o sistema dentro do chroot (demora)"
  install -d "$CHROOT/tmp/rkdxos"
  local p="$ROOT/config/packages"
  cp "$ROOT/config/rkdxos.conf" "$p/base.list" "$p/desktop-$DESKTOP.list" "$p/live.list" "$CHROOT/tmp/rkdxos/"
  # o chroot roda com "env -i": fixa a edição escolhida (pode ter vindo do ambiente)
  echo "DESKTOP=\"$DESKTOP\"" >> "$CHROOT/tmp/rkdxos/rkdxos.conf"
  if [ "$DESKTOP" = trinity ]; then
    install -d "$CHROOT/tmp/rkdxos/debs"
    cp "$WORK"/interface-debs/*.deb "$CHROOT/tmp/rkdxos/debs/"
  fi
  sed 's/\r$//' "$ROOT/scripts/chroot-setup.sh" > "$CHROOT/tmp/rkdxos/chroot-setup.sh"
  rm -f "$CHROOT/etc/resolv.conf"
  cp -L /etc/resolv.conf "$CHROOT/etc/resolv.conf"
  mount_chroot
  chroot "$CHROOT" /usr/bin/env -i HOME=/root TERM="${TERM:-xterm}" \
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    /bin/bash /tmp/rkdxos/chroot-setup.sh
  chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' > "$WORK/filesystem.manifest"
  umount_chroot
  rm -rf "$CHROOT/tmp/rkdxos"
  ln -sf ../run/systemd/resolve/stub-resolv.conf "$CHROOT/etc/resolv.conf"
}

newest() { find "$CHROOT/boot" -maxdepth 1 -name "$1" | sort -V | tail -n1; }

build_image() {
  log "Montando a estrutura da ISO"
  rm -rf "$IMAGE"
  install -d "$IMAGE/casper" "$IMAGE/boot/grub" "$IMAGE/.disk"

  local k i
  k="$CHROOT/boot/vmlinuz";    [ -e "$k" ] || k="$(newest 'vmlinuz-*')"
  i="$CHROOT/boot/initrd.img"; [ -e "$i" ] || i="$(newest 'initrd.img-*')"
  [ -n "$k" ] && [ -n "$i" ] || die "kernel/initrd não encontrados em $CHROOT/boot"
  cp -L "$k" "$IMAGE/casper/vmlinuz"
  cp -L "$i" "$IMAGE/casper/initrd"
  if [ -f "$WORK/filesystem.manifest" ]; then
    mv "$WORK/filesystem.manifest" "$IMAGE/casper/filesystem.manifest"
  else
    chroot "$CHROOT" dpkg-query -W --showformat='${Package} ${Version}\n' > "$IMAGE/casper/filesystem.manifest"
  fi

  log "Comprimindo o sistema (squashfs/$SQUASHFS_COMP)"
  local opts=(-noappend -comp "$SQUASHFS_COMP")
  [ "$SQUASHFS_COMP" = xz ] && opts+=(-b 1M -Xbcj x86)
  mksquashfs "$CHROOT" "$IMAGE/casper/filesystem.squashfs" "${opts[@]}"
  du -sx --block-size=1 "$CHROOT" | cut -f1 > "$IMAGE/casper/filesystem.size"

  echo "$DISTRO_NAME $DISTRO_VERSION $ARCH ($(date +%Y%m%d))" > "$IMAGE/.disk/info"

  cat > "$IMAGE/boot/grub/grub.cfg" <<EOF
search --no-floppy --set=root --file /casper/filesystem.squashfs
insmod all_video
set default=0
set timeout=10

menuentry "Experimentar ou instalar o $DISTRO_NAME" {
    linux /casper/vmlinuz boot=casper locale=$LOCALE keyboard-layouts=$KEYBOARD_LAYOUT quiet splash ---
    initrd /casper/initrd
}
menuentry "$DISTRO_NAME (modo de vídeo seguro)" {
    linux /casper/vmlinuz boot=casper locale=$LOCALE keyboard-layouts=$KEYBOARD_LAYOUT nomodeset quiet splash ---
    initrd /casper/initrd
}
if [ "\$grub_platform" = "efi" ]; then
menuentry "Configurações do firmware UEFI" {
    fwsetup
}
fi
EOF

  log "Gerando ISO híbrida (BIOS + UEFI)"
  install -d "$OUT"
  grub-mkrescue -o "$OUT/$ISO_NAME" "$IMAGE" -- -volid "$ISO_LABEL"
  (cd "$OUT" && sha256sum "$ISO_NAME" > "$ISO_NAME.sha256")
  log "ISO pronta: $OUT/$ISO_NAME ($(du -h "$OUT/$ISO_NAME" | cut -f1))"
}

# ------------------------------------------------------------------
[ "$(id -u)" -eq 0 ] || die "rode como root: sudo bash build.sh"

if [ "${1:-}" = menu ]; then
  rc=0; bash "$ROOT/scripts/menu.sh" || rc=$?
  case "$rc" in 0) ;; 10) exit 0 ;; *) exit "$rc" ;; esac
  # recomeça com o .conf novo; sem DESKTOP no ambiente, vale o que foi salvo
  exec env -u DESKTOP bash "$ROOT/build.sh" build
fi

trap umount_chroot EXIT

case "${1:-build}" in
  build)
    host_deps
    bootstrap
    apply_overlay
    render_artwork
    build_interface_debs
    run_chroot_setup
    build_image
    ;;
  iso)
    [ -d "$CHROOT/usr" ] || die "chroot não existe; rode 'build' primeiro"
    host_deps
    umount_chroot
    build_image
    ;;
  clean)
    umount_chroot
    rm -rf "$WORK"
    log "Removido: $WORK"
    ;;
  shell)
    [ -d "$CHROOT/usr" ] || die "chroot não existe; rode 'build' primeiro"
    mount_chroot
    chroot "$CHROOT" /bin/bash || true
    ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
