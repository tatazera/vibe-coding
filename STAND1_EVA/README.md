# EVA Stand1

Plugin SketchUp 2026 da **Stand1 Produções**. Quatro abas, um fluxo: exportar as
Scenes, gerar os prompts de render com IA (**Nano Banana** / Google Gemini),
tratar as logos e diagramar o **Mapa de Artes**.

Substitui o fluxo manual: SketchUp → export → fundo no Canva → prompt manual → DeepL.

---

## Abas

### Render IA — gerador de prompts
Um prompt curto, em português, para colar no **Nano Banana** junto do PNG exportado da cena.
A câmera e a geometria vêm da imagem: o texto não descreve ângulo nem o estande.
- **Tipo de projeto** (início da frase): *Estande*, *Interna de estande*, *Estande externo* ou
  *Cenografia* — ex.: "Imagem foto-realística interna de estande em pavilhão...". Estande externo
  sai sem o pavilhão (sem teto em grid) e com "Luz geral em branco frio/quente"
- **Base fixa**, igual em todos os projetos: pavilhão tecnológico, teto em grid metálico preto,
  luminárias LED, sem estruturas aéreas, sem alterar a geometria
- **Alternâncias a cada render:** branco frio ou quente, com ou sem público
- **Ajustes gerais:** frases do projeto inteiro, uma por linha (piso, materiais...). Salvos por projeto
- **Ajustes da cena:** só daquela vista, somados aos gerais. Linhas "elemento → por" (ex.: *linhas
  amarelas das colunas → fita LED branco frio*) ou só a frase livre. Ficam salvos na própria cena,
  dentro do arquivo do SketchUp (os antigos CRITICALs por cena foram migrados para cá)
- O prompt se atualiza sozinho a cada mudança. Clique numa cena para editá-la; marque as cenas
  para **Copiar marcadas** (ou **Salvar .txt**). **Copiar** no card copia só a cena em edição

### Apresentação — exportador de Scenes
- Resolução 4K padrão (2K / FHD / HD ou customizada): você define a largura e a
  altura acompanha o enquadramento da vista, para o PNG sair exatamente como a cena mostra
- Fundo branco / preto / transparente
- Cenas com proporção própria (as pranchas 16:9 do Mapa de Artes) exportam exatamente em 16:9
- **Estilo do print:** *Como está na cena* (padrão) grava a cena exatamente como está no SketchUp.
  *Otimizado para IA* muda o estilo **só durante o export** (nada é salvo na cena): sombras off,
  texturas on, sem perfis, profundidade, extensão, pontas e tremido de linha, sem geometria oculta,
  guias, névoa, marca d'água, céu, chão e horizonte. Arestas finas ficam (separam planos de mesma
  cor); a opção *Sem linhas* esconde todas. A escolha fica salva
- Opções de estilo que não existirem na sua versão do SketchUp são ignoradas e listadas nos avisos
  ao fim do export
- Export em lote, uma cena por vez, com o nome do arquivo em andamento no rodapé
- **Corte automático (ISO e planta):** a imagem acompanha o que está desenhado (modelo, grid,
  cotas e textos) com a mesma margem nos quatro lados (padrão 3% do lado maior, ajustável) — o
  corte que era feito à mão. A margem é medida na resolução final da imagem (texto e pontos de
  cota têm tamanho fixo em pixel). Só em câmera paralela; vistas e renders saem como a cena está, e o
  corte nunca passa do quadro da cena. A resolução escolhida vale para o lado maior da imagem
