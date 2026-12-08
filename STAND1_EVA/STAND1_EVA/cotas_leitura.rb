# encoding: UTF-8
# cotas_leitura.rb — Leitura ÚNICA do modelo por cena, para as cotas.
#
# Percorre só o que está no QUADRO da cena e visível nela (tags desligadas na cena ficam de fora)
# e devolve uma lista de peças (grupos/componentes) com caixa, projeção na tela e classe pela forma.
# Planta, vista, ISO e a futura prévia leem dessa mesma lista: o modelo é percorrido uma vez por
# cena, não uma vez por tipo de cota, e um modelo grande com vários ambientes não é lido inteiro.
#
# O que a leitura NÃO faz:
#   • não entra em peça fora do quadro (basta a caixa dela, sem abrir);
#   • não entra em piso nem em parede (são folhas), nem em peça menor que 0,8 m (detalhe);
#   • para quando o modelo é pesado demais (limite de Planta.novo_estado) e avisa.

module STAND1
  module EVA
    module CotasLeitura

      ABRE_MIN_M = 0.8          # peça menor que isto não é aberta (cadeira, frigobar, acessório)
      GRANDE_VEZES = 1.25       # peça maior que o quadro × isto é um conjunto (ou o piso geral): abre

      # Devolve a lista de nós, ou nil quando a câmera não dá um quadro. Cada nó:
      #   { pts:, xmin:, xmax:, ymin:, ymax:, zmin:, zmax:, umin:, umax:, vmin:, vmax:,
      #     eixos:, l:, s:, h:, classe:, grande:, pai: }   (medidas em polegadas, mundo)
      def self.ler(model, view, avisos, nome)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        nos    = []
        varrer(model.entities, Geom::Transformation.new, fr, area, estado, nil, nos)
        avisos << "#{nome}: modelo muito pesado — leitura interrompida (as cotas podem estar incompletas)." if estado[:estourou]
        nos
      end

      def self.varrer(ents, tr, fr, area, estado, pai, nos)
        aw = area[:umax] - area[:umin]
        ah = area[:vmax] - area[:vmin]
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          next if Planta.ignorada?(e)
          next if CotasIso.descartar?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          next if Planta.fora_do_quadro?(pts, fr, area)        # outro espaço do arquivo: nem abre
          us = []; vs = []
          pts.each { |q| u, v = Planta.proj(q, fr); us << u; vs << v }
          xs = pts.map(&:x); ys = pts.map(&:y); zs = pts.map(&:z)
          c0 = bb.corner(0).transform(etr)
          eixos = [1, 2, 4].map { |i| q = bb.corner(i).transform(etr); [q.x - c0.x, q.y - c0.y, q.z - c0.z] }
          l, s, h = CotasIso.dimensoes(eixos)
          grande = (us.max - us.min) > GRANDE_VEZES * aw || (vs.max - vs.min) > GRANDE_VEZES * ah
          no = { pts: pts, xmin: xs.min, xmax: xs.max, ymin: ys.min, ymax: ys.max, zmin: zs.min, zmax: zs.max,
                 umin: us.min, umax: us.max, vmin: vs.min, vmax: vs.max, eixos: eixos, l: l, s: s, h: h,
                 classe: CotasMotor.classe(l, s, h), grande: grande, pai: pai }
          nos << no
          folha = !grande && (CotasIso.parede?(eixos) || CotasIso.piso?(eixos))
          next if folha || (!grande && eixos.map { |v| Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) }.max < ABRE_MIN_M / 0.0254)
          filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
          varrer(filhos, etr, fr, area, estado, no, nos)
        end
      end

      # true quando todos os ancestrais do nó passam no teste do bloco (conjuntos "transparentes").
      def self.so_sob?(no)
        a = no[:pai]
        while a
          return false unless yield(a)
          a = a[:pai]
        end
        true
      end
    end
  end
end
