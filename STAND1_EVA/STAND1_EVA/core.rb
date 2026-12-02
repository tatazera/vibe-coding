# encoding: UTF-8
# core.rb — EVA Stand1: núcleo principal

require 'sketchup'
require 'json'
require 'tmpdir'
require 'fileutils'

require_relative 'dictionary'
require_relative 'exporter'
require_relative 'prompt_builder'
require_relative 'autoupdate'
require_relative 'mapa_artes'
require_relative 'planta'
require_relative 'cotas_iso'
require_relative 'kit'

module STAND1
  module EVA

    DIALOG_HTML  = File.join(File.dirname(__FILE__), 'html', 'dialog.html')   # interface clássica
    UI2_HTML     = File.join(File.dirname(__FILE__), 'html', 'ui2.html')      # interface nova (padrão)
    SETTINGS_KEY = 'STAND1_EVA'

    def self.open_dialog
      unless Sketchup.active_model
        UI.messagebox('Nenhum modelo aberto no SketchUp.')
        return
      end

      # Instância única: se já está aberto, traz para frente.
      if @dialog && @dialog.visible?
        @dialog.bring_to_front
        return
      end

      novo = ui_nova?
      @dialog = UI::HtmlDialog.new(
        dialog_title:    'EVA Stand1',
        scrollable:      false,
        resizable:       true,
        width:           novo ? 1040 : 820,
        height:          novo ? 740 : 620,
        min_width:       novo ? 560 : 600,
        min_height:      novo ? 480 : 400,
        style:           UI::HtmlDialog::STYLE_DIALOG
      )

      @dialog.set_file(novo ? UI2_HTML : DIALOG_HTML)
      @dialog.add_action_callback('get_scenes')     { |_, _|   send_scenes      }
      @dialog.add_action_callback('choose_folder')  { |_, tgt| choose_folder(tgt) }
      @dialog.add_action_callback('export_scenes')  { |_, msg| handle_export(msg) }
      @dialog.add_action_callback('get_materials')  { |_, msg| send_materials(msg) }
      @dialog.add_action_callback('build_prompts')  { |_, msg| handle_build(msg) }
      @dialog.add_action_callback('check_update')   { |_, _|   AutoUpdate.check(@dialog, true) }
      @dialog.add_action_callback('install_update') { |_, url| AutoUpdate.install(url, @dialog) }
      @dialog.add_action_callback('get_settings')    { |_, _|   send_settings        }
      @dialog.add_action_callback('save_settings')  { |_, msg| save_settings(msg)   }
      @dialog.add_action_callback('choose_logo_file') { |_, _|   choose_logo_file            }
      @dialog.add_action_callback('remove_bg')        { |_, msg| handle_remove_bg(msg)       }
      @dialog.add_action_callback('save_logo_png')    { |_, msg| save_logo_png(msg)         }
      @dialog.add_action_callback('load_logo_data')   { |_, msg| load_logo_data(msg)        }
      @dialog.add_action_callback('pick_color')       { |_, _|   start_color_pick           }
      @dialog.add_action_callback('tint_logo')        { |_, msg| handle_tint_logo(msg)       }
      @dialog.add_action_callback('save_api_key')     { |_, key| save_api_key(key)           }
      @dialog.add_action_callback('open_url')         { |_, url| UI.openURL(url)             }
      @dialog.add_action_callback('save_scene_subs')      { |_, msg| save_scene_subs(msg)      }
      @dialog.add_action_callback('export_prompts_txt')   { |_, msg| export_prompts_txt(msg)   }
      @dialog.add_action_callback('mapa_ativo')          { |_, v|   MapaArtes.aba_ativa(v) }
      @dialog.add_action_callback('mapa_estado')         { |_, msg| MapaArtes.estado_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_junto')          { |_, v|   MapaArtes.junto_from_dialog(v, @dialog) }
      @dialog.add_action_callback('mapa_salvar')         { |_, msg| MapaArtes.salvar_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_add')            { |_, msg| MapaArtes.add_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_trocar')         { |_, msg| MapaArtes.trocar_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_restaurar')      { |_, msg| MapaArtes.restaurar_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_atualizar')      { |_, _|   MapaArtes.atualizar_from_dialog(@dialog) }
      @dialog.add_action_callback('mapa_emitir')         { |_, _|   MapaArtes.emitir_from_dialog(@dialog) }
      @dialog.add_action_callback('mapa_gerar')          { |_, msg| MapaArtes.gerar_from_dialog(msg, @dialog) }
      @dialog.add_action_callback('mapa_cancelar')       { |_, _|   MapaArtes.cancelar(@dialog) }
      @dialog.add_action_callback('kit_estado')          { |_, _|   Kit.enviar(@dialog) }
      @dialog.add_action_callback('kit_mover')           { |_, msg| Kit.mover(msg, @dialog) }
      @dialog.add_action_callback('kit_juntar')          { |_, msg| Kit.juntar(msg, @dialog) }
      @dialog.add_action_callback('kit_renomear')        { |_, msg| Kit.renomear(msg, @dialog) }
      @dialog.add_action_callback('kit_ignorar')         { |_, msg| Kit.ignorar(msg, @dialog) }
      @dialog.add_action_callback('kit_refazer')         { |_, _|   Kit.refazer(@dialog) }
      @dialog.add_action_callback('kit_pasta_escolher')  { |_, _|   Kit.escolher_pasta(@dialog) }
      @dialog.add_action_callback('kit_pasta')           { |_, _|   Kit.enviar_pasta(@dialog) }
      @dialog.add_action_callback('kit_exportar')        { |_, msg| exportar_kit(msg) }
      @dialog.add_action_callback('ux_get')              { |_, _|   enviar_ux }
      @dialog.add_action_callback('ux_set')              { |_, msg| salvar_ux(msg) }
      @dialog.add_action_callback('ui_trocar')           { |_, msg| trocar_ui(msg) }
      @dialog.add_action_callback('ir_para_cena')        { |_, sid| ir_para_cena(sid) }
      @dialog.add_action_callback('planta_get_cfg')      { |_, _|   planta_enviar_cfg }
      @dialog.add_action_callback('planta_save_cfg')     { |_, msg| planta_salvar_cfg(msg) }
      @dialog.add_action_callback('planta_tomada')       { |_, _|   Planta.ativar_tomada(@dialog) }
      @dialog.add_action_callback('planta_preview')      { |_, msg| planta_preview(msg) }
      @dialog.add_action_callback('planta_limpar')       { |_, _|   planta_limpar }
      @dialog.add_action_callback('planta_ignorar')      { |_, _|   planta_ignorar }
      @dialog.add_action_callback('planta_tecla')        { |_, k|   Planta.tecla_tomada(k) }
      @dialog.set_on_closed { MapaArtes.dialogo_fechado }
      @dialog.show
      MapaArtes.dialogo_aberto(@dialog)

      # Checagem silenciosa de atualização ao abrir (não bloqueia a UI).
      UI.start_timer(2.0, false) { AutoUpdate.check(@dialog, false) } rescue nil
    end

    # ── Interface: nova (padrão) ou clássica; tema e dicas da interface nova ──────
    # Fica em settings.json, na chave 'ux', separada das preferências da interface clássica.
    UX_PADRAO = { 'ui' => 'novo', 'tema' => 'dark', 'dicas' => true }.freeze

    def self.ux_cfg
      u = read_settings_obj['ux']
      UX_PADRAO.merge(u.is_a?(Hash) ? u.select { |k, _| UX_PADRAO.key?(k) } : {})
    end

    def self.ui_nova?
      ux_cfg['ui'] != 'classica'
    end

    def self.enviar_ux
      @dialog.execute_script("window.uxConfig(#{ux_cfg.to_json})") if @dialog
    end

    def self.salvar_ux(msg)
      novo = (JSON.parse(msg.to_s) rescue nil)
      return unless novo.is_a?(Hash)
      obj = read_settings_obj
      obj['ux'] = ux_cfg.merge(novo.select { |k, _| UX_PADRAO.key?(k) })
      File.open(settings_file, 'w:UTF-8') { |f| f.write(obj.to_json) } rescue nil
    end

    # Troca de interface: grava a escolha, fecha e reabre. `aba` (da interface clássica) leva
    # direto à área que a interface nova ainda não migrou.
    def self.trocar_ui(msg)
      cfg  = (JSON.parse(msg.to_s) rescue {})
      modo = cfg['modo'] == 'classica' ? 'classica' : 'novo'
      aba  = cfg['aba'].to_s
      salvar_ux({ 'ui' => modo }.to_json)
      @dialog.close if @dialog
      UI.start_timer(0.3, false) do
        if modo == 'classica' && !aba.empty?
          mostrar_aba(aba)
        else
          open_dialog
        end
      end
    end

    # Ativa a cena no SketchUp (duplo clique na lista da interface nova).
    def self.ir_para_cena(sid)
      model = Sketchup.active_model
      pg = model.pages.find { |p| scene_sid(p) == sid.to_s }
      model.pages.selected_page = pg if pg
    rescue
      nil
    end

    # Abre (ou traz para frente) o diálogo já na aba pedida. Usado pela toolbar.
    def self.mostrar_aba(tab)
      open_dialog
      UI.start_timer(0.7, false) do
        @dialog.execute_script("switchTab('#{tab}')") if @dialog && @dialog.visible?
      end
    end

    # ── Planta (projeções, grid, elétrica, DXF): config POR PROJETO ────────────

    def self.planta_enviar_cfg
      raw = read_project_text(Sketchup.active_model, 'planta_cfg')
      cfg = (raw.to_s.empty? ? {} : (JSON.parse(raw) rescue {}))
      @dialog.execute_script("window.plantaCfg(#{Planta.normalizar_cfg(cfg).to_json})")
    end

    def self.planta_salvar_cfg(msg)
      return if msg.to_s.empty?
      novo = (JSON.parse(msg.to_s) rescue nil)
      return unless novo.is_a?(Hash)
      novo['escSimb'] ||= Planta.cfg_projeto(Sketchup.active_model)['escSimb']
      msg = novo.to_json
      write_project_text(Sketchup.active_model, 'planta_cfg', msg)
      Planta.atualizar_cor(Sketchup.active_model, (JSON.parse(msg.to_s) rescue {}))
    end

    def self.planta_status(txt, ok)
      @dialog.execute_script("window.plantaStatus(#{txt.to_json}, #{(!!ok).to_json})") if @dialog && @dialog.visible?
    end

    def self.planta_preview(msg)
      cfg = JSON.parse(msg.to_s) rescue {}
      r = Planta.aplicar_na_cena(cfg)
      planta_status(r[:msg], r[:ok])
    rescue => e
      planta_status("Falha: #{e.message}", false)
    end

    def self.planta_ignorar
      r = Planta.alternar_ignorar(Sketchup.active_model)
      planta_status(r[:msg], r[:ok])
    end

    def self.planta_limpar
      n = Planta.limpar(Sketchup.active_model)
      planta_status(n > 0 ? 'Planta removida do modelo.' : 'Não havia planta aplicada.', true)
    end

    def self.dialog_aberto
      @dialog if @dialog && @dialog.visible?
    end

    # ── Envia lista de Scenes para o HTML ─────────────────────────────────────

    def self.send_scenes
      model  = Sketchup.active_model
      scenes = model.pages.map { |p| { name: p.name, sid: scene_sid(p) } }
      @dialog.execute_script("window.setScenes(#{scenes.to_json})")
    end

    # ID estável por cena, gravado na própria Page (sobrevive a renomear a cena).
    def self.scene_sid(page)
      sid = (page.get_attribute(SETTINGS_KEY, 'sid', nil) rescue nil)
      if sid.nil? || sid.to_s.empty?
        sid = "s#{Time.now.to_i}#{rand(100000)}"
        page.set_attribute(SETTINGS_KEY, 'sid', sid) rescue nil
      end
      sid.to_s
    end

    # ── Store por cena: { sid => { subs: [{de, para}, ...] } } ──────────────────
    # Gravado no modelo (.skp) + sidecar POR PROJETO (não usa mais registro
    # global — o fallback global vazava dados entre projetos e era sobrescrito
    # pelo último projeto aberto).
    def self.read_scene_store(model)
      raw = (model && model.get_attribute(SETTINGS_KEY, 'scene_store', nil) rescue nil)
      if raw.nil? || raw.to_s.empty?
        f = project_text_file(model, 'scene_store')
        raw = (File.read(f, encoding: 'UTF-8') rescue '') if File.file?(f)
      end
      h = (raw.nil? || raw.to_s.empty?) ? {} : (JSON.parse(raw) rescue {})
      h.is_a?(Hash) ? h : {}
    end

    def self.write_scene_store(model, store)
      json = store.to_json
      model.set_attribute(SETTINGS_KEY, 'scene_store', json) if model
      File.open(project_text_file(model, 'scene_store'), 'w:UTF-8') { |f| f.write(json) } rescue nil
      # Limpa o resíduo global antigo (não é mais usado).
      Sketchup.write_default(SETTINGS_KEY, 'last_scene_store', '') rescue nil
    end

    # Substituições de UMA cena: lista de { 'de', 'para' }.
    # Entradas antigas (campo 'criticals', uma linha = uma frase) viram itens só com
    # 'para', então nada que o usuário já escreveu se perde.
    def self.scene_subs(entry)
      return [] unless entry.is_a?(Hash)
      if entry['subs'].is_a?(Array)
        entry['subs'].select { |s| s.is_a?(Hash) }
                     .map { |s| { 'de' => s['de'].to_s, 'para' => s['para'].to_s } }
      else
        entry['criticals'].to_s.split(/\r?\n/).map(&:strip).reject(&:empty?)
                          .map { |l| { 'de' => '', 'para' => l } }
      end
    end

    # Salva as substituições de UMA cena (por sid). msg = { sid, subs: [{de, para}] }.
    # Grava no .skp + sidecar do projeto (mesmo store das demais coisas por cena).
    def self.save_scene_subs(msg)
      data  = JSON.parse(msg) rescue nil
      return unless data && data['sid'] && data['subs'].is_a?(Array)
      model = Sketchup.active_model
      store = read_scene_store(model)
      entry = store[data['sid']] || {}
      entry['subs'] = data['subs'].select { |s| s.is_a?(Hash) }
                                  .map { |s| { 'de' => s['de'].to_s, 'para' => s['para'].to_s } }
                                  .reject { |s| s['de'].strip.empty? && s['para'].strip.empty? }
      # campos de versões anteriores (já migrados para 'subs' / não existem mais)
      %w[criticals camera prompt].each { |k| entry.delete(k) }
      store[data['sid']] = entry
      write_scene_store(model, store)
    rescue
    end

    # ── Persistência de preferências (entre sessões) ──────────────────────────

    # Pasta de backup fora do plugin (sobrevive a reinstalação do .rbz e a
    # eventuais problemas de gravação no registro do Windows).
    def self.backup_dir
      d = File.join(ENV['APPDATA'] || Dir.home, 'STAND1_EVA')
      Dir.mkdir(d) unless File.directory?(d)
      d
    rescue
      ENV['TEMP'] || Dir.tmpdir
    end

    def self.api_key_backup_file
      File.join(backup_dir, 'rbg_api_key.txt')
    end

    # Chave estável POR PROJETO: hash do caminho do .skp. Modelo nunca salvo
    # usa 'unsaved' (compartilhado entre não-salvos — melhor que perder o texto).
    def self.project_key(model)
      path = (model && model.path.to_s) || ''
      return 'unsaved' if path.strip.empty?
      require 'digest'
      Digest::MD5.hexdigest(path.downcase)
    end

    # ── Sidecar POR PROJETO (%APPDATA%/STAND1_EVA/<campo>_<hash-do-path>.txt) ──
    # Regra de sincronização por projeto: cada campo por-projeto grava no .skp
    # (attr) E no sidecar; leitura tenta o .skp e cai no sidecar. Assim o dado
    # sobrevive mesmo sem salvar o .skp e NUNCA vaza entre projetos.
    def self.project_text_file(model, attr)
      File.join(backup_dir, "#{attr}_#{project_key(model)}.txt")
    end

    def self.read_project_text(model, attr)
      val = (model && model.get_attribute(SETTINGS_KEY, attr, '').to_s rescue '')
      if val.empty?
        f = project_text_file(model, attr)
        val = (File.read(f, encoding: 'UTF-8').to_s rescue '') if File.file?(f)
      end
      val
    end

    def self.write_project_text(model, attr, val)
      return if val.nil?
      if model
        cur = (model.get_attribute(SETTINGS_KEY, attr, '').to_s rescue '')
        # Só grava (e "suja" o .skp) se realmente mudou.
        model.set_attribute(SETTINGS_KEY, attr, val.to_s) if cur != val.to_s
      end
      File.open(project_text_file(model, attr), 'w:UTF-8') { |f| f.write(val.to_s) } rescue nil
    end

    # Preferências gerais (pasta, fundo, resolução...) num arquivo em %APPDATA%.
    # O SketchUp grava no PrivatePreferences.json sem escapar as aspas internas do
    # JSON ("{"pBg":...}"), então o que vinha do registro nunca era lido de volta e a
    # pasta de destino sumia a cada abertura. O registro fica só como origem antiga.
    def self.settings_file
      File.join(backup_dir, 'settings.json')
    end

    def self.read_settings_obj
      if File.file?(settings_file)
        obj = (JSON.parse(File.read(settings_file, encoding: 'UTF-8')) rescue nil)
        return obj if obj.is_a?(Hash)
      end
      raw = (Sketchup.read_default(SETTINGS_KEY, 'settings', '').to_s rescue '')
      return {} if raw.empty?
      obj = (JSON.parse(raw) rescue nil)
      return obj if obj.is_a?(Hash)
      # gravação antiga quebrada: recupera ao menos a pasta
      pasta = raw[/"pFolder"\s*:\s*"([^"]*)"/, 1].to_s
      pasta.empty? ? {} : { 'pFolder' => pasta }
    rescue
      {}
    end

    def self.send_settings
      obj = read_settings_obj
      model = Sketchup.active_model
      # CRITICALs são POR-PROJETO: .skp + sidecar do projeto. Sem fallback
      # global — não vazam entre projetos e não somem sem salvar o .skp.
      obj['criticals'] = read_project_text(model, 'criticals')
      obj['rbgApiKey'] = read_api_key
      # Substituições por cena, chaveadas por sid (já migradas do formato antigo).
      obj['sceneStore'] = read_scene_store(model).each_with_object({}) do |(sid, entry), h|
        h[sid] = { 'subs' => scene_subs(entry) }
      end
      @dialog.execute_script("window.applySettings(#{obj.to_json})")
    end

    def self.save_settings(json)
      return if json.nil? || json.to_s.empty?
      parsed = JSON.parse(json) rescue nil
      return unless parsed
      model = Sketchup.active_model
      # CRITICALs: POR-PROJETO (.skp + sidecar do projeto), sem registro
      # global — não vazam entre projetos e não somem sem salvar o .skp.
      write_project_text(model, 'criticals', parsed.delete('criticals'))
      # Limpa resíduos globais antigos (não são mais usados).
      Sketchup.write_default(SETTINGS_KEY, 'last_criticals', '')   rescue nil
      Sketchup.write_default(SETTINGS_KEY, 'last_description', '') rescue nil
      # API key: NUNCA sobrescreve com vazio aqui (evita apagar a chave numa
      # gravação geral disparada por outro campo). Limpar só pelo onApiKeyInput.
      api_key = parsed.delete('rbgApiKey')
      save_api_key(api_key) unless api_key.nil? || api_key.to_s.strip.empty?
      # Painel aberto antes de as preferências chegarem manda a pasta vazia: não
      # apaga a última pasta boa por isso.
      if parsed['pFolder'].to_s.empty?
        antiga = read_settings_obj['pFolder'].to_s
        parsed['pFolder'] = antiga unless antiga.empty?
      end
      ux_antigo = read_settings_obj['ux']
      parsed['ux'] = ux_antigo if ux_antigo && !parsed.key?('ux')
      File.open(settings_file, 'w:UTF-8') { |f| f.write(parsed.to_json) } rescue nil
    end

    # Grava a API key imediatamente. O ARQUIVO em %APPDATA% é a fonte primária
    # (sobrevive a reinstalação do .rbz e a resets do registro do SketchUp, que
    # era o motivo de a chave "sumir" entre sessões); o registro é só espelho.
    # Desacoplado de save_settings: persiste mesmo se outro campo falhar.
    def self.save_api_key(key)
      k = key.to_s.strip
      begin
        File.open(api_key_backup_file, 'w:UTF-8') { |f| f.write(k) }
      rescue
      end
      (Sketchup.write_default(SETTINGS_KEY, 'rbg_api_key', k) rescue nil)
      # Confirma na UI que a chave ficou gravada (ou que foi limpa).
      if @dialog && @dialog.visible?
        saved = (read_api_key == k)
        @dialog.execute_script("window.apiKeySaved(#{saved.to_json}, #{(!k.empty?).to_json})")
      end
    rescue => e
      # silencioso — não derruba a UI
    end

    # Lê a API key: arquivo primeiro (fonte de verdade), registro como reserva.
    def self.read_api_key
      k = ''
      if File.file?(api_key_backup_file)
        k = (File.read(api_key_backup_file, encoding: 'UTF-8').to_s.strip rescue '')
      end
      if k.empty?
        k = (Sketchup.read_default(SETTINGS_KEY, 'rbg_api_key', '').to_s.strip rescue '')
        # recuperou do registro → materializa no arquivo p/ não perder de novo
        (File.open(api_key_backup_file, 'w:UTF-8') { |f| f.write(k) } rescue nil) unless k.empty?
      end
      k
    rescue
      ''
    end

    # ── Abre diálogo de pasta e retorna path ──────────────────────────────────

    # O seletor de pasta do Windows não lista arquivos — só pastas. O painel de
    # salvar lista o que já está na pasta e deixa clicar num arquivo para
    # substituí-lo.
    #
    # O painel abre com um nome já preenchido (o da primeira cena marcada): com
    # um filtro no lugar do nome, o campo vinha vazio e o Salvar não confirmava
    # numa pasta sem arquivos. Se o caminho devolvido é um arquivo que já existe,
    # o usuário clicou nele para substituir; senão, vale só a pasta.
    def self.choose_folder(msg = 'render')
      data   = (JSON.parse(msg.to_s) rescue nil)
      target = data.is_a?(Hash) ? data['target'].to_s : msg.to_s
      nome   = data.is_a?(Hash) ? data['nome'].to_s : ''
      nome   = nome.gsub(/[\\\/:\*\?"<>\|]/, '_').strip
      nome   = 'export' if nome.empty?

      escolha = UI.savepanel('Pasta de destino — clique num arquivo para substituir ou salve',
                             ultima_pasta(target), "#{nome}.png")
      return unless escolha
      folder = File.directory?(escolha) ? escolha : File.dirname(escolha)
      return unless File.directory?(folder)

      substituir = File.file?(escolha) ? File.basename(escolha) : ''
      tgt = target.empty? ? 'render' : target
      @dialog.execute_script("window.setFolder(#{tgt.to_json}, #{folder.tr('\\', '/').to_json})")
      @dialog.execute_script("window.setReplaceTarget(#{substituir.to_json})")
    end

    # Reabre o painel na última pasta usada, em vez de sempre no mesmo lugar.
    def self.ultima_pasta(_target)
      dir = read_settings_obj['pFolder'].to_s
      File.directory?(dir) ? dir : ''
    rescue
      ''
    end

    # ── Recebe configuração do HTML e dispara export ───────────────────────────

    # Exporta uma cena por vez, devolvendo o controle ao SketchUp entre elas: o
    # diálogo continua respondendo e o status anda junto com os arquivos. Um
    # laço fechado congelaria a interface até a última cena.
    def self.handle_export(msg)
      config = JSON.parse(msg, symbolize_names: true)
      sessao = Exporter.preparar(config)
      unless sessao[:ok]
        @dialog.execute_script("window.exportDone(#{sessao.to_json})")
        return
      end
      exportar_proxima
    rescue => e
      @dialog.execute_script("window.exportDone(#{ { ok: false, error: e.message }.to_json })")
    end

    # Exporta o kit: pasta por ambiente, um arquivo por cena (ver Kit.plano_exportacao).
    def self.exportar_kit(msg)
      cfg = Kit.config_exportacao(msg)
      @dialog.execute_script("window.kitPlano(#{ { arquivos: cfg[:arquivos], avisos: cfg[:avisos_kit] }.to_json })")
      return @dialog.execute_script("window.exportDone(#{ { ok: false, error: 'Nenhuma cena para exportar.' }.to_json })") if cfg[:scenes].empty?
      handle_export(cfg.to_json)
    rescue => e
      @dialog.execute_script("window.exportDone(#{ { ok: false, error: e.message }.to_json })")
    end

    def self.exportar_proxima
      passo = Exporter.passo
      if passo[:fim]
        @dialog.execute_script("window.exportDone(#{Exporter.finalizar.to_json})")
        return
      end
      @dialog.execute_script(
        "window.exportProgress(#{passo[:feito]}, #{passo[:nome].to_json}, #{!!passo[:erro]})"
      )
      # Intervalo curto, mas nunca zero: um timer de 0s não dispara de forma
      # confiável no SketchUp e o export parava na primeira cena.
      UI.start_timer(0.05, false) { exportar_proxima }
    rescue => e
      Exporter.finalizar rescue nil
      @dialog.execute_script("window.exportDone(#{ { ok: false, error: e.message }.to_json })")
    end

    # ── Fase 2: envia materiais detectados para o HTML ────────────────────────

    def self.send_materials(_msg = nil)
      model = Sketchup.active_model
      mats  = PromptBuilder.read_palette(model)
      data  = mats.map do |m|
        t = Dictionary.translate(m)
        { original: m, translated: t, mapped: (t != m) }
      end
      # Reconhecidos (paleta Stand1) primeiro; demais por ordem alfabética.
      data = data.sort_by { |d| [d[:mapped] ? 0 : 1, d[:original].downcase] }
      @dialog.execute_script("window.setMaterials(#{data.to_json})")
    rescue => e
      @dialog.execute_script("window.setMaterials([]); window.buildError(#{e.message.to_json})")
    end

    # ── Monta os prompts das cenas pedidas ─────────────────────────────────────
    # config: { scenes: [nomes], lighting, people, general: [linhas] }.
    # O prompt é curto e determinístico: não é persistido (só as substituições de
    # cada cena e os ajustes gerais ficam salvos), então é refeito a cada pedido.

    def self.handle_build(msg)
      model  = Sketchup.active_model
      config = JSON.parse(msg, symbolize_names: true)

      scene_names = config[:scenes] || []
      store       = read_scene_store(model)

      # nome-da-cena => substituições (do store, por sid)
      scene_subs_map = {}
      model.pages.each do |p|
        next unless scene_names.include?(p.name)
        subs = scene_subs(store[scene_sid(p)])
        scene_subs_map[p.name] = subs unless subs.empty?
      end

      shared = {
        lighting:    config[:lighting] || 'frio',
        tipo:        config[:tipo]     || 'estande',
        people:      config[:people],
        general:     config[:general]  || [],      # ajustes de todas as cenas
        scene_subs:  scene_subs_map                # substituições por cena
      }

      results = PromptBuilder.build_all(model, scene_names, shared)
      write_scene_store(model, store) # grava os sid recém-criados (cenas novas)

      @dialog.execute_script("window.promptsDone(#{results.to_json})")
    rescue => e
      @dialog.execute_script("window.buildError(#{e.message.to_json})")
    end

    # ── U2: exporta os prompts para um .txt (savepanel) ───────────────────────
    def self.export_prompts_txt(msg)
      data = JSON.parse(msg) rescue nil
      items = data && data['prompts']
      return unless items.is_a?(Array) && !items.empty?
      default = (data['name'].to_s.strip.empty? ? 'prompts_EVA' : data['name'].to_s) + '.txt'
      path = UI.savepanel('Salvar prompts', '', default)
      return unless path
      path += '.txt' unless path.downcase.end_with?('.txt')
      separador = '-' * 60 + "\n"
      cabeca = "PROMPTS EVA - #{items.size} cena(s)\n" + '=' * 60 + "\n\n"
      corpo = items.map { |it| "=== #{it['scene']} ===\n#{it['prompt']}\n" }.join("\n" + separador + "\n")
      body = cabeca + corpo
      File.open(path, 'w:UTF-8') { |f| f.write(body) }
      @dialog.execute_script("window.promptsTxtDone(#{path.to_json})")
    rescue => e
      @dialog.execute_script("window.promptsTxtDone(#{ { error: e.message }.to_json })")
    end

    # ── Aba Logos: seleção de arquivo (PNG ou JPEG) ──────────────────────────

    def self.choose_logo_file
      path = UI.openpanel('Selecionar imagem', '', 'Imagens|*.png;*.jpg;*.jpeg||')
      return unless path
      data = image_data_url(path)
      @dialog.execute_script("window.setLogoFile(#{path.to_json}, #{data.to_json})")
    end

    # Lê um arquivo de imagem e devolve um data URL base64 (preview embutido).
    # CEF do HtmlDialog bloqueia file:///, então previews vão por data URL.
    def self.image_data_url(path)
      return '' unless File.exist?(path)
      ext  = File.extname(path).downcase
      mime = case ext
             when '.jpg', '.jpeg' then 'image/jpeg'
             else 'image/png'
             end
      b64 = [File.binread(path)].pack('m0')
      "data:#{mime};base64,#{b64}"
    rescue
      ''
    end

    # Executa um script PowerShell SEM piscar janela de console. `system` abre um
    # console (mesmo com -WindowStyle Hidden o conhost aparece por um instante);
    # o WScript.Shell.Run com estilo 0 roda totalmente oculto. Espera terminar
    # (bWaitOnReturn=true) e devolve true se o código de saída for 0.
    def self.run_ps_hidden(tmp_ps)
      cmd = "powershell -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File \"#{tmp_ps}\""
      require 'win32ole'
      shell = WIN32OLE.new('WScript.Shell')
      shell.Run(cmd, 0, true) == 0
    rescue
      system(cmd)
    end

    # ── Aba Logos: remoção de fundo via remove.bg API ─────────────────────────
    # Usa System.Net.Http via PowerShell (compatível com PS 5.1+) para enviar
    # multipart form-data sem dependências externas.

    def self.handle_remove_bg(msg)
      config   = JSON.parse(msg)
      api_key  = config['apikey'].to_s.strip
      src_path = config['path'].to_s
      name     = (config['name'] || 'logo').gsub(/[^a-z0-9\-_]/i, '_')

      # remove.bg sempre devolve PNG (com transparência), independente da entrada.
      out_path = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_rmbg_#{name}.png")
      in_ext   = File.extname(src_path).downcase
      in_mime  = (in_ext == '.jpg' || in_ext == '.jpeg') ? 'image/jpeg' : 'image/png'
      in_fname = "image#{in_ext.empty? ? '.png' : in_ext}"

      err_path = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_rmbg_err_#{Process.pid}.txt")
      safe_in  = src_path.gsub("'", "''")
      safe_out = out_path.gsub("'", "''")
      safe_key = api_key.gsub("'", "''")
      safe_err = err_path.gsub("'", "''")

      ps = <<~PS
        Add-Type -AssemblyName System.Net.Http
        try {
          $client = [System.Net.Http.HttpClient]::new()
          $client.Timeout = [System.TimeSpan]::FromSeconds(60)
          $client.DefaultRequestHeaders.Add('X-Api-Key', '#{safe_key}')
          $content = [System.Net.Http.MultipartFormDataContent]::new()
          $bytes   = [System.IO.File]::ReadAllBytes('#{safe_in}')
          $fc      = [System.Net.Http.ByteArrayContent]::new($bytes)
          $fc.Headers.ContentType = [System.Net.Http.Headers.MediaTypeHeaderValue]::Parse('#{in_mime}')
          $content.Add($fc, 'image_file', '#{in_fname}')
          $sc = [System.Net.Http.StringContent]::new('auto')
          $content.Add($sc, 'size')
          $resp = $client.PostAsync('https://api.remove.bg/v1.0/removebg', $content).GetAwaiter().GetResult()
          if ($resp.StatusCode -eq [System.Net.HttpStatusCode]::OK) {
            $out = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
            [System.IO.File]::WriteAllBytes('#{safe_out}', $out)
            exit 0
          } else {
            $err = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            [System.IO.File]::WriteAllText('#{safe_err}', [string]$resp.StatusCode + ': ' + $err)
            exit 1
          }
        } catch {
          [System.IO.File]::WriteAllText('#{safe_err}', $_.Exception.Message)
          exit 1
        }
      PS

      File.delete(out_path) rescue nil
      File.delete(err_path) rescue nil
      tmp_ps = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_rmbg_#{Process.pid}.ps1")
      File.write(tmp_ps, ps, encoding: 'UTF-8')
      ok = run_ps_hidden(tmp_ps)
      File.delete(tmp_ps) rescue nil

      if ok && File.exist?(out_path)
        data = image_data_url(out_path)
        @dialog.execute_script("window.removeBgDone(#{{ ok: true, path: out_path, data: data }.to_json})")
      else
        detail = (File.read(err_path) rescue nil) if File.exist?(err_path)
        File.delete(err_path) rescue nil
        msg_err = parse_rmbg_error(detail)
        @dialog.execute_script("window.removeBgDone(#{{ ok: false, error: msg_err }.to_json})")
      end
    rescue => e
      @dialog.execute_script("window.removeBgDone(#{{ ok: false, error: e.message }.to_json})")
    end

    # Traduz erros comuns da API remove.bg para mensagens claras em PT.
    def self.parse_rmbg_error(detail)
      d = detail.to_s
      return 'Falha na API. Verifique a key ou o crédito disponível.' if d.empty?
      return 'API key inválida. Confira a chave em remove.bg.'          if d =~ /403|401|invalid.*api.*key|Unauthorized/i
      return 'Crédito mensal esgotado (50 grátis/mês).'                 if d =~ /402|insufficient|credit/i
      return 'Tempo de conexão esgotado. Verifique a internet.'         if d =~ /timeout|timed out/i
      return 'Sem conexão com a internet.'                              if d =~ /resolve|connect|network/i
      d.length > 160 ? (d[0, 160] + '…') : d
    end

    # ── Aba Logos: conta-gotas GLOBAL — captura a cor de QUALQUER pixel da tela ─
    # Funciona dentro do SketchUp OU em qualquer outro programa. Um processo
    # PowerShell fica em segundo plano aguardando o próximo clique (ou ESC) e lê
    # a cor do pixel sob o cursor. O SketchUp não trava: acompanhamos por timer.

    def self.start_color_pick
      out    = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_pick_#{Process.pid}.txt")
      tmp_ps = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_pick_#{Process.pid}.ps1")
      File.delete(out) rescue nil
      safe_out = out.gsub("'", "''")

      ps = <<~PS
        Add-Type -AssemblyName System.Drawing
        Add-Type @"
        using System;
        using System.Runtime.InteropServices;
        public class EvaPick {
          [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int k);
          [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
          [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
          public struct POINT { public int X; public int Y; }
        }
        "@
        [void][EvaPick]::SetProcessDPIAware()
        Start-Sleep -Milliseconds 350   # ignora o clique que abriu o modo
        $hex = 'CANCEL'
        while ($true) {
          if (([EvaPick]::GetAsyncKeyState(0x1B) -band 0x8000) -ne 0) { break }   # ESC cancela
          if (([EvaPick]::GetAsyncKeyState(0x01) -band 0x8000) -ne 0) {           # clique esquerdo
            $p = New-Object EvaPick+POINT
            [void][EvaPick]::GetCursorPos([ref]$p)
            $bmp = New-Object System.Drawing.Bitmap 1,1
            $g   = [System.Drawing.Graphics]::FromImage($bmp)
            $g.CopyFromScreen($p.X, $p.Y, 0, 0, (New-Object System.Drawing.Size 1,1))
            $c   = $bmp.GetPixel(0,0)
            $hex = ('{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B)
            $g.Dispose(); $bmp.Dispose()
            break
          }
          Start-Sleep -Milliseconds 20
        }
        [System.IO.File]::WriteAllText('#{safe_out}', $hex)
      PS

      File.write(tmp_ps, ps, encoding: 'UTF-8')
      # Lança em segundo plano (não bloqueia o SketchUp) e sem piscar console.
      Thread.new { run_ps_hidden(tmp_ps) }

      # Cancela um pick anterior ainda pendente (evita timer órfão).
      UI.stop_timer(@pick_timer) if @pick_timer
      ticks = 0
      @pick_timer = UI.start_timer(0.25, true) do
        ticks += 1
        done = File.exist?(out)
        # Timeout de segurança (~30s) caso o PowerShell não escreva o resultado.
        if done || ticks > 120
          UI.stop_timer(@pick_timer) rescue nil
          @pick_timer = nil
          val = done ? (File.read(out).strip rescue '') : ''
          File.delete(out) rescue nil
          File.delete(tmp_ps) rescue nil
          hex = (val =~ /\A#?[0-9A-Fa-f]{6}\z/) ? ('#' + val.delete('#').upcase) : nil
          report_picked_color(hex)
        end
      end
    end

    # Devolve a cor capturada (#RRGGBB) ao HTML; nil dispara mensagem de erro.
    def self.report_picked_color(hex)
      @dialog.execute_script("window.setPickedColor(#{hex.to_json})") if @dialog
    end

    # ── Aba Logos: tingir logo com cor sólida (preserva alfa) ─────────────────

    def self.handle_tint_logo(msg)
      config = JSON.parse(msg)
      src    = config['path'].to_s
      hex    = config['hex'].to_s.strip
      name   = (config['name'] || 'logo').gsub(/[^a-z0-9\-_]/i, '_')

      raise 'Cor inválida.'        unless hex =~ /\A#?[0-9a-fA-F]{6}\z/
      raise 'Arquivo não existe.'  unless File.exist?(src)
      hex = hex.delete('#')
      r = hex[0, 2].to_i(16)
      g = hex[2, 2].to_i(16)
      b = hex[4, 2].to_i(16)

      # Nome único por aplicação: se o destino fosse fixo, tingir a mesma logo
      # uma segunda vez apagaria o próprio arquivo de origem (src == out) e a
      # cor nunca mais mudava até reimportar a imagem.
      @tint_seq = (@tint_seq || 0) + 1
      out_path  = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_tint_#{name}_#{@tint_seq}.png")
      raise 'Origem e destino iguais.' if File.expand_path(out_path) == File.expand_path(src)
      safe_in  = src.gsub("'", "''")
      safe_out = out_path.gsub("'", "''")

      ps = <<~PS
        Add-Type -AssemblyName System.Drawing
        try {
          $src = [System.Drawing.Bitmap]::FromFile('#{safe_in}')
          $w = $src.Width; $h = $src.Height
          $dst = [System.Drawing.Bitmap]::new($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
          $rect = [System.Drawing.Rectangle]::new(0, 0, $w, $h)
          $sd = $src.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly,  [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
          $dd = $dst.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
          $n = $w * $h * 4
          $buf = New-Object byte[] $n
          [System.Runtime.InteropServices.Marshal]::Copy($sd.Scan0, $buf, 0, $n)
          for ($i = 0; $i -lt $n; $i += 4) {
            # Formato em memória (little-endian ARGB) = B,G,R,A
            $buf[$i]   = #{b}
            $buf[$i+1] = #{g}
            $buf[$i+2] = #{r}
            # $buf[$i+3] (alfa) preservado
          }
          [System.Runtime.InteropServices.Marshal]::Copy($buf, 0, $dd.Scan0, $n)
          $src.UnlockBits($sd)
          $dst.UnlockBits($dd)
          $src.Dispose()
          $dst.Save('#{safe_out}', [System.Drawing.Imaging.ImageFormat]::Png)
          $dst.Dispose()
          exit 0
        } catch {
          exit 1
        }
      PS

      File.delete(out_path) rescue nil
      tmp_ps = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_tint_#{Process.pid}.ps1")
      File.write(tmp_ps, ps, encoding: 'UTF-8')
      ok = run_ps_hidden(tmp_ps)
      File.delete(tmp_ps) rescue nil

      if ok && File.exist?(out_path)
        data = image_data_url(out_path)
        @dialog.execute_script("window.tintDone(#{{ ok: true, path: out_path, data: data }.to_json})")
      else
        @dialog.execute_script("window.tintDone(#{{ ok: false, error: 'Falha ao aplicar a cor.' }.to_json})")
      end
    rescue => e
      @dialog.execute_script("window.tintDone(#{{ ok: false, error: e.message }.to_json})")
    end

    # ── Aba Logos: carrega imagem arrastada (drag-and-drop) ───────────────────
    # O HTML lê o arquivo solto como data URL base64 e manda pra cá; gravamos
    # num temp e devolvemos como se tivesse sido escolhido pelo seletor.

    def self.load_logo_data(msg)
      config = JSON.parse(msg)
      data   = config['data'].to_s
      raw    = config['name'].to_s
      base   = File.basename(raw, File.extname(raw))
      base   = 'logo' if base.strip.empty?
      base   = base.gsub(/[^a-z0-9\-_]/i, '_')
      ext    = data =~ %r{image/jpe?g} ? '.jpg' : '.png'
      b64    = data.sub(/\Adata:[^,]*,/, '')
      path   = File.join(ENV['TEMP'] || Dir.tmpdir, "eva_drop_#{base}#{ext}")
      File.binwrite(path, b64.unpack1('m0'))
      @dialog.execute_script("window.setLogoFile(#{path.to_json}, #{data.to_json})")
    rescue => e
      @dialog.execute_script("window.dropError(#{e.message.to_json})")
    end

    # ── Aba Logos: salva o PNG resultante numa pasta escolhida ────────────────

    def self.save_logo_png(msg)
      config = JSON.parse(msg)
      src    = config['path'].to_s
      name   = (config['name'].to_s.strip.empty? ? 'logo' : config['name'].to_s)
      raise 'Nenhuma imagem para salvar.' unless File.exist?(src)

      dest = UI.savepanel('Salvar PNG', @last_logo_dir || '', "#{name}.png")
      return unless dest
      dest += '.png' unless dest.downcase.end_with?('.png')
      @last_logo_dir = File.dirname(dest)
      File.binwrite(dest, File.binread(src))

      @dialog.execute_script("window.saveLogoDone(#{{ ok: true, path: dest }.to_json})")
    rescue => e
      @dialog.execute_script("window.saveLogoDone(#{{ ok: false, error: e.message }.to_json})")
    end

    # ── Menu + Toolbar ────────────────────────────────────────────────────────

    unless file_loaded?(__FILE__)
      icons_dir   = File.join(File.dirname(__FILE__), 'icons')
      icon_small  = File.join(icons_dir, 'eva_small.png')
      icon_large  = File.join(icons_dir, 'eva_large.png')

      cmd = UI::Command.new('EVA Stand1') { STAND1::EVA.open_dialog }
      cmd.tooltip         = 'EVA Stand1'
      cmd.status_bar_text = 'EVA — Export de Scenes e geração de prompts para render IA'
      cmd.small_icon = icon_small if File.exist?(icon_small)
      cmd.large_icon = icon_large if File.exist?(icon_large)

      # Comando: Diagramar KV (Mapa de Artes) — modo AUTOMÁTICO por nome do material.
      icon_kv_small = File.join(icons_dir, 'eva_kv_small.png')
      icon_kv_large = File.join(icons_dir, 'eva_kv_large.png')
      cmd_kv = UI::Command.new('Mapa de Artes') { STAND1::EVA.mostrar_aba('mapa') }
      cmd_kv.tooltip         = 'Mapa de Artes — selecione a arte, adicione ao ambiente e gere as pranchas 16:9'
      cmd_kv.status_bar_text = 'Abre o EVA na aba Mapa de Artes: peças ligadas ao modelo, revisões e uma prancha 16:9 por ambiente'
      cmd_kv.small_icon = (File.exist?(icon_kv_small) ? icon_kv_small : icon_small)
      cmd_kv.large_icon = (File.exist?(icon_kv_large) ? icon_kv_large : icon_large)

      # Comando: pontos elétricos (tomadas) — liga/desliga a ferramenta sem abrir o painel.
      icon_t_small = File.join(icons_dir, 'eva_tomada_small.png')
      icon_t_large = File.join(icons_dir, 'eva_tomada_large.png')
      cmd_t = UI::Command.new('Pontos elétricos (tomadas)') { STAND1::EVA::Planta.ativar_tomada }
      cmd_t.tooltip         = 'Pontos elétricos — tomadas, rede, quadro (ABNT)'
      cmd_t.status_bar_text = 'Liga/desliga a ferramenta de pontos elétricos: clique no piso para soltar, numa tomada para editar'
      cmd_t.small_icon = (File.exist?(icon_t_small) ? icon_t_small : icon_small)
      cmd_t.large_icon = (File.exist?(icon_t_large) ? icon_t_large : icon_large)
      cmd_t.set_validation_proc { STAND1::EVA::Planta.tomada_ativa ? MF_CHECKED : MF_ENABLED }

      # Menu
      menu = UI.menu('Plugins')
      sub  = menu.add_submenu('STAND1')
      sub.add_item(cmd)
      sub.add_item(cmd_kv)
      sub.add_item(cmd_t)

      # Toolbar (barra de ícones)
      toolbar = UI::Toolbar.new('EVA Stand1')
      toolbar.add_item(cmd)
      toolbar.add_item(cmd_kv)
      toolbar.add_item(cmd_t)
      toolbar.restore

      file_loaded(__FILE__)
    end

  end
end