- **Detalhamento (cotas):** com o Detalhamento ligado no conjunto, a ISO, a planta e a vista (câmera
  paralela) saem **cotadas, em um arquivo só** (`NOME.png`); desligado, saem limpas. As cotas são **nativas do SketchUp** (herdam o
  estilo e a cor de cotas do seu modelo; o EVA pede o vinho e os pontos nas pontas quando a
  versão do SketchUp deixa): largura e profundidade nas **duas arestas do piso que a câmera vê na
  frente**, afastadas do estande, e a **altura total** na quina mais à esquerda. A altura (a que o
  orçamento usa) vem das **paredes e testeiras**, reconhecidas pela forma — placa vertical com
  pelo menos 1 m de comprimento, 30 cm de altura e no máximo 40 cm de espessura —, da base da
  mais baixa ao topo da mais alta; planta, luminária, truss, anel suspenso, coluna e balcão não
  contam (sem nenhuma parede achada, usa o topo de tudo e avisa). **Largura e profundidade vêm do
  piso do estande** (o m² do orçamento): a laje do piso — até 35 cm de altura, lados de pelo menos
  1 m, ou várias peças de piso no mesmo nível lado a lado — dentro do quadro da cena; o que passa
  do piso (jardineira, painel, truss) não conta, nem o piso geral do pavilhão, os outros espaços do
  arquivo ou as pranchas do Mapa de Artes (grupo KV). Sem piso achado, usa o envelope de tudo que
  está no quadro e avisa. As cotas só existem durante a gravação: o modelo não muda. Peças soltas
  (faces sem grupo ou componente) não entram na leitura
- **Kit Canva · ambientes (etapa 1 de 5):** a seção lê as cenas do modelo e as agrupa por ambiente
  para o kit que vai ao Canva (imagens em uma pasta por ambiente + CSV de texto para o *Criar em
  massa*). O **tipo** da cena vem da **câmera**: planta de topo, ISO paralela ou vista paralela;
  perspectiva é render e fica fora. O **ambiente** vem do **nome** da cena sem as palavras PLANTA,
  ISO, VISTA (`PLANTA HACKATHON` e `HACKATHON` → ambiente HACKATHON). Nomes que não casam
  (`PLANTA PALCO ECO` × `PALCO ECOSSISTEMAS`) ficam em grupos separados com a sugestão **juntar
  com...**. Na tela você move cenas entre ambientes, cria ambiente novo, renomeia, junta, tira
  cenas do kit; avisos mostram o que falta ("sem planta", "sem ISO", "2 ISOs"). A revisão fica no
  .skp, presa ao ID da cena (sobrevive a renomear a cena). *Ainda não exporta: imagens, medidas e
  CSV são as próximas etapas.*
- Restaura as configurações originais do modelo ao final

### Logos — tratamento de imagem
- Remoção de fundo via API remove.bg (chave persistida em `%APPDATA%/STAND1_EVA`)
- Recolorir a logo com cor sólida preservando a transparência
- Conta-gotas global (captura a cor de qualquer pixel da tela, dentro ou fora do SketchUp)
- Drag-and-drop de PNG/JPEG e exportação do PNG final

### Mapa de Artes — pranchas 16:9 por ambiente, ligadas ao modelo
Você marca a arte; o EVA mede, cota, diagrama e acompanha as mudanças do projeto.
- **Marcação manual (nada é deduzido do nome do material):** selecione no SketchUp um **grupo**,
  um **componente**, uma **imagem importada (PNG/JPG colocado direto)** ou **faces** (clique triplo
  pega as vizinhas) — vários de uma vez, ou dentro de um grupo aberto. O painel mostra **ao vivo** a
  medida, a forma e avisa se a seleção já está na lista. Dê o nome (ou clique num nome rápido:
  TESTEIRA FRONTAL, PAREDE FUNDO, LOGO PVC...), a **quantidade** e **frente e verso** — digitados por
  você, o plugin não conta nada — e uma observação opcional
- **Item inteiro = uma peça, pela caixa envolvente:** cada grupo, componente ou imagem selecionado
  vira **uma peça só**, medida pela **largura total × altura máxima** do item no plano frontal —
  vale para uma frase em PVC com várias letras (que não vira uma peça por letra), peças curvas,
  letras extrudadas (só a face da frente entra) e PNGs. Para uma peça com recorte (porta, nicho),
  as cotas em corrente continuam. **Faces soltas** que se encostam formam uma peça; marque
  **Peça única** para juntar TUDO o que está selecionado numa peça só (caixa do conjunto).
  Marque **Seccionado** para painel modulado (ex.: parede de vidro em octanorm com a arte
  passando pelos vidros): vira uma peça com a medida total, cada seção é desenhada no lugar
  com o vão dos montantes e as cotas em corrente mostram seção por seção e cada montante
