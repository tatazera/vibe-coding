# encoding: UTF-8
# exporter.rb — Exportação de Scenes para PNG (render IA ou apresentação/plantas)

require 'tmpdir'
require 'fileutils'

module STAND1
  module EVA

    module Exporter

      # config esperado (vindo do HTML via JSON):
      # {
      #   mode:       "render" | "presentation",
      #   scenes:     ["Scene 1", "Scene 3"],
      #   folder:     "C:/caminho/destino",
      #   resolution: { width: 3840, height: 2160 },
      #   style:      "flat" | "textured",          # só usado no modo render
      #   background: "black" | "white" | "transparent"
      # }
      #
      # MODO render        → sobrescreve estilo + fundo, desativa sombras, oculta
      #                      eixos e tags de anotação. Insumo para a IA.
      # MODO presentation  → exporta a cena COMO ESTÁ (estilo/sombras da própria
      #                      cena), aplicando apenas o fundo escolhido e a resolução.

      # ── Estilo "otimizado para IA" ────────────────────────────────────────────
      # Opcional no export da Apresentação. Troca o estilo SÓ durante o export e
      # devolve tudo no fim: nada é salvo na cena nem no estilo do SketchUp.
      #
      # O que ajuda a IA a ler o print: sombras desligadas (a IA cria a própria luz;
      # sombra do SketchUp vira "sujeira" ou é copiada), texturas ligadas (logos e
      # artes legíveis), e nenhum efeito de linha: perfis grossos, profundidade,
      # extensão, pontas e tremido viram traço de desenho no render. Arestas finas
      # continuam, porque separam planos de mesma cor. Também some tudo que não é
      # estande: geometria oculta, guias, névoa, marca d'água, céu, chão e horizonte.
      #
      # O nome das chaves de rendering_options muda entre versões do SketchUp e a
      # documentação oficial é incompleta. Por isso cada ajuste tem nomes candidatos
      # e só vale se a chave EXISTE em rendering_options.keys; o que não existir é
      # ignorado e listado nos avisos do export.
      IA_AJUSTES = [
        # [rótulo no aviso,   chaves candidatas,                    valor]
        ['texturas',          %w[Texture Textures],                 true ],
        ['perfis',            %w[DrawSilhouettes],                  false],
        ['profundidade',      %w[DrawDepthQue],                     false],
        ['extensão de linha', %w[ExtendLines],                      false],
        ['pontas de linha',   %w[DrawLineEnds DrawLineEndPoints],   false],
        ['linhas tremidas',   %w[JitterEdges],                      false],
        ['geometria oculta',  %w[DrawHidden],                       false],
        ['guias',             %w[HideConstructionGeometry],         true ],
        ['névoa',             %w[DisplayFog],                       false],
        ['marca d\'água',     %w[DisplayWatermarks],                false],
        ['céu',               %w[DisplaySky DrawSky],               false],
        ['chão',              %w[DrawGround DisplayGround],         false],
        ['horizonte',         %w[DrawHorizon],                      false]
      ].freeze

      # Só com "Sem linhas": esconde as arestas por completo.
      IA_SEM_LINHAS = ['arestas', %w[EdgeDisplayMode], false].freeze

      # Quais chaves aplicar neste SketchUp: { chaves: [[chave, valor]], faltando: [rótulos] }.
      # Sem acesso à lista de chaves, tenta o 1º candidato (safe_set ignora o que falhar).
      def self.ia_resolver(ro, linhas = 'finas')
        keys = (ro.keys.map(&:to_s) rescue nil)
        ajustes = IA_AJUSTES.dup
        ajustes << IA_SEM_LINHAS if linhas.to_s == 'sem'
        chaves = []
        faltando = []
        ajustes.each do |rotulo, candidatas, valor|
          achou = keys ? candidatas.find { |c| keys.include?(c) } : candidatas.first
          achou ? chaves << [achou, valor] : faltando << rotulo
        end
        { chaves: chaves, faltando: faltando }
      end

      # Valores atuais das chaves que serão alteradas (+ RenderMode), para restaurar.
      def self.ia_snapshot(ro, chaves)
        h = {}
        chaves.each { |k, _| h[k] = safe_get(ro, k) }
        h['RenderMode'] = safe_get(ro, 'RenderMode')
        h
      end

      # Aplica o estilo IA na cena atual. Chamado a cada cena, DEPOIS de selecioná-la
      # (selecionar a página reaplica o estilo salvo nela).
      def self.ia_aplicar(model, ro, chaves)
        (model.shadow_info['DisplayShadows'] = false) rescue nil
        safe_set(ro, 'RenderMode', 3) # Shaded with Textures
        chaves.each { |k, v| safe_set(ro, k, v) }
      end

      # O export corre em passos — uma cena por chamada de `passo` — para o
      # diálogo continuar respondendo e o status andar junto com os arquivos.
      # `preparar` valida e guarda o estado, `passo` grava um PNG, `finalizar`
      # devolve o modelo ao estado original.

      def self.preparar(config)
        model = Sketchup.active_model
        view  = model.active_view
        ro    = model.rendering_options

        selected_names = config[:scenes] || []
        folder         = config[:folder].to_s

        return { ok: false, error: 'Nenhuma cena selecionada.' }      if selected_names.empty?
        return { ok: false, error: 'Pasta de destino não definida.' } if folder.empty?
        return { ok: false, error: 'Pasta de destino não existe.' }   unless File.directory?(folder)

        pages = model.pages.select { |p| selected_names.include?(p.name) }
        return { ok: false, error: 'Nenhuma cena encontrada no modelo.' } if pages.empty?

        # Estilo otimizado para IA (opcional): resolve as chaves ANTES do snapshot.
        ia      = !!config[:ia]
        ia_info = ia ? ia_resolver(ro, config[:linhas]) : nil
        avisos  = []
        if ia_info && !ia_info[:faltando].empty?
          avisos << 'Estilo IA: não encontrei estas opções neste SketchUp (ignoradas): ' +
                    ia_info[:faltando].join(', ') + '.'
        end

        @sessao = {
          model:      model,
          view:       view,
          ro:         ro,
          pages:      pages,
          folder:     folder,
          mode:       (config[:mode] || 'render').to_s,
          style:      config[:style]      || 'flat',
          bg:         config[:background] || 'black',
          resolution: config[:resolution] || { width: 3840, height: 2160 },
          replace:    config[:replace],
          destinos:   (config[:destinos].is_a?(Hash) ? config[:destinos].each_with_object({}) { |(k, v), h| h[k.to_s] = v.to_s } : {}),
          planta:     Planta.normalizar_cfg(config[:planta]),
          corte:      config.key?(:corte) ? !!config[:corte] : true,
          cotas_iso:  !!config[:cotas_iso],
          cotas_planta: !!config[:cotas_planta],
          cotas_niveis: !!config[:cotas_niveis],
          sem_cotas:  (config[:sem_cotas].is_a?(Array) ? config[:sem_cotas].map(&:to_s) : []),
          corte_pct:  [[(config[:corte_pct] || CORTE_PCT).to_f, 0.0].max, 20.0].min,
          ia:         ia,
          ia_chaves:  ia_info ? ia_info[:chaves] : [],
          avisos:     avisos,
          saved:      snapshot_settings(model, view, ro).merge(
                        ia: (ia ? ia_snapshot(ro, ia_info[:chaves]) : nil)),
          exported:   [],
          failed:     [],
          i:          0
        }
        { ok: true, total: pages.length }
      end

      def self.passo
        s = @sessao
        return { fim: true } unless s
        page = s[:pages][s[:i]]
        return { fim: true } unless page

        erro = nil
        begin
          s[:model].pages.selected_page = page
          # A transição animada entre cenas está desligada no snapshot, mas a
          # câmera da página é reaplicada direto para o enquadramento ser o da
          # cena, e não um estado intermediário do movimento.
          aplicar_camera(s[:view], page) if page.use_camera?
          apply_settings(s[:model], s[:ro], s[:mode], s[:style], s[:bg])
          ia_aplicar(s[:model], s[:ro], s[:ia_chaves]) if s[:ia]

          path = caminho_saida(s, page)

          larg         = s[:resolution][:width] || 3840
          out_w, out_h = fit_resolution(s[:view], larg, s[:resolution][:height] || 2160)

          # ISO e planta: a câmera é reenquadrada no desenho só para gravar e volta depois.
          # ampliar: as cotas que o EVA desenha ficam FORA do quadro da cena; o quadro cresce um pouco antes de
          # medir o desenho, senão as cotas saem cortadas na borda da imagem.
          gravar_em = lambda do |destino, ampliar = false|
            w, h = out_w, out_h
            cam_cena = corte_auto?(s, s[:view], ampliar) ? clonar_camera(s[:view].camera) : nil
            begin
              if cam_cena
                ampliar_quadro(s[:view], QUADRO_COM_COTAS) if ampliar
                dims = begin
                  enquadrar(s[:view], larg, s[:corte_pct])
                rescue => e
                  s[:avisos] << "#{page.name}: corte automático falhou (#{e.message})."
                  nil
                end
                if dims
                  w, h = dims
                  avisar_margens(s, page.name)
                else
                  s[:view].camera = cam_cena
                  s[:avisos] << "#{page.name}: corte automático não aplicado (nada desenhado no quadro) — exportada como está."
                end
              end
              s[:view].write_image(filename:    destino,
                                   width:       w,
                                   height:      h,
                                   antialias:   true,
                                   transparent: (s[:bg] == 'transparent'))
            ensure
              s[:view].camera = cam_cena if cam_cena
            end
          end
          # Uma imagem só por cena: com o Detalhamento ligado ela sai COTADA (ISO, planta ou vista), com ele
          # desligado sai limpa. Nada de arquivo extra.
          detalhar = !(s[:sem_cotas] || []).include?(page.name)   # conjunto com o detalhamento desligado
          tipo_cota = Planta.tipo_camera(s[:view].camera)[:tipo]
          # planta com overlay: as cotas entram na operação dele (desfeita ao final); sem, abrem a sua
          tem_op = tipo_cota == :planta && Planta.cfg_ativa?(s[:planta])
          gravar = if detalhar && s[:cotas_iso] && tipo_cota == :iso
                     lambda { CotasIso.com_cotas(s[:model], s[:view], s[:avisos], page.name, s[:cotas_niveis]) { gravar_em.call(path, true) } }
                   elsif detalhar && s[:cotas_planta] && [:planta, :vista].include?(tipo_cota)
                     lambda { CotasIso.com_cotas_2d(s[:model], s[:view], s[:avisos], page.name, tipo_cota, !tem_op) { gravar_em.call(path, true) } }
                   else
                     lambda { gravar_em.call(path) }
                   end
          planta_na_cena(s, page, gravar)
          s[:exported] << page.name
        rescue => e
          erro = e.message
          s[:failed] << { name: page.name, error: e.message }
        end

        s[:i] += 1
        { fim: false, feito: s[:i], total: s[:pages].length, nome: page.name, erro: erro }
      end

      # Projeções/grid/elétrica só em cena de topo paralelo; o DXF também em vista
      # paralela (frontal/lateral). Isométricas e perspectivas passam direto.
      def self.planta_na_cena(s, page, gravar, dxf = true)
        cfg  = s[:planta]
        info = Planta.tipo_camera(s[:view].camera)
        tipo = info[:tipo]
        visual = Planta.cfg_ativa?(cfg)

        if visual && tipo == :planta_torta
          s[:avisos] << "#{page.name}: cena inclinada #{info[:graus]}° da vertical — ajuste para topo reto (planta ignorada)."
        end
        if cfg['dxf'] && tipo == :vista_torta
          s[:avisos] << "#{page.name}: vista inclinada #{info[:graus]}° — ajuste para vista reta (DXF ignorado)."
        end

        if visual && tipo == :planta
          Planta.com_overlay(s[:model], s[:view].camera, cfg, s[:avisos], page.name) { gravar.call }
        else
          gravar.call
        end

        if dxf && cfg['dxf'] && [:planta, :vista].include?(tipo)
          nome = page.name.gsub(/[\\\/:\*\?"<>\|]/, '_')
          Planta.exportar_dxf(s[:model], s[:view].camera, cfg, tipo,
                              File.join(s[:folder], "#{nome}.dxf"), s[:avisos], page.name)
        end
      end

      def self.finalizar
        s = @sessao
        return { ok: false, error: 'Nenhum export em andamento.' } unless s
        restore_settings(s[:model], s[:ro], s[:saved])
        @sessao = nil
        { ok: true, exported: s[:exported], failed: s[:failed], folder: s[:folder], avisos: s[:avisos] }
      end

      # Com uma cena só e um arquivo escolhido para substituir, grava por cima
      # dele (o formato segue a extensão: .jpg sai JPEG). Com várias cenas cada
      # uma grava com o próprio nome — um arquivo só não comporta várias cenas.
      def self.caminho_saida(s, page)
        alvo = s[:replace].to_s
        if !alvo.empty? && s[:pages].length == 1
          return File.join(s[:folder], File.basename(alvo))
        end
        rel = s[:destinos] && s[:destinos][page.name]
        if rel && !rel.empty?
          # Kit: "AMBIENTE/ISO 01" (relativo à pasta escolhida; sem ../ e sem caminho absoluto)
          partes = rel.split('/').map { |x| x.strip }.reject { |x| x.empty? || x == '.' || x == '..' }
          unless partes.empty?
            destino = File.join(s[:folder], *partes) + '.png'
            FileUtils.mkdir_p(File.dirname(destino))
            return destino
          end
        end
        safe_name = page.name.gsub(/[\\\/:\*\?"<>\|]/, '_')
        File.join(s[:folder], "#{safe_name}.png")
      end

      MAX_LADO = 8192

      # Resolução de saída com a proporção do enquadramento da vista.
      #
      # O SketchUp preserva a ALTURA enquadrada pela câmera e estica a largura
      # até a proporção pedida. Pedir 16:9 num viewport de outra proporção faz
      # entrar conteúdo lateral que a cena não mostra.
      def self.fit_resolution(view, width, height)
        w  = width.to_i
        # Cena com proporção própria (ex.: as pranchas 16:9 do Mapa de Artes): a imagem
        # sai exatamente nessa proporção, seja qual for o formato da janela.
        asp = ((view.camera.aspect_ratio).to_f rescue 0.0)
        return limitar(w, (w / asp).round) if asp > 0.01
        vw = view.vpwidth.to_i
        vh = view.vpheight.to_i
        return limitar(w, height.to_i > 0 ? height.to_i : (w * 9 / 16)) if vw <= 0 || vh <= 0

        limitar(w, (w * vh.to_f / vw).round)
      end

      # Cópia independente de uma câmera: o enquadramento é ajustado sobre ela e
      # nunca sobre a câmera guardada na página — exportar não pode alterar a
      # cena, e guardar a câmera da view para restaurar depois exige uma cópia.
      def self.clonar_camera(c)
        nova = Sketchup::Camera.new(c.eye, c.target, c.up, c.perspective?, c.fov)
        (nova.height = c.height) rescue nil unless c.perspective?
        (nova.aspect_ratio = c.aspect_ratio) rescue nil     # proporção fixa da cena (16:9 do mapa)
        nova
      rescue
        c
      end

      # ── Corte automático: ISO e planta ─────────────────────────────────────────
      # Faz o corte que era manual: a imagem acompanha o que está desenhado (modelo,
      # grid, projeções, cotas, textos) com a mesma margem nos quatro lados — % do lado
      # maior da imagem final. Só em câmera paralela (planta de topo e ISO); vistas e
      # renders saem como estão. Nunca passa do quadro da cena: num arquivo com vários
      # espaços, não puxa o vizinho para dentro da imagem.
      #
      # Como mede: grava uma prévia pequena com fundo transparente e lê os pixels com
      # desenho. Uma segunda prévia, com a câmera um pouco acima, mostra para que lado o
      # desenho anda (sentido das linhas da imagem) e quanto vale um px no modelo, sem
      # depender de convenção do SketchUp.
      CORTE_PCT = 3.0
      QUADRO_COM_COTAS = 1.6    # quanto o quadro da cena cresce para caber as cotas que ficam fora dele
      SONDA_W   = 1200
      REFINOS   = 2             # rodadas de medição na resolução final (cada uma é uma imagem inteira)

      def self.corte_auto?(s, view, com_cotas = false)
        return false unless s[:corte]
        cam = view.camera
        return false if cam.perspective?
        tipo = Planta.tipo_camera(cam)[:tipo]
        [:planta, :iso].include?(tipo) || (com_cotas && tipo == :vista)
      rescue
        false
      end

      def self.cam_aspecto(view)
        asp = (view.camera.aspect_ratio.to_f rescue 0.0)
        return asp if asp > 0.01
        vw = view.vpwidth.to_f; vh = view.vpheight.to_f
        vw > 0 && vh > 0 ? vw / vh : 16.0 / 9.0
      end

      # Prévia pequena e transparente -> caixa do desenho em px, nas linhas do arquivo.
      # w, h: tamanho da prévia (padrão: leve, 1200 px). No refinamento é o da imagem final:
      # texto e pontos das cotas têm tamanho em pixel e não escalam igual com a resolução.
      def self.sondar(view, w = SONDA_W, h = nil, antialias = false)
        tmp = File.join(Dir.tmpdir, "eva_sonda_#{Process.pid}.png")
        h ||= [(w / cam_aspecto(view)).round, 16].max
        ok = view.write_image(filename: tmp, width: w, height: h, antialias: antialias, transparent: true)
        return nil unless ok && File.file?(tmp)
        caixa_alfa(tmp)
      ensure
        (File.delete(tmp) if tmp && File.file?(tmp)) rescue nil
      end

      # { x0, x1, r0, r1, w, h }: colunas e linhas (ordem do arquivo) com alfa; nil se vazio.
      def self.caixa_alfa(path)
        rep = Sketchup::ImageRep.new
        rep.load_file(path)
        return nil unless rep.bits_per_pixel.to_i == 32
        w = rep.width.to_i; h = rep.height.to_i
        data   = rep.data
        stride = w * 4 + rep.row_padding.to_i
        x0 = w; x1 = -1; r0 = nil; r1 = nil
        h.times do |r|
          # pixel de 32 bits por vez; o alfa é o último byte (BGRA ou RGBA)
          px = data.byteslice(r * stride, w * 4).unpack('N*')
          primeiro = px.index { |v| (v & 0xFF) > 8 }
          next unless primeiro
          ultimo = px.rindex { |v| (v & 0xFF) > 8 }
          x0 = primeiro if primeiro < x0
          x1 = ultimo if ultimo > x1
          r0 ||= r
          r1 = r
        end
        r0 ? { x0: x0, x1: x1, r0: r0, r1: r1, w: w, h: h } : nil
      rescue
        nil
      end

      # Aumenta o quadro (altura da câmera paralela) mantendo centro e proporção.
      def self.ampliar_quadro(view, fator)
        c = view.camera
        return if c.perspective? || fator <= 1.0
        deslocar_camera(view, 0.0, 0.0, c.height * fator, cam_aspecto(view))
      end

      # Desloca a câmera no plano da tela (unidades do modelo): du para a direita, dv para cima.
      def self.deslocar_camera(view, du, dv, altura = nil, aspecto = nil)
        c  = view.camera
        xa = c.xaxis; ya = c.yaxis
        off = Geom::Vector3d.new(xa.x * du + ya.x * dv, xa.y * du + ya.y * dv, xa.z * du + ya.z * dv)
        n = Sketchup::Camera.new(c.eye + off, c.target + off, c.up, false)
        n.height = altura || c.height
        asp = aspecto || (c.aspect_ratio.to_f rescue 0.0)
        (n.aspect_ratio = asp) rescue nil if asp > 0.01
        view.camera = n
      end

      # Reenquadra a câmera no desenho e devolve [largura, altura] da imagem final (nil se
      # não deu para medir: a cena sai como está).
      def self.enquadrar(view, larg, pct)
        @medida_corte = nil
        return nil unless defined?(Sketchup::ImageRep)
        asp0 = cam_aspecto(view)
        a = sondar(view) or return nil
        alt0 = view.camera.height
        d = alt0 * 0.04
        deslocar_camera(view, 0.0, d)            # câmera sobe -> desenho desce na tela
        b = sondar(view)
        deslocar_camera(view, 0.0, -d)
        return nil unless b

        livre = ->(c, r) { r > 0 && r < c[:h] - 1 }
        deltas = []
        deltas << b[:r0] - a[:r0] if livre.call(a, a[:r0]) && livre.call(b, b[:r0])
        deltas << b[:r1] - a[:r1] if livre.call(a, a[:r1]) && livre.call(b, b[:r1])
        dr = deltas.max_by(&:abs) || 0
        de_cima = dr >= 0                         # linha 0 do arquivo = topo da imagem
        upp = dr.abs >= 2 ? d / dr.abs : alt0 / a[:h].to_f

        w = a[:w]; h = a[:h]
        x0 = a[:x0]; x1 = a[:x1] + 1
        y0, y1 = de_cima ? [a[:r0], a[:r1] + 1] : [h - 1 - a[:r1], h - a[:r0]]
        cw = x1 - x0; ch = y1 - y0
        lado = [cw, ch].max / (1.0 - 2.0 * pct / 100.0)
        m = lado * pct / 100.0
        fx0 = [x0 - m, 0.0].max; fx1 = [x1 + m, w.to_f].min
        fy0 = [y0 - m, 0.0].max; fy1 = [y1 + m, h.to_f].min
        fw = fx1 - fx0; fh = fy1 - fy0
        return nil if fw < 4 || fh < 4

        du  = ((fx0 + fx1) / 2.0 - w / 2.0) * upp
        dv  = (h / 2.0 - (fy0 + fy1) / 2.0) * upp
        asp = fw / fh
        deslocar_camera(view, du, dv, fh * upp, asp)

        # Refina na resolução final (a prévia leve erra onde há texto e pontos de cota).
        asp = refinar(view, larg, pct, de_cima, asp, du, dv, asp0 * alt0 / 2.0, alt0 / 2.0)
        dims_finais(larg, asp)
      end

      # Margens medidas no último refinamento (% do lado maior da imagem): vão para o Registro quando
      # saem do alvo — é o dado que mostra por que um corte não ficou com as quatro margens iguais.
      def self.avisar_margens(s, nome)
        m = @medida_corte
        return unless m && m[:w] && m[:h]
        lado = [m[:w], m[:h]].max.to_f
        e = m[:x0] / lado * 100; d = (m[:w] - m[:x1]) / lado * 100
        c = m[:y0] / lado * 100; b = (m[:h] - m[:y1]) / lado * 100
        alvo = s[:corte_pct]
        return if [e, d, c, b].all? { |v| (v - alvo).abs <= 1.5 }
        s[:avisos] << format("%s: margens do corte fora do alvo (%.1f%%) — esq %.1f%%, dir %.1f%%, topo %.1f%%, base %.1f%% (%s).",
                             nome, alvo, e, d, c, b, m[:estavel] ? 'estável' : 'não estabilizou')
      end

      # A resolução escolhida vale para o lado maior (planta alta não vira uma tira gigante).
      def self.dims_finais(larg, asp)
        asp >= 1.0 ? limitar(larg.to_i, (larg.to_i / asp).round) : limitar((larg.to_i * asp).round, larg.to_i)
      end

      # Mede o desenho NA RESOLUÇÃO FINAL e ajusta centro e tamanho do quadro até as quatro
      # margens ficarem iguais. Nunca passa do quadro original da cena.
      # cx, cy: deslocamento já aplicado ao centro; qu, qv: meio quadro original (u, v).
      def self.refinar(view, larg, pct, de_cima, asp, cx, cy, qu, qv)
        alvo = pct / 100.0
        REFINOS.times do
          cam_h = view.camera.height
          w, h  = dims_finais(larg, asp)
          # Mede no quadro exato (texto e pontos de cota têm tamanho fixo em px: uma medida
          # num quadro maior erraria). Só se o desenho encostar na borda — e então estaria
          # cortado — mede de novo com folga.
          pad = 1.0
          c = nil
          2.times do
            deslocar_camera(view, 0.0, 0.0, cam_h * pad, asp)
            c = sondar(view, w, h, false)       # sem antialias: a borda varia 1 px e a medição fica bem mais rápida
            deslocar_camera(view, 0.0, 0.0, cam_h, asp)
            break unless c
            break unless c[:x0] <= 0 || c[:x1] >= w - 1 || c[:r0] <= 0 || c[:r1] >= h - 1
            pad = 1.15
          end
          return asp unless c
          @medida_corte = { w: w, h: h, x0: c[:x0], x1: c[:x1] + 1, y0: (de_cima ? c[:r0] : h - 1 - c[:r1]), y1: (de_cima ? c[:r1] + 1 : h - c[:r0]), estavel: false }
          upp = cam_h * pad / h
          y0 = de_cima ? c[:r0] : h - 1 - c[:r1]
          y1 = de_cima ? c[:r1] + 1 : h - c[:r0]
          x0 = c[:x0]; x1 = c[:x1] + 1
          # desenho em unidades do modelo, relativo ao centro atual da câmera
          u0 = (x0 - w / 2.0) * upp; u1 = (x1 - w / 2.0) * upp
          v1 = (h / 2.0 - y0) * upp; v0 = (h / 2.0 - y1) * upp
          lado = [u1 - u0, v1 - v0].max / (1.0 - 2.0 * alvo)
          m = lado * alvo
          fu0 = [u0 - m, -qu - cx].max; fu1 = [u1 + m, qu - cx].min
          fv0 = [v0 - m, -qv - cy].max; fv1 = [v1 + m, qv - cy].min
          return asp if fu1 - fu0 < 1e-6 || fv1 - fv0 < 1e-6
          fw = fu1 - fu0; fh = fv1 - fv0
          du = (fu0 + fu1) / 2.0; dv = (fv0 + fv1) / 2.0
          cur_w = cam_h * asp
          estavel = (fh - cam_h).abs < 0.004 * cam_h && (fw - cur_w).abs < 0.004 * cur_w &&
                    du.abs < 0.004 * cur_w && dv.abs < 0.004 * cam_h
          (@medida_corte[:estavel] = true) if estavel
          break if estavel
          deslocar_camera(view, du, dv, fh, fw / fh)
          cx += du; cy += dv; asp = fw / fh
        end
        asp
      end

      def self.aplicar_camera(view, page)
        view.camera = clonar_camera(page.camera)
      rescue
        (view.camera = page.camera) rescue nil
      end

      def self.limitar(w, h)
        h = 1 if h < 1
        if h > MAX_LADO
          w = (w * MAX_LADO.to_f / h).round
          h = MAX_LADO
        end
        [w, h]
      end

      # Acesso tolerante a rendering_options: opções inexistentes nesta versão do
      # SketchUp são ignoradas em vez de derrubar o export inteiro.
      def self.safe_get(ro, key)
        ro[key]
      rescue
        nil
      end

      def self.safe_set(ro, key, value)
        ro[key] = value
      rescue
        # opção não suportada nesta versão — ignora
      end

      # ── Captura estado atual (para restaurar fielmente) ─────────────────────
      # Também desliga a transição entre cenas: restaurada em restore_settings.

      def self.snapshot_settings(model, view, ro)
        layer_vis = {}
        model.layers.each { |l| layer_vis[l.persistent_id] = l.visible? }

        # Transição animada entre cenas: com ela ligada, o write_image logo após
        # trocar de página captura um frame no meio do movimento.
        po = (model.options['PageOptions'] rescue nil)
        transition = nil
        if po
          transition = { show: (po['ShowTransition'] rescue nil),
                         time: (po['TransitionTime'] rescue nil) }
          (po['ShowTransition'] = false) rescue nil
          (po['TransitionTime'] = 0)     rescue nil
        end

        {
          camera:      clonar_camera(view.camera),
          transition:  transition,
          page:        model.pages.selected_page,
          shadows:     (model.shadow_info['DisplayShadows'] rescue nil),
          sky:         safe_get(ro, 'DisplaySky'),
          ground:      safe_get(ro, 'DisplayGround'),
          background:  safe_get(ro, 'BackgroundColor'),
          render_mode: safe_get(ro, 'RenderMode'),
          texture_on:  safe_get(ro, 'Textures'),
          color_layer: safe_get(ro, 'DisplayColorByLayer'),
          layer_vis:   layer_vis,
        }
      end

      # ── Aplica configurações conforme o modo ────────────────────────────────

      def self.apply_settings(model, ro, mode, style_mode, bg_mode)
        # Fundo (comum aos dois modos)
        safe_set(ro, 'DisplaySky', false)
        safe_set(ro, 'DisplayGround', false)
        case bg_mode
        when 'white'
          safe_set(ro, 'BackgroundColor', Sketchup::Color.new(255, 255, 255))
        when 'transparent'
          # tratado em write_image (transparent: true)
        else # black
          safe_set(ro, 'BackgroundColor', Sketchup::Color.new(0, 0, 0))
        end

        return unless mode == 'render'

        # ── Específico do modo RENDER ──
        (model.shadow_info['DisplayShadows'] = false) rescue nil

        # Oculta tags de anotação (nome contém annotation/texto/cota/tag)
        model.layers.each do |layer|
          n = layer.name.downcase
          if n.include?('annotation') || n.include?('texto') ||
             n.include?('cota') || n.include?('tag')
            layer.visible = false rescue nil
          end
        end

        case style_mode
        when 'flat'
          # Hidden Line: faces sólidas (cor do papel) + arestas, sem textura/sombra.
          safe_set(ro, 'RenderMode', 1)
          safe_set(ro, 'Textures', false)
          safe_set(ro, 'DisplayColorByLayer', false)
        when 'textured'
          # Shaded with Textures: mostra os materiais aplicados.
          safe_set(ro, 'RenderMode', 3)
          safe_set(ro, 'Textures', true)
          safe_set(ro, 'DisplayColorByLayer', false)
        end
      end

      # ── Restaura estado original (só o que foi alterado) ────────────────────

      def self.restore_settings(model, ro, saved)
        (model.shadow_info['DisplayShadows'] = saved[:shadows]) rescue nil unless saved[:shadows].nil?
        safe_set(ro, 'DisplaySky',          saved[:sky])         unless saved[:sky].nil?
        safe_set(ro, 'DisplayGround',       saved[:ground])      unless saved[:ground].nil?
        safe_set(ro, 'BackgroundColor',     saved[:background])  unless saved[:background].nil?
        safe_set(ro, 'RenderMode',          saved[:render_mode]) unless saved[:render_mode].nil?
        safe_set(ro, 'Textures',            saved[:texture_on])  unless saved[:texture_on].nil?
        safe_set(ro, 'DisplayColorByLayer', saved[:color_layer]) unless saved[:color_layer].nil?
        # Estilo IA: devolve cada chave que foi alterada
        (saved[:ia] || {}).each { |k, v| safe_set(ro, k, v) unless v.nil? }

        # Restaura visibilidade de cada tag ao estado original
        model.layers.each do |l|
          v = saved[:layer_vis][l.persistent_id]
          l.visible = v unless v.nil? || l.visible? == v
        end

        if saved[:page]
          model.pages.selected_page = saved[:page]
        else
          # Não havia cena ativa: sai sem nenhuma selecionada, senão o modelo
          # fica parado na última cena exportada.
          (model.pages.selected_page = nil) rescue nil
        end
        (model.active_view.camera = saved[:camera]) rescue nil if saved[:camera]
        if saved[:transition]
          po = (model.options['PageOptions'] rescue nil)
          if po
            (po['ShowTransition'] = saved[:transition][:show]) rescue nil unless saved[:transition][:show].nil?
            (po['TransitionTime'] = saved[:transition][:time]) rescue nil unless saved[:transition][:time].nil?
          end
        end
      end

    end

  end
end
