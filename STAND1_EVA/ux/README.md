# Nova UX do EVA — protótipo e decisões

`prototipo.html` é a interface nova como página navegável, com dados de exemplo (nomes reais do
arquivo do BTX, medidas inventadas). Abra no navegador. A barra do topo troca a largura da janela
(840, 1100, 1280, máxima) e o tema, para ver o comportamento adaptável. "Simular exportação do kit"
mostra o painel de atividade em andamento.

É a base da interface real: a fase 2 troca os dados de exemplo pelas chamadas ao plugin.

## Decisões (entrevista com o Tarcisio)

| Ponto | Decisão |
|---|---|
| Escopo | Reestruturar pelo fluxo, com o kit Canva dentro |
| Eixo | **Ambiente no centro**: lista de ambientes à esquerda |
| Janela | Adaptável: 3 colunas a partir de ~1180 px; abaixo, 2 colunas com os detalhes numa gaveta; abaixo de ~720 px a lista também vira gaveta |
| Visual | Escuro por padrão, claro opcional. O degradê Stand1 só marca o que é ativo |
| Fonte | Barlow em tudo, embutida no plugin |
| Projeto inteiro | Item fixo "Projeto" no topo da lista: kit completo, predefinições, Logos |
| Dentro do ambiente | Abas: Cenas · Artes · Render IA · Exportar |
| Miniaturas de cena | **Não existem** (pesam e não agregam) |
| Opções de exportação | Predefinição do projeto, com exceção por ambiente (Padrão / Ligado / Desligado) |
| Operações longas | Painel de atividade no rodapé: progresso, cancelar, histórico |
| Clique numa cena | Um clique seleciona no painel; duplo clique vai para a cena no SketchUp |
| Entrega | Interface nova por padrão, com interruptor para voltar à antiga por algumas semanas |
| Dicas | Botão **Dicas** no cabeçalho (ou a tecla `?`) esconde ou mostra os textos explicativos; a escolha fica salva |

### Dicas

Texto marcado com a classe `tip` é explicação, não informação: instruções de uso ("um clique
seleciona"), descrição das opções, atalhos e o parágrafo que acompanha um aviso. Com as dicas
escondidas (`.no-tips .tip { display:none }`) continuam na tela: o título dos avisos, os estados, as
medidas e a origem delas, os contadores e os nomes dos arquivos. Regra para a fase 2: todo texto novo
que ensina a usar entra com `tip`; o que informa o estado do projeto, não.

## Sistema de design

- **Cores** (tokens em `:root`; o escuro é o padrão, o claro entra por `prefers-color-scheme` ou `data-theme`):
  superfícies `--bg`, `--s1`..`--s4`; linhas `--line`, `--line2`; texto `--fg`, `--fg2`, `--fg3`;
  destaque `--accent`; estados `--ok`, `--warn`, `--err`; tipos de cena `--iso`, `--planta`, `--vista`.
- **Identidade Stand1:** degradê `#FF4D8D → #C84FBF → #4DA8F0` (`--grad`), azul `#1A2DB8`, rosa `#D6357F`.
  O degradê aparece só na linha do cabeçalho, na aba atual, na ação principal e no progresso.
  O botão principal usa uma versão mais escura (`--grad-btn`) para o texto branco passar de 4,5:1.
- **Contraste:** texto e chips conferidos nos dois temas (WCAG AA, mínimo 4,5:1).
- **Tipografia:** Barlow 400/500/600/700; título 26 px, corpo 14 px, rótulos em caixa alta com
  espaçamento; números tabulares nas medidas.
- **Responsivo pela janela, não pela tela:** `container-type: inline-size` na janela do plugin e
  `@container` nos limiares, porque o plugin é uma janela flutuante de largura variável.
- **Estado nos ícones de tipo:** o ponto do tipo que falta (ISO ou planta) vira anel âmbar na lista
  de ambientes; não há triângulos de aviso espalhados.

## Fases

1. **Sistema de design e protótipo** (este diretório).
2. **Feita:** casca nova ligada ao plugin (`html/ui2.*`): lista de ambientes, abas, rodapé de atividade e
   item Projeto. Cenas e revisão do kit já funcionam; Artes, Render IA e Exportar abrem a interface
   clássica na aba certa (`ui_trocar`). Interface, tema e Dicas ficam em `settings.json`, chave `ux`.
   A clássica tem o botão "Interface nova" no cabeçalho.
3. **Feita:** todas as áreas na interface nova (`html/ui2_ext.js`): Predefinição, Render IA (por ambiente), Logos
   e Mapa de Artes (peças por ambiente na aba Artes; revisões, PDF e nomes rápidos na aba Mapa de Artes do projeto).
   Mesmos callbacks do Ruby da clássica; a Predefinição é a mesma das preferências e vale para o kit.
4. Predefinições, testes visuais e o interruptor interface nova/antiga.