- **Ambientes:** você cria e nomeia (barra lateral) e **renomeia quando quiser**: lápis ✎ em cada
  ambiente, botão **✎ Renomear** no título, ou clique no nome do ambiente que já está ativo (Enter
  confirma, Esc cancela). Tudo que adicionar entra no ambiente ativo, e é
  esse vínculo (não a posição no modelo nem o nome) que separa o Credenciamento da Plenária: cada
  peça carrega o ambiente, e as alterações são lidas peça a peça e agrupadas por ambiente.
  Mover uma peça de ambiente é um clique. Funciona igual num arquivo com vários ambientes ou num só
- **Ambiente sugerido pela cena ativa:** se a cena ativa do SketchUp tem o nome de um ambiente (acento,
  caixa e pontuação não contam; "01 CREDENCIAMENTO - vista 2" e "ARTES - 01 CREDENCIAMENTO" servem), o
  destino já vem marcado ("→ 08 PLENÁRIA · pela cena") e a lista pula para ele ao adicionar. Cena que
  cabe em mais de um ambiente não sugere nada. Dá para desligar em "seguir a cena ativa"
- **Nomes rápidos editáveis:** a lista de botões (padrão: o vocabulário do mapa do BTX) é sua — **✎ Nomes**
  edita um por linha (sem repetidos, até 40), **＋ Salvar nome** guarda o que você digitou, **Restaurar
  padrão** volta ao original. Ficam salvos neste computador e valem para todos os projetos
- **Peça ligada ao modelo:** ela guarda a *referência* do objeto (grupo, componente ou imagem; ou das
  faces soltas), não uma cópia da medida. **Atualizar do modelo** (e a abertura da aba, e o Gerar)
  relê as medidas: esticou a testeira ou uma letra, a peça acompanha. Como a referência é o objeto,
  editar o desenho por dentro (apagar e refazer a face, trocar a textura) não a desliga. O painel
  avisa "modelo alterado" quando o projeto muda
- **Substituir sem refazer:** **⟳ Trocar origem** (selecione a arte nova e clique) mantém nome,
  quantidade e ambiente. Se o objeto (ou as faces soltas) for apagado, a peça fica marcada como
  *origem perdida*, avisa o que fazer e usa a última medida lida
- **Revisões (R00, R01...):** **Emitir** congela as medidas e quantidades como a revisão enviada.
  Dali em diante cada peça mostra *nova* ou *alterada (antes → depois)*, e a **lista de alterações**
  sai pronta para copiar e mandar à produção, por ambiente ("altura 3,20 → 3,40 m (+0,20)",
  "quantidade 1 → 3 und.", "REMOVIDA"...). Voltar à medida antiga apaga a alteração da lista
- **Gerar:** uma **prancha 16:9 por ambiente** no grupo "KV - Mapa de Artes" (tag KV), à esquerda do
  modelo, **sem fundo nem retângulo** (exporte com fundo transparente e edite no Canva): título
  "ARTES - AMBIENTE" e rótulo da revisão, cada peça de frente com largura no topo,
  altura à esquerda, **cotas em corrente dos recortes** (ou das seções, no painel seccionado,
  com a altura total à direita) e a etiqueta só com o que você define no plugin: *NOME – 03 und.*
  (e *FRENTE E VERSO*, quando marcado) — a medida já está nas cotas; material e número de
  seções ficam no PDF e no card da peça —, em **Barlow** — a fonte do Canva
  (instalada no Windows; sem ela, sai em Arial) (+ observação e, em vermelho, o que mudou desde a
  revisão — opcional). As
  peças são encaixadas no enquadramento 16:9 mais justo, com texto proporcional à prancha
