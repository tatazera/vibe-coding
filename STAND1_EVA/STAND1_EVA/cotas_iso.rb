# encoding: UTF-8
# cotas_iso.rb — Cotas automáticas na ISO (largura, profundidade e altura do estande).
#
# Só roda no export da Apresentação, e só em ISO de câmera paralela. As cotas são NATIVAS do
# SketchUp (como as do Mapa de Artes), então herdam o estilo de cotas do seu modelo; ficam
# numa operação que é desfeita logo depois de gravar a imagem: o modelo não muda.
#
# O que é cotado (só o envelope, para não poluir):
#   • largura e profundidade nas DUAS arestas do PISO DO ESTANDE que a câmera vê na frente,
#     afastadas dele (é o piso que dá o m² do orçamento: o que passa dele — jardineira,
#     painel, truss — não conta);
#   • altura total na quina mais à esquerda da imagem. A altura vem das PAREDES E TESTEIRAS
#     (o que o orçamento usa), reconhecidas pela forma e pelas arestas de cada peça — não do
#     topo de tudo que está no quadro (planta, luminária, truss e anel suspenso não contam).
#
# O envelope é o do que está dentro do QUADRO da cena (não o arquivo todo): num arquivo com
# vários espaços 3D não puxa os vizinhos, nem o piso geral do pavilhão, nem as pranchas do
# Mapa de Artes (grupo KV).

