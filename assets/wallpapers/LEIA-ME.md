# Papéis de parede de exemplo

Coloque aqui imagens `.jpg`, `.jpeg`, `.png` ou `.webp` (ideal: 1920x1080 ou maior).

O build faz duas coisas com elas:

1. **Seletor do KDE**: cada imagem vira um papel de parede em
   *Botão direito na área de trabalho → Configurar área de trabalho e papel de parede*.
   (Ficam em `/usr/share/rkdxos/wallpapers/` no sistema.)
2. **Pasta do usuário**: no primeiro login, são copiadas para
   `~/Imagens/Papéis de parede/` de cada usuário (inclusive na sessão live).

O nome do arquivo vira o nome exibido (ex.: `Serra da Canastra.jpg` → "Serra da Canastra").

Para usar uma delas como **papel de parede padrão**, coloque o nome do arquivo em
`DEFAULT_WALLPAPER` no `config/rkdxos.conf`.

Este arquivo `LEIA-ME.md` é ignorado pelo build.
