# Memorial Stand1 — nova UX: classificação por lista

Plano definido em entrevista com o Tarcisio (dez/2026). Nada implementado ainda.

## Problema

Hoje a seção de uma peça é a **tag** aplicada na instância do componente (`ESTRUTURAS`,
`MOBILIÁRIO`…). Só componentes viram item; grupos são apenas atravessados. Multi-Espaço é um modo
separado. Resultado: para o memorial funcionar o modelo precisa ser organizado em função dele
(tag em cada peça, converter grupo em componente), o que trava a criação.

## Ideia central

Uma **caixa de entrada** lista o que foi modelado e ainda não tem destino. Cada linha é direcionada
para uma seção (ou "Fora do memorial"). A classificação fica gravada no modelo como atributo, não
como tag.

## Decisões

| Ponto | Decisão |
|---|---|
| Onde grava a seção | **Atributo na definição** do componente (todas as cópias herdam). Tags ficam livres para organização visual |
| Exceção por cópia | Permitida. Ao classificar pela seleção, pergunta "todas as cópias" ou "só estas"; "só estas" grava na instância, que vence a definição. A linha mostra "N exceções" |
| Prioridade de leitura | atributo da instância → atributo da definição → tag (legado) → pendente |
| Projetos antigos | Tag é lida como classificação quando não há atributo. Nada é gravado no modelo sem ação do usuário |
| Aninhamento | A lista mostra só o **componente mais externo** (descendo por grupos). Subcomponentes não aparecem; ação "Abrir" para detalhar as partes |
| Grupos | **Grupo com nome** vira item (igual a componente). Grupo sem nome continua só sendo atravessado |
| Filtro da lista | Caixa de entrada mostra **só o pendente**. Classificados ficam na aba Memorial |
| Descarte | 7ª destinação **"Fora do memorial"**, reversível, com lista própria. Tags `0. OCULTAR` e `4. KV` continuam excluídas automaticamente |
| Sugestão | Cada linha traz uma **seção sugerida** (nome do componente, memória de projetos anteriores, palavras-chave já existentes). Um clique/Enter confirma; "Aceitar todas as sugestões" em lote |
| Memória entre projetos | Biblioteca local nome do componente → seção, alimentada a cada classificação confirmada |
| Formas de classificar | Chips de seção na linha · teclado 1–7 com seleção múltipla (↑↓, Shift) · arrastar para a seção · pela seleção do SketchUp (painel "N selecionadas" com os chips). Clique na linha seleciona e dá zoom no modelo |
| Materiais | Linhas próprias (filtro **Peças / Materiais**), com área e sugestão pelas palavras-chave atuais. Destinos: Revestimentos, Elétrica (fita LED), Fora. Substitui "Gerenciar Revestimentos" |
| Padrão × Multi | **Fluxo único**, sem botão de modo. Sem ambiente criado = memorial padrão; com ambientes = multi |
| Ambiente de uma peça | Pela geometria (grupo de 1º nível marcado como ambiente, como hoje). Peças fora de ambiente caem em **"Sem ambiente"** e podem ser atribuídas pela lista, sem mover geometria (atributo na instância) |
| Atualização | Observer só marca "modelo mudou"; a releitura roda ao voltar para a janela do plugin ou no ⟳. Nada roda enquanto se modela |
| Edição manual | **Edição vence, com aviso**: se a medida/quantidade do modelo mudou, o item ganha marca âmbar "modelo mudou" com o valor novo e botão "usar do modelo" |
| Layout | Sistema de design do EVA (escuro padrão, Barlow, degradê só no ativo, `@container`). Lateral: Projeto, ambientes, "Sem ambiente". Centro com abas **CLASSIFICAR · MEMORIAL · EXPORTAR**. Direita: detalhe do item ou da seleção (vira gaveta em janela estreita) |
| Entrega | Fases, com protótipo antes do motor |

## Atributos (dicionário `STAND1_Memorial`)

- Definição: `secao` = `ESTRUTURAS` … `ELÉTRICA` | `FORA`.
- Instância: `secao` (exceção), `ambiente` (atribuição manual; pid do grupo-ambiente).
- Grupo de 1º nível: `espaco` = true (já existe).
- Material: classificação guardada no estado do projeto (materiais não têm instância).

## Riscos e cuidados

- **Desempenho:** varredura só até o componente mais externo; cache por definição; nada de observer
  que releia o modelo.
- **Undo:** cada classificação é uma operação nomeada ("Stand1 — Classificar"), em lote numa só.
- **Componente compartilhado entre projetos:** atributo na definição viaja com o componente salvo
  em biblioteca — é o comportamento desejado (memória), mas a exceção por instância precisa existir.
- **Chaves de agrupamento** (nome + medidas) continuam as do motor atual, para não quebrar estado
  salvo, revisões (PDF Alt) e KVA.
- **Grupo com nome que é só organização** (ex.: "Iluminação") vai aparecer na lista: resolve-se
  com "Fora do memorial" ou "Abrir" (classificar os filhos).

## Fases

1. **Feita (aguardando validação):** protótipo `ux/prototipo.html`: página navegável com dados de exemplo (caixa de entrada,
   chips, teclado, arrastar, sugestões, ambientes, aba Memorial com aviso "modelo mudou").
   Validação com o Tarcisio antes de seguir.
2. **Motor Ruby**: leitura de atributos com prioridade, varredura "mais externo", grupos nomeados,
   sugestão + biblioteca, materiais, "Sem ambiente". Testes Ruby fora do SketchUp (como
   `tests/test_dimensoes.rb`).
3. **Interface ligada** (`html/ui2.*`, mesmos callbacks), interruptor interface nova/clássica por
   algumas semanas, `build.py` e `latest.json` no padrão do EVA.
4. Conferência no SketchUp real e publicação.

## Estado (versão de teste 8.0.0.1)

- Motor (`classificacao.rb`), janela nova (`ui2.html`, `classificar_ui.rb`) e coletor do memorial já usam
  atributos; testes: `ruby STAND1_Memorial/tests/test_classificacao.rb`.
- Pacote de teste: `python3 STAND1_Memorial_Plugin/build_teste.py` → `teste/STAND1_Memorial_v<versão>.rbz`
  (não mexe no `latest.json`). Nova versão de teste = subir o último número no loader.
- O comando principal abre a janela nova; o memorial completo (editar, PDF, Canva, KVA) segue na janela
  clássica, aberta pelo botão **Abrir memorial**. Edição na aba Memorial nova e o aviso "modelo mudou"
  ficam para as próximas versões de teste.

