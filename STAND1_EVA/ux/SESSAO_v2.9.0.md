# EVA Stand1 v2.9.0 — resumo da sessão de desenvolvimento

Registro do que foi pedido, decidido e feito (branch `claude/sharp-ramanujan-9eiazc`).
O `main` continua na 2.8.2; **nada foi publicado**. Só publicar quando o Tarcisio disser
"publicar" (processo no `CLAUDE.md`).

## Estado atual da interface (ui2.html / ui2.js / ui2_ext.js)

- **Cabeçalho:** EVA STAND1 (maiúsculas), botão ⟳ de atualização (ponto no degradê quando há versão
  nova; faixa "Atualizar / Depois" como no modelo antigo), tema, versão.
- **Lateral:** Projeto + "CONJUNTOS DE CENAS" (antes "Ambientes"), "Novo conjunto", "Sugerir pelos nomes".
- **Conjunto de cenas:** abas Cenas · Render · Exportar (a aba Artes saiu).
  - **Render:** começa vazio; "Incluir cena" lista todas as cenas do modelo (as do conjunto primeiro);
    cada card tem "Remover"; rodapé só com "Salvar .txt" em destaque.
  - **Exportar:** pasta de saída + linha do conjunto (Pasta, Detalhamento, Exportar).
- **Projeto:** abas Exportar kit · Planta e elétrica · Mapa de Artes · Logos; **Predefinição** abre
  pela engrenagem ⚙ no canto do cabeçalho do projeto (não é aba). Sem botão "Exportar kit completo".
  - **Exportar kit:** Pasta de saída; lista de conjuntos, cada um com PASTA (subpasta ou arquivos soltos
    com o nome do conjunto na frente), DETALHAMENTO (ISO e planta cotadas) e Exportar; "Exportar todos".
  - **Planta e elétrica:** bloco LEGENDAS (Projeções, Grid, Elétrica, Fita LED, Cor texto, Escala texto,
    Posição legenda). Leitura das peças sempre **Livre**.
  - **Mapa de Artes (tela única, independente dos conjuntos):** captura da seleção → lista de todas as
    peças → rodapé (Cena 16:9, Destacar alterações, Etiquetas, Nomes rápidos, Gerar mapa, PDF).
    Ambientes são opcionais (＋ Novo ambiente; cada um vira uma prancha).
  - **Predefinição (⚙):** estilo do print, fundo, largura, corte automático (margem), cotas parciais.
- **Padrão visual:** sem textos explicativos nem Dicas; títulos de bloco em maiúsculas com barra do
  degradê; legendas em maiúsculas, menores e em cinza.

## Ruby

- `kit.rb`: por conjunto `pasta` e `det` (salvos no arquivo); `sem_cotas` no plano de exportação.
- `exporter.rb`: ISO/planta cotadas só quando o conjunto tem detalhamento; `ampliar_quadro` antes do
  corte quando há cotas; falha do corte vai para o Registro.
- `cotas_iso.rb`: dedupe de cotas manuais (tolerância 2 cm); planta cotada no padrão da ISO — total
  por fora e parciais pelas arestas das peças, mesmo afastamento (15% do lado maior, 0,5–1,5 m).
- `planta.rb`: `modo_livre?` sempre verdadeiro.

## Para conferir no SketchUp real (não dá para testar fora dele)

1. Margens do corte automático iguais nos quatro lados (se não, mandar o que o **Registro** mostrar).
2. ISO: cotas automáticas não duplicam as feitas à mão.
3. Planta cotada: total + parciais dentro da imagem, no padrão da ISO de referência (SEBRAE 4,00 × 6,50);
   ajustar limites de altura/tamanho das peças (`PARCIAL_PECA_*`) se faltar ou sobrar parcial.
4. Detalhamento desligado: planta cotada some; Pasta desligada: arquivos na raiz com "CONJUNTO - ISO.png".
5. Mapa de Artes: peças antigas continuam no mapa; gerar mapa/PDF com e sem ambientes.
6. Qualquer aba que dê erro ao abrir (lição: a aba Planta quebrou uma vez por definição apagada).

## Testes usados (ficam no scratchpad da sessão, não no repositório)

Playwright com `window.sketchup` simulado: ui3 (60 ok), ui4 (95 ok); Ruby: test_kit2 (32 ok),
test_dedup, test_corte3, test_cotas_planta (parciais 9 ok).

## Teste instalável

`python3 STAND1_EVA/build.py --sem-manifesto` gera o `.rbz` sem mexer no `latest.json`;
depois `git checkout -- STAND1_EVA` restaura o `.rbz` rastreado.

## Próxima etapa

Estudo das cotas (plantas detalhadas, vistas e ISOs): ver `ESTUDO_COTAS.md`.