- **Cores do texto:** títulos, etiquetas e rótulo de revisão em **preto**; observações e destaques
  (alteração desde a revisão, origem perdida) em **vermelho**. A cor das cotas segue o estilo de
  dimensões do modelo
- **Texturas:** a imagem de cada face é ancorada em 3 ou 4 vértices bem espalhados do contorno
  (nunca nos primeiros, que podiam ser quase alinhados e entortavam a arte em riscos diagonais)
- **📄 PDF:** gera (ou atualiza) as pranchas e salva **um PDF só**, com um ou vários ambientes
  (segue o escopo do rodapé): **página de resumo** com todas as peças por ambiente — nome,
  material, largura × altura, quantidade, frente e verso e observação em vermelho, com totais — e
  **uma página 16:9 por ambiente** com a prancha (imagem em alta, fundo branco). O estilo da cena e a
  câmera voltam como estavam e o PDF abre sozinho no fim
- **Cena 16:9 por ambiente:** câmera paralela de frente, proporção 16:9, enquadrando a prancha. Gerar
  de novo atualiza a cena **no lugar** (mesmo nome e posição na lista). A aba Apresentação exporta
  essas cenas exatamente em 16:9
- **Não trava:** a leitura roda só sobre o que você marcou (nunca varre o arquivo inteiro), e o
  desenho é feito em etapas, com progresso e **Cancelar**. Um Ctrl+Z desfaz a geração inteira
- Tudo fica salvo no `.skp` (e num arquivo ao lado, por projeto). O modelo real nunca é alterado
- Ainda não faz: apliques em PVC desenhados sobre o painel com cotas de posição até o piso

### Planta — projeções, grid, elétrica e DXF (aba Apresentação)
Seção **Planta · cenas de topo**, no mesmo fluxo do export. O EVA lê a câmera de cada cena:
topo paralelo = planta; vista paralela horizontal = elevação; isométrica e perspectiva são
ignoradas por essas funções. Cena inclinada mais de 2° avisa em vez de gerar torto.
- **Projeções acima do corte:** contorno tracejado só da tag **ESTRUTURAS** que fica inteira
  acima do plano de corte (testeira, travessas). Mobiliário, equipamentos e comunicação visual
  não entram. Cor configurável
- **Grid 1 m:** só dentro do perímetro do piso (achado na tag ESTRUTURAS), alinhado ao canto e
  à orientação do piso. Cor configurável
- **Elétrica + legenda:** simbologia ABNT (NBR 5444) — refletor = arandela, dicroica = ponto de
  luz no teto, plafon = luminária no teto, tomadas baixa/média/dupla/220 V, ponto de rede, ponto de TV (legenda com h = 1,60 m), quadro
  e caixa de passagem (fita
  LED em traço e ponto, com cor própria) e legenda com quantidades. A fita é lida pelo material
  (como no Memorial), em metros pela mesma conta (área ÷ largura configurada lá). Símbolos com
  miolo branco, todos na mesma escala
- **No export, a planta fica por cima de tudo** (inclusive das paredes cortadas): o corte é
  isolado num grupo temporário, desfeito logo após gravar o PNG. No "Aplicar na cena" ela fica
  logo abaixo do corte (sobre móveis e piso)
- **Pontos elétricos (botão do raio na toolbar, ou ＋ Tomada no painel):** liga/desliga a
  ferramenta sem abrir o EVA. Clique no piso solta um ponto; clique numa tomada existente marca
  para editar (trocar o tipo pela lista/↑↓, girar com ←→, F8 liga o ortogonal). Tamanho: + / − (ou PgUp / PgDn) sem nada marcado muda o
  tamanho padrão de todos os símbolos — tomadas já inseridas, próximas, refletores e dicroicas;
  com tomadas marcadas, só elas. "Padronizar todas" no seletor desfaz as exceções. O
  componente é o próprio símbolo ABNT, na cor da elétrica do projeto. Seletor visual no canto da
  tela, clique direito com os tipos, Esc sai. Guia de
  distância até a tomada vizinha e ponto equidistante com imã; cria
  componentes na tag ELÉTRICA que o Memorial já conta
