# LegisBrasil — VadeInk para KOReader

<p align="center">
  <img src="legisbrasil.koplugin/assets/vadeink_logo.png" alt="VadeInk — Vade Mecum para E-Ink" width="360">
</p>

**Vade Mecum brasileiro offline e otimizado para leitores E-Ink (Kindle, Kobo e KOReader)**, com download direto das leis oficiais do Portal da Legislação do Planalto via Wi-Fi, busca numérica instantânea por artigo e módulo didático de **Explicação, Exemplos Práticos e Flashcards** carregado via JSON.

> **Versão atual do plugin:** `0.6.0` · **Resolução-base calibrada:** `1072 × 1448` (Kindle Paperwhite 4, com escala proporcional para outras telas KOReader)

---

## Capturas de tela reais (KOReader `1072 × 1448`)

| Início & Biblioteca | Teclado Numérico de Artigos | Leitor Oficial |
| :---: | :---: | :---: |
| ![Início e Biblioteca](docs/screenshots/01-inicio-biblioteca.png) | ![Teclado de Artigos](docs/screenshots/02-teclado-artigos.png) | ![Leitor de Artigo](docs/screenshots/03-leitor-artigo.png) |

| Estudo — Explicação Didática | Estudo — Flashcard de Fixação |
| :---: | :---: |
| ![Estudo Explicação](docs/screenshots/04-estudo-explicacao.png) | ![Estudo Fixação](docs/screenshots/05-estudo-fixacao.png) |

---

## Principais funcionalidades

- **Navegação em tela cheia estilo aplicativo:** telas proporcionais sem janelas flutuantes empilhadas, com logo **VadeInk** no cabeçalho e confirmação opcional ao sair no `✕` (*"Não perguntar novamente"*).
- **8 normas federais no catálogo:**
  - **CF/88** (`br:cf:1988`) — Constituição Federal
  - **CLT** (`br:clt:1943`) — Consolidação das Leis do Trabalho
  - **Código Civil** (`br:cc:2002`)
  - **CPC/15** (`br:cpc:2015`) — Código de Processo Civil
  - **Código Penal** (`br:cp:1940`)
  - **CPP** (`br:cpp:1941`) — Código de Processo Penal
  - **CDC** (`br:cdc:1990`) — Código de Defesa do Consumidor
  - **CTB** (`br:ctb:1997`) — Código de Trânsito Brasileiro
- **Download direto pelo Wi-Fi do leitor:** baixa o HTML oficial direto de `planalto.gov.br`, converte `CP1252 → UTF-8`, remove dispositivos revogados/tachados (`<strike>`, `<s>`, `<del>`) e indexa artigos e ADCT em Lua puro (sem depender do PC).
- **Teclado numérico dedicado:** antes de digitar, oferece atalhos de **Sumário** (Títulos/Capítulos), **Artigos com Estudo** e **Buscar na lei** (sem listar artigos antecipadamente); ao digitar, exibe sugestões de prefixo, prévia e `ABRIR ART. X`.
- **Leitor com ajuste de fonte (`A-` / `A+`) e Notas Pessoais:** ajuste rápido da tipografia (`17pt`–`31pt`) e anotações próprias por artigo salvas separadamente do texto oficial.
- **Consulta rápida, Busca Textual, Favoritos e Histórico:** retome o último artigo lido em 1 toque na tela inicial e pesquise também nos resumos de estudo.
- **Modo Explicação & Estudo (3 abas):**
  1. **Explicação:** card `EM RESUMO` + regra geral, pontos-chave e pegadinhas de prova.
  2. **Exemplo:** cenários concretos com aplicação prática.
  3. **Fixação:** flashcards interativos com resposta oculta e botão `REVELAR RESPOSTA`.
  - Navegação inteligente entre artigos comentados (`◀ Estudo Anterior` / `Próximo Estudo ▶`).
- **Pacotes de estudo remotos em JSON (sem servidor/banco):** sincronize todas as leis em 1 toque (`↻ Baixar / atualizar todos os pacotes`) direto de [`vadeinkbrasil-collab/study-repo-template`](https://github.com/vadeinkbrasil-collab/study-repo-template) (ou qualquer URL em **⚙ Ajustes**).

---

## Instalação no KOReader

### Kindle / Kobo (via USB)
1. Baixe este repositório (ou o `.zip` da release) e localize a pasta `legisbrasil.koplugin/`.
2. Conecte seu leitor ao computador por USB.
3. Copie a pasta `legisbrasil.koplugin` inteira para dentro do diretório de plugins do KOReader:
   - **Kindle:** `/mnt/us/koreader/plugins/legisbrasil.koplugin` (aparece no Windows como `koreader\plugins\legisbrasil.koplugin`)
   - **Kobo:** `.adds/koreader/plugins/legisbrasil.koplugin`
4. Se já existir uma versão antiga de `legisbrasil.koplugin`, remova ou substitua a pasta antiga antes de copiar.
5. Reinicie o KOReader e abra **LegisBrasil** pelo menu principal (ícone de ferramentas / lupa conforme sua barra superior).

### Linux / WSL (testes no desktop)
Copie `legisbrasil.koplugin` para `~/.config/koreader/plugins/legisbrasil.koplugin` e reinicie o KOReader.

---

## Como baixar leis e pacotes de estudo no dispositivo

1. Conecte o Kindle/Kobo ao Wi-Fi.
2. No LegisBrasil, toque em qualquer norma marcada como **`(baixar)`** ou acesse **↻ Atualizar Wi-Fi**.
3. Para receber explicações, exemplos e questões de prova: toque em **↻ Atualizar Wi-Fi → Baixar pacotes de estudo (GitHub JSON)**.

Os textos legais são gravados localmente em `<KOReader DataDir>/legisbrasil/library/<slug>/content.json` e os pacotes didáticos ficam separados em `<KOReader DataDir>/legisbrasil/education/<slug>.json`.

---

## Estrutura do repositório

```text
.
├── README.md
├── docs/
│   └── screenshots/
│       ├── 01-inicio-biblioteca.png
│       ├── 02-teclado-artigos.png
│       ├── 03-leitor-artigo.png
│       ├── 04-estudo-explicacao.png
│       └── 05-estudo-fixacao.png
└── legisbrasil.koplugin/
    ├── _meta.lua
    ├── main.lua
    ├── legisbrasil_storage.lua
    ├── legisbrasil_widgets.lua
    ├── legisbrasil_ui.lua
    ├── legisbrasil_parser.lua
    ├── legisbrasil_downloader.lua
    ├── README.md
    ├── assets/
    │   └── vadeink_logo.png
    └── data/
        └── catalog.json
```

---

## Aviso sobre fontes oficiais

Os textos normativos baixados pelo plugin são obtidos diretamente do **Portal da Legislação da Presidência da República (`planalto.gov.br`)**. Para uso jurídico profissional, sempre confira a vigência atualizada na fonte oficial.
