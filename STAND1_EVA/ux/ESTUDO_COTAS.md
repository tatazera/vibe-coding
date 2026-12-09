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

## Padrão das plantas cotadas da referência (observado em apresentação de projeto real)

- Cadeias de cota nos **quatro lados**, em níveis (o total no nível mais afastado).
- **Dois envelopes:** o piso/carpete e a estrutura, cada um com o seu total.
- As parciais seguem as **bordas das peças** (paredes, degraus, carpetes de cor diferente, balcão) e não
  fecham obrigatoriamente no total: trechos sem interesse ficam sem cota.
- Há **cotas internas** medindo elementos dentro da planta, com linhas de chamada atravessando a imagem.
- Mesas, cadeiras e plantas não recebem cota.
- A maioria das plantas da apresentação sai sem cota; as ISOs levam cota de envelope + legendas.

Obs.: os arquivos e imagens de referência são confidenciais; este repositório é público. Não gravar aqui
nomes de cliente, medidas nem imagens dos projetos.

## Como mandar os projetos de referência

Os `.skp` não são legíveis fora do SketchUp. `STAND1_EVA/tools/extrair_estrutura.rb` (Console Ruby do
SketchUp) gera um `.json` de poucos KB com a hierarquia de grupos/componentes, tags, cenas e as cotas já
existentes no modelo. Só leitura.

## O que os modelos de referência mostraram (extração de estrutura, dados genéricos)

- Todo o estande vem dentro de **um grupo-raiz** (mais um grupo na tag da ISO e, às vezes, um de apoio).
  As peças reais ficam 1–2 níveis abaixo; em projeto grande a árvore chega a 5 níveis e milhares de nós
  (mobiliário e acessórios repetidos, com muita geometria interna).
- **Quase nada tem nome** (nomes automáticos "Agrupar#N", "Componente#N"); tags só `Layer0` e a da ISO.
  Logo: classificar pela **forma** (caixa envolvente), não por nome nem tag.
- Famílias por forma: piso/carpete (placa de ~2 mm, grande), parede/testeira (fina, alta), painel baixo,
  pilar/ripa (seção pequena, alto, repetido), degrau/palco (baixo, largo), balcão/mobiliário.
  Ripas e pilares repetidos (dezenas de cópias iguais) não devem receber cota individual.
- Peças com **ângulo** e caixas rotacionadas existem: usar o contorno projetado, não só o min/max.
- As cotas manuais existentes são poucas (6–10), todas **lineares de envelope** (largura, profundidade,
  altura total); em planta, cadeias de vãos iguais. Ficam em `Layer0` ou na tag da ISO.
- Os modelos estavam sem cenas salvas na extração; a prévia/teste deve criar a cena temporária.

## Estado da fase 1 (implementada na branch de trabalho, ainda não testada no SketchUp real)

- `cotas_motor.rb` (novo, só matemática): classifica a peça pela forma (piso, parede, painel, pilar,
  palco, balcão, mobiliário, estrutura), ignora séries repetidas, monta as cadeias em escada
  (nível 1 parciais, nível 2 total do piso, nível 3 total da estrutura quando passa do piso) e
  compara cotas manuais por POSIÇÃO.
- `cotas_iso.rb`: planta e vista frontal/lateral usam o mesmo motor (`com_cotas_2d`); a ISO usa a
  comparação por posição. As cotas continuam nativas e temporárias (operação desfeita), então herdam
  fonte e tamanho do SketchUp de cada usuário.
- `exporter.rb`: uma imagem só por cena. Com o Detalhamento ligado, a planta, a vista e a ISO saem cotadas
  (sem arquivo extra); desligado, saem limpas. A vista paralela horizontal também recebe o corte automático.
- Fica para as fases 2 e 3: prévia em Overlay, diagnóstico das cotas manuais, "Sempre/Nunca cotar" por
  peça, cadeias nos lados de cima e direita, carpetes de cor diferente como guia, amarração interna.

## Leitura única por cena (`cotas_leitura.rb`)

Antes cada tipo de cota percorria o modelo por conta própria (ISO: 3 varreduras; planta: 2). Agora há
uma leitura só por cena: só entra o que está no quadro e visível na cena; peça fora do quadro nem é
aberta (basta a caixa); piso e parede são folhas; peça menor que 0,8 m não é aberta; limite de
segurança para modelo pesado. Planta, vista, ISO e a futura prévia (fase 2) consomem a mesma lista.

