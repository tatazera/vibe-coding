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
#   • não entra em parede (é folha), nem em peça menor que 0,8 m (detalhe);
#   • para quando o modelo é pesado demais (limite de Planta.novo_estado) e avisa.

module STAND1
  module EVA
    module CotasLeitura

      ABRE_MIN_M = 0.8          # peça menor que isto não é aberta (cadeira, frigobar, acessório)
      GRANDE_VEZES = 1.25       # peça maior que o quadro × isto é um conjunto (ou o piso geral): abre

      # Devolve a lista de nós, ou nil quando a câmera não dá um quadro. Cada nó:
      #   { pts:, xmin:, xmax:, ymin:, ymax:, zmin:, zmax:, umin:, umax:, vmin:, vmax:,
      #     eixos:, l:, s:, h:, classe:, grande:, pai: }   (medidas em polegadas, mundo)
      def self.ler(model, view, avisos, nome, fora = nil)
        cam  = view.camera
        area = Planta.area_visivel(cam, view)
        return nil unless area
        fr     = Planta.frame(cam)
        estado = Planta.novo_estado
        nos    = []
        varrer(model.entities, Geom::Transformation.new, fr, area, estado, nil, nos, fora)
        avisos << "#{nome}: modelo muito pesado — leitura interrompida (as cotas podem estar incompletas)." if estado[:estourou]
        nos
      end

      def self.varrer(ents, tr, fr, area, estado, pai, nos, fora)
        aw = area[:umax] - area[:umin]
        ah = area[:vmax] - area[:vmin]
        if fora       # cota/texto de outro ambiente: só vale olhar quando vai ocultar
          (ents.grep(Sketchup::DimensionLinear) + ents.grep(Sketchup::Text)).each do |e|
            fora << e if fora_estrito?(pontos_de(e, tr), fr, area)
          end
        end
        (ents.grep(Sketchup::Group) + ents.grep(Sketchup::ComponentInstance)).each do |e|
          return if Planta.livre_estourou?(estado)
          next unless Planta.visivel?(e)
          etr  = tr * e.transformation
          defn = e.definition
          bb   = defn.bounds
          next if bb.empty?
          pts = (0..7).map { |i| bb.corner(i).transform(etr) }
          # outro espaço do arquivo (inclusive as pranchas do Mapa de Artes): não é lido e some da imagem
          if fora_estrito?(pts, fr, area)
            fora << e if fora
            next
          end
          next if Planta.ignorada?(e)
          next if CotasIso.descartar?(e)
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
          # parede é folha; mobiliário (bistrô, jardineira, mesa) também: as folhas e peças de dentro não guiam cota
          # (uma jardineira tem dezenas de grupos de folhagem). O piso é aberto: pode ser feito de carpetes.
          folha = !grande && (CotasIso.parede?(eixos) || no[:classe] == :mobiliario)
          next if folha || (!grande && eixos.map { |v| Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) }.max < ABRE_MIN_M / 0.0254)
          filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
          varrer(filhos, etr, fr, area, estado, no, nos, fora)
        end
      end

      # Toda a caixa está fora do quadro da cena (sem folga)?
      def self.fora_estrito?(pts, fr, area)
        return false if pts.nil? || pts.empty?
        us = []; vs = []
        pts.each { |q| u, v = Planta.proj(q, fr); us << u; vs << v }
        us.max < area[:umin] || us.min > area[:umax] || vs.max < area[:vmin] || vs.min > area[:vmax]
      end

      # Pontos do mundo de uma cota linear ou de um texto.
      def self.pontos_de(e, tr)
        if e.is_a?(Sketchup::DimensionLinear)
          a = e.start; b = e.end
          a = a[1] if a.is_a?(Array); b = b[1] if b.is_a?(Array)
          [a, b].compact.map { |q| q.transform(tr) }
        else
          [e.point.transform(tr)]
        end
      rescue
        []
      end

      # Esconde o que ficou fora do quadro (só dentro de uma operação que será desfeita): com as cotas
      # o quadro cresce para caber o texto, e sem isso entram na imagem os ambientes vizinhos.
      def self.ocultar(fora)
        fora.each { |e| (e.visible = false) rescue nil }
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
