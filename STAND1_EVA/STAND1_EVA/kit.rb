# encoding: UTF-8
# kit.rb — ambientes do kit e exportação em pastas.
#
# Regras (decididas com o usuário):
#   • O AMBIENTE é criado à mão: o usuário dá o nome e escolhe as cenas de cada um. Nada é
#     agrupado sozinho; cena que não está em nenhum ambiente simplesmente não vai para o kit.
#     (Há um atalho opcional, "Sugerir pelos nomes", que só cria ambientes para cenas soltas.)
#   • O TIPO da cena vem do NOME (PLANTA, ISO, VISTA, RENDER); só sem essas palavras a câmera
#     decide (topo = planta, isométrica = ISO, vista reta = vista, perspectiva = render).
#   • Os ambientes ficam no .skp, presos ao ID estável da cena (sobrevivem a renomear a cena).

require 'json'

module STAND1
  module EVA
    module Kit

      ATTR = 'kit'

      NAO_LETRA = '(?<![[:alnum:]])'
      SEM_LETRA = '(?![[:alnum:]])'
      # Palavras de tipo que saem do nome para sugerir o ambiente ("Sugerir pelos nomes").
      PALAVRAS_TIPO = Regexp.new(
        NAO_LETRA + '(planta(?:\s+baixa)?|iso(?:m[eéÉ]trica)?|vistas?|frontal|lateral|render)' + SEM_LETRA +
        '(?:\s*\d{1,2}' + SEM_LETRA + ')?', Regexp::IGNORECASE
      )
      # Tipo pelo nome: a primeira dessas palavras que aparecer.
      TIPO_NOME = [
        [:planta, Regexp.new(NAO_LETRA + 'planta' + SEM_LETRA, Regexp::IGNORECASE)],
        [:iso,    Regexp.new(NAO_LETRA + 'iso(?:m[eéÉ]trica)?' + SEM_LETRA, Regexp::IGNORECASE)],
        [:vista,  Regexp.new(NAO_LETRA + 'vistas?' + SEM_LETRA, Regexp::IGNORECASE)],
        [:render, Regexp.new(NAO_LETRA + 'render' + SEM_LETRA, Regexp::IGNORECASE)]
      ].freeze

      NOME_TIPO  = { planta: 'PLANTA', iso: 'ISO', vista: 'VISTA', render: 'RENDER' }.freeze
      ORDEM_TIPO = %i[iso planta vista render].freeze

      # ── Texto (puro: testável sem o SketchUp) ─────────────────────────────────

      def self.chave(s)
        s.to_s.downcase.unicode_normalize(:nfkd).gsub(/\p{Mn}/, '').gsub(/[^a-z0-9]+/, ' ').strip
      rescue
        s.to_s.downcase.strip
      end

      # Sugestão de ambiente a partir do nome: "PLANTA ARENA 2" -> "ARENA"; "VISTA 01" -> "".
      def self.nome_ambiente(nome_cena)
        s = nome_cena.to_s.gsub(PALAVRAS_TIPO, ' ')
        s = s.gsub(/\s+/, ' ').strip
        s = s.gsub(/\A[\s\-_–—:\/]+|[\s\-_–—:\/]+\z/, '').strip
        sem = s.sub(/\s+\d{1,2}\z/, '').strip      # número depois do nome = outra vista do mesmo ambiente
        sem.empty? ? s : sem
      end

      def self.tipo_do_nome(nome)
        pos = TIPO_NOME.map { |t, re| (m = re.match(nome.to_s)) ? [m.begin(0), t] : nil }.compact
        pos.empty? ? nil : pos.min_by(&:first)[1]
      end

      # Câmera (Planta.tipo_camera) -> [tipo, inclinação em graus ou nil]
      def self.tipo_da_camera(info)
        case info[:tipo]
        when :planta       then [:planta, nil]
        when :planta_torta then [:planta, info[:graus]]
        when :vista        then [:vista, nil]
        when :vista_torta  then [:vista, info[:graus]]
        when :iso          then [:iso, nil]
        when :persp        then [:render, nil]
        else                    [nil, nil]
        end
      end

      # Cena lida -> hash para a tela. O nome manda no tipo; a inclinação só vale se a câmera
      # for do mesmo tipo (uma "PLANTA" em perspectiva não é "inclinada", é outra coisa).
      def self.descrever(sid, nome, info, usa_camera = true)
        tcam, incl = tipo_da_camera(info || {})
        tnome = tipo_do_nome(nome)
        tipo = tnome || tcam || :render
        { sid: sid, nome: nome.to_s, tipo: NOME_TIPO[tipo], tipo_sym: tipo,
          camera: (info || {})[:tipo], inclinada: (tcam == tipo ? incl : nil),
          sem_camera: !usa_camera, pelo_nome: !tnome.nil? }
      end

      # ── Leitura das cenas ─────────────────────────────────────────────────────

      def self.cenas(model)
        model.pages.map do |pg|
          info = (Planta.tipo_camera(pg.camera) rescue { tipo: nil })
          descrever(EVA.scene_sid(pg), pg.name.to_s, info, (pg.use_camera? rescue true))
        end
      end

      # ── Estado (no .skp) ──────────────────────────────────────────────────────
      #   { 'v' => 2, 'seq' => n, 'ambientes' => [{ 'id' => 'a1', 'nome' => 'ARENA', 'cenas' => [sid, ...] }] }

      def self.estado_vazio
        { 'v' => 2, 'seq' => 0, 'ambientes' => [] }
      end

      def self.normalizar(est)
        return estado_vazio unless est.is_a?(Hash) && est['v'] == 2 && est['ambientes'].is_a?(Array)
        vistos = {}
        ambs = est['ambientes'].select { |a| a.is_a?(Hash) && !a['id'].to_s.empty? }.map do |a|
          cs = (a['cenas'].is_a?(Array) ? a['cenas'] : []).map(&:to_s).reject { |s| s.empty? || vistos[s] }
          cs.each { |s| vistos[s] = true }                       # uma cena fica num ambiente só
          # pasta: o conjunto sai numa subpasta (padrão) ou solto na pasta do kit, com o nome na frente.
          # det: detalhamento = ISO e planta cotadas (padrão ligado).
          { 'id' => a['id'].to_s, 'nome' => a['nome'].to_s.strip, 'cenas' => cs,
            'pasta' => a['pasta'] != false, 'det' => a['det'] != false }
        end
        { 'v' => 2, 'seq' => est['seq'].to_i, 'ambientes' => ambs }
      end

      def self.carregar(model)
        raw = (EVA.read_project_text(model, ATTR) rescue '')
        normalizar(raw.to_s.empty? ? nil : (JSON.parse(raw) rescue nil))
      end

      def self.persistir(model, est)
        EVA.write_project_text(model, ATTR, est.to_json)
      end

      # ── Montagem para a tela (puro) ───────────────────────────────────────────
      #
      # → { ambientes: [{ chave: id, nome:, cenas: [...], avisos: [...] }],
      #     cenas: [todas, com amb: id ou nil], soltas: n, total: n }
      # As cenas de cada ambiente seguem a ordem das cenas do SketchUp (é a numeração dos arquivos).
      def self.montar(cenas, est)
        por_sid = {}
        cenas.each { |c| por_sid[c[:sid]] = c }
        dono = {}
        ambientes = est['ambientes'].map do |a|
          sids = a['cenas'].select { |s| por_sid.key?(s) }         # cena apagada do modelo some
          sids.each { |s| dono[s] = a['id'] }
          cs = cenas.select { |c| sids.include?(c[:sid]) }
          { chave: a['id'], nome: a['nome'], cenas: cs, avisos: avisos_do_ambiente(cs),
            pasta: a['pasta'] != false, det: a['det'] != false }
        end
        todas = cenas.map { |c| c.merge(amb: dono[c[:sid]]) }
        { ambientes: ambientes, cenas: todas, soltas: todas.count { |c| c[:amb].nil? }, total: cenas.size }
      end

      def self.avisos_do_ambiente(cs)
        return ['vazio'] if cs.empty?
        av = []
        tipos = cs.map { |c| c[:tipo_sym] }
        av << 'sem planta' unless tipos.include?(:planta)
        av << 'sem ISO' unless tipos.include?(:iso)
        cs.each do |c|
          av << "\"#{c[:nome]}\" inclinada #{c[:inclinada]}°" if c[:inclinada]
          av << "\"#{c[:nome]}\" não guarda a câmera" if c[:sem_camera]
        end
        av
      end

      # ── Exportação: pasta por ambiente, arquivo por tipo ───────────────────────

      def self.pasta_segura(nome)
        n = nome.to_s.gsub(/[\\\/:\*\?"<>\|]/, '_').strip.sub(/[. ]+\z/, '')
        n.empty? ? '_' : n
      end

      # ISO e PLANTA saem sem número quando há uma só no ambiente; várias (e VISTA/RENDER) numeradas.
      def self.plano_exportacao(res)
        destinos = {}; arquivos = []; avisos = []; sem_cotas = []
        res[:ambientes].each do |a|
          if a[:cenas].empty?
            avisos << "#{a[:nome]}: conjunto sem cenas (nada exportado)."
            next
          end
          pasta = pasta_segura(a[:nome])
          sub = a[:pasta] != false
          a[:cenas].each { |c| sem_cotas << c[:nome] } if a[:det] == false
          ORDEM_TIPO.each do |t|
            cs = a[:cenas].select { |c| c[:tipo_sym] == t }
            rot = NOME_TIPO[t]
            cs.each_with_index do |c, i|
              base = (cs.size > 1 || t == :vista || t == :render) ? format('%s %02d', rot, i + 1) : rot
              base = "#{pasta} - #{base}" unless sub
              destinos[c[:nome]] = sub ? "#{pasta}/#{base}" : base
              arquivos << { ambiente: a[:nome], pasta: (sub ? pasta : ''), arquivo: "#{base}.png", cena: c[:nome], sid: c[:sid], tipo: t.to_s }
            end
          end
        end
        { destinos: destinos, scenes: destinos.keys, avisos: avisos, arquivos: arquivos, sem_cotas: sem_cotas }
      end

      def self.escolher_pasta(dlg)
        model = Sketchup.active_model
        atual = STAND1::EVA.read_project_text(model, 'kit_pasta').to_s
        ini = File.directory?(atual) ? atual : (STAND1::EVA.ultima_pasta('kit') rescue '')
        dir = UI.select_directory(title: 'Pasta do kit (uma subpasta por conjunto)', directory: ini.to_s)
        return unless dir && File.directory?(dir)
        STAND1::EVA.write_project_text(model, 'kit_pasta', dir)
        dlg.execute_script("window.kitPasta(#{dir.tr('\\', '/').to_json})") if dlg
      end

      def self.enviar_pasta(dlg)
        atual = STAND1::EVA.read_project_text(Sketchup.active_model, 'kit_pasta').to_s
        dlg.execute_script("window.kitPasta(#{(File.directory?(atual) ? atual.tr('\\', '/') : '').to_json})") if dlg
      end

      # DXF não entra no kit: é um arquivo de vetor à parte, para a construção das peças.
      # Config do Exporter para o kit inteiro (ou só os ambientes pedidos, pelos ids).
      def self.config_exportacao(msg)
        model = Sketchup.active_model
        cfg = parse(msg)
        res = montar(cenas(model), carregar(model))
        if cfg['ambientes'].is_a?(Array) && !cfg['ambientes'].empty?
          quer = cfg['ambientes'].map(&:to_s)
          res[:ambientes] = res[:ambientes].select { |a| quer.include?(a[:chave]) }
        end
        plano = plano_exportacao(res)
        larg = [[cfg['largura'].to_i, 1280].max, 8192].min
        larg = 3840 if cfg['largura'].to_i <= 0
        pasta = cfg['pasta'].to_s
        pasta = STAND1::EVA.read_project_text(model, 'kit_pasta').to_s if pasta.empty?
        # Predefinição (fundo, corte automático, estilo do print): vem da tela; sem ela, os padrões do kit.
        fundo = %w[white black transparent].include?(cfg['fundo'].to_s) ? cfg['fundo'].to_s : 'white'
        pct = cfg['corte_pct'].to_f
        { mode: 'presentation', scenes: plano[:scenes], destinos: plano[:destinos], folder: pasta,
          resolution: { width: larg, height: (larg * 9 / 16) }, background: fundo,
          planta: Planta.cfg_projeto(model).merge('dxf' => false), corte: cfg['corte'] != false,
          corte_pct: (pct > 0 || cfg.key?('corte_pct') ? pct : nil),
          cotas_iso: cfg['cotas'] != false, cotas_planta: cfg['cotas_planta'] != false, cotas_niveis: cfg['cotas_niveis'] != false,
          sem_cotas: plano[:sem_cotas],
          ia: cfg['ia'] == true, linhas: (cfg['linhas'] == 'sem' ? 'sem' : 'finas'),
          avisos_kit: plano[:avisos], arquivos: plano[:arquivos] }.reject { |_, v| v.nil? }
      end

      # ── Ações (puras sobre o estado: testáveis sem o SketchUp) ─────────────────

      def self.achar(est, id)
        est['ambientes'].find { |a| a['id'] == id.to_s }
      end

      # Cria o ambiente (ou devolve o que já tem esse nome). → id
      def self.criar!(est, nome)
        nome = nome.to_s.strip
        return nil if nome.empty?
        igual = est['ambientes'].find { |a| chave(a['nome']) == chave(nome) }
        return igual['id'] if igual
        est['seq'] += 1
        id = "a#{est['seq']}"
        est['ambientes'] << { 'id' => id, 'nome' => nome, 'cenas' => [] }
        id
      end

      def self.renomear!(est, id, nome)
        a = achar(est, id); nome = nome.to_s.strip
        return false unless a && !nome.empty?
        a['nome'] = nome
        true
      end

      def self.excluir!(est, id)
        n = est['ambientes'].size
        est['ambientes'].reject! { |a| a['id'] == id.to_s }
        est['ambientes'].size < n
      end

      # Põe as cenas no ambiente; se estavam em outro, saem de lá.
      def self.adicionar!(est, id, sids)
        a = achar(est, id)
        return 0 unless a
        sids = Array(sids).map(&:to_s).reject(&:empty?).uniq
        est['ambientes'].each { |o| o['cenas'] -= sids unless o.equal?(a) }
        novos = sids - a['cenas']
        a['cenas'].concat(novos)
        novos.size
      end

      # Liga/desliga a subpasta e o detalhamento (ISO e planta cotadas) de um conjunto.
      def self.opcoes!(est, id, o)
        a = achar(est, id)
        return false unless a
        a['pasta'] = o['pasta'] != false if o.key?('pasta')
        a['det'] = o['det'] != false if o.key?('det')
        true
      end

      def self.remover!(est, id, sids)
        a = achar(est, id)
        return 0 unless a
        antes = a['cenas'].size
        a['cenas'] -= Array(sids).map(&:to_s)
        antes - a['cenas'].size
      end

      # Atalho opcional: cria ambientes, pelo nome, só para as cenas que ainda não têm ambiente.
      # Renders e cenas cujo nome não dá ambiente ficam soltas. → quantas cenas entraram
      def self.sugerir!(est, cenas)
        dono = {}
        est['ambientes'].each { |a| a['cenas'].each { |s| dono[s] = true } }
        n = 0
        cenas.each do |c|
          next if dono[c[:sid]] || c[:tipo_sym] == :render
          nome = nome_ambiente(c[:nome])
          next if nome.empty?
          id = criar!(est, nome)
          n += adicionar!(est, id, [c[:sid]])
        end
        n
      end

      # ── Ponte com a tela ──────────────────────────────────────────────────────

      def self.enviar(dlg, foco = nil, aviso = nil)
        model = Sketchup.active_model
        res = montar(cenas(model), carregar(model))
        res[:projeto] = (model.title.to_s.empty? ? 'Sem título' : model.title.to_s)
        res[:versao]  = ((Sketchup.extensions['EVA Stand1'].version.to_s) rescue '')
        res[:foco]    = foco if foco && !foco.to_s.empty?          # ambiente que a tela deve abrir
        res[:aviso]   = aviso if aviso
        dlg.execute_script("window.kitEstado(#{res.to_json})") if dlg
        res
      rescue => e
        dlg.execute_script("window.kitErro(#{e.message.to_json})") rescue nil if dlg
        nil
      end

      def self.parse(msg)
        h = (JSON.parse(msg.to_s) rescue nil)
        h.is_a?(Hash) ? h : {}
      end

      # Lê o estado, aplica a ação e devolve a tela atualizada.
      def self.acao(msg, dlg)
        model = Sketchup.active_model
        cfg = parse(msg)
        est = carregar(model)
        foco = nil; aviso = nil
        case cfg['acao']
        when 'criar'    then foco = criar!(est, cfg['nome'])
        when 'renomear' then renomear!(est, cfg['id'], cfg['nome']); foco = cfg['id']
        when 'excluir'  then excluir!(est, cfg['id'])
        when 'adicionar'
          n = adicionar!(est, cfg['id'], cfg['sids']); foco = cfg['id']
          aviso = n.zero? ? nil : "#{n} #{n == 1 ? 'cena adicionada' : 'cenas adicionadas'}"
        when 'remover'  then remover!(est, cfg['id'], cfg['sids']); foco = cfg['id']
        when 'opcoes'   then opcoes!(est, cfg['id'], cfg)
        when 'sugerir'
          n = sugerir!(est, cenas(model))
          aviso = n.zero? ? 'Nenhuma cena solta com nome de conjunto.' : "#{n} cenas distribuídas pelos nomes"
        end
        persistir(model, est)
        enviar(dlg, foco, aviso)
      rescue => e
        dlg.execute_script("window.kitErro(#{e.message.to_json})") rescue nil if dlg
      end

    end
  end
end
