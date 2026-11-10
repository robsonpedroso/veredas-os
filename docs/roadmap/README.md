# Roadmap do Veredas

Cada item com plano detalhado tem um documento próprio. Atualize o **Status** ao começar/terminar.

| # | Item | Status | Documento |
|---|---|---|---|
| 01 | Repositório APT próprio (programas próprios em `.deb`, reprepro) | 📝 Planejado | [01-repositorio-apt.md](01-repositorio-apt.md) |
| 02 | Configs e arte como pacotes (`veredas-settings`, `veredas-artwork`) — tirar do `includes.chroot` para chegarem por atualização | 🚧 Em andamento — feito na edição Trinity (`veredas-tde-*`, projeto rkdxInterface); falta o Plasma e publicar no repositório (01) | `../rkdxInterface/README.md` |
| 03 | Tema de boot Plymouth e tema SDDM próprios | 🚧 Em andamento — Plymouth e tela de login (TDM) prontos na edição Trinity; falta o SDDM do Plasma | `../rkdxInterface/README.md` |
| 06 | Edição Trinity (visual do KDE 3): `DESKTOP="trinity"` | 🚧 Em andamento — build pronto, falta testar em VM | `../rkdxInterface/README.md` |
| 04 | ISO live com Secure Boot (shim + GRUB assinados do Ubuntu na imagem EFI) | 💡 Ideia | — |
| 05 | CI (GitHub Actions) gerando a ISO e publicando o repositório | 💡 Ideia | — |

**Legenda:** 💡 Ideia · 📝 Planejado (decisões tomadas, pronto para implementar) · 🚧 Em andamento · ✅ Feito
