# Estudo: aprimoramento das cotas (plantas, plantas detalhadas, vistas e ISOs)

Discussão de 04/12/2026. Ainda não implementado; é a direção combinada para a próxima etapa.

## Referência das cotas: peça, não aresta

- A unidade de cota é o **grupo/componente** (a peça do estande: parede, balcão, testeira, arquibancada,
  pórtico). Cotar pelas arestas cota ripas, chanfros, segmentos de curva e letras: centenas de cotas.
- **Arestas só para refinar:**
  - peça girada ou com contorno irregular (curva, L): pontos extremos da geometria projetada na vista,
    em vez da caixa envolvente;
  - vãos dentro de uma peça (porta, nicho, abertura de TV): recortes nas faces da parede;
  - ancoragem: a cota sai do ponto real da quina.

## Motor único, no plano da câmera

1. Projetar na vista as peças visíveis no quadro (contorno 2D de cada uma).
2. Levantar as linhas de referência (limites horizontais e verticais na imagem); linhas a menos de
   1–2 cm viram uma só; cada linha com peso pelo tamanho/tipo da peça.
3. Cadeias em escada: 1º nível parciais, 2º nível total; mesmo afastamento entre níveis; segmento
   curto demais junta com o vizinho ou leva o texto para fora.
4. Lados: baixo e esquerda da imagem; direita e topo quando precisar.

## Regras por tipo de vista

| Vista | O que cotar |
|---|---|
| Planta baixa | Total e parciais nos dois eixos, área, nível do piso (ex.: +0,10) |
| Planta detalhada | O mesmo + amarração dos elementos internos a partir de uma parede de referência + vãos |
| Vista frontal/lateral (paralela, de frente) | Larguras em cadeia (painéis, vãos) e alturas em cadeia (piso, base, topo da parede, testeira) |
| ISO | Envelope e poucas parciais escolhidas (cotar tudo na ISO polui) |

## Controle do usuário

- Classificação automática pela forma (parede, piso, testeira, balcão, mobiliário) e pelas tags já usadas
  (ESTRUTURAS, ELÉTRICA, KV).
- Por peça: botão direito → "Sempre cotar" / "Nunca cotar" (guardado na peça, como o "Ignorar seleção").
- Nível de detalhe por cena: Envelope / Parciais / Completo.
- Prévia na cena: desenhar as cotas no SketchUp para conferir antes de exportar, e desfazer.

## Fases

1. Motor comum + vistas frontais (a planta baixa já está parcialmente pronta em `cotas_iso.rb`).
2. Controle por peça + prévia na cena.
3. Planta detalhada (amarração interna e vãos) + ISO com parciais escolhidas.

## Pendente do Tarcisio para calibrar

1. Nos projetos da montadora, cada elemento é um grupo/componente separado, ou é comum vir explodido?
2. Dois ou três `.skp` reais + uma prancha de detalhamento considerada "certa" pela montadora.