## Correções após o primeiro teste real

- **Duas imagens da planta (limpa e cotada):** removido; sai uma só, conforme o Detalhamento.
- **ISO com ambientes vizinhos:** com cotas o quadro cresce 60%; agora o que está fora do quadro da cena
  (grupos, cotas e textos de outros ambientes) é ocultado dentro da operação desfeita, então o corte
  automático não enquadra os vizinhos.
- **Totais quase iguais (36,00 e 36,60):** o total da estrutura só aparece se passar do piso por mais de
  0,5 m (ou 3% do lado); pilar e peça baixa não contam para a estrutura.
- **Parciais minúsculas (0,56 m em 36 m):** trecho menor que 0,5 m (ou 2,5% do lado) é fundido.
- **Texto atropelando as linhas:** o passo entre níveis tem mínimo de 2,8% da altura do quadro (o texto da
  cota tem tamanho fixo na imagem).
- **Margens do corte:** o Registro agora diz as quatro margens medidas quando saem do alvo.

## Velocidade do export

- O custo maior não é ler o modelo, é o corte automático: cada medição é uma imagem inteira. A medição
  na resolução final passou a ser sem antialias e com no máximo 2 rodadas (`REFINOS`).
- A planta deixou de gerar duas imagens (limpa e cotada): uma só, uma medição só.
- Leitura de peças e de cotas manuais usam `grep` por tipo (não passam faces e arestas pelo Ruby) e
  cada definição de componente é lida uma vez.

## Correções após o segundo teste real

| Sintoma | Causa | Correção |
|---|---|---|
| ISO diferente da cena salva, com pranchas de arte e outros ambientes | as pranchas (KV/Mapa de Artes) eram descartadas pela leitura **antes** do teste "fora do quadro", então nunca eram escondidas; e o recorte por pixels enquadrava tudo que aparecia no quadro ampliado | o teste "fora do quadro" vem antes de qualquer filtro; o enquadramento agora mede o desenho **na câmera salva** (com as cotas escondidas) e só soma a caixa calculada das cotas do EVA — nada além disso aumenta a imagem |
| faltou a cota de altura da ISO | ficava na quina do piso mais perto da câmera, escondida pela estrutura, e podia cair na comparação de duplicatas | sobe na quina do envelope mais à esquerda da imagem, afastada para fora; duplicata na ISO só no mesmo trecho exato |
| parcial de 9,20 m e trechos estranhos | cadeiras/mesas (até 0,9 m) liam como balcão ou palco; séries repetidas guiavam | balcão só entre 0,90 e 1,30 m; mesa e cadeira são mobiliário; série de 4+ peças iguais não guia |
| dois totais quase iguais | o total da estrutura ia num 3º nível | um total por lado; quando o palco passa do piso, a cadeia vai até ele e a borda do piso vira divisão |
| carpetes não apareciam na cadeia | o piso não era aberto na leitura | o piso é aberto; parte de piso (≤ 90% da área) guia a cadeia |

## Proporção da imagem e peças elevadas (terceiro teste)

- **Proporção padrão:** planta, vista e ISO saem na proporção padrão mais próxima do desenho
  (16:9, 3:2, 4:3, 1:1, 3:4, 2:3, 9:16). Só o lado menor cresce, e o desenho fica centralizado, para
  encaixar no Canva sem sobrar fundo branco. Sem cotas, a imagem não passa do quadro da cena; se
  nenhuma proporção couber, ela fica como está.
- **Altura da ISO:** a cota da quina mede a altura das paredes que dominam a cena (maior área de face),
  não a peça mais alta. Uma peça que passa dessa altura em mais de 30 cm (painel de LED sobre treliça,
  testeira alta) ganha cota própria, junto dela: do chão até a peça e a altura da peça, em escada.
  São no máximo 3 peças.

## Planta = corte (quarto teste)

- **Planta baixa:** só as peças que o plano de corte atravessa (zmin < corte < zmax) guiam as cotas. O que está
  abaixo (palco, carpete, balcão baixo) ou acima do corte não é seccionado e não é cotado. Sem plano de corte
  horizontal ativo, a planta cota tudo como antes e avisa no Registro. Uma futura planta de COBERTURA (sem corte)
  cotaria as arestas vistas do plano.
- **ISO:** a cota de altura sobe da ponta da cota horizontal que termina mais à esquerda da imagem, com o mesmo
  afastamento; a linha vertical fica alinhada com a ponta da horizontal.