module STAND1
  module EVA
    module CotasIso

      COR_VINHO = [130, 40, 40].freeze        # o vinho das cotas e textos da ISO de referência
      OFFSET_MIN_M  = 0.5
      OFFSET_MAX_M  = 1.5
      OFFSET_FRACAO = 0.15                    # do lado maior do estande
      GRANDE_VEZES  = 1.25                    # peça maior que o quadro × isto: abre e olha dentro
      EXCLUIR_TAGS  = %w[KV OCULTAR OCULTO].freeze

      # Parede / testeira = placa vertical: comprimento, altura e espessura da caixa da peça.
      PAREDE_COMP_MIN_M = 1.0                 # comprimento mínimo
      PAREDE_ALT_MIN_M  = 0.30                # altura mínima (a testeira de 70 cm entra)
      PAREDE_ESP_MAX_M  = 0.40                # espessura máxima
      PAREDE_COMP_ESP   = 3.0                 # comprimento >= 3 × espessura
      PAREDE_ALT_ESP    = 1.5                 # altura >= 1,5 × espessura (barra horizontal não é parede)
      PAREDE_VERTICAL   = 0.9                 # eixo "vertical" da peça: cos com o Z >= 0,9

      # Piso = laje: altura <= 35 cm e os dois lados >= 1 m. O piso geral do pavilhão (muito
      # maior que o quadro da cena) fica de fora.
      PISO_ALT_MAX_M  = 0.35
      PISO_LADO_MIN_M = 1.0
      PISO_JUNTA_M    = 0.05                  # peças de piso no mesmo nível, lado a lado

      M = 1.0 / 0.0254                        # 1 m em polegadas

      # Roda o bloco (a gravação da imagem) com as cotas desenhadas; desfaz tudo no fim.
      def self.com_cotas(model, view, avisos, nome, niveis = false)
        model.start_operation('EVA cotas ISO', true)
        cor_antes = aplicar_cor(model)
        begin
          begin
            construir(model, view, avisos, nome, niveis)
          rescue => e
            avisos << "#{nome}: falha nas cotas da ISO (#{e.message})."
          end
          yield
        ensure
          restaurar_cor(model, cor_antes)
          model.abort_operation
        end
      end

      # ── Envelope do estande ──────────────────────────────────────────────────

      # { min: Point3d, max: Point3d } em coordenadas do mundo, ou nil.
      def self.envoltoria(model, view, avisos, nome)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        box    = { min: nil, max: nil }
        varrer(model.entities, Geom::Transformation.new, fr, area, estado, box)
        avisos << "#{nome}: modelo muito pesado — leitura do envelope interrompida (cotas podem estar incompletas)." if estado[:estourou]
        box[:min] ? box : nil
      end

      def self.descartar?(e)
        return true if (e.get_attribute('EVA', 'kv') == '1' rescue false)
        return true if (e.get_attribute(Planta::ATTR, Planta::OV_FLAG) rescue nil)
        return true if (e.get_attribute(Planta::ATTR, 'cotas_iso') rescue nil)
        l = e.layer
        return false unless l
        base = Planta.norm_tag(l.name)
        EXCLUIR_TAGS.include?(base) || base == Planta.norm_tag(Planta::TAG_NOME)
      rescue
        false
      end

      def self.varrer(ents, tr, fr, area, estado, box)
        aw = area[:umax] - area[:umin]
        ah = area[:vmax] - area[:vmin]
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          next if Planta.ignorada?(e)
          next if descartar?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          next if Planta.fora_do_quadro?(pts, fr, area)      # outro espaço do arquivo
          us = []; vs = []
          pts.each { |q| u, v = Planta.proj(q, fr); us << u; vs << v }
          if (us.max - us.min) > GRANDE_VEZES * aw || (vs.max - vs.min) > GRANDE_VEZES * ah
            # Maior que o quadro: ou é um conjunto (abre e olha dentro) ou é piso geral (folha
            # grande: sai).
            filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
            varrer(filhos, etr, fr, area, estado, box)
          else
            expandir(box, pts)
          end
        end
      end

      def self.expandir(box, pts)
        xs = pts.map(&:x); ys = pts.map(&:y); zs = pts.map(&:z)
        mn = Geom::Point3d.new(xs.min, ys.min, zs.min)
        mx = Geom::Point3d.new(xs.max, ys.max, zs.max)
        if box[:min]
          box[:min] = Geom::Point3d.new([box[:min].x, mn.x].min, [box[:min].y, mn.y].min, [box[:min].z, mn.z].min)
          box[:max] = Geom::Point3d.new([box[:max].x, mx.x].max, [box[:max].y, mx.y].max, [box[:max].z, mx.z].max)
        else
          box[:min] = mn
          box[:max] = mx
        end
      end

      # ── Altura geral: paredes e testeiras ────────────────────────────────────

      # eixos: 3 arestas da caixa da peça no mundo ([x, y, z] em polegadas).
      def self.parede?(eixos)
        info = eixos.map do |v|
          len = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
          [len, len < 1e-9 ? 0.0 : v[2].abs / len]
        end
        vert = info.max_by { |_len, cos| cos }
        return false if vert[1] < PAREDE_VERTICAL            # peça deitada ou inclinada
        h = vert[0]
        horiz = info.reject { |i| i.equal?(vert) }.map(&:first).sort
        esp, comp = horiz[0], horiz[1]
        return false unless horiz.size == 2
        comp >= PAREDE_COMP_MIN_M * M && h >= PAREDE_ALT_MIN_M * M && esp <= PAREDE_ESP_MAX_M * M &&
          comp >= PAREDE_COMP_ESP * esp && h >= PAREDE_ALT_ESP * esp
      end

      # ── Piso do estande ──────────────────────────────────────────────────────

      def self.piso?(eixos)
        info = eixos.map do |v|
          len = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
          [len, len < 1e-9 ? nil : v[2].abs / len]
        end
        ord = info.sort_by(&:first)
        fino, b, c = ord
        return false unless fino[0] <= PISO_ALT_MAX_M * M && b[0] >= PISO_LADO_MIN_M * M
        # o lado fino tem de ser o vertical; laje sem espessura (len 0): os outros dois são horizontais
        fino[1].nil? ? [b[1], c[1]].all? { |cs| cs.nil? || cs <= 0.2 } : fino[1] >= PAREDE_VERTICAL
      end

      # { min: [x, y], max: [x, y], z: topo } do piso do estande no quadro da cena, ou nil.
      def self.piso(model, view, avisos, nome)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        cand   = []
        varrer_pisos(model.entities, Geom::Transformation.new, fr, area, estado, cand)
        avisos << "#{nome}: modelo muito pesado — leitura do piso interrompida." if estado[:estourou]
        return nil if cand.empty?
        base = cand.max_by { |c| c[:area] }
        grupo = [base]
        # peças de piso no mesmo nível encostadas no maior (piso feito em partes)
        loop do
          novo = cand.find do |c|
            next false if grupo.include?(c) || (c[:z] - base[:z]).abs > 0.02 * M
            j = PISO_JUNTA_M * M
            xmin = grupo.map { |g| g[:xmin] }.min; xmax = grupo.map { |g| g[:xmax] }.max
            ymin = grupo.map { |g| g[:ymin] }.min; ymax = grupo.map { |g| g[:ymax] }.max
            c[:xmin] <= xmax + j && c[:xmax] >= xmin - j && c[:ymin] <= ymax + j && c[:ymax] >= ymin - j
          end
          break unless novo
          grupo << novo
        end
        { min: [grupo.map { |g| g[:xmin] }.min, grupo.map { |g| g[:ymin] }.min],
          max: [grupo.map { |g| g[:xmax] }.max, grupo.map { |g| g[:ymax] }.max],
          z: base[:z] }
      end

      def self.varrer_pisos(ents, tr, fr, area, estado, cand)
        aw = area[:umax] - area[:umin]
        ah = area[:vmax] - area[:vmin]
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          next if Planta.ignorada?(e)
          next if descartar?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          next if Planta.fora_do_quadro?(pts, fr, area)      # outro espaço do arquivo
          c0 = bb.corner(0).transform(etr)
          eixos = [1, 2, 4].map { |i| q = bb.corner(i).transform(etr); [q.x - c0.x, q.y - c0.y, q.z - c0.z] }
          if piso?(eixos)
            us = []; vs = []
            pts.each { |q| u, v = Planta.proj(q, fr); us << u; vs << v }
            # piso geral do pavilhão: maior que o quadro da cena
            next if (us.max - us.min) > GRANDE_VEZES * aw || (vs.max - vs.min) > GRANDE_VEZES * ah
            xs = pts.map(&:x); ys = pts.map(&:y)
            cand << { xmin: xs.min, xmax: xs.max, ymin: ys.min, ymax: ys.max, z: pts.map(&:z).max,
                      area: (xs.max - xs.min) * (ys.max - ys.min) }
          else
            maior = eixos.map { |v| Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) }.max
            next if maior < PISO_LADO_MIN_M * M
            filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
            varrer_pisos(filhos, etr, fr, area, estado, cand)
          end
        end
      end

      # { zmin:, zmax:, n: } das paredes/testeiras no quadro da cena (base mais baixa, topo mais alto).
      def self.alturas(model, view, avisos, nome)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        acc    = { zmin: nil, zmax: nil, n: 0, topos: [] }
        varrer_paredes(model.entities, Geom::Transformation.new, fr, area, estado, acc)
        avisos << "#{nome}: modelo muito pesado — leitura das paredes interrompida (altura pode estar incompleta)." if estado[:estourou]
        acc[:zmin] ? acc : nil
      end

      def self.varrer_paredes(ents, tr, fr, area, estado, acc)
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          next if Planta.ignorada?(e)
          next if descartar?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          next if Planta.fora_do_quadro?(pts, fr, area)      # outro espaço do arquivo
          c0 = bb.corner(0).transform(etr)
          eixos = [1, 2, 4].map { |i| q = bb.corner(i).transform(etr); [q.x - c0.x, q.y - c0.y, q.z - c0.z] }
          if parede?(eixos)
            zs = pts.map(&:z)
            acc[:zmin] = acc[:zmin] ? [acc[:zmin], zs.min].min : zs.min
            acc[:zmax] = acc[:zmax] ? [acc[:zmax], zs.max].max : zs.max
            acc[:n] += 1
            acc[:topos] << zs.max
          else
            maior = eixos.map { |v| Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) }.max
            next if maior < PAREDE_COMP_MIN_M * M            # não cabe uma parede dentro
            filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
            varrer_paredes(filhos, etr, fr, area, estado, acc)
          end
        end
      end

      # ── Posições das cotas (puro: testável sem o SketchUp) ───────────────────

      # mn, mx: cantos do envelope [x, y, z] em polegadas. d: direção do olhar [x, y, z].
      # u_de: lambda [x, y, z] -> posição horizontal na tela (esquerda < direita).
      # Devolve { larg:, prof:, alt: } com { a:, b:, off: } ([x,y,z] e vetor de afastamento).
      def self.posicoes(mn, mx, d, u_de, alt_z = nil)
        off_m  = [[[mx[0] - mn[0], mx[1] - mn[1], mx[2] - mn[2]].max / M * OFFSET_FRACAO, OFFSET_MIN_M].max, OFFSET_MAX_M].min
        off    = off_m * M
        z0     = mn[2]
        za, zb = alt_z || [mn[2], mx[2]]        # altura: paredes/testeiras (ou, sem elas, tudo)
        cantos = [[mn[0], mn[1]], [mx[0], mn[1]], [mx[0], mx[1]], [mn[0], mx[1]]]

        # canto do piso mais perto da câmera (menor projeção na direção do olhar)
        fx, fy = cantos.min_by { |x, y| x * d[0] + y * d[1] + z0 * d[2] }
        ox = fx == mn[0] ? -1.0 : 1.0               # para fora do estande, em x e em y
        oy = fy == mn[1] ? -1.0 : 1.0
        ax = fx == mn[0] ? mx[0] : mn[0]            # extremidade oposta da aresta em x
        ay = fy == mn[1] ? mx[1] : mn[1]

        # quina mais à esquerda da imagem: onde sobe a cota de altura
        lx, ly = cantos.min_by { |x, y| u_de.call([x, y, z0]) }
        lox = lx == mn[0] ? -1.0 : 1.0
        loy = ly == mn[1] ? -1.0 : 1.0
        # afasta pelo eixo que leva mais para a esquerda da imagem
        ux = u_de.call([lx + lox * off, ly, z0]) - u_de.call([lx, ly, z0])
        uy = u_de.call([lx, ly + loy * off, z0]) - u_de.call([lx, ly, z0])
        off_alt = ux <= uy ? [lox * off, 0.0, 0.0] : [0.0, loy * off, 0.0]

        {
          larg: { a: [fx, fy, z0], b: [ax, fy, z0], off: [0.0, oy * off, 0.0], valor: (mx[0] - mn[0]).abs },
          prof: { a: [fx, fy, z0], b: [fx, ay, z0], off: [ox * off, 0.0, 0.0], valor: (mx[1] - mn[1]).abs },
          alt:  { a: [lx, ly, za], b: [lx, ly, zb], off: off_alt, valor: (zb - za).abs }
        }
      end

      def self.texto_cota(polegadas)
        format('%.2f m', polegadas / M).tr('.', ',')
      end

      # ── Planta cotada: como a ISO de referência ─────────────────────────────────
      #
      # Em dois lados do piso (o de baixo e o da esquerda da imagem):
      #   • linha de FORA: a medida total do piso, no mesmo afastamento da ISO;
      #   • linha de DENTRO (metade do afastamento, como os níveis da ISO): a cadeia de parciais
      #     pelas arestas das peças (paredes, balcão, arquibancada, pórtico…), que mostra onde
      #     cada espaço começa e termina.
      PARCIAL_PECA_LADO_M = 0.8    # peça com lado menor que isso não guia cota (cadeira, frigobar)
      PARCIAL_PECA_ALT_M  = 0.9    # nem peça mais baixa que isso (mesa, piso, tapete)
      PARCIAL_JUNTA_M     = 0.10   # arestas a menos de 10 cm viram uma só (e da borda do piso, somem)
      PARCIAL_MAX         = 6      # no máximo 6 divisões por lado (a planta não vira tabela)
      PECA_CONJUNTO       = 0.8    # peça que cobre 80% do piso nos dois sentidos é um conjunto: abre

      # Puro. a, b: início e fim do lado. cortes: [[posição, peso]] (peso = tamanho da peça).
      # Devolve as posições intermediárias, em ordem, já juntadas e limitadas.
      def self.divisoes(a, b, cortes)
        junta = PARCIAL_JUNTA_M * M
        lo, hi = [a, b].min, [a, b].max
        dentro = cortes.select { |x, _w| x > lo + junta && x < hi - junta }
        escolhidas = []
        dentro.sort_by { |_x, w| -w }.each do |x, _w|
          next if escolhidas.any? { |y| (y - x).abs < junta }
          escolhidas << x
          break if escolhidas.size >= PARCIAL_MAX
        end
        escolhidas.sort
      end

      # Puro (testável sem o SketchUp). mn, mx: cantos do piso [x, y, z] em polegadas.
      # pecas: [{ xmin:, xmax:, ymin:, ymax: }] das peças que guiam as parciais.
      # uv: lambda [x, y, z] -> [u, v] na tela (padrão: planta com o norte para cima).
      def self.posicoes_planta(mn, mx, _fator = 1.0, pecas = [], uv = nil)
        uv ||= ->(q) { [q[0], q[1]] }
        dx  = (mx[0] - mn[0]).abs
        dy  = (mx[1] - mn[1]).abs
        off = [[[dx, dy].max / M * OFFSET_FRACAO, OFFSET_MIN_M].max, OFFSET_MAX_M].min * M
        z   = mx[2]
        cx = (mn[0] + mx[0]) / 2.0; cy = (mn[1] + mx[1]) / 2.0
        # lados do piso: o de baixo da imagem leva a medida em x ou em y, conforme a câmera
        lados = [
          { eixo: 0, fixo: mn[1], sinal: -1.0, meio: [cx, mn[1], z] }, { eixo: 0, fixo: mx[1], sinal: 1.0, meio: [cx, mx[1], z] },
          { eixo: 1, fixo: mn[0], sinal: -1.0, meio: [mn[0], cy, z] }, { eixo: 1, fixo: mx[0], sinal: 1.0, meio: [mx[0], cy, z] }
        ]
        baixo = lados.min_by { |l| uv.call(l[:meio])[1] }
        esq   = lados.reject { |l| l[:eixo] == baixo[:eixo] }.min_by { |l| uv.call(l[:meio])[0] }

        cota = lambda do |lado, p0, p1, dist|
          if lado[:eixo] == 0
            { a: [p0, lado[:fixo], z], b: [p1, lado[:fixo], z], off: [0.0, lado[:sinal] * dist, 0.0], valor: (p1 - p0).abs }
          else
            { a: [lado[:fixo], p0, z], b: [lado[:fixo], p1, z], off: [lado[:sinal] * dist, 0.0, 0.0], valor: (p1 - p0).abs }
          end
        end
        res = { parciais: [] }
        [[:larg, baixo], [:prof, esq]].each do |chave, lado|
          e = lado[:eixo]
          a = mn[e]; b = mx[e]
          res[chave] = cota.call(lado, a, b, off)
          k0, k1 = e == 0 ? %i[xmin xmax] : %i[ymin ymax]
          cortes = []
          pecas.each do |pc|
            w = (pc[:xmax] - pc[:xmin]) * (pc[:ymax] - pc[:ymin])
            cortes << [pc[k0], w] << [pc[k1], w]
          end
          ds = divisoes(a, b, cortes)
          next if ds.empty?
          ([a] + ds + [b]).each_cons(2) { |p0, p1| res[:parciais] << cota.call(lado, p0, p1, off * 0.5) }
        end
        res[:area] = { centro: [cx, cy, z], m2: (dx / M) * (dy / M) }
        res
      end

      def self.texto_area(m2)
        format('%.2f m²', m2).tr('.', ',')
      end

      # Desenha as cotas e a área na planta, deixa o bloco gravar e desfaz tudo.
      # op: false quando já há uma operação aberta (overlay da planta), que desfaz tudo ao final.
      def self.com_cotas_planta(model, view, avisos, nome, op = true)
        model.start_operation('EVA cotas planta', true) if op
        cor_antes = aplicar_cor(model)
        begin
          begin
            construir_planta(model, view, avisos, nome)
          rescue => e
            avisos << "#{nome}: falha nas cotas da planta (#{e.message})."
          end
          yield
        ensure
          restaurar_cor(model, cor_antes)
          model.abort_operation if op
        end
      end

      def self.construir_planta(model, view, avisos, nome)
        pi = piso(model, view, avisos, nome)
        unless pi
          avisos << "#{nome}: cotas da planta ignoradas (piso do estande não encontrado no quadro da cena)."
          return nil
        end
        cam = view.camera
        fr  = Planta.frame(cam)
        pecas = pecas_planta(model, view, pi)
        pos = posicoes_planta([pi[:min][0], pi[:min][1], pi[:z]], [pi[:max][0], pi[:max][1], pi[:z]], 1.0, pecas,
                              ->(q) { Planta.proj(Geom::Point3d.new(*q), fr) })
        ents = model.entities
        existentes = medidas_existentes(model)
        # a total sempre sai (é a medida do piso); só as parciais respeitam as cotas feitas à mão
        cotas = sem_repetidas([pos[:larg], pos[:prof]], existentes, avisos, nome) + sem_repetidas(pos[:parciais], existentes)
        cotas.each do |c|
          a = Geom::Point3d.new(*c[:a]); b = Geom::Point3d.new(*c[:b])
          dim = ents.add_dimension_linear(a, b, Geom::Vector3d.new(*c[:off]))
          (dim.text = texto_cota(c[:valor])) rescue nil
          estilo(dim)
          (dim.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
        end
        ar = pos[:area]
        txt = ents.add_text("ÁREA #{texto_area(ar[:m2])}", Geom::Point3d.new(*ar[:centro]))
        (txt.leader_type = Sketchup::Text::LEADER_NONE) rescue nil
        (txt.height = [0.25 * M, cam.height * 0.035].max) rescue nil
        (txt.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
        pos
      end

      # Peças que guiam as parciais da planta: grupos e componentes no quadro, sobre o piso,
      # com altura e tamanho de peça de estande (parede, balcão, arquibancada, pórtico).
      def self.pecas_planta(model, view, pi)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return [] unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        out    = []
        varrer_pecas(model.entities, Geom::Transformation.new, fr, area, estado, pi, out)
        out
      rescue
        []
      end

      def self.varrer_pecas(ents, tr, fr, area, estado, pi, out)
        pw = pi[:max][0] - pi[:min][0]
        ph = pi[:max][1] - pi[:min][1]
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          next if Planta.ignorada?(e)
          next if descartar?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          next if Planta.fora_do_quadro?(pts, fr, area)
          xs = pts.map(&:x); ys = pts.map(&:y); zs = pts.map(&:z)
          # fora do piso
          next if xs.max < pi[:min][0] || xs.min > pi[:max][0] || ys.max < pi[:min][1] || ys.min > pi[:max][1]
          lx = xs.max - xs.min; ly = ys.max - ys.min
          if lx >= PECA_CONJUNTO * pw && ly >= PECA_CONJUNTO * ph
            filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
            varrer_pecas(filhos, etr, fr, area, estado, pi, out)        # conjunto (o estande inteiro): abre
          elsif (zs.max - zs.min) >= PARCIAL_PECA_ALT_M * M && [lx, ly].max >= PARCIAL_PECA_LADO_M * M
            out << { xmin: xs.min, xmax: xs.max, ymin: ys.min, ymax: ys.max }
          end
        end
      end

      # ── Desenho ───────────────────────────────────────────────────────────────

      def self.construir(model, view, avisos, nome, niveis = false)
        box = envoltoria(model, view, avisos, nome)
        unless box
          avisos << "#{nome}: cotas da ISO ignoradas (nenhum estande encontrado no quadro da cena)."
          return nil
        end
        cam = view.camera
        fr  = Planta.frame(cam)
        d   = cam.direction
        mn  = box[:min]; mx = box[:max]
        # Largura e profundidade: o PISO do estande (o m² do orçamento), não tudo que está no
        # quadro. Sem piso achado, cai no envelope e avisa.
        pi = piso(model, view, avisos, nome)
        if pi
          mn = Geom::Point3d.new(pi[:min][0], pi[:min][1], pi[:z])
          mx = Geom::Point3d.new(pi[:max][0], pi[:max][1], [mx.z, pi[:z]].max)
        else
          avisos << "#{nome}: piso do estande não encontrado — largura e profundidade pelo envelope de tudo que está no quadro."
        end
        alt = alturas(model, view, avisos, nome)
        alt_z = alt ? [alt[:zmin], alt[:zmax]] : nil
        avisos << "#{nome}: nenhuma parede/testeira achada no quadro — a altura da ISO é o topo de tudo que está nele." unless alt
        pos = posicoes([mn.x, mn.y, mn.z], [mx.x, mx.y, mx.z], [d.x, d.y, d.z],
                       ->(p) { Planta.proj(Geom::Point3d.new(*p), fr)[0] }, alt_z)

        ents = model.entities
        lista = pos.values
        if niveis && alt
          # Níveis de altura: da base até cada topo de parede/testeira, na mesma quina, mais perto do estande.
          zs = niveis_de_altura(alt[:topos], alt[:zmin], alt[:zmax])
          if zs.any?
            c = pos[:alt]
            ([alt[:zmin]] + zs + [alt[:zmax]]).each_cons(2) do |z0, z1|
              lista << { a: [c[:a][0], c[:a][1], z0], b: [c[:b][0], c[:b][1], z1], off: c[:off].map { |v| v * 0.5 }, valor: (z1 - z0).abs }
            end
          end
        end
        lista = sem_repetidas(lista, medidas_existentes(model), avisos, nome)
        lista.each do |c|
          a = Geom::Point3d.new(*c[:a]); b = Geom::Point3d.new(*c[:b])
          dim = ents.add_dimension_linear(a, b, Geom::Vector3d.new(*c[:off]))
          (dim.text = texto_cota(c[:valor])) rescue nil
          estilo(dim)
          (dim.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
        end
        pos
      end

      # ── Cotas que já existem no modelo (feitas à mão) ────────────────────────
      DUPLICADA_TOL_M = 0.02   # cota automática a menos de 2 cm de uma que já existe: não repete

      # Comprimentos (polegadas) das cotas lineares VISÍVEIS do modelo, inclusive dentro de grupos.
      def self.medidas_existentes(model)
        out = []
        varrer_cotas(model.entities, out, 0)
        out
      rescue
        []
      end

      def self.varrer_cotas(ents, out, nivel)
        return if nivel > 3
        ents.each do |e|
          next if (e.respond_to?(:hidden?) && e.hidden?) || (e.respond_to?(:visible?) && !e.visible?)
          next if (e.respond_to?(:layer) && e.layer && !e.layer.visible?)
          if e.is_a?(Sketchup::DimensionLinear)
            next if (e.get_attribute(Planta::ATTR, 'cotas_iso') rescue nil)
            a = e.start; b = e.end
            a = a[1] if a.is_a?(Array); b = b[1] if b.is_a?(Array)
            out << a.distance(b) if a && b
          elsif e.is_a?(Sketchup::Group)
            varrer_cotas(e.entities, out, nivel + 1)
          elsif e.is_a?(Sketchup::ComponentInstance)
            varrer_cotas(e.definition.entities, out, nivel + 1)
          end
        end
      end

      # Puro. Tira da lista as cotas automáticas que repetem uma medida já existente.
      def self.sem_repetidas(lista, existentes, avisos = nil, nome = nil)
        return lista if existentes.nil? || existentes.empty?
        tol = DUPLICADA_TOL_M * M
        mantidas = lista.reject { |c| existentes.any? { |l| (l - c[:valor]).abs <= tol } }
        pulou = lista.size - mantidas.size
        avisos << "#{nome}: #{pulou} cota(s) automática(s) não desenhada(s) por já existirem no modelo (as suas ficam)." if pulou > 0 && avisos
        mantidas
      end

      NIVEL_JUNTA_M  = 0.03   # topos até 3 cm de diferença são o mesmo nível
      NIVEL_MIN_M    = 0.15   # nível a menos de 15 cm da base ou do topo geral não ganha cota
      NIVEL_MAX      = 3      # no máximo 3 níveis intermediários (a imagem não pode virar tabela)

      # Puro. topos: z (polegadas) do topo de cada parede/testeira. Devolve os níveis intermediários,
      # em ordem crescente, entre a base (zmin) e o topo geral (zmax).
      def self.niveis_de_altura(topos, zmin, zmax)
        grupos = []
        topos.sort.each do |z|
          g = grupos.last
          if g && z - g.last <= NIVEL_JUNTA_M * M then g << z else grupos << [z] end
        end
        medios = grupos.map { |g| g.sort[g.size / 2] }
        medios.select { |z| z - zmin >= NIVEL_MIN_M * M && zmax - z >= NIVEL_MIN_M * M }.first(NIVEL_MAX)
      end

      # Pontos nas extremidades (como na ISO de referência), quando o SketchUp deixa pela API.
      def self.estilo(dim)
        if dim.respond_to?(:arrow_type=) && Sketchup::Dimension.const_defined?(:ARROW_DOT)
          dim.arrow_type = Sketchup::Dimension::ARROW_DOT
        end
      rescue
        nil
      end

      # Cor das cotas: vinho, só durante o export (depois volta a que o modelo tinha).
      def self.aplicar_cor(model)
        ro = model.rendering_options
        return nil unless ro.respond_to?(:keys) && ro.keys.include?('DimensionColor')
        antes = ro['DimensionColor']
        ro['DimensionColor'] = Sketchup::Color.new(*COR_VINHO)
        { chave: 'DimensionColor', valor: antes }
      rescue
        nil
      end

      def self.restaurar_cor(model, antes)
        return unless antes
        model.rendering_options[antes[:chave]] = antes[:valor]
      rescue
        nil
      end

    end
  end
end
