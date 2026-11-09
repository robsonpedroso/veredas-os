# Veredas

Distribuição Linux leve baseada no **Ubuntu 24.04 LTS**, com **KDE Plasma** mínimo.
A ideia: vir com o essencial e deixar o usuário instalar o resto pela loja **Discover**
(pacotes .deb do Ubuntu + apps Flatpak do Flathub).

## O que vem instalado

| Área | Incluído |
|---|---|
| Desktop | KDE Plasma (X11 e Wayland), SDDM, tema Breeze |
| Apps | Konsole, Dolphin, KWrite, Ark, Firefox (.deb da Mozilla) |
| Loja | Discover + Flatpak/Flathub |
| Sistema | NetworkManager, PipeWire, Bluetooth, pt_BR, teclado ABNT2 |
| Removido | **Snap** bloqueado (`/etc/apt/preferences.d/nosnap.pref`) |
| Instalador | Calamares (UEFI e BIOS, ext4/btrfs/xfs, criptografia opcional) |

## Como gerar a ISO (no Windows, via WSL2)

1. Abra o Ubuntu do WSL:
   ```powershell
   wsl -d Ubuntu
   ```
2. Rode o build (vai pedir a senha do sudo; leva de 20 a 40 min e precisa de **~15 GB** livres):
   ```bash
   cd /mnt/d/dev/rkdxOsUbuntu
   sudo bash build.sh
   ```
3. A ISO sai em `out/veredas-1.00-amd64.iso` (+ `.sha256`).

Outros comandos:

```bash
sudo bash build.sh shell   # entra no sistema construído para testar comandos
sudo bash build.sh clean   # apaga a pasta de trabalho (/var/tmp/veredas-build)
```

> O trabalho pesado acontece em `/var/tmp` dentro do WSL (sistema de arquivos Linux),
> porque o NTFS de `/mnt/d` não guarda as permissões que um sistema Linux precisa.

## Testar

- **VirtualBox**: nova VM "Ubuntu (64-bit)", 4 GB RAM, 25 GB disco, marque *Enable EFI* (opcional) e use a ISO.
- **Hyper-V**: VM Geração 2 → **desative o Secure Boot** (a ISO live não é assinada; o sistema *instalado* funciona com Secure Boot).
- **Pendrive**: grave com [Rufus](https://rufus.ie) (modo DD) ou Ventoy.

## Como personalizar

| Quero… | Edite |
|---|---|
| Nome, versão, idioma, mirror, kernel | `config/rkdxos.conf` |
| Adicionar/remover programas | `config/packages/desktop.list` |
| Arquivos/configs dentro do sistema | `config/includes.chroot/` (espelha o `/`) |
| Logo e wallpaper | `assets/logo.svg`, `assets/wallpaper.svg` |
| Telas do instalador | `config/includes.chroot/etc/calamares/` |
| Passos de instalação/configuração | `scripts/chroot-setup.sh` |

Nos arquivos de `includes.chroot`, os marcadores `@DISTRO_NAME@` e `@DISTRO_VERSION@`
são trocados automaticamente pelos valores do `rkdxos.conf`.

## Como funciona (o mesmo modelo do Linux Mint)

```
debootstrap ──► chroot com Ubuntu mínimo
                 ├─ apt install (kernel, Plasma, apps, casper, calamares)
                 ├─ includes.chroot/ (suas configs) + artes
                 └─ identidade (/usr/lib/os-release via dpkg-divert)
mksquashfs  ──► casper/filesystem.squashfs   (o sistema inteiro, comprimido)
grub-mkrescue ► veredas-1.00-amd64.iso      (boot BIOS + UEFI)
```

- **Live**: o `casper` (do Ubuntu) monta o squashfs na memória e faz login automático no Plasma;
  um atalho **"Instalar o Veredas"** aparece na área de trabalho.
- **Instalação**: o Calamares copia o squashfs para o disco, cria o usuário, instala o GRUB
  e roda `postinstall.sh`, que remove o instalador e o casper do sistema final.
- **Atualizações**: vêm direto dos repositórios do Ubuntu (`apt`/Discover). O `os-release`
  fica protegido por `dpkg-divert`, então atualizações do Ubuntu não apagam o nome da distro.
- `/etc/lsb-release` continua dizendo "Ubuntu" de propósito: assim PPAs e
  `add-apt-repository` funcionam normalmente.

## Próximos passos (para virar uma distro "de verdade")

- Transformar `includes.chroot` em pacotes `.deb` próprios (`veredas-settings`, `veredas-artwork`)
  e publicar num repositório APT assinado (`reprepro`/`aptly`). Assim, mudanças chegam por atualização.
- Tema de boot Plymouth e tema SDDM próprios.
- ISO live com Secure Boot (shim + GRUB assinados do Ubuntu na imagem EFI).
- CI (GitHub Actions) gerando a ISO automaticamente.

**Marca:** não use o nome "Ubuntu" nem o logo da Canonical no nome/arte da distro.
