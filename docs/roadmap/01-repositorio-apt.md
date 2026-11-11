# 01 — Repositório APT próprio

**Status:** 📝 Planejado (ainda não implementado) · **Decidido em:** 2026-11-09

## Objetivo

Distribuir **programas próprios do Veredas** como pacotes `.deb` num repositório APT assinado,
para que sejam instalados na ISO e cheguem ao sistema instalado por `apt` / Discover
(incluindo atualizações).

## Decisões tomadas

| Questão | Decisão |
|---|---|
| Hospedagem | **Só local por enquanto** (pasta no WSL, servida por HTTP só para testes). Hospedagem pública fica para depois — ver [Hospedagem futura](#hospedagem-futura). |
| Ferramenta | **reprepro** (simples, só arquivos, ideal para um único repositório estático). |
| Programas | **Ainda não existem.** Criar estrutura genérica + um programa de exemplo, `veredas-hello`, que serve de modelo. |

## Estado atual do projeto (o que já existe e importa)

- Os pacotes vêm só do Ubuntu e da Mozilla: fontes em `scripts/chroot-setup.sh` (~linhas 33–86).
- Helpers reutilizáveis em `scripts/chroot-setup.sh:12-16`:
  - `list arquivo.list` — lê uma lista de pacotes ignorando comentários e CRLF;
  - `install_pkgs pkg...` — `apt-get install` sem recommends e mantendo configs.
- `build.sh:13` trabalha em `/var/tmp` porque o NTFS de `/mnt/d` não guarda permissões Linux —
  **vale o mesmo para build de pacotes e para o repositório.**
- `build.sh` → `host_deps()` (linha ~49) é o padrão de checagem/instalação de dependências do host.
- `build.sh` → `run_chroot_setup()` copia `config/rkdxos.conf` e `config/packages/*.list` para
  `/tmp/rkdxos` dentro do chroot; `mount_chroot`/`umount_chroot` cuidam dos binds.
- O `postinstall.sh` (Calamares) remove o instalador e o casper do sistema final.

## Estrutura planejada

```
packages/
  veredas-hello/                    # programa de exemplo (modelo para os próximos)
    src/veredas-hello               # script bash
    src/veredas-hello.desktop       # atalho no menu do Plasma
    debian/
      control                       # Source/Package, Depends, Description
      changelog                     # versão (dch -i para subir)
      rules                         # "#!/usr/bin/make -f" + "%:\n\tdh $@"
      install                       # src/veredas-hello usr/bin/ ; src/*.desktop usr/share/applications/
      copyright
      source/format                 # 3.0 (native)
  veredas-archive-keyring/          # chave PÚBLICA do repositório
    veredas-archive-keyring.gpg     # → /usr/share/keyrings/veredas-archive-keyring.gpg
    debian/...
repo/
  conf/distributions                # config do reprepro (versionada)
  conf/options                      # verbose, ask-passphrase
repo.sh                             # ferramenta do repositório
config/packages/veredas.list        # pacotes do repo próprio que entram na ISO (ex.: veredas-hello)
```

Detalhes do `debian/`:
- `Build-Depends: debhelper-compat (= 13)`.
- `Architecture: all` para scripts. Programas compilados no futuro usam `Architecture: any`
  e as `Build-Depends` do compilador.
- Formato `3.0 (native)` (o código é nosso, não há tarball upstream).

Exemplo de `repo/conf/distributions`:

```
Origin: Veredas
Label: Veredas
Codename: resolute
Architectures: amd64 source
Components: main
Description: Pacotes próprios do Veredas
SignWith: <ID-DA-CHAVE>          # preenchido pelo "repo.sh key"
```

`Codename` deve acompanhar `CODENAME` de `config/rkdxos.conf`. Pacotes `Architecture: all`
aparecem automaticamente em `amd64`.

## `repo.sh` — comandos

Roda como **usuário normal** (não `sudo`), dentro do WSL. A chave GPG fica no `~/.gnupg` desse usuário.

| Comando | O que faz |
|---|---|
| `key` | Gera a chave GPG "Veredas Archive Signing Key" (ed25519), exporta a **pública** para `packages/veredas-archive-keyring/veredas-archive-keyring.gpg` e grava o ID em `repo/conf/distributions`. A **privada nunca vai para o git** (faça backup dela à parte: `gpg --export-secret-keys`). |
| `build [pacote]` | Copia cada pasta de `packages/` para `/var/tmp/veredas-pkgbuild/` e roda `dpkg-buildpackage -us -uc -b`. Os `.deb` vão para `$REPO_DIR/incoming/`. Sem argumento, compila todos. |
| `publish` | Copia `repo/conf/` para `$REPO_DIR/conf/`, roda `reprepro -b $REPO_DIR includedeb resolute incoming/*.deb`, limpa `incoming/` e coloca a chave pública na raiz do repo (usada pelo build da ISO). |
| `serve` | `python3 -m http.server 8080` em `$REPO_DIR` para testar `apt` numa VM. |
| `list` | `reprepro -b $REPO_DIR list resolute`. |

- `REPO_DIR` padrão: `/var/tmp/veredas-repo` (sobrescrevível por variável de ambiente / `rkdxos.conf`).
- Dependências do host (checar como em `host_deps()`): `reprepro dpkg-dev debhelper devscripts gnupg lintian`.
- Mesmo cuidado do `build.sh` com CRLF: rodar `sed 's/\r$//'` nos arquivos de texto ao copiar
  (arquivos editados no Windows).

## Integração com o build da ISO

1. **`config/rkdxos.conf`** — novas variáveis:
   ```bash
   # --- Repositório próprio -------------------------------------------
   REPO_DIR="/var/tmp/veredas-repo"   # gerado pelo repo.sh
   REPO_URL=""                        # vazio = sistema instalado não aponta p/ repo remoto (ainda)
   ```
2. **`build.sh` → `run_chroot_setup()`**: se `$REPO_DIR/dists` existir, fazer
   `mount --bind -o ro "$REPO_DIR" "$CHROOT/tmp/rkdxos/repo"` antes do chroot e desmontar
   depois (incluir em `umount_chroot`, que roda no `trap EXIT`). O `veredas.list` já é copiado pelo
   `cp config/packages/*.list` existente.
3. **`scripts/chroot-setup.sh`**, logo após o bloco do Flathub (~linha 91):
   ```bash
   if [ -d "$D/repo/dists" ]; then
     log "Pacotes próprios (repositório local do $DISTRO_NAME)"
     echo "deb [signed-by=$D/repo/veredas-archive-keyring.gpg] file:$D/repo $CODENAME main" \
       > /etc/apt/sources.list.d/veredas-local.list
     apt-get update
     mapfile -t PKGS < <(list "$D/veredas.list")
     install_pkgs veredas-archive-keyring "${PKGS[@]}"
     rm -f /etc/apt/sources.list.d/veredas-local.list
     apt-get update
   fi
   if [ -n "${REPO_URL:-}" ]; then
     cat > /etc/apt/sources.list.d/veredas.sources <<EOF
   Types: deb
   URIs: $REPO_URL
   Suites: $CODENAME
   Components: main
   Signed-By: /usr/share/keyrings/veredas-archive-keyring.gpg
   EOF
   fi
   ```
   O `_apt` precisa conseguir ler o repo montado (bind read-only de `/var/tmp` funciona;
   se der erro de permissão, ajuste as permissões da pasta — **não** use `[trusted=yes]`,
   que desliga a verificação da assinatura).
4. **`.gitignore`**: ignorar artefatos de build de pacote (`packages/*/debian/.debhelper/`,
   `packages/*/debian/<pacote>/`, `packages/*/debian/files`, `*.deb`, `*.buildinfo`, `*.changes`).
5. **`README.md`**: seção "Repositório próprio" com o fluxo abaixo.

## Fluxo de uso (WSL)

```bash
cd /mnt/d/dev/rkdxOsUbuntu
bash repo.sh key                          # só uma vez
bash repo.sh build && bash repo.sh publish
sudo bash build.sh                        # a ISO já sai com os pacotes do veredas.list
```

### Criar um novo programa

1. Copiar `packages/veredas-hello/` para `packages/<novo-nome>/`.
2. Ajustar `debian/control` (nome, descrição, `Depends`), `debian/install` e `debian/changelog`.
3. Colocar o código em `src/`.
4. `bash repo.sh build <novo-nome> && bash repo.sh publish`.
5. Se deve vir na ISO, adicionar o nome em `config/packages/veredas.list`.

### Lançar atualização de um programa

`cd packages/<nome> && dch -i` (sobe a versão) → `repo.sh build <nome>` → `repo.sh publish`.
Com o repo hospedado, os usuários recebem por `apt upgrade` / Discover.

## Hospedagem futura

O repositório é **estático**: basta publicar o conteúdo de `$REPO_DIR` **sem** `conf/` e `db/`
(só `dists/`, `pool/` e a chave pública) e definir `REPO_URL` no `rkdxos.conf`. Opções avaliadas:

| Opção | Prós | Contras |
|---|---|---|
| GitHub Pages | Grátis, publica via GitHub Actions | ~1 GB de limite |
| VPS + nginx | Controle total, domínio próprio | Manter o servidor |
| Cloudflare R2 / S3 | Barato, escala | Script de sync |

Com HTTPS, o pacote `apt-transport-https` não é mais necessário (já vem no apt do 26.04).

## Checklist de implementação

- [ ] `packages/veredas-hello/` (script + `.desktop` + `debian/`)
- [ ] `packages/veredas-archive-keyring/` (`debian/` instalando a chave em `/usr/share/keyrings/`)
- [ ] `repo/conf/distributions` e `repo/conf/options`
- [ ] `repo.sh` com `key`, `build`, `publish`, `serve`, `list`
- [ ] `config/packages/veredas.list`
- [ ] `REPO_DIR` / `REPO_URL` em `config/rkdxos.conf`
- [ ] Bind-mount do repo em `build.sh` (`run_chroot_setup` + `umount_chroot`)
- [ ] Bloco de instalação em `scripts/chroot-setup.sh`
- [ ] `.gitignore` para artefatos de pacote
- [ ] Seção no `README.md` e status ✅ em `docs/roadmap/README.md`

## Verificação

1. `bash repo.sh key && bash repo.sh build && bash repo.sh publish` sem erros;
   `bash repo.sh list` mostra `veredas-hello` e `veredas-archive-keyring`.
2. Assinatura válida: `gpg --verify /var/tmp/veredas-repo/dists/resolute/InRelease`.
3. `lintian` nos `.deb` sem erros graves.
4. Teste de APT isolado: `bash repo.sh serve` e, em `sudo bash build.sh shell` (ou uma VM),
   adicionar a fonte com a chave → `apt update && apt install veredas-hello` → o comando roda e o
   atalho aparece no menu.
5. `sudo bash build.sh` → `veredas-hello` aparece em `casper/filesystem.manifest` e não sobra
   `veredas-local.list` em `/etc/apt/sources.list.d/` do chroot.
6. Subir a versão (`dch -i`), rebuild + publish, e `apt upgrade` no chroot atualiza o pacote.
