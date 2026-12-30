#!/usr/bin/env bash
# Menu de personalização do build (chamado por: sudo bash build.sh menu).
# Só edita config/rkdxos.conf; nada é gravado antes de "Salvar".
# Sai com 0 = salvo, gerar a ISO | 10 = terminou sem gerar | outro = erro
set -Eeuo pipefail

ROOT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
CONF="${CONF:-$ROOT/config/rkdxos.conf}"
export LC_ALL=C.UTF-8   # acentos no whiptail mesmo quando o sudo limpa o ambiente

command -v whiptail >/dev/null || { echo "[erro] falta o whiptail: sudo apt install whiptail" >&2; exit 1; }
[ -t 0 ] && [ -t 2 ] || { echo "[erro] o menu precisa de um terminal interativo" >&2; exit 1; }

unset DESKTOP   # mostra o que está no arquivo, não um DESKTOP=... do ambiente
# shellcheck disable=SC1090
source <(sed 's/\r$//' "$CONF")
: "${DEFAULT_WALLPAPER:=}" "${EXTRA_PACKAGES:=}"

KEYS=(CODENAME KERNEL_PKG DESKTOP DISTRO_NAME DISTRO_VERSION DEFAULT_WALLPAPER INCLUDE_FIREFOX ENABLE_FLATHUB EXTRA_PACKAGES SQUASHFS_COMP)
declare -A ORIG
for k in "${KEYS[@]}"; do ORIG[$k]="${!k}"; done

# O whiptail desenha no stdout e responde no stderr: troca os dois
ui()    { whiptail --title "Veredas: personalizar o build" --ok-button OK --cancel-button Voltar "$@" 3>&1 1>&2 2>&3; }
aviso() { ui --msgbox "$1" 12 70 || true; }
simnao() { if [ "$1" = 1 ]; then echo sim; else echo não; fi; }

CACHE="$(mktemp -d)"
trap 'rm -rf "$CACHE"' EXIT

baixar() {   # baixar URL → stdout
  if command -v curl >/dev/null; then curl -fsSL --connect-timeout 10 --max-time 90 "$1"
  else wget -qO- --timeout=20 --tries=2 "$1"; fi
}
aguarde() { TERM=ansi whiptail --title "Veredas" --infobox "$1" 7 60 >&2 || true; }

# Versões com suporte, da mais nova para a mais antiga: "codinome versão [LTS]".
# Começa na 24.04: a 22.04 não tem todos os pacotes de config/packages/.
versoes_ubuntu() {
  [ -s "$CACHE/versoes" ] || baixar https://changelogs.ubuntu.com/meta-release | tr -d '\r' | awk '
      /^Dist:/ { d = $2 }
      /^Version:/ { v = substr($2, 1, 5); lts = ($3 == "LTS" ? " LTS" : "") }
      /^Supported: 1/ && v + 0 >= 24.04 { print d, v lts }' | sort -k2,2r > "$CACHE/versoes"
  [ -s "$CACHE/versoes" ]
}

# Kernels da versão escolhida: "pacote versão" (o que vem de -updates prevalece)
kernels() {
  local f="$CACHE/kernels-$CODENAME" ver suite
  if [ ! -s "$f" ]; then
    versoes_ubuntu || return 1
    ver="$(awk -v d="$CODENAME" '$1 == d { print $2 }' "$CACHE/versoes")"
    for suite in "$CODENAME" "$CODENAME-updates"; do
      baixar "${MIRROR%/}/dists/$suite/main/binary-$ARCH/Packages.gz" | gunzip || return 1
    done | awk -v ver="${ver//./[.]}" '
      BEGIN { re = "^linux-image-(generic|lowlatency)(-[0-9]+\\.[0-9]+|-hwe-" ver "(-edge)?)?$|^linux-image-oem-" ver "[a-z]?$" }
      /^Package: / { p = $2 }
      /^Version: / && p ~ re { v[p] = $2 }
      END { for (p in v) print p, v[p] }' | sort > "$f" || { rm -f "$f"; return 1; }
  fi
  [ -s "$f" ]
}

