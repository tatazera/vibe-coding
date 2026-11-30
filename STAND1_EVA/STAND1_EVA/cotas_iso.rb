# encoding: UTF-8
# cotas_iso.rb — Cotas automáticas na ISO (largura, profundidade e altura do estande).
#
# Só roda no export da Apresentação, e só em ISO de câmera paralela. As cotas são NATIVAS do
# SketchUp (como as do Mapa de Artes), então herdam o estilo de cotas do seu modelo; ficam
# numa operação que é desfeita logo depois de gravar a imagem: o modelo não muda.
#
# O que é cotado (só o envelope, para não poluir):
#   • largura e profundidade nas DUAS arestas do piso que a câmera vê na frente, afastadas
#     do estande;
#   • altura total na quina mais à esquerda da imagem.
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

      M = 1.0 / 0.0254                        # 1 m em polegadas

      # Roda o bloco (a gravação da imagem) com as cotas desenhadas; desfaz tudo no fim.
      def self.com_cotas(model, view, avisos, nome)
        model.start_operation('EVA cotas ISO', true)
        cor_antes = aplicar_cor(model)
        begin
          begin
            construir(model, view, avisos, nome)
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

      # ── Posições das cotas (puro: testável sem o SketchUp) ───────────────────

      # mn, mx: cantos do envelope [x, y, z] em polegadas. d: direção do olhar [x, y, z].
      # u_de: lambda [x, y, z] -> posição horizontal na tela (esquerda < direita).
      # Devolve { larg:, prof:, alt: } com { a:, b:, off: } ([x,y,z] e vetor de afastamento).
      def self.posicoes(mn, mx, d, u_de)
        off_m  = [[[mx[0] - mn[0], mx[1] - mn[1], mx[2] - mn[2]].max / M * OFFSET_FRACAO, OFFSET_MIN_M].max, OFFSET_MAX_M].min
        off    = off_m * M
        z0     = mn[2]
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
          alt:  { a: [lx, ly, z0], b: [lx, ly, mx[2]], off: off_alt, valor: (mx[2] - mn[2]).abs }
        }
      end

      def self.texto_cota(polegadas)
        format('%.2f m', polegadas / M).tr('.', ',')
      end

      # ── Desenho ───────────────────────────────────────────────────────────────

      def self.construir(model, view, avisos, nome)
        box = envoltoria(model, view, avisos, nome)
        unless box
          avisos << "#{nome}: cotas da ISO ignoradas (nenhum estande encontrado no quadro da cena)."
          return nil
        end
        cam = view.camera
        fr  = Planta.frame(cam)
        d   = cam.direction
        mn  = box[:min]; mx = box[:max]
        pos = posicoes([mn.x, mn.y, mn.z], [mx.x, mx.y, mx.z], [d.x, d.y, d.z],
                       ->(p) { Planta.proj(Geom::Point3d.new(*p), fr)[0] })

        ents = model.entities
        pos.each_value do |c|
          a = Geom::Point3d.new(*c[:a]); b = Geom::Point3d.new(*c[:b])
          dim = ents.add_dimension_linear(a, b, Geom::Vector3d.new(*c[:off]))
          (dim.text = texto_cota(c[:valor])) rescue nil
          estilo(dim)
          (dim.set_attribute(Planta::ATTR, 'cotas_iso', '1')) rescue nil
        end
        pos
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
