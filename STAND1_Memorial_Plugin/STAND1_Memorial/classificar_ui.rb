# encoding: UTF-8
# =============================================================================
# classificar_ui.rb — janela "caixa de entrada" do Memorial (nova UX)
# Interface em ui2.html; o motor está em classificacao.rb.
# =============================================================================

require 'json'

module STAND1_Memorial

  # JSON seguro para execute_script (U+2028/2029 quebram strings JS antigas).
  def self.js_json(obj)
    obj.to_json.gsub("\u2028", "\\u2028").gsub("\u2029", "\\u2029")
  end

  def self.cls_enviar
    m = Sketchup.active_model
    return unless m && @dlg_cls
    dados = Classificacao.escanear(m, @cls_raiz)
    aberto = nil
    if @cls_raiz
      e = Classificacao.entidade_por_pid(m, @cls_raiz)
      aberto = Classificacao.nome_da(e) if e
      @cls_raiz = nil unless e
    end
    dados["aberto"]  = aberto
    dados["selecao"] = Classificacao.linhas_da_selecao(m)
    @dlg_cls.execute_script("receberLinhas(#{js_json(dados)})")
  rescue => e
    cls_aviso("Erro ao ler o modelo: #{e.message}")
  end

  def self.cls_aviso(msg)
    @dlg_cls.execute_script("toast(#{js_json(msg.to_s)})") if @dlg_cls
  rescue
    nil
  end

  def self.abrir_classificar
    model = Sketchup.active_model
    return UI.messagebox("Nenhum modelo aberto.") unless model
    if @dlg_cls && @dlg_cls.visible?
      @dlg_cls.bring_to_front
      return
    end
    html = File.join(__dir__, 'ui2.html')
    return UI.messagebox("Arquivo ui2.html não encontrado em:\n#{__dir__}") unless File.exist?(html)

    @cls_raiz = nil
    @dlg_cls = UI::HtmlDialog.new(
      dialog_title:    "STAND1 Memorial",
      preferences_key: "STAND1_Memorial_UI2",
      width: 1180, height: 780, min_width: 560, min_height: 480, resizable: true
    )
    @dlg_cls.set_file(html)

    @dlg_cls.add_action_callback("pronto") do |_c|
      cfg = {
        "arquivo" => nome_do_arquivo(Sketchup.active_model),
        "versao"  => VERSAO,
        "tema"    => Sketchup.read_default("STAND1_Memorial", "ui2_tema", "dark"),
        "dicas"   => Sketchup.read_default("STAND1_Memorial", "ui2_dicas", "1") == "1"
      }
      @dlg_cls.execute_script("receberConfig(#{js_json(cfg)})")
      cls_enviar
    end

    @dlg_cls.add_action_callback("reler") { |_c| cls_enviar }

    @dlg_cls.add_action_callback("classificar") do |_c, ids_json, cod|
      begin
        n = Classificacao.classificar_linhas(Sketchup.active_model, JSON.parse(ids_json.to_s), cod)
        cls_aviso("Nada foi gravado (a lista estava desatualizada).") if n == 0
      rescue => e
        cls_aviso("Erro ao classificar: #{e.message}")
      end
      cls_enviar
    end

    @dlg_cls.add_action_callback("classificar_lote") do |_c, pares_json|
      begin
        pares = JSON.parse(pares_json.to_s).map { |p| [p["ids"], p["cod"]] }
        Classificacao.classificar_pares(Sketchup.active_model, pares)
      rescue => e
        cls_aviso("Erro ao classificar: #{e.message}")
      end
      cls_enviar
    end

    @dlg_cls.add_action_callback("classificar_selecao") do |_c, cod, escopo|
      begin
        n = Classificacao.classificar_selecao(Sketchup.active_model, cod, escopo)
        cls_aviso("Selecione peças no SketchUp primeiro.") if n == 0
      rescue => e
        cls_aviso("Erro ao classificar a seleção: #{e.message}")
      end
      cls_enviar
    end

    @dlg_cls.add_action_callback("atribuir") do |_c, ids_json, amb|
      begin
        Classificacao.atribuir_ambiente(Sketchup.active_model, JSON.parse(ids_json.to_s), amb)
      rescue => e
        cls_aviso("Erro ao atribuir ambiente: #{e.message}")
      end
      cls_enviar
    end

    @dlg_cls.add_action_callback("novo_ambiente") do |_c|
      begin
        n = Classificacao.novo_ambiente_pela_selecao(Sketchup.active_model)
        cls_aviso("Selecione, no SketchUp, o grupo de primeiro nível que é o ambiente.") if n == 0
      rescue => e
        cls_aviso("Erro ao criar ambiente: #{e.message}")
      end
      cls_enviar
    end

    @dlg_cls.add_action_callback("abrir_item") do |_c, pid|
      @cls_raiz = pid.to_s
      cls_enviar
    end

    @dlg_cls.add_action_callback("voltar") do |_c|
      @cls_raiz = nil
      cls_enviar
    end

    @dlg_cls.add_action_callback("localizar") do |_c, id|
      begin
        Classificacao.selecionar_linha(Sketchup.active_model, id, true)
      rescue => e
        cls_aviso("Não foi possível localizar: #{e.message}")
      end
    end

    @dlg_cls.add_action_callback("desfazer") do |_c|
      Sketchup.send_action("editUndo:") rescue nil
      UI.start_timer(0.3, false) { cls_enviar }
    end

    @dlg_cls.add_action_callback("salvar_pref") do |_c, chave, valor|
      Sketchup.write_default("STAND1_Memorial", "ui2_#{chave}", valor.to_s) if %w[tema dicas].include?(chave.to_s)
    end

    @dlg_cls.add_action_callback("abrir_memorial") do |_c|
      begin
        amb = Sketchup.active_model.entities.any? { |e| Classificacao.espaco_marcado?(e) }
        salvar_modo_multi_espaco(amb)
        abrir_dialog
      rescue => e
        cls_aviso("Erro ao abrir o memorial: #{e.message}")
      end
    end

    @dlg_cls.set_on_closed { @dlg_cls = nil }
    @dlg_cls.show
  end

end