# Troca o valor de uma chave, mantendo o comentário da linha
set_conf() {
  local key="$1" val="\"$2\"" tmp
  case "$key" in
    DESKTOP) val="\"\${DESKTOP:-$2}\"" ;;   # continua aceitando DESKTOP=... na linha de comando
    INCLUDE_FIREFOX|ENABLE_FLATHUB) val="$2" ;;
  esac
  tmp="$(mktemp)"
  if KEY="$key" VAL="$val" awk '
      !ok && match($0, "^" ENVIRON["KEY"] "=(\"[^\"]*\"|[^ \t\r]*)") {
        $0 = ENVIRON["KEY"] "=" ENVIRON["VAL"] substr($0, RLENGTH + 1); ok = 1
      }
      { print }
      END { exit !ok }' "$CONF" > "$tmp"; then
    cat "$tmp" > "$CONF"   # mantém dono e permissões do arquivo
    rm -f "$tmp"
  else
    rm -f "$tmp"
    echo "[erro] $key não encontrado em $CONF" >&2
    return 1
  fi
}

mudancas() {
  local k
  for k in "${KEYS[@]}"; do
    [ "${!k}" = "${ORIG[$k]}" ] || printf '%s: %s -> %s\n' "$k" "${ORIG[$k]:-(vazio)}" "${!k:-(vazio)}"
  done
}

salvar() {
  local k m
  m="$(mudancas)"
  [ -n "$m" ] || return 0
  if [ "$DESKTOP" = trinity ] && [ "$CODENAME$DESKTOP" != "${ORIG[CODENAME]}${ORIG[DESKTOP]}" ]; then
    aguarde "Conferindo se o Trinity atende o Ubuntu $CODENAME..."
    baixar "${TRINITY_REPO%/}/dists/$CODENAME/Release" >/dev/null 2>&1 \
      || ui --defaultno --yes-button Continuar --no-button Voltar --yesno \
           "Não encontrei pacotes do Trinity para o Ubuntu $CODENAME (ou a internet falhou). Continuar mesmo assim?" 10 70 \
      || return 1
  fi
  ui --yes-button Salvar --no-button Voltar --yesno "Gravar em config/rkdxos.conf?"$'\n\n'"$m" 20 76 || return 1
  for k in "${KEYS[@]}"; do
    [ "${!k}" = "${ORIG[$k]}" ] || set_conf "$k" "${!k}"
  done
}

base() {
  local v d n itens=()
  aguarde "Buscando as versões do Ubuntu..."
  versoes_ubuntu 2>/dev/null || { aviso "Não consegui buscar as versões do Ubuntu. Confira a internet."; return 0; }
  while read -r d n; do itens+=("$d" "Ubuntu $n"); done < "$CACHE/versoes"
  v="$(ui --default-item "$CODENAME" --menu "Versão do Ubuntu usada como base" 16 70 6 "${itens[@]}")" || return 0
  [ "$v" != "$CODENAME" ] || return 0
  local antes="$CODENAME"
  CODENAME="$v"
  aguarde "Buscando os kernels do Ubuntu $v..."
  if ! kernels 2>/dev/null; then
    CODENAME="$antes"
    aviso "Não consegui buscar os kernels do Ubuntu $v. A base não foi trocada."
    return 0
  fi
  # o kernel antigo pode não existir na base nova: prefere o HWE, senão o padrão
  KERNEL_PKG="$(awk '$1 ~ /generic-hwe-[0-9.]+$/ { h = $1 } END { print (h ? h : "linux-image-generic") }' "$CACHE/kernels-$v")"
  aviso "Kernel ajustado para $KERNEL_PKG."$'\n\n'"O Veredas é desenvolvido no Ubuntu 26.04 (resolute). Em outra base, teste a ISO em uma VM antes de usar."
}

kernel() {
  local v p n itens=()
  aguarde "Buscando os kernels do Ubuntu $CODENAME..."
  kernels 2>/dev/null || { aviso "Não consegui buscar os kernels do Ubuntu $CODENAME. Confira a internet."; return 0; }
  while read -r p n; do itens+=("$p" "$n"); done < "$CACHE/kernels-$CODENAME"
  v="$(ui --default-item "$KERNEL_PKG" --menu "Kernel (hwe = mais novo; oem = para PCs certificados)" 20 76 11 "${itens[@]}")" || return 0
  KERNEL_PKG="$v"
}

edicao() {
  DESKTOP="$(ui --default-item "$DESKTOP" --menu "Interface gráfica" 17 70 7 \
    plasma "KDE Plasma moderno" xfce "XFCE, leve e tradicional" \
    cinnamon "Cinnamon, a do Linux Mint" lxqt "LXQt, muito leve" \
    budgie "Budgie, moderna e simples" gnome "GNOME, moderna e completa" \
    trinity "Trinity, visual clássico do KDE 3")" || true
}

