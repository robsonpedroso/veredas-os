# Política de segurança

O **Veredas** é um **projeto de estudo e não recebe atualizações de segurança**.

Os pacotes do sistema vêm dos repositórios do Ubuntu 26.04 LTS, então o `apt`/Discover instala
as correções que o próprio Ubuntu publicar. Já a ISO, os scripts de build, as configurações e as
artes deste repositório **não têm suporte nem correções garantidas**. A sessão live entra com
login automático, sem senha.

- **Não use** o Veredas como sistema principal, em servidores, com dados sensíveis ou para
  operações bancárias.
- Se encontrar um problema de segurança **nos scripts deste repositório** (por exemplo, algo que
  exponha o computador de quem gera a ISO), relate de forma **privada** pela aba
  **Security → [Report a vulnerability](https://github.com/robsonpedroso/veredas-os/security/advisories/new)**,
  em vez de abrir uma issue pública.
- Vulnerabilidades em pacotes de terceiros (kernel, Ubuntu, KDE Plasma, Trinity, Firefox,
  Calamares…) devem ser relatadas aos respectivos projetos.
