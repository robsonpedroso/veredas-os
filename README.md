<div align="center">

<img src="assets/logo.svg" alt="Logo do Veredas" width="120">

# Veredas

### Distribuição Linux leve baseada no Ubuntu 26.04 LTS, com KDE Plasma mínimo

Vem só com o essencial — o resto você instala pela loja **Discover**
(pacotes `.deb` do Ubuntu + apps Flatpak do Flathub). Sem Snap.

[![Download](https://img.shields.io/badge/download-v1.00-2ea44f?style=for-the-badge)](https://github.com/robsonpedroso/veredas-os/releases/tag/v1.00)
[![Site](https://img.shields.io/badge/site-veredas-1d4ed8?style=for-the-badge)](https://robsonpedroso.github.io/veredas/)
[![Apoie](https://img.shields.io/badge/apoie-PIX%20%C2%B7%20Bitcoin%20%C2%B7%20Sponsors-db2777?style=for-the-badge)](https://robsonpedroso.github.io/veredas/#apoie)

![base](https://img.shields.io/badge/base-Ubuntu%2026.04%20LTS-E95420)
![desktop](https://img.shields.io/badge/desktop-KDE%20Plasma-1D99F3)
![edição](https://img.shields.io/badge/edi%C3%A7%C3%A3o-Trinity%20%28TDE%2014.1%29-6b7280)
![boot](https://img.shields.io/badge/boot-BIOS%20%2B%20UEFI-374151)
![instalador](https://img.shields.io/badge/instalador-Calamares-0f766e)
![snap](https://img.shields.io/badge/snap-bloqueado-b91c1c)
[![licença](https://img.shields.io/badge/licen%C3%A7a-MIT-eab308)](LICENSE)

[Site](https://robsonpedroso.github.io/veredas/) ·
[Download](https://github.com/robsonpedroso/veredas-os/releases/tag/v1.00) ·
[Como gerar a ISO](#como-gerar-a-iso-no-windows-via-wsl2) ·
[Como personalizar](#como-personalizar) ·
[Contribuir](CONTRIBUTING.md)

<img src="assets/wallpapers/veredas.png" alt="Papel de parede do Veredas" width="720">

Criado por **Robson Pedroso** — <robson.pedroso@outlook.com>

</div>

> **Projeto de estudo.** O Veredas não recebe atualizações de segurança próprias — veja
> [SECURITY.md](SECURITY.md) antes de usar.

## O que vem instalado

| Área | Incluído |
|---|---|
| Desktop | KDE Plasma (X11 e Wayland), SDDM, tema Breeze |
| Apps | Konsole, Dolphin, KWrite, Ark, Firefox (.deb da Mozilla) |
| Loja | Discover + Flatpak/Flathub |
| Sistema | NetworkManager, PipeWire, Bluetooth, pt_BR, teclado ABNT2 |
| Removido | **Snap** bloqueado (`/etc/apt/preferences.d/nosnap.pref`) |
| Instalador | Calamares (UEFI e BIOS, ext4/btrfs/xfs, criptografia opcional) |

### Edição Trinity (visual do KDE 3)

Com `DESKTOP="trinity"` no `config/rkdxos.conf` (ou `sudo DESKTOP=trinity bash build.sh`), a ISO
vem com o **Trinity Desktop Environment (TDE)**, o fork mantido do KDE 3.5, com a cara do Veredas:

| Área | Incluído |
|---|---|
| Desktop | TDE 14.1 (X11): painel Kicker clássico, menu K, estilo Plastik, ícones Crystal SVG |
| Login / boot | TDM com tema Veredas, splash Veredas, Plymouth Veredas |
| Apps | Konqueror, Konsole, Kate, Ark, KCalc, KSnapshot, KPDF, Gwenview, Firefox |
| Programas | **Synaptic** + Flatpak/Flathub pelo terminal (sem Discover) |
| Sistema | KNetworkManager (rede/Wi-Fi), TDEBluez, TDEPowersave, KMix |

O visual e as configurações padrão vêm de pacotes `.deb` do projeto
[**veredas-tde**](https://github.com/robsonpedroso/veredas-tde). Por padrão o build baixa os pacotes
prontos da release (`INTERFACE_REPO` e `INTERFACE_VERSION` no `rkdxos.conf`) e confere o `SHA256SUMS`.
Para desenvolver a interface localmente, deixe `INTERFACE_REPO` vazio e o build compila a partir da
pasta `INTERFACE_DIR` (padrão `../rkdxInterface`):
`sudo INTERFACE_REPO= DESKTOP=trinity bash build.sh`.
A ISO sai como `out/veredas-1.00-amd64-trinity.iso`, sem sobrescrever a do Plasma.

### Edições XFCE, Cinnamon, LXQt, Budgie e GNOME

Escolha no `DESKTOP` do `config/rkdxos.conf` ou pelo menu. A ISO sai com o nome da interface
no final (ex.: `out/veredas-1.00-amd64-xfce.iso`). Todas têm Flathub e usam a tela
de login SDDM, menos a do GNOME, que usa o GDM.

| `DESKTOP` | Estilo | Loja |
|---|---|---|
| `xfce` | Leve e tradicional | GNOME Software |
| `cinnamon` | A interface do Linux Mint | GNOME Software |
| `lxqt` | Muito leve, em Qt | Discover |
| `budgie` | Moderna e simples; só Wayland a partir do Ubuntu 26.04 | GNOME Software |
| `gnome` | GNOME puro, sem os ajustes do Ubuntu | GNOME Software |

**Experimentais:** ainda não foram testadas em VM.

## Como gerar a ISO (no Windows, via WSL2)

1. Abra o Ubuntu do WSL:
   ```powershell
   wsl -d Ubuntu
   ```
2. Rode o build (vai pedir a senha do sudo; leva de 20 a 40 min e precisa de **~15 GB** livres):
   ```bash
   cd /mnt/d/dev/rkdxOsUbuntuVeredas
   sudo bash build.sh
   ```
3. A ISO sai em `out/veredas-1.00-amd64.iso` (+ `.sha256`).

Edição Trinity: `sudo DESKTOP=trinity bash build.sh` → `out/veredas-1.00-amd64-trinity.iso`
(pasta de trabalho separada: `/var/tmp/veredas-build-trinity`). Os comandos `iso`, `shell` e
`clean` também aceitam `DESKTOP=trinity` na frente.

Outros comandos:

```bash
sudo bash build.sh menu    # escolhe as opções em um menu e gera a ISO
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

O jeito mais fácil é `sudo bash build.sh menu`: escolhe a versão do Ubuntu e o kernel (listas
buscadas na internet), interface, nome, versão, papel de parede, Firefox, Flathub, pacotes extras e
compressão. O Veredas é desenvolvido no Ubuntu 26.04: em outra base, teste a ISO em uma VM.
As escolhas são gravadas no `config/rkdxos.conf`. Para o resto, edite os arquivos:

| Quero… | Edite |
|---|---|
| Nome, versão, idioma, mirror, kernel, interface (`DESKTOP`) | `config/rkdxos.conf` |
| Programas de todas as edições | `config/packages/base.list` (ou `EXTRA_PACKAGES` no `rkdxos.conf`) |
| Programas de uma interface só | `config/packages/desktop-<interface>.list` (plasma, trinity, xfce, cinnamon, lxqt, budgie, gnome) |
| Visual e padrões do Trinity (cores, painel, login, splash) | projeto `veredas-tde` |
| Arquivos/configs dentro do sistema | `config/includes.chroot/` (espelha o `/`) |
| Logo e wallpaper | `assets/logo.svg`, `assets/wallpaper.svg` |
| Livros que já vêm no Calibre | `assets/books/` (importados no 1º login) |
| Telas do instalador | `config/includes.chroot/etc/calamares/` |
| Passos de instalação/configuração | `scripts/chroot-setup.sh` |

Nos arquivos de `includes.chroot`, os marcadores `@DISTRO_NAME@`, `@DISTRO_VERSION@`,
`@DISTRO_AUTHOR@`, `@DISTRO_AUTHOR_EMAIL@`, `@HOME_URL@`, `@SUPPORT_URL@`, `@RELEASE_NOTES_URL@` e `@DONATE_URL@` são trocados automaticamente
pelos valores do `rkdxos.conf`.

### Criador, contato e links

Os dados ficam em `config/rkdxos.conf` (`DISTRO_AUTHOR`, `DISTRO_AUTHOR_EMAIL`,
`SUPPORT_URL`, `HOME_URL`, `RELEASE_NOTES_URL`, `DONATE_URL`). Mudando lá, tudo abaixo acompanha no próximo build,
exceto as linhas marcadas como *fixo*.

| Onde aparece | Arquivo | Valor |
|---|---|---|
| "Sobre este sistema" (`/etc/os-release`: `HOME_URL`, `SUPPORT_URL`, `VENDOR_NAME`) | `scripts/chroot-setup.sh` (bloco "Identidade da distro") | vem do `rkdxos.conf` (`HOME_URL` = site do projeto; `SUPPORT_URL` = seção de instalação do site) |
| Mensagem do TTY após o login (`/etc/update-motd.d/00-header`, `/etc/legal`; scripts do Ubuntu desviados para `/usr/lib/rkdxos/motd.disabled`) | `scripts/chroot-setup.sh` (bloco "Identidade da distro") | vem do `rkdxos.conf` (nome, versão, `HOME_URL`, `SUPPORT_URL`) |
| Arquivo de autoria `/usr/share/doc/<DISTRO_ID>/AUTHORS` | `scripts/chroot-setup.sh` (bloco "Identidade da distro") | vem do `rkdxos.conf` |
| Botão de suporte na tela de boas-vindas do instalador | `config/includes.chroot/etc/calamares/branding/rkdxos/branding.desc` (`supportUrl`) | `@SUPPORT_URL@` |
| Site do projeto no instalador (`productUrl`) | `config/includes.chroot/etc/calamares/branding/rkdxos/branding.desc` | `@HOME_URL@` |
| Botão de notas de versão do instalador (`releaseNotesUrl`) | `config/includes.chroot/etc/calamares/branding/rkdxos/branding.desc` | `@RELEASE_NOTES_URL@` (release do GitHub da versão) |
| Botão de doação do instalador (`donateUrl`) | `config/includes.chroot/etc/calamares/branding/rkdxos/branding.desc` | `@DONATE_URL@` (seção `#apoie` do site: PIX, Bitcoin e GitHub Sponsors) |
| Outros links do instalador (`knownIssuesUrl`) | `config/includes.chroot/etc/calamares/branding/rkdxos/branding.desc` | **vazios** |
| Quais botões o instalador mostra | `config/includes.chroot/etc/calamares/modules/welcome.conf` (`showSupportUrl`, `showKnownIssuesUrl`, `showReleaseNotesUrl`) | suporte, notas de versão e doação ligados |
| Autor do papel de parede padrão | `config/includes.chroot/usr/share/wallpapers/rkdxos/metadata.json` | `@DISTRO_AUTHOR@` / `@DISTRO_AUTHOR_EMAIL@` |
| Autor dos papéis de parede de `assets/wallpapers/` | `build.sh` (função `install_wallpapers`) | vem do `rkdxos.conf` |
| Linha "Criado por" no topo deste README | `README.md` | *fixo* (editar à mão) |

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

Planos detalhados e status em [`docs/roadmap/`](docs/roadmap/README.md).

- Transformar `includes.chroot` em pacotes `.deb` próprios (`veredas-settings`, `veredas-artwork`)
  e publicar num repositório APT assinado (`reprepro`/`aptly`). Assim, mudanças chegam por atualização.
- Tema de boot Plymouth e tema SDDM próprios.
- ISO live com Secure Boot (shim + GRUB assinados do Ubuntu na imagem EFI).
- CI (GitHub Actions) gerando a ISO automaticamente.

**Marca:** não use o nome "Ubuntu" nem o logo da Canonical no nome/arte da distro.

## Contribuição, conduta, segurança e licença

- [CONTRIBUTING.md](CONTRIBUTING.md) — como reportar problemas e enviar mudanças.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) — Contributor Covenant 2.1.
- [SECURITY.md](SECURITY.md) — projeto de estudo, **sem atualizações de segurança próprias**.
- [LICENSE](LICENSE) — MIT. A licença cobre os scripts, configurações e artes deste repositório;
  os pacotes do Ubuntu e de terceiros incluídos na ISO mantêm suas próprias licenças.
