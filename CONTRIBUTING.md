# Como contribuir

Obrigado pelo interesse no **Veredas**! Este é um projeto de estudo — perguntas de iniciante,
correções de texto e ideias são todas bem-vindas.

## Reportar um problema

Abra uma issue com:

- versão da ISO (ex.: `veredas-1.00-amd64.iso`) e edição (**Plasma** ou **Trinity**);
- onde rodou (VirtualBox, Hyper-V, pendrive/hardware real) e se é boot BIOS ou UEFI;
- o que você fez, o que esperava e o que aconteceu;
- se o problema for no build, a saída do `build.sh` (ou os arquivos da pasta `log/`).

Problemas de segurança: veja [SECURITY.md](SECURITY.md).

## Enviar uma mudança

1. Faça um fork e crie uma branch a partir da `main`.
2. Faça a mudança — a tabela [Como personalizar](README.md#como-personalizar) do README mostra
   qual arquivo cuida de cada coisa.
3. Teste gerando a ISO (no WSL2 ou Linux):
   ```bash
   sudo bash build.sh                 # edição Plasma
   sudo DESKTOP=trinity bash build.sh # se mexeu na edição Trinity
   # mexendo no visual do Trinity (veredas-tde) numa pasta local:
   sudo INTERFACE_REPO= INTERFACE_DIR=../rkdxInterface DESKTOP=trinity bash build.sh
   ```
   e dê boot nela numa VM (instale, se a mudança afetar o instalador).
4. Abra um pull request explicando o que mudou, por quê e como você testou.

## Combinados

- Scripts em `bash`; comentários e textos em português do Brasil.
- Não use o nome "Ubuntu" nem o logo da Canonical no nome ou na arte da distro.
- Não envie ISOs, a pasta `out/` nem arquivos grandes gerados pelo build.
- Ao contribuir, você concorda que sua contribuição fica sob a [licença MIT](LICENSE) do projeto
  e que vai seguir o [Código de Conduta](CODE_OF_CONDUCT.md).
