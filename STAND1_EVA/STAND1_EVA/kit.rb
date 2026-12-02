# encoding: UTF-8
# kit.rb — Kit Canva, etapa 1: reconhece as cenas, agrupa por ambiente e guarda a revisão.
#
# O kit entrega, por ambiente, as imagens (ISO, planta, vistas) e um CSV de texto para o
# "Criar em massa" do Canva. Esta etapa só LÊ as cenas e monta os grupos; exportar é a próxima.
#
# Regras (decididas com o usuário):
#   • TIPO da cena pela câmera, não pelo nome: planta de topo, ISO paralela, vista paralela.
#     Perspectiva = render: fica fora do kit.
#   • AMBIENTE pelo nome da cena, tirando as palavras de tipo (PLANTA, ISO, VISTA...). Nomes
#     que não casam ("PLANTA PALCO ECO" × "PALCO ECOSSISTEMAS") viram grupos separados, com
#     SUGESTÃO de juntar; quem decide é o usuário, na tela de revisão.
#   • A revisão (mover cena, juntar, renomear, ignorar) fica no .skp, presa ao ID estável da
#     cena (sobrevive a renomear a cena).

require 'json'

module STAND1
  module EVA
    module Kit

      ATTR = 'kit'

      # Palavras de tipo que saem do nome da cena para achar o ambiente. Letra isolada (não
      # dentro de outra palavra): "PLANTAÇÃO" não perde "PLANTA".
      NAO_LETRA = '(?<![[:alnum:]])'
      SEM_LETRA = '(?![[:alnum:]])'
      PALAVRAS_TIPO = Regexp.new(
        NAO_LETRA + '(planta(?:\s+baixa)?|iso(?:m[eéÉ]trica)?|vistas?|frontal|lateral|render)' + SEM_LETRA +
        '(?:\s*\d{1,2}' + SEM_LETRA + ')?', Regexp::IGNORECASE
      )

      NOME_TIPO = { planta: 'PLANTA', iso: 'ISO', vista: 'VISTA' }.freeze
      SEM_AMBIENTE = '(sem ambiente)'

      # ── Texto (puro: testável sem o SketchUp) ─────────────────────────────────

      def self.chave(s)
        s.to_s.downcase.unicode_normalize(:nfkd).gsub(/\p{Mn}/, '').gsub(/[^a-z0-9]+/, ' ').strip
      rescue
        s.to_s.downcase.strip
      end

      # "ISO STAND C/ LED" -> "STAND C/ LED";  "01 CREDENCIAMENTO - vista 2" -> "01 CREDENCIAMENTO";
      # "VISTA 01" -> "" (sem ambiente).
      def self.nome_ambiente(nome_cena)
        s = nome_cena.to_s.gsub(PALAVRAS_TIPO, ' ')
        s = s.gsub(/\s+/, ' ').strip
        s = s.gsub(/\A[\s\-_–—:\/]+|[\s\-_–—:\/]+\z/, '').strip
        # Número depois do nome = outra vista da mesma categoria do mesmo ambiente ("ARENA 2").
        sem = s.sub(/\s+\d{1,2}\z/, '').strip
        sem.empty? ? s : sem
      end

      # Tipo do kit a partir do tipo de câmera do EVA (Planta.tipo_camera).
      # → [tipo (:planta|:iso|:vista|nil), inclinada (graus ou nil), motivo-fora (ou nil)]
      def self.tipo_da_camera(info)
        case info[:tipo]
        when :planta       then [:planta, nil, nil]
        when :planta_torta then [:planta, info[:graus], nil]
        when :vista        then [:vista, nil, nil]
        when :vista_torta  then [:vista, info[:graus], nil]
        when :iso          then [:iso, nil, nil]
        when :persp        then [nil, nil, 'render']
        else                    [nil, nil, 'câmera não reconhecida']
        end
      end

      # B é "continuação" de A? "palco eco" × "palco ecossistemas" (último termo é começo do
      # outro) ou "stands ativacoes" × "stands ativacoes ecossistemas" (um é começo do outro).
      def self.parecidos?(chave_a, chave_b)
        return false if chave_a.empty? || chave_b.empty? || chave_a == chave_b
        # número na frente ("01 credenciamento") não distingue o ambiente
        sa = chave_a.sub(/\A\d+\s+/, ''); sb = chave_b.sub(/\A\d+\s+/, '')
        return false if sa.empty? || sb.empty?
        return true if sa == sb
        a = sa.split; b = sb.split
        curto, longo = a.size <= b.size ? [a, b] : [b, a]
        return false if curto.size == longo.size && curto.size == 1 && curto[0].size < 3
        return false unless curto[0...-1] == longo[0...(curto.size - 1)]
        ultimo = curto.last; alvo = longo[curto.size - 1]
        ultimo.size >= 3 && alvo.start_with?(ultimo)
      end

      # ── Leitura das cenas ─────────────────────────────────────────────────────

      # [{ sid:, nome:, tipo:, inclinada:, fora: }] na ordem das cenas do SketchUp.
      def self.cenas(model)
        model.pages.map do |pg|
          info = (Planta.tipo_camera(pg.camera) rescue { tipo: nil })
          tipo, incl, fora = tipo_da_camera(info)
          fora ||= 'a cena não guarda a câmera' unless (pg.use_camera? rescue true)
          { sid: EVA.scene_sid(pg), nome: pg.name.to_s, tipo: tipo, inclinada: incl, fora: fora }
        end
      end

      # ── Estado da revisão (no .skp) ───────────────────────────────────────────
      #   { 'v' => 1, 'map' => { sid => "NOME DO AMBIENTE" }, 'ignorar' => [sid, ...] }

      def self.estado_vazio
        { 'v' => 1, 'map' => {}, 'ignorar' => [] }
      end

      def self.carregar(model)
        raw = (EVA.read_project_text(model, ATTR) rescue '')
        est = raw.to_s.empty? ? nil : (JSON.parse(raw) rescue nil)
        return estado_vazio unless est.is_a?(Hash)
        est['map']     = {} unless est['map'].is_a?(Hash)
        est['ignorar'] = [] unless est['ignorar'].is_a?(Array)
        est
      end

      def self.persistir(model, est)
        EVA.write_project_text(model, ATTR, est.to_json)
      end

      # ── Agrupamento (puro: recebe as cenas lidas e o estado) ──────────────────
      #
      # → { ambientes: [{ nome:, cenas: [...], avisos: [...], sugestoes: [nome, ...] }],
      #     fora: [{ sid:, nome:, motivo: }], total: n }
      # Cada cena do grupo: { sid:, nome:, tipo: 'ISO', inclinada:, manual: true/false }.
      def self.agrupar(cenas, est)
        grupos = {}       # chave => { nome:, cenas: [] }
        ordem  = []
        fora   = []
        cenas.each do |c|
          if est['ignorar'].include?(c[:sid])
            fora << { sid: c[:sid], nome: c[:nome], motivo: 'ignorada por você' }
            next
          end
          if c[:fora]
            fora << { sid: c[:sid], nome: c[:nome], motivo: c[:fora] }
            next
          end
          manual = est['map'].key?(c[:sid])
          nome = manual ? est['map'][c[:sid]].to_s.strip : nome_ambiente(c[:nome])
          nome = SEM_AMBIENTE if nome.empty?
          k = chave(nome)
          k = '' if nome == SEM_AMBIENTE
          unless grupos[k]
            grupos[k] = { nome: nome, cenas: [] }
            ordem << k
          end
          grupos[k][:cenas] << { sid: c[:sid], nome: c[:nome], tipo: NOME_TIPO[c[:tipo]], tipo_sym: c[:tipo],
                                 inclinada: c[:inclinada], manual: manual }
        end

        ambientes = ordem.map do |k|
          g = grupos[k]
          { nome: g[:nome], chave: k, cenas: g[:cenas], avisos: avisos_do_grupo(g), sugestoes: [] }
        end
        ambientes.each do |a|
          next if a[:chave].empty?
          ambientes.each do |b|
            next if a.equal?(b) || b[:chave].empty?
            a[:sugestoes] << b[:nome] if parecidos?(a[:chave], b[:chave])
          end
        end
        { ambientes: ambientes, fora: fora, total: cenas.size }
      end

      def self.avisos_do_grupo(g)
        av = []
        tipos = g[:cenas].map { |c| c[:tipo_sym] }
        av << 'sem planta' unless tipos.include?(:planta)
        av << 'sem ISO' unless tipos.include?(:iso)
        av << "#{tipos.count(:iso)} ISOs (saem numeradas)" if tipos.count(:iso) > 1
        av << "#{tipos.count(:planta)} plantas (saem numeradas)" if tipos.count(:planta) > 1
        g[:cenas].each { |c| av << "\"#{c[:nome]}\" inclinada #{c[:inclinada]}°" if c[:inclinada] }
        av << 'nome de ambiente vazio: escolha um ambiente' if g[:nome] == SEM_AMBIENTE
        av
      end

      # ── Exportação do kit (etapa 2): pasta por ambiente, arquivo por tipo ─────────

      def self.pasta_segura(nome)
        n = nome.to_s.gsub(/[\\\/:\*\?"<>\|]/, '_').strip.sub(/[. ]+\z/, '')
        n.empty? ? '_' : n
      end

      # { destinos: { 'nome da cena' => 'AMBIENTE/ISO 01' }, scenes: [...], avisos: [...], arquivos: [...] }
      # ISO e PLANTA saem sem número quando há uma só no ambiente; várias (ou VISTA) saem numeradas.
      def self.plano_exportacao(res)
        destinos = {}; arquivos = []; avisos = []
        res[:ambientes].each do |a|
          if a[:chave].to_s.empty?
            avisos << "Cenas sem ambiente ficaram de fora (#{a[:cenas].size}): escolha um ambiente para elas."
            next
          end
          pasta = pasta_segura(a[:nome])
          %i[iso planta vista].each do |t|
            cs = a[:cenas].select { |c| c[:tipo_sym] == t }
            rot = NOME_TIPO[t].to_s.upcase
            cs.each_with_index do |c, i|
              base = (cs.size > 1 || t == :vista) ? format('%s %02d', rot, i + 1) : rot
              destinos[c[:nome]] = "#{pasta}/#{base}"
              arquivos << { ambiente: a[:nome], pasta: pasta, arquivo: "#{base}.png", cena: c[:nome], tipo: t.to_s }
            end
          end
        end
        { destinos: destinos, scenes: destinos.keys, avisos: avisos, arquivos: arquivos }
      end

      def self.escolher_pasta(dlg)
        model = Sketchup.active_model
        atual = STAND1::EVA.read_project_text(model, 'kit_pasta').to_s
        ini = File.directory?(atual) ? atual : (STAND1::EVA.ultima_pasta('kit') rescue '')
        dir = UI.select_directory(title: 'Pasta do kit (uma subpasta por ambiente)', directory: ini.to_s)
        return unless dir && File.directory?(dir)
        STAND1::EVA.write_project_text(model, 'kit_pasta', dir)
        dlg.execute_script("window.kitPasta(#{dir.tr('\\', '/').to_json})") if dlg
      end

      def self.enviar_pasta(dlg)
        atual = STAND1::EVA.read_project_text(Sketchup.active_model, 'kit_pasta').to_s
        dlg.execute_script("window.kitPasta(#{(File.directory?(atual) ? atual.tr('\\', '/') : '').to_json})") if dlg
      end

      # DXF não entra no kit: é um arquivo de vetor à parte, para a construção das peças.
      # Monta a config do Exporter para o kit inteiro (ou só os ambientes pedidos).
      def self.config_exportacao(msg)
        model = Sketchup.active_model
        cfg = parse(msg)
        res = agrupar(cenas(model), carregar(model))
        if cfg['ambientes'].is_a?(Array) && !cfg['ambientes'].empty?
          quer = cfg['ambientes'].map { |x| x.to_s }
          res[:ambientes] = res[:ambientes].select { |a| quer.include?(a[:chave]) }
        end
        plano = plano_exportacao(res)
        larg = [[cfg['largura'].to_i, 1280].max, 8192].min
        larg = 3840 if cfg['largura'].to_i <= 0
        pasta = cfg['pasta'].to_s
        pasta = STAND1::EVA.read_project_text(model, 'kit_pasta').to_s if pasta.empty?
        { mode: 'presentation', scenes: plano[:scenes], destinos: plano[:destinos], folder: pasta,
          resolution: { width: larg, height: (larg * 9 / 16) }, background: 'white',
          planta: Planta.cfg_projeto(model).merge('dxf' => false), corte: true, cotas_iso: cfg['cotas'] != false, cotas_planta: cfg['cotas_planta'] != false, cotas_niveis: cfg['cotas_niveis'] == true,
          ia: false, avisos_kit: plano[:avisos], arquivos: plano[:arquivos] }
      end

      # ── Ações da tela de revisão ──────────────────────────────────────────────

      def self.enviar(dlg, foco = nil)
        model = Sketchup.active_model
        est = carregar(model)
        res = agrupar(cenas(model), est)
        res[:projeto] = (model.title.to_s.empty? ? 'Sem título' : model.title.to_s)
        res[:versao]  = ((Sketchup.extensions['EVA Stand1'].version.to_s) rescue '')
        res[:foco]    = foco if foco && !foco.empty?          # ambiente que a tela deve selecionar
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

      # Move uma cena para um ambiente (nome); nome vazio = volta ao automático.
      def self.mover(msg, dlg)
        model = Sketchup.active_model
        cfg = parse(msg)
        est = carregar(model)
        sid = cfg['sid'].to_s
        return enviar(dlg) if sid.empty?
        nome = cfg['amb'].to_s.strip
        if nome.empty?
          est['map'].delete(sid)            # volta ao automático
        else
          est['map'][sid] = nome
        end
        persistir(model, est)
        enviar(dlg, chave(nome))
      end

      # Junta todas as cenas do ambiente `de` no ambiente `para`.
      def self.juntar(msg, dlg)
        model = Sketchup.active_model
        cfg = parse(msg)
        est = carregar(model)
        res = agrupar(cenas(model), est)
        de   = res[:ambientes].find { |a| a[:chave] == chave(cfg['de']) && !a[:chave].empty? }
        para = cfg['para'].to_s.strip
        return enviar(dlg) unless de && !para.empty?
        de[:cenas].each { |c| est['map'][c[:sid]] = para }
        persistir(model, est)
        enviar(dlg, chave(para))
      end

      # Renomeia um ambiente inteiro.
      def self.renomear(msg, dlg)
        model = Sketchup.active_model
        cfg = parse(msg)
        est = carregar(model)
        res = agrupar(cenas(model), est)
        amb = res[:ambientes].find { |a| a[:chave] == chave(cfg['de']) }
        novo = cfg['para'].to_s.strip
        return enviar(dlg) unless amb && !novo.empty?
        amb[:cenas].each { |c| est['map'][c[:sid]] = novo }
        persistir(model, est)
        enviar(dlg, chave(novo))
      end

      # Tira a cena do kit (ou devolve).
      def self.ignorar(msg, dlg)
        model = Sketchup.active_model
        cfg = parse(msg)
        est = carregar(model)
        sid = cfg['sid'].to_s
        return enviar(dlg) if sid.empty?
        if cfg['ignorar'] == false
          est['ignorar'].delete(sid)
        else
          est['ignorar'] << sid unless est['ignorar'].include?(sid)
        end
        persistir(model, est)
        enviar(dlg)
      end

      # Descarta as correções e volta ao agrupamento automático.
      def self.refazer(dlg)
        model = Sketchup.active_model
        persistir(model, estado_vazio)
        enviar(dlg)
      end

    end
  end
end
