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
      TEXTO_FRAC = 0.014                      # altura estimada do texto da cota: 1,4% da altura do quadro

      # Cotas desenhadas na gravação atual e a caixa delas na tela (relativa ao centro da câmera, com
      # folga para o texto). O exportador usa a caixa para aumentar a imagem só o necessário.
      def self.caixa_cotas
        @caixa
      end

      def self.zerar
        @desenhadas = []
        @caixa = nil
      end

      # Roda o bloco com as cotas do EVA escondidas (para medir o que a cena mostra sem elas).
      def self.sem_cotas_visiveis
        ds = (@desenhadas || []).select { |e| (e.valid? rescue true) }
        ds.each { |e| (e.visible = false) rescue nil }
        yield
      ensure
        ds.each { |e| (e.visible = true) rescue nil } if ds
      end

      # Soma à caixa das cotas a linha de cada cota (pontas + afastamento), na tela, com folga para o texto.
      def self.registrar_caixa(lista, cam)
        fr = Planta.frame(cam)
        tu, tv = Planta.proj(cam.target, fr)
        th = TEXTO_FRAC * cam.height
        lista.each do |c|
          pts = [c[:a], c[:b]].map { |q| [q[0] + c[:off][0], q[1] + c[:off][1], q[2] + c[:off][2]] }
          uv = pts.map { |q| u, v = Planta.proj(Geom::Point3d.new(*q), fr); [u - tu, v - tv] }
          du = (uv[1][0] - uv[0][0]).abs; dv = (uv[1][1] - uv[0][1]).abs
          # texto deitado sobre cota horizontal; na vertical o texto fica de pé e ocupa a largura dele
          pu, pv = if dv < 0.3 * du then [0.0, 1.0 * th]
                   elsif du < 0.3 * dv then [2.4 * th, 0.6 * th]
                   else [1.8 * th, 1.8 * th]
                   end
          b = { u0: uv.map(&:first).min - pu, u1: uv.map(&:first).max + pu,
                v0: uv.map(&:last).min - pv, v1: uv.map(&:last).max + pv }
          @caixa = @caixa ? { u0: [@caixa[:u0], b[:u0]].min, u1: [@caixa[:u1], b[:u1]].max,
                              v0: [@caixa[:v0], b[:v0]].min, v1: [@caixa[:v1], b[:v1]].max } : b
        end
      end

      # Roda o bloco (a gravação da imagem) com as cotas desenhadas; desfaz tudo no fim.
      def self.com_cotas(model, view, avisos, nome, niveis = false)
        model.start_operation('EVA cotas ISO', true)
        zerar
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

      LeituraNos = CotasLeitura

      # { min: Point3d, max: Point3d } do envelope do que está no quadro, ou nil. Peças maiores que o
      # quadro (o piso geral, o conjunto) não contam; o que está dentro delas, sim.
      def self.envoltoria(nos)
        box = { min: nil, max: nil }
        nos.each do |n|
          next if n[:grande]
          next unless LeituraNos.so_sob?(n) { |a| a[:grande] }
          expandir(box, n[:pts])
        end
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
      def self.piso(nos)
        cand = nos.select { |n| !n[:grande] && piso?(n[:eixos]) }.map do |n|
          { xmin: n[:xmin], xmax: n[:xmax], ymin: n[:ymin], ymax: n[:ymax], z: n[:zmax],
            area: (n[:xmax] - n[:xmin]) * (n[:ymax] - n[:ymin]) }
        end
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

      # Altura do estande pelas paredes/testeiras do quadro: { zmin:, zmax:, n:, topos:, elevadas: }.
      # zmax é a altura PRINCIPAL — a das paredes que dominam a cena (maior área de face) —, não a peça
      # mais alta: um painel de LED sobre treliça, a 7 m, não vira a "altura do estande" medida na quina.
      # O que passa dessa altura vai em :elevadas ([{ min: [x, y], max: [x, y], zmin:, zmax: }]) e ganha
      # cota própria, junto da peça.
      ALTA_EXTRA_M = 0.30      # passa da altura principal por mais que isto: peça elevada, cota própria
      ELEVADAS_MAX = 3

      def self.alturas(nos)
        ps = nos.select { |n| !n[:grande] && parede?(n[:eixos]) }
        return nil if ps.empty?
        extra = ALTA_EXTRA_M * M
        grupos = []
        ps.sort_by { |n| n[:zmax] }.each do |n|
          g = grupos.last
          if g && n[:zmax] - g.last[:zmax] <= extra then g << n else grupos << [n] end
        end
        dom = grupos.max_by { |g| g.sum { |n| n[:l] * (n[:zmax] - n[:zmin]) } }
        topo = dom.map { |n| n[:zmax] }.max
        baixas = ps.select { |n| n[:zmax] <= topo + 1e-6 }
        altas  = ps - baixas
        { zmin: baixas.map { |n| n[:zmin] }.min, zmax: topo, n: baixas.size, topos: baixas.map { |n| n[:zmax] },
          elevadas: agrupar_xy(altas).sort_by { |e| -(e[:max][0] - e[:min][0]) * (e[:zmax] - e[:zmin]) }.first(ELEVADAS_MAX) }
      end

      # Junta peças que se tocam em planta (painel + moldura + testeira do mesmo elemento).
      def self.agrupar_xy(nos)
        j = ALTA_EXTRA_M * M
        grupos = []
        nos.each do |n|
          b = { min: [n[:xmin], n[:ymin]], max: [n[:xmax], n[:ymax]], zmin: n[:zmin], zmax: n[:zmax] }
          loop do
            g = grupos.find { |o| o[:min][0] <= b[:max][0] + j && o[:max][0] >= b[:min][0] - j && o[:min][1] <= b[:max][1] + j && o[:max][1] >= b[:min][1] - j }
            break unless g
            grupos.delete(g)
            b = { min: [[b[:min][0], g[:min][0]].min, [b[:min][1], g[:min][1]].min], max: [[b[:max][0], g[:max][0]].max, [b[:max][1], g[:max][1]].max],
                  zmin: [b[:zmin], g[:zmin]].min, zmax: [b[:zmax], g[:zmax]].max }
          end
          grupos << b
        end
        grupos
      end

      # Quina de uma caixa em planta que fica mais à esquerda da imagem, e o afastamento para fora pelo
      # eixo que leva mais para a esquerda. Devolve [x, y, [ox, oy, 0]].
      def self.quina_esquerda(emn, emx, z0, u_de, off)
        ecantos = [[emn[0], emn[1]], [emx[0], emn[1]], [emx[0], emx[1]], [emn[0], emx[1]]]
        lx, ly = ecantos.min_by { |x, y| u_de.call([x, y, z0]) }
        lox = lx == emn[0] ? -1.0 : 1.0
        loy = ly == emn[1] ? -1.0 : 1.0
        ux = u_de.call([lx + lox * off, ly, z0]) - u_de.call([lx, ly, z0])
        uy = u_de.call([lx, ly + loy * off, z0]) - u_de.call([lx, ly, z0])
        [lx, ly, ux <= uy ? [lox * off, 0.0, 0.0] : [0.0, loy * off, 0.0]]
      end

      # Cotas próprias das peças elevadas: da base do estande até a peça (se ela está no alto) e a
      # altura da peça, em escada, na quina dela mais à esquerda da imagem.
      def self.cotas_elevadas(elevadas, zbase, z0, u_de, off)
        elevadas.flat_map do |e|
          x, y, o = quina_esquerda(e[:min], e[:max], z0, u_de, off)
          zs = e[:zmin] - zbase > NIVEL_ALTO_M * M ? [zbase, e[:zmin], e[:zmax]] : [zbase, e[:zmax]]
          zs.each_cons(2).map { |za, zb| { a: [x, y, za], b: [x, y, zb], off: o, valor: (zb - za).abs } }
        end
      end
      NIVEL_ALTO_M = 0.5       # peça a mais que isto do chão: a cota mostra também a altura até ela

      # ── Posições das cotas (puro: testável sem o SketchUp) ───────────────────

      # mn, mx: cantos do envelope [x, y, z] em polegadas. d: direção do olhar [x, y, z].
      # u_de: lambda [x, y, z] -> posição horizontal na tela (esquerda < direita).
      # Devolve { larg:, prof:, alt: } com { a:, b:, off: } ([x,y,z] e vetor de afastamento).
      # A cota de altura sobe da ponta da cota horizontal que termina mais à esquerda da imagem, com o mesmo
      # afastamento (a linha vertical fica alinhada com a ponta da horizontal e fora da silhueta).
      def self.posicoes(mn, mx, d, u_de, alt_z = nil)
        off_m  = [[[mx[0] - mn[0], mx[1] - mn[1], mx[2] - mn[2]].max / M * OFFSET_FRACAO, OFFSET_MIN_M].max, OFFSET_MAX_M].min
        off    = off_m * M
        z0     = mn[2]
        za, zb = alt_z || [mn[2], mx[2]]        # altura: paredes/testeiras (ou, sem elas, tudo)
        za = z0 if (za - z0).abs <= 0.10 * M    # base na mesma cota da ponta horizontal (piso e parede quase no mesmo nível)
        cantos = [[mn[0], mn[1]], [mx[0], mn[1]], [mx[0], mx[1]], [mn[0], mx[1]]]

        # canto do piso mais perto da câmera (menor projeção na direção do olhar)
        fx, fy = cantos.min_by { |x, y| x * d[0] + y * d[1] + z0 * d[2] }
        ox = fx == mn[0] ? -1.0 : 1.0               # para fora do estande, em x e em y
        oy = fy == mn[1] ? -1.0 : 1.0
        ax = fx == mn[0] ? mx[0] : mn[0]            # extremidade oposta da aresta em x
        ay = fy == mn[1] ? mx[1] : mn[1]

        # A cota de altura sobe da PONTA da cota horizontal que termina mais à esquerda da imagem, com o mesmo
        # afastamento: a linha vertical fica alinhada com a ponta da horizontal.
        pontas = [[ax, fy, [0.0, oy * off, 0.0]], [fx, ay, [ox * off, 0.0, 0.0]]]    # fim de larg e fim de prof
        lx, ly, off_alt = pontas.min_by { |x, y, _o| u_de.call([x, y, z0]) }

        {
          larg: { a: [fx, fy, z0], b: [ax, fy, z0], off: [0.0, oy * off, 0.0], valor: (mx[0] - mn[0]).abs },
          prof: { a: [fx, fy, z0], b: [fx, ay, z0], off: [ox * off, 0.0, 0.0], valor: (mx[1] - mn[1]).abs },
          alt:  { a: [lx, ly, za], b: [lx, ly, zb], off: off_alt, valor: (zb - za).abs }
        }
      end

      # ── Planta e vista cotadas (motor único: cotas_motor.rb) ─────────────────────
      #
      # Planta (topo reto) e vista frontal/lateral (câmera horizontal) usam o mesmo plano: as peças
      # do quadro são projetadas na tela, classificadas pela forma e viram cadeias em escada
      # (parciais, total do piso e, se passar do piso, total da estrutura) embaixo e à esquerda.
      CM = CotasMotor
      PASSO_QUADRO = 0.028    # passo mínimo entre níveis de cota: 2,8% da altura do quadro

      def self.texto_cota(polegadas)
        CM.texto(polegadas)
      end

      # Desenha as cotas (e a área, na planta), deixa o bloco gravar e desfaz tudo.
      # op: false quando já há uma operação aberta (overlay da planta), que desfaz tudo ao final.
      # tipo: :planta ou :vista (Planta.tipo_camera).
      def self.com_cotas_2d(model, view, avisos, nome, tipo, op = true)
        model.start_operation('EVA cotas', true) if op
        zerar
        cor_antes = aplicar_cor(model)
        begin
          begin
            construir_2d(model, view, avisos, nome, tipo)
          rescue => e
            avisos << "#{nome}: falha nas cotas (#{e.message})."
          end
          yield
        ensure
          restaurar_cor(model, cor_antes)
          model.abort_operation if op
        end
      end

      def self.construir_2d(model, view, avisos, nome, tipo)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr = Planta.frame(cam)
        fora = []
        nos = LeituraNos.ler(model, view, avisos, nome, fora)
        return nil unless nos
        LeituraNos.ocultar(fora)
        pi = piso(nos)
        unless pi
          avisos << "#{nome}: cotas ignoradas (piso do estande não encontrado no quadro da cena)."
          return nil
        end
        proj = ->(q) { Planta.proj(Geom::Point3d.new(*q), fr) }
        us = []; vs = []
        [[pi[:min][0], pi[:min][1]], [pi[:max][0], pi[:min][1]], [pi[:max][0], pi[:max][1]], [pi[:min][0], pi[:max][1]]].each do |x, y|
          u, v = proj.call([x, y, pi[:z]]); us << u; vs << v
        end
        piso2 = { umin: us.min, umax: us.max, vmin: vs.min, vmax: vs.max }
        # Planta é um CORTE: só as peças que o plano de corte atravessa guiam as cotas (o que está abaixo ou
        # acima dele não é seccionado). Sem plano de corte horizontal ativo, vale tudo, e avisa.
        corte = tipo == :planta ? Planta.corte_z(model) : nil
        avisos << "#{nome}: sem plano de corte horizontal ativo — a planta cota todas as peças, não só as seccionadas." if tipo == :planta && corte.nil?
        pecas = pecas_2d(nos, piso2, tipo, corte)
        base = piso2
        if tipo == :vista
          # larguras: do piso ao que passa dele; alturas: do chão ao topo das peças que guiam
          g = pecas.select { |q| CM.guia?(q) }
          base = CM.envelope(piso2, g)
          base[:vmin] = piso2[:vmin]
          base[:vmax] = [g.map { |q| q[:vmax] }.max || piso2[:vmax], piso2[:vmax]].max
        end
        plano = CM.planejar(base, pecas)
        lado  = [plano[:env][:umax] - plano[:env][:umin], plano[:env][:vmax] - plano[:env][:vmin]].max
        step  = [[lado / M * OFFSET_FRACAO, OFFSET_MIN_M].max, OFFSET_MAX_M].min * M * 0.5
        # o texto da cota tem tamanho fixo na imagem: o passo entre níveis acompanha o quadro, não só a peça
        step  = [step, PASSO_QUADRO * cam.height].max if cam.respond_to?(:height)
        ref   = [(pi[:min][0] + pi[:max][0]) / 2.0, (pi[:min][1] + pi[:max][1]) / 2.0, pi[:z]]
        uref, vref = proj.call(ref)
        lista = CM.para_3d(plano[:cotas], plano[:env], ref, uref, vref,
                           [fr[:rx], fr[:ry], fr[:rz]], [fr[:ux], fr[:uy], fr[:uz]], step)
        lista = sem_duplicadas(model, lista, avisos, nome, proj,
                               { min: [plano[:env][:umin], plano[:env][:vmin]], max: [plano[:env][:umax], plano[:env][:vmax]] })
        desenhar(model.entities, lista, cam)
        if tipo == :planta
          ents = model.entities
          txt = ents.add_text("ÁREA #{CM.texto_area(plano[:area_m2])}", Geom::Point3d.new(*ref))
          (txt.leader_type = Sketchup::Text::LEADER_NONE) rescue nil
          (txt.height = [0.25 * M, cam.height * 0.035].max) rescue nil
          (txt.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
          (@desenhadas ||= []) << txt
        end
        plano
      end

      def self.desenhar(ents, lista, cam = nil)
        @desenhadas ||= []
        lista.each do |c|
          a = Geom::Point3d.new(*c[:a]); b = Geom::Point3d.new(*c[:b])
          dim = ents.add_dimension_linear(a, b, Geom::Vector3d.new(*c[:off]))
          (dim.text = texto_cota(c[:valor])) rescue nil
          estilo(dim)
          (dim.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
          @desenhadas << dim
        end
        registrar_caixa(lista, cam) if cam
      end

      PECA_CONJUNTO = 0.8    # peça que cobre 80% do piso na largura (e na profundidade, na planta) é um conjunto: abre

      # Peças do quadro projetadas na tela e classificadas pela forma (ver CotasMotor.classe).
      # piso2: retângulo do piso na tela. Na planta só entram peças sobre o piso; os conjuntos
      # (o estande inteiro) não contam, mas o que está dentro deles, sim.
      def self.pecas_2d(nos, piso2, tipo, corte = nil)
        pw = piso2[:umax] - piso2[:umin]
        ph = piso2[:vmax] - piso2[:vmin]
        conjunto = lambda do |n|
          %i[estrutura piso].include?(n[:classe]) && (n[:umax] - n[:umin]) >= PECA_CONJUNTO * pw &&
            (tipo == :vista || (n[:vmax] - n[:vmin]) >= PECA_CONJUNTO * ph)
        end
        out = []
        nos.each do |n|
          next if n[:umax] < piso2[:umin] || n[:umin] > piso2[:umax]               # fora do piso na largura
          next if tipo == :planta && (n[:vmax] < piso2[:vmin] || n[:vmin] > piso2[:vmax])
          next if n[:grande]
          next if corte && !(n[:zmin] < corte && n[:zmax] > corte)               # não é seccionada pelo corte
          next if conjunto.call(n) && n[:classe] == :estrutura
          next unless LeituraNos.so_sob?(n) { |a| a[:grande] || conjunto.call(a) }
          out << { classe: n[:classe], umin: n[:umin], umax: n[:umax], vmin: n[:vmin], vmax: n[:vmax], l: n[:l], s: n[:s], h: n[:h] }
        end
        out
      end

      # eixos: 3 arestas da caixa no mundo. Devolve [maior lado horizontal, menor lado horizontal, altura].
      def self.dimensoes(eixos)
        info = eixos.map do |v|
          len = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
          [len, len < 1e-9 ? 0.0 : v[2].abs / len]
        end
        vert = info.max_by { |_len, cos| cos }
        horiz = info.reject { |i| i.equal?(vert) }.map(&:first).sort
        [horiz[1] || 0.0, horiz[0] || 0.0, vert[0]]
      end

      # ── Desenho ───────────────────────────────────────────────────────────────

      def self.construir(model, view, avisos, nome, niveis = false)
        fora = []
        nos = LeituraNos.ler(model, view, avisos, nome, fora)
        LeituraNos.ocultar(fora) if nos
        box = nos && envoltoria(nos)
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
        pi = piso(nos)
        if pi
          mn = Geom::Point3d.new(pi[:min][0], pi[:min][1], pi[:z])
          mx = Geom::Point3d.new(pi[:max][0], pi[:max][1], [mx.z, pi[:z]].max)
        else
          avisos << "#{nome}: piso do estande não encontrado — largura e profundidade pelo envelope de tudo que está no quadro."
        end
        alt = alturas(nos)
        alt_z = alt ? [alt[:zmin], alt[:zmax]] : nil
        avisos << "#{nome}: nenhuma parede/testeira achada no quadro — a altura da ISO é o topo de tudo que está nele." unless alt
        pos = posicoes([mn.x, mn.y, mn.z], [mx.x, mx.y, mx.z], [d.x, d.y, d.z],
                       ->(p) { Planta.proj(Geom::Point3d.new(*p), fr)[0] }, alt_z)

        ents = model.entities
        lista = pos.values
        if alt && alt[:elevadas].any?
          u_de = ->(p) { Planta.proj(Geom::Point3d.new(*p), fr)[0] }
          off = pos[:alt][:off].map(&:abs).max
          lista += cotas_elevadas(alt[:elevadas], alt[:zmin], mn.z, u_de, off)
        end
        if niveis && alt
          # Níveis de altura: da base até cada topo de parede/testeira, na mesma quina, mais perto do estande.
          zs = niveis_de_altura(alt[:topos], alt[:zmin], alt[:zmax])
          if zs.any?
            c = pos[:alt]
            ([c[:a][2]] + zs + [alt[:zmax]]).each_cons(2) do |z0, z1|
              lista << { a: [c[:a][0], c[:a][1], z0], b: [c[:b][0], c[:b][1], z1], off: c[:off].map { |v| v * 0.5 }, valor: (z1 - z0).abs }
            end
          end
        end
        # na ISO só some a automática que repete o MESMO trecho de uma manual (a manual pode estar escondida
        # atrás do estande; a altura é a cota mais importante da ISO e não pode sumir por engano)
        lista = sem_duplicadas(model, lista, avisos, nome, nil, nil)
        desenhar(ents, lista, cam)
        pos
      end

      # ── Cotas que já existem no modelo (feitas à mão) ────────────────────────
      # Comparação por POSIÇÃO (não só pelo valor): a automática some quando uma manual mede o
      # mesmo trecho (mesmas pontas, ou mesmo comprimento sobre uma aresta do envelope).

      # [[a, b]] (pontos [x, y, z] em polegadas, no mundo) das cotas lineares VISÍVEIS, inclusive em grupos.
      # Barato: separa por tipo (grep) em vez de passar cada face e aresta pelo Ruby, e olha cada
      # definição de componente uma vez só (50 cadeiras iguais são uma leitura, não cinquenta).
      MANUAIS_NIVEL = 3

      def self.cotas_manuais(model)
        out = []
        varrer_manuais(model.entities, Geom::Transformation.new, out, 0, {})
        out
      rescue
        []
      end

      def self.oculta?(e)
        (e.respond_to?(:hidden?) && e.hidden?) || (e.respond_to?(:visible?) && !e.visible?) ||
          (e.respond_to?(:layer) && e.layer && !e.layer.visible?)
      end

      def self.varrer_manuais(ents, tr, out, nivel, vistos)
        return if nivel > MANUAIS_NIVEL
        ents.grep(Sketchup::DimensionLinear).each do |e|
          next if oculta?(e)
          next if (e.get_attribute(Planta::ATTR, 'cotas_iso') rescue nil)
          a = e.start; b = e.end
          a = a[1] if a.is_a?(Array); b = b[1] if b.is_a?(Array)
          out << [a.transform(tr).to_a, b.transform(tr).to_a] if a && b
        end
        ents.grep(Sketchup::Group).each do |g|
          varrer_manuais(g.entities, tr * g.transformation, out, nivel + 1, vistos) unless oculta?(g)
        end
        ents.grep(Sketchup::ComponentInstance).each do |c|
          next if oculta?(c)
          d = c.definition
          next if vistos[d]
          vistos[d] = true
          varrer_manuais(d.entities, tr * c.transformation, out, nivel + 1, vistos)
        end
      end

      # lista: cotas automáticas { a:, b:, ... } em 3D. proj: lambda 3D -> coordenadas de comparação
      # (a tela, nas vistas paralelas; nil = 3D, na ISO). env: { min:, max: } no mesmo espaço.
      def self.sem_duplicadas(model, lista, avisos, nome, proj, env)
        ex = cotas_manuais(model)
        return lista if ex.empty?
        ex = ex.map { |a, b| [proj.call(a), proj.call(b)] } if proj
        pares = lista.map { |c| { a: proj ? proj.call(c[:a]) : c[:a], b: proj ? proj.call(c[:b]) : c[:b], c: c } }
        manter, pular = CM.sem_duplicadas(pares, ex, env)
        avisos << "#{nome}: #{pular.size} cota(s) automática(s) não desenhada(s) por já existirem no modelo (as suas ficam)." unless pular.empty?
        manter.map { |x| x[:c] }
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
