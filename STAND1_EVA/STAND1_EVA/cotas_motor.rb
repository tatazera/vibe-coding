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
#   • cadeias em ESCADA: 1º nível = parciais pelas bordas das peças; 2º = total do piso;
#     3º = total da estrutura (só quando passa do piso);
#   • peças repetidas e pequenas (ripa, pilar, cadeira, acessório) não guiam cota;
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
      CLASSE_BALCAO_ALT_M = 1.3

      # l: maior lado horizontal, s: menor lado horizontal, h: altura (todos em polegadas).
      def self.classe(l, s, h)
        lm, sm, hm = l / M, s / M, h / M
        return :piso if hm <= CLASSE_PISO_ALT_M && sm >= CLASSE_PISO_LADO_M
        return :piso if hm <= 0.05 && lm >= CLASSE_PISO_LADO_M
        return :pilar if lm <= CLASSE_PILAR_LADO_M && hm >= CLASSE_PAREDE_ALT_M
        if sm <= CLASSE_FINA_M && lm >= CLASSE_COMP_M
          return hm >= CLASSE_PAREDE_ALT_M ? :parede : :painel
        end
        return :palco if hm <= 0.9 && lm >= CLASSE_COMP_M && sm >= 0.8
        return :balcao if hm <= CLASSE_BALCAO_ALT_M && lm >= 0.8
        return :mobiliario if lm < 0.8
        :estrutura
      end

      # Classes que guiam as cotas parciais e entram no envelope da estrutura.
      GUIAS = %i[parede painel palco balcao estrutura].freeze
      PESO_CLASSE = { parede: 3.0, estrutura: 2.0, palco: 2.0, balcao: 1.5, painel: 1.0 }.freeze
      PAINEL_ALT_MIN_M = 0.9       # painel mais baixo que isto (tapete, degrau fino) não guia

      def self.guia?(p)
        return false unless GUIAS.include?(p[:classe])
        return false if p[:classe] == :painel && p[:h] < PAINEL_ALT_MIN_M * M
        true
      end

      # Peças iguais (mesma classe e medidas ±1 cm) em quantidade >= 4 são uma série repetida
      # (ripas, pilares): saem como guia — viram um bloco só, do primeiro ao último.
      REPETIDA_MIN = 4

      def self.sem_repetidas(pecas)
        grupos = pecas.group_by { |p| [p[:classe], (p[:l] / (0.01 * M)).round, (p[:s] / (0.01 * M)).round, (p[:h] / (0.01 * M)).round] }
        out = []
        grupos.each_value do |g|
          if g.size >= REPETIDA_MIN && !%i[parede].include?(g[0][:classe])
            out << g.first.merge(umin: g.map { |p| p[:umin] }.min, umax: g.map { |p| p[:umax] }.max,
                                 vmin: g.map { |p| p[:vmin] }.min, vmax: g.map { |p| p[:vmax] }.max, serie: g.size)
          else
            out.concat(g)
          end
        end
        out
      end

      # ── Cadeia 1D ───────────────────────────────────────────────────────────────
      JUNTA_M = 0.10    # arestas a menos de 10 cm viram uma (e a menos de 10 cm da ponta, somem)
      SEG_MIN_M = 0.5   # trecho de cota mais curto que isto (ou 2,5% do lado) é fundido com o vizinho
      SEG_MIN_FRACAO = 0.025
      ENV_MIN_M = 0.5   # total da estrutura só aparece se passar do piso por mais que isto (ou 3% do lado)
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
          a_, b_ = pts[i], pts[i + 1]
          cand = [a_, b_].select { |x| ds.include?(x) }
          break if cand.empty?
          ds.delete(cand.min_by { |x| peso.call(x) })
        end
        ds
      end

      # ── Plano das cotas (coordenadas da tela: u para a direita, v para cima) ─────
      # piso: { umin:, umax:, vmin:, vmax: } do piso do estande (a base das totais).
      # pecas: [{ classe:, umin:, umax:, vmin:, vmax:, l:, s:, h: }].
      # Na vista frontal/lateral, piso = { umin:, umax:, vmin: (chão), vmax: (topo da estrutura) } e o
      # mesmo plano dá as larguras (bordas em u) e as alturas (bordas em v). Devolve:
      #   { cotas: [{ eixo: :h|:v, lado: :baixo|:esq, nivel: 1..3, de:, ate:, valor: }], area_m2: }
      # eixo :h = cota na horizontal da tela (ao longo de u), posta abaixo; :v = vertical, posta à esquerda.
      def self.planejar(piso, pecas, opts = {})
        guias = sem_repetidas(pecas.select { |p| GUIAS.include?(p[:classe]) }).select { |p| guia?(p) }
        env = envelope(piso, pecas.select { |p| guia?(p) })   # pilar e peça baixa não aumentam a estrutura
        cotas = []
        { h: [:umin, :umax], v: [:vmin, :vmax] }.each do |eixo, (k0, k1)|
          lado = eixo == :h ? :baixo : :esq
          a, b = piso[k0], piso[k1]
          cortes = []
          guias.each do |p|
            w = (p[:umax] - p[:umin]) * (p[:vmax] - p[:vmin]) * (PESO_CLASSE[p[:classe]] || 1.0)
            cortes << [p[k0], w] << [p[k1], w]
          end
          ds = opts[:so_totais] ? [] : divisoes(a, b, cortes)
          ([a] + ds + [b]).each_cons(2) { |x0, x1| cotas << { eixo: eixo, lado: lado, nivel: 1, de: x0, ate: x1, valor: (x1 - x0).abs } } unless ds.empty?
          cotas << { eixo: eixo, lado: lado, nivel: 2, de: a, ate: b, valor: (b - a).abs }
          # total da estrutura: só quando passa do piso de forma relevante (não por uma caixinha ou um pilar)
          ea, eb = env[k0], env[k1]
          passa = [SEG_MIN_M * M, ENV_MIN_M * M, ENV_MIN_FRACAO * (b - a).abs].max
          if (a - ea) > passa || (eb - b) > passa
            cotas << { eixo: eixo, lado: lado, nivel: 3, de: ea, ate: eb, valor: (eb - ea).abs }
          end
        end
        { cotas: cotas, env: env, area_m2: ((piso[:umax] - piso[:umin]) / M) * ((piso[:vmax] - piso[:vmin]) / M) }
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
