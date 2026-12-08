# encoding: UTF-8
# cotas_motor.rb — Motor único das cotas automáticas (planta e vista frontal/lateral).
#
# Só matemática (sem SketchUp): recebe as peças já projetadas na tela e devolve as cotas em
# coordenadas da tela; quem desenha (cotas_iso.rb) converte para pontos 3D. Assim dá para
# testar fora do SketchUp.
#
# Ideias:
#   • a unidade de cota é a PEÇA (grupo/componente), classificada pela forma da caixa — os
#     modelos reais quase não têm nomes nem tags;
#   • cadeias em ESCADA: 1º nível = parciais pelas bordas das peças (e dos carpetes); 2º = total,
#     que vai até a estrutura quando ela passa do piso (palco atrás do carpete);
#   • séries repetidas e peças pequenas (cadeira, ripa, pilar, balcão repetido) não guiam cota;
#   • cota manual que já mede o mesmo trecho não é repetida (comparação por POSIÇÃO).
#
# Unidades: polegadas (as do SketchUp). `M` converte metros em polegadas.

module STAND1
  module EVA
    module CotasMotor

      M = 1.0 / 0.0254

      # ── Classificação pela forma ────────────────────────────────────────────────
      CLASSE_PISO_ALT_M   = 0.35   # laje: baixa e larga nos dois sentidos
      CLASSE_PISO_LADO_M  = 1.0
      CLASSE_FINA_M       = 0.40   # parede/painel: espessura até isto
      CLASSE_COMP_M       = 1.0    # comprimento mínimo de parede/painel
      CLASSE_PAREDE_ALT_M = 1.8    # parede: tão alta quanto isto
      CLASSE_PILAR_LADO_M = 0.60   # pilar/ripa: seção pequena e alta
      CLASSE_BALCAO_ALT   = [0.9, 1.3].freeze   # balcão: entre 90 cm e 1,30 m (mesa e cadeira ficam abaixo)
      CLASSE_BALCAO_COMP  = 1.4                 # e comprido: bistrô, jardineira e pedestal (até 1,4 m) são mobiliário

      # l: maior lado horizontal, s: menor lado horizontal, h: altura (todos em polegadas).
      def self.classe(l, s, h)
        lm, sm, hm = l / M, s / M, h / M
        return :piso if hm <= CLASSE_PISO_ALT_M && sm >= CLASSE_PISO_LADO_M
        return :piso if hm <= 0.05 && lm >= CLASSE_PISO_LADO_M
        return :pilar if lm <= CLASSE_PILAR_LADO_M && hm >= CLASSE_PAREDE_ALT_M
        if sm <= CLASSE_FINA_M && lm >= CLASSE_COMP_M
          return hm >= CLASSE_PAREDE_ALT_M ? :parede : :painel
        end
        # palco: baixo e largo; entre 60 e 90 cm só quando é comprido (mesa de 75 cm não é palco)
        return :palco if hm <= 0.9 && lm >= CLASSE_COMP_M && sm >= 0.8 && (hm <= 0.6 || lm >= 2.5)
        if hm >= CLASSE_BALCAO_ALT[0] && hm <= CLASSE_BALCAO_ALT[1] && lm >= 0.8
          return lm >= CLASSE_BALCAO_COMP ? :balcao : :mobiliario
        end
        return :mobiliario if lm < 0.8 || hm < CLASSE_BALCAO_ALT[0]
        :estrutura
      end

      # Classes que guiam as cotas parciais. :piso só guia quando é uma PARTE do piso (carpete de outra
      # cor, tablado): as bordas dela dividem a cadeia.
      GUIAS = %i[parede painel palco balcao estrutura piso].freeze
      PESO_CLASSE = { piso: 3.0, parede: 3.0, estrutura: 2.0, palco: 2.0, balcao: 1.5, painel: 1.0 }.freeze
      PAINEL_ALT_MIN_M = 0.9       # painel mais baixo que isto (tapete, degrau fino) não guia
      GUIA_MIN_FRACAO  = 0.10      # peça menor que 10% do lado do piso (nos dois sentidos) não guia
      PISO_PARTE_MAX   = 0.9       # parte de piso com até 90% da área do piso; acima disso é o piso todo

      def self.guia?(p, piso = nil)
        return false unless GUIAS.include?(p[:classe])
        return false if p[:classe] == :painel && p[:h] < PAINEL_ALT_MIN_M * M
        return true unless piso
        pw = piso[:umax] - piso[:umin]; ph = piso[:vmax] - piso[:vmin]
        fu = pw > 0 ? (p[:umax] - p[:umin]) / pw : 1.0
        fv = ph > 0 ? (p[:vmax] - p[:vmin]) / ph : 1.0
        return false if [fu, fv].max < GUIA_MIN_FRACAO
        return false if p[:classe] == :piso && fu * fv > PISO_PARTE_MAX
        true
      end

      # Peças iguais (mesma classe e medidas ±1 cm) em quantidade >= 4 são uma SÉRIE: cadeiras, ripas,
      # pilares, balcões repetidos. Série não guia cota (no detalhamento de referência, mobiliário e
      # elementos repetidos ficam sem cota). Carpetes iguais lado a lado continuam guiando.
      REPETIDA_MIN = 4

      def self.sem_series(pecas)
        grupos = pecas.group_by { |p| [p[:classe], (p[:l] / (0.01 * M)).round, (p[:s] / (0.01 * M)).round, (p[:h] / (0.01 * M)).round] }
        grupos.values.flat_map { |g| g.size >= REPETIDA_MIN && !%i[piso parede].include?(g[0][:classe]) ? [] : g }
      end

      # ── Cadeia 1D ───────────────────────────────────────────────────────────────
      JUNTA_M = 0.10    # arestas a menos de 10 cm viram uma (e a menos de 10 cm da ponta, somem)
      SEG_MIN_M = 0.5   # trecho de cota mais curto que isto (ou 2,5% do lado) é fundido com o vizinho
      SEG_MIN_FRACAO = 0.025
      ENV_MIN_M = 0.5   # a estrutura só estende a cadeia se passar do piso por mais que isto (ou 3% do lado)
      ENV_MIN_FRACAO = 0.03
      MAX_DIV = 6       # no máximo 6 divisões por lado (a prancha não vira tabela)

      # a, b: pontas do lado. cortes: [[posição, peso]]. Devolve as posições intermediárias, em ordem.
      def self.divisoes(a, b, cortes, max = MAX_DIV)
        junta = JUNTA_M * M
        lo, hi = [a, b].min, [a, b].max
        dentro = cortes.select { |x, _w| x > lo + junta && x < hi - junta }
        esc = []
        dentro.sort_by { |_x, w| -w }.each do |x, _w|
          next if esc.any? { |y| (y - x).abs < junta }
          esc << x
          break if esc.size >= max
        end
        sem_trechos_curtos(a, b, esc.sort, cortes)
      end

      # Tira as divisões que deixam trecho curtinho (o texto da cota não cabe e atropela o vizinho).
      def self.sem_trechos_curtos(a, b, ds, cortes)
        lo, hi = [a, b].min, [a, b].max
        minimo = [SEG_MIN_M * M, SEG_MIN_FRACAO * (hi - lo)].max
        peso = ->(x) { (cortes.select { |y, _w| (y - x).abs < 1e-6 }.map { |_y, w| w }.max || 0.0) }
        ds = ds.dup
        loop do
          pts = [lo] + ds + [hi]
          i = (0...pts.size - 1).find { |k| pts[k + 1] - pts[k] < minimo && !(k.zero? && ds.empty?) }
          break unless i
          cand = [pts[i], pts[i + 1]].select { |x| ds.include?(x) }
          break if cand.empty?
          ds.delete(cand.min_by { |x| peso.call(x) })
        end
        ds
      end

      # ── Plano das cotas (coordenadas da tela: u para a direita, v para cima) ─────
      # piso: { umin:, umax:, vmin:, vmax: } do piso do estande.
      # pecas: [{ classe:, umin:, umax:, vmin:, vmax:, l:, s:, h: }].
      # Na vista frontal/lateral, piso = { umin:, umax:, vmin: (chão), vmax: (topo da estrutura) }.
      #
      # Por lado, UMA cadeia em escada: nível 1 = parciais pelas bordas das peças-guia; nível 2 = total.
      # Quando a estrutura passa do piso de forma relevante (um palco de 3 m atrás do carpete), a cadeia
      # vai até ela e a borda do piso vira uma divisão — sem um segundo total quase igual ao primeiro.
      # Devolve { cotas: [{ eixo: :h|:v, lado:, nivel: 1|2, de:, ate:, valor: }], env:, area_m2: }.
      def self.planejar(piso, pecas, opts = {})
        guias = sem_series(pecas).select { |p| guia?(p, piso) }
        env = envelope(piso, guias.reject { |p| p[:classe] == :piso })
        cotas = []
        base = piso.dup
        { h: [:umin, :umax], v: [:vmin, :vmax] }.each do |eixo, (k0, k1)|
          lado = eixo == :h ? :baixo : :esq
          a, b = piso[k0], piso[k1]
          passa = [ENV_MIN_M * M, ENV_MIN_FRACAO * (b - a).abs].max
          a2 = (a - env[k0]) > passa ? env[k0] : a
          b2 = (env[k1] - b) > passa ? env[k1] : b
          base[k0] = a2; base[k1] = b2
          cortes = []
          guias.each do |p|
            w = (p[:umax] - p[:umin]) * (p[:vmax] - p[:vmin]) * (PESO_CLASSE[p[:classe]] || 1.0)
            cortes << [p[k0], w] << [p[k1], w]
          end
          grande = 1e30
          cortes << [a, grande] if a2 != a          # a borda do piso entra na cadeia da estrutura
          cortes << [b, grande] if b2 != b
          ds = opts[:so_totais] ? [] : divisoes(a2, b2, cortes)
          ([a2] + ds + [b2]).each_cons(2) { |x0, x1| cotas << { eixo: eixo, lado: lado, nivel: 1, de: x0, ate: x1, valor: (x1 - x0).abs } } unless ds.empty?
          cotas << { eixo: eixo, lado: lado, nivel: ds.empty? ? 1 : 2, de: a2, ate: b2, valor: (b2 - a2).abs }
        end
        { cotas: cotas, env: envelope(base, guias.reject { |p| p[:classe] == :piso }),
          area_m2: ((piso[:umax] - piso[:umin]) / M) * ((piso[:vmax] - piso[:vmin]) / M) }
      end

      # Envelope do piso somado às peças da estrutura.
      def self.envelope(piso, pecas)
        e = piso.dup
        pecas.each do |p|
          e[:umin] = [e[:umin], p[:umin]].min; e[:umax] = [e[:umax], p[:umax]].max
          e[:vmin] = [e[:vmin], p[:vmin]].min; e[:vmax] = [e[:vmax], p[:vmax]].max
        end
        e
      end

      # ── Enquadramento final (puro) ───────────────────────────────────────────────
      # desenho: caixa do que a CENA mostra (medida no quadro salvo); cotas: caixa das cotas desenhadas
      # (com folga para o texto), ou nil. Caixas { u0:, u1:, v0:, v1: } em unidades do modelo, relativas
      # ao centro da câmera. pct: margem em % do lado maior. limite: caixa que o quadro não pode passar
      # (o quadro da cena, quando não há cotas), ou nil.
      # Devolve { du:, dv:, w:, h: } — novo centro e tamanho do quadro — ou nil.
      def self.quadro(desenho, cotas, pct, limite = nil)
        c = [desenho, cotas].compact
        return nil if c.empty?
        u0 = c.map { |x| x[:u0] }.min; u1 = c.map { |x| x[:u1] }.max
        v0 = c.map { |x| x[:v0] }.min; v1 = c.map { |x| x[:v1] }.max
        return nil if u1 - u0 <= 0 || v1 - v0 <= 0
        p = pct / 100.0
        lado = [u1 - u0, v1 - v0].max / (1.0 - 2.0 * p)
        m = lado * p
        fu0 = u0 - m; fu1 = u1 + m; fv0 = v0 - m; fv1 = v1 + m
        if limite
          fu0 = [fu0, limite[:u0]].max; fu1 = [fu1, limite[:u1]].min
          fv0 = [fv0, limite[:v0]].max; fv1 = [fv1, limite[:v1]].min
        end
        return nil if fu1 - fu0 <= 0 || fv1 - fv0 <= 0
        cu = (fu0 + fu1) / 2.0; cv = (fv0 + fv1) / 2.0
        w, h = proporcao(fu1 - fu0, fv1 - fv0, cu, cv, limite)
        { du: cu, dv: cv, w: w, h: h }
      end

      # Proporções de imagem padrão (as do Canva, do PowerPoint e dos recortes do Windows). A imagem
      # sai na mais próxima delas, só CRESCENDO o lado menor, com o desenho centralizado: no Canva ela
      # encaixa sem sobra de fundo branco.
      PROPORCOES = [16.0 / 9, 3.0 / 2, 4.0 / 3, 1.0, 3.0 / 4, 2.0 / 3, 9.0 / 16].freeze

      # [w, h] na proporção padrão que menos aumenta a área; respeita o limite (quadro da cena, sem
      # cotas) — se nenhuma cabe nele, fica como está.
      def self.proporcao(w, h, cu = 0.0, cv = 0.0, limite = nil)
        a = w / h
        cands = PROPORCOES.map { |r| r >= a ? [h * r, h] : [w, w / r] }.sort_by { |cw, ch| cw * ch }
        cabe = lambda do |cw, ch|
          !limite || (cu - cw / 2.0 >= limite[:u0] - 1e-6 && cu + cw / 2.0 <= limite[:u1] + 1e-6 &&
                      cv - ch / 2.0 >= limite[:v0] - 1e-6 && cv + ch / 2.0 <= limite[:v1] + 1e-6)
        end
        cands.find { |cw, ch| cabe.call(cw, ch) } || [w, h]
      end

      # ── Posições 3D: converte as cotas da tela em { a:, b:, off:, valor: } ────────
      # ref: ponto 3D [x, y, z] que está em (uref, vref) da tela. r, up: vetores da tela no mundo.
      # env: envelope (as cotas ficam fora dele). O nível n fica a n × step da borda.
      def self.para_3d(cotas, env, ref, uref, vref, r, up, step)
        pt = ->(u, v) { [0, 1, 2].map { |i| ref[i] + (u - uref) * r[i] + (v - vref) * up[i] } }
        cotas.map do |c|
          dist = c[:nivel] * step
          if c[:eixo] == :h
            v = env[:vmin]
            { a: pt.call(c[:de], v), b: pt.call(c[:ate], v), off: up.map { |x| -x * dist }, valor: c[:valor], nivel: c[:nivel] }
          else
            u = env[:umin]
            { a: pt.call(u, c[:de]), b: pt.call(u, c[:ate]), off: r.map { |x| -x * dist }, valor: c[:valor], nivel: c[:nivel] }
          end
        end
      end

      # ── Cotas que já existem (feitas à mão) ─────────────────────────────────────
      TOL_M = 0.03     # extremidades a menos de 3 cm são o mesmo ponto

      # Puro. lista: cotas automáticas { a:, b: } (3D ou 2D, no mesmo espaço de `existentes`).
      # existentes: [[a, b]] das cotas manuais. env: { min:, max: } do envelope (para a comparação
      # relaxada: mesma direção e mesmo comprimento sobre uma aresta do envelope).
      # Devolve [mantidas, repetidas].
      def self.sem_duplicadas(lista, existentes, env = nil)
        return [lista, []] if existentes.nil? || existentes.empty?
        tol = TOL_M * M
        manter, pular = [], []
        lista.each do |c|
          (existentes.any? { |ex| mesmo_trecho?(c, ex, tol, env) } ? pular : manter) << c
        end
        [manter, pular]
      end

      def self.dist(p, q)
        Math.sqrt(p.each_index.sum { |i| (p[i] - (q[i] || 0.0))**2 })
      end

      # Mesmo trecho = extremidades coincidem (em qualquer ordem) OU mesma direção, mesmo
      # comprimento e a cota manual está sobre uma aresta do envelope (outra aresta paralela).
      def self.mesmo_trecho?(c, ex, tol, env)
        a, b = c[:a], c[:b]
        m0, m1 = ex
        return true if (dist(a, m0) <= tol && dist(b, m1) <= tol) || (dist(a, m1) <= tol && dist(b, m0) <= tol)
        return false unless env
        va = a.each_index.map { |i| b[i] - a[i] }
        vm = m0.each_index.map { |i| m1[i] - m0[i] }
        la = Math.sqrt(va.sum { |x| x * x }); lm = Math.sqrt(vm.sum { |x| x * x })
        return false if la < 1e-6 || lm < 1e-6 || (la - lm).abs > tol
        cos = va.each_index.sum { |i| va[i] * vm[i] } / (la * lm)
        return false unless cos.abs >= 0.999
        # a cota manual tem as duas pontas dentro do envelope (nas arestas dele): é a mesma medida
        [m0, m1].all? { |q| q.each_index.all? { |i| q[i] >= env[:min][i] - tol && q[i] <= env[:max][i] + tol } }
      end

      def self.texto(polegadas)
        format('%.2f m', polegadas / M).tr('.', ',')
      end

      def self.texto_area(m2)
        format('%.2f m²', m2).tr('.', ',')
      end
    end
  end
end