nome() {
  local v
  while v="$(ui --inputbox "Nome da distro (aceita espaços e acentos)" 10 70 "$DISTRO_NAME")"; do
    # estes caracteres quebrariam o .conf, o sed do build.sh ou o grub.cfg
    case "$v" in
      *[\"\'\\\`\$\|\&]*) aviso "Não use aspas, crase nem os símbolos \\ \$ | &" ;;
      *[![:space:]]*) DISTRO_NAME="$v"; return ;;
      *) aviso "O nome não pode ficar vazio." ;;
    esac
  done
}

versao() {
  local v
  while v="$(ui --inputbox "Versão (entra no nome da ISO)" 10 70 "$DISTRO_VERSION")"; do
    if [[ "$v" =~ ^[0-9A-Za-z][0-9A-Za-z._-]*$ ]]; then DISTRO_VERSION="$v"; return; fi
    aviso "Use só letras sem acento, números, ponto, hífen e _"
  done
}

wallpaper() {
  local f v itens=(padrao "assets/wallpaper.svg")
  shopt -s nullglob nocaseglob
  for f in "$ROOT"/assets/wallpapers/*.{jpg,jpeg,png,webp}; do itens+=("${f##*/}" "assets/wallpapers"); done
  shopt -u nullglob nocaseglob
  v="$(ui --default-item "${DEFAULT_WALLPAPER:-padrao}" --menu "Papel de parede padrão" 18 76 8 "${itens[@]}")" || return 0
  if [ "$v" = padrao ]; then v=""; fi
  DEFAULT_WALLPAPER="$v"
}

extras() {
  local v p ruim
  while v="$(ui --inputbox "Pacotes do Ubuntu a mais, separados por espaço"$'\n'"(ex.: vlc gimp). Vazio = nenhum." 11 70 "$EXTRA_PACKAGES")"; do
    ruim=""
    set -f   # não expande * digitado pelo usuário
    for p in $v; do [[ "$p" =~ ^[a-z0-9][a-z0-9+.-]+$ ]] || ruim="$p"; done
    set +f
    if [ -z "$ruim" ]; then EXTRA_PACKAGES="$v"; return; fi
    aviso "Nome de pacote inválido: $ruim"
  done
}

compressao() {
  SQUASHFS_COMP="$(ui --default-item "$SQUASHFS_COMP" --menu "Compressão da ISO" 12 70 2 \
    xz "ISO menor" zstd "build mais rápido, ISO maior")" || true
}

item=base
while true; do
  item="$(ui --cancel-button Sair --default-item "$item" --menu "Escolha o que mudar" 21 76 12 \
    base       "Base Ubuntu:     $CODENAME" \
    kernel     "Kernel:          ${KERNEL_PKG#linux-image-}" \
    edicao     "Interface:       $DESKTOP" \
    nome       "Nome:            $DISTRO_NAME" \
    versao     "Versão:          $DISTRO_VERSION" \
    wallpaper  "Papel de parede: ${DEFAULT_WALLPAPER:-padrão}" \
    firefox    "Firefox:         $(simnao "$INCLUDE_FIREFOX")" \
    flathub    "Flathub:         $(simnao "$ENABLE_FLATHUB")" \
    extras     "Pacotes extras:  ${EXTRA_PACKAGES:-nenhum}" \
    compressao "Compressão:      $SQUASHFS_COMP" \
    salvar     "Salvar e sair" \
    gerar      "Salvar e gerar a ISO")" || {
      if [ -z "$(mudancas)" ] || ui --yes-button Descartar --no-button Voltar --yesno "Sair sem salvar as mudanças?" 8 60; then
        exit 10
      fi
      item=salvar; continue
    }
  case "$item" in
    base|kernel|edicao|nome|versao|wallpaper|extras|compressao) "$item" ;;
    firefox) INCLUDE_FIREFOX=$(( ! INCLUDE_FIREFOX )) ;;
    flathub) ENABLE_FLATHUB=$(( ! ENABLE_FLATHUB )) ;;
    salvar)  if salvar; then exit 10; fi ;;
    gerar)   if salvar; then exit 0; fi ;;
  esac
done