- **Exportar DXF:** marcado, grava um `.dxf` por cena de topo/vista, em mm e 1:1, com camadas
  `ESTRUTURA`, `PROJECAO` (tracejada), `GRID`, `ELETRICA`, `FITA_LED` (traço e ponto) e `LEGENDA`
- **Legenda em tabela:** símbolo | nome | QTD, símbolos no mesmo tamanho, fonte Barlow (se
  instalada; senão Arial) e cor do texto configurável. Posição escolhida no painel: automática,
  ao lado da planta (direita, esquerda, acima, abaixo) ou num canto da imagem
- **Espessura e tamanho:** linhas, tracejados, símbolos e legenda crescem sozinhos com a altura
  do enquadramento (1× até 4 m, no máximo 8×); o painel multiplica por cima (50% a 300%). Vale
  só para o PNG — o DXF sai em tamanho real
- **Aplicar na cena / Limpar:** mostra o resultado na cena atual e deixa selecionadas as peças
  que geraram projeção
- **Ignorar seleção:** tira (ou devolve) da planta e do DXF as peças selecionadas no SketchUp
- As opções ficam salvas por projeto. Nada roda na abertura do plugin

---

## Instalação

1. Baixe o `.rbz` mais recente (`STAND1_EVA_v2.1.0.rbz`)
2. No SketchUp: **Extensions → Extension Manager → Install Extension**
3. Selecione o `.rbz` e reinicie o SketchUp
4. Menu: **Plugins → STAND1 → EVA Stand1** (ou o botão na toolbar)

Na toolbar há três botões: **EVA Stand1** (abre o diálogo), **Mapa de Artes**
(varredura automática, ícone com as cores invertidas para diferenciar) e **Pontos elétricos**
(ícone branco com raio; fica aceso enquanto a ferramenta está ativa).

O plugin checa atualizações automaticamente ao abrir (via GitHub).

---

## Desenvolvimento

Estrutura:

```
STAND1_EVA/
├── build.ps1                 # empacota o .rbz e atualiza latest.json
├── latest.json               # manifesto de auto-update
├── STAND1_EVA_loader.rb      # registra a extension (fonte da versão)
└── STAND1_EVA/
    ├── core.rb               # dialog + callbacks + menu/toolbar
    ├── dictionary.rb         # dicionário PT→EN
    ├── exporter.rb           # export padronizado de Scenes
    ├── prompt_builder.rb     # montagem do prompt (blocos fixos + ajustes e substituições)
    ├── mapa_artes.rb         # mapa de artes: peças ligadas ao modelo, revisões, pranchas 16:9 e cenas
    ├── pdf_mapa.rb           # PDF do mapa (Ruby puro): resumo das peças + pranchas
    ├── planta.rb             # projeções, grid, elétrica, tomadas e DXF
    ├── autoupdate.rb         # checagem/instalação de update via GitHub
    ├── icons/                # ícones da toolbar (EVA e Mapa de Artes)
    └── html/
        └── dialog.html       # interface (identidade visual Stand1)
```

**Build:**

```powershell
powershell -ExecutionPolicy Bypass -File build.ps1
```

Gera o `.rbz` versionado e atualiza o `latest.json`. A versão é lida de
`eva_ext.version` no loader.

Sem PowerShell (macOS, Linux ou publicação pelo Claude), use o equivalente em Python — faz o
mesmo e ainda confere o pacote antes de mexer no `latest.json`:

```bash
python3 STAND1_EVA/build.py --notas "o que mudou nesta versão"
```

O passo a passo completo de publicação (build, commit e push no `main`) está no `CLAUDE.md`.

---

© 2025 Stand1 Produções
