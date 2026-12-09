# encoding: UTF-8
# =============================================================================
# classificacao.rb — motor da "caixa de entrada" do Memorial (nova UX)
#
# A seção de cada peça passa a ser um ATRIBUTO (dicionário STAND1_Memorial,
# chave "secao" = E/R/C/M/Q/L/F). A tag continua valendo como classificação
# LEGADA: só é usada quando a peça não tem atributo.
#
# Prioridade de leitura:  atributo da instância → atributo da definição → tag.
# "F" = Fora do memorial (a peça e o que há dentro dela são ignorados).
#
# Este arquivo não abre janela nem depende do DOM; recebe as entidades do
# SketchUp e devolve estruturas simples (Hash/Array), o que permite testá-lo
# fora do SketchUp (tests/test_classificacao.rb, com entidades de mentira).
# =============================================================================

require 'json'

module STAND1_Memorial
  module Classificacao

    DICT = "STAND1_Memorial"

    CODIGOS = {
      "E" => "ESTRUTURAS",
      "R" => "REVESTIMENTOS",
      "C" => "COMUNICAÇÃO VISUAL",
      "M" => "MOBILIÁRIO",
      "Q" => "EQUIPAMENTOS",
      "L" => "ELÉTRICA",
      "F" => "FORA"
    }.freeze

    NOMES_CURTOS = {
      "E" => "Estruturas", "R" => "Revestimentos", "C" => "Comunicação visual",
      "M" => "Mobiliário", "Q" => "Equipamentos", "L" => "Elétrica", "F" => "Fora do memorial"
    }.freeze

    LIMITE_PROFUNDIDADE = 14

    # ── leitura ───────────────────────────────────────────────────────────────

    def self.nome_tag(ent)
      n = (ent.layer && ent.layer.name).to_s
      (n == "" || n == "Untagged" || n == "Layer0") ? "" : n
    end

    # Tags auxiliares ("0. OCULTAR", "4. KV") nunca entram no memorial.
    def self.tag_ignorada?(tag_nome)
      base = tag_nome.to_s.upcase.sub(/\A\d+\.\s*/, '')
      %w[KV OCULTAR OCULTO].include?(base)
    end

    def self.codigo_da_tag(tag_nome)
      t = tag_nome.to_s.upcase
      CODIGOS.each { |c, n| return c if c != "F" && t == n }
      nil
    end

    def self.codigo_valido(v)
      s = v.to_s
      CODIGOS.key?(s) ? s : nil
    end

    # => [codigo, origem] com origem "inst" ou "def"; nil se não há atributo.
    def self.codigo_attr(ent)
      c = codigo_valido(ent.get_attribute(DICT, "secao"))
      return [c, "inst"] if c
      if ent.is_a?(Sketchup::ComponentInstance)
        c = codigo_valido(ent.definition.get_attribute(DICT, "secao"))
        return [c, "def"] if c
      end
      nil
    end

    def self.ambiente_atribuido(ent)
      v = ent.get_attribute(DICT, "ambiente")
      v.nil? || v.to_s.empty? ? nil : v.to_s
    end

    def self.espaco_marcado?(ent)
      return false unless ent.is_a?(Sketchup::Group)
      m = ent.get_attribute(DICT, "espaco", false)
      m == true || m == "true"
    end

    # ── materiais (classificação guardada no modelo, não em instância) ────────

    def self.mat_secoes(model)
      raw = model.get_attribute(DICT, "mat_secoes", "").to_s
      h = {}
      raw.split("\n").each do |ln|
        k, v = ln.split("=", 2)
        k = k.to_s.strip
        next if k.empty? || codigo_valido(v.to_s.strip).nil?
        h[k] = v.to_s.strip
      end
      h
    end

    def self.salvar_mat_secoes(model, h)
      linhas = h.map { |k, v| "#{k}=#{v}" }
      model.set_attribute(DICT, "mat_secoes", linhas.join("\n"))
    end

    def self.mat_secao(nome)
      m = Sketchup.active_model
      m ? mat_secoes(m)[nome.to_s] : nil
    rescue
      nil
    end

    # ── sugestão ──────────────────────────────────────────────────────────────

    # Ordem importa: "painel led" (equipamento) vem antes de "painel" (estrutura).
    PALAVRAS_SUGESTAO = [
      ["F", %w[pessoa pessoas boneco silhueta humano referência referencia cota gabarito árvore arvore]],
      ["Q", ["painel led", "painel de led", "tv", "televisão", "televisao", "monitor", "geladeira", "frigobar",
             "freezer", "ar condicionado", "projetor", "bebedouro", "cafeteira", "caixa de som"]],
      ["L", ["fita led", "led cob", "spot", "luminária", "luminaria", "refletor", "lâmpada", "lampada",
             "tomada", "interruptor", "quadro elétrico", "quadro eletrico", "pendente"]],
      ["C", %w[adesivo logomarca logo placa lona totem banner letreiro]],
      ["M", %w[mesa cadeira banco sofá sofa poltrona puff pufe aparador estante bistrô bistro]],
      ["E", %w[balcão balcao nicho]]
    ].freeze

    def self.casa_palavra?(nome_lower, kw)
      re = /(?<![[:alpha:]])#{Regexp.escape(kw)}(?:s|es)?(?![[:alpha:]])/
      !!(nome_lower =~ re)
    end

    # nome: String · memoria: {nome_lower => codigo} · regras: palavras das
    # Regras de Medição · kw_rev: palavras de revestimento automático.
    # Devolve {"s"=>codigo, "why"=>motivo} ou nil.
    def self.sugerir(nome, tipo, memoria: {}, regras: [], kw_rev: [])
      n = nome.to_s.downcase.strip
      return nil if n.empty?
      if tipo == "mat"
        return { "s" => "L", "why" => "palavra: fita led" } if STAND1_Memorial::PALAVRAS_FITA_LED.any? { |k| n.include?(k) }
        kw = kw_rev.map { |k| k.to_s.downcase }.reject(&:empty?).find { |k| n.include?(k) }
        return { "s" => "R", "why" => "palavra: #{kw}" } if kw
        return nil
      end
      mem = memoria[n]
      return { "s" => mem, "why" => "você classificou assim antes" } if mem && codigo_valido(mem)
      PALAVRAS_SUGESTAO.each do |cod, kws|
        kw = kws.find { |k| casa_palavra?(n, k) }
        return { "s" => cod, "why" => "palavra: #{kw}" } if kw
      end
      rg = regras.map { |k| k.to_s.downcase }.reject(&:empty?).find { |k| casa_palavra?(n, k) }
      return { "s" => "E", "why" => "regra de medição: #{rg}" } if rg
      nil
    end

    # ── varredura (a caixa de entrada) ────────────────────────────────────────

    def self.fmt_m(v)
      format('%.2f', v.to_f).tr('.', ',')
    end

    def self.nome_da(ent)
      if ent.is_a?(Sketchup::Group)
        ent.name.to_s.strip
      else
        n = ent.definition.name.to_s.strip
        n.empty? ? "Componente sem nome" : n
      end
    end

    def self.entidades_de(ent)
      ent.is_a?(Sketchup::Group) ? ent.entities : ent.definition.entities
    end

    def self.instancia?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    def self.contar_filhos(ent)
      entidades_de(ent).count { |e| instancia?(e) }
    rescue
      0
    end

    # Algum descendente já tem classificação (atributo ou tag de seção)?
    # Enquanto houver, o contêiner é atravessado em vez de listado como pendente.
    def self.tem_classificado_abaixo?(ent, prof = 0)
      return false if prof > LIMITE_PROFUNDIDADE
      @cache_abaixo ||= {}
      chave = ent.respond_to?(:definition) ? ent.definition.object_id : nil
      return @cache_abaixo[chave] if chave && @cache_abaixo.key?(chave)
      achou = false
      entidades_de(ent).each do |e|
        next unless instancia?(e)
        if codigo_attr(e) || codigo_da_tag(nome_tag(e)) || tem_classificado_abaixo?(e, prof + 1)
          achou = true
          break
        end
      end
      @cache_abaixo[chave] = achou if chave
      achou
    end

    def self.chave_linha(ent, chave_dims)
      if ent.is_a?(Sketchup::Group)
        "g:#{nome_da(ent).downcase}|#{chave_dims}"
      else
        d = ent.definition
        id = d.respond_to?(:persistent_id) ? d.persistent_id : d.name
        "c:#{id}"
      end
    end

    # Acumula uma peça numa linha da lista (uma linha por definição/nome+medida e código).
    def self.registrar(acc, ent, cod, origem, amb, tr)
      dims = STAND1_Memorial.dimensoes_reais(ent, tr)
      chave_dims = STAND1_Memorial::Dimensoes.chave_dims(dims[:largura], dims[:profund], dims[:altura])
      chave = chave_linha(ent, chave_dims)
      id = "#{chave}|#{cod || '-'}"
      l = (acc[:linhas][id] ||= {
        "id" => id, "chave" => chave, "nome" => nome_da(ent),
        "tipo" => ent.is_a?(Sketchup::Group) ? "grupo" : "comp",
        "dims" => "#{fmt_m(dims[:largura])} × #{fmt_m(dims[:profund])} × #{fmt_m(dims[:altura])} m",
        "qtd" => 0, "ambs" => [], "sec" => cod,
        "origem" => cod.nil? ? "pend" : (origem == "tag" ? "tag" : "attr"),
        "filhos" => nil, "abrir" => nil
      })
      l["qtd"] += 1
      l["ambs"] << amb unless l["ambs"].include?(amb)
      m = (acc[:mapa][id] ||= { insts: [], sem_amb: [], defs: [] })
      unless m[:insts].include?(ent)
        m[:insts] << ent
        m[:sem_amb] << ent if amb.nil?
      end
      d = ent.is_a?(Sketchup::ComponentInstance) ? ent.definition : nil
      m[:defs] << d if d && !m[:defs].include?(d)
      if cod.nil? && l["filhos"].nil?
        l["filhos"] = contar_filhos(ent)
        l["abrir"] = ent.persistent_id.to_s if l["filhos"] > 0
      end
    end

    def self.visitar(ents, tag_herd, amb, tr, acc, prof, raiz_modelo)
      return if prof > LIMITE_PROFUNDIDADE
      ents.each do |e|
        next unless instancia?(e)
        tag_p = nome_tag(e)
        tag   = tag_p != "" ? tag_p : tag_herd.to_s
        next if tag_ignorada?(tag)
        tr_e = tr ? tr * e.transformation : e.transformation

        # Ambiente: grupo de primeiro nível marcado → contêiner, não item.
        if raiz_modelo && espaco_marcado?(e)
          visitar(entidades_de(e), tag, e.persistent_id.to_s, tr_e, acc, prof + 1, false)
          next
        end

        amb_e = amb || ambiente_atribuido(e)
        amb_e = nil if amb_e && !acc[:ambientes_ids].include?(amb_e)

        cod, origem = codigo_attr(e)
        if cod
          registrar(acc, e, cod, origem, amb_e, tr)
          next
        end

        cod_tag = codigo_da_tag(tag)
        if e.is_a?(Sketchup::Group)
          if cod_tag
            # grupo com tag de seção (legado): os filhos herdam a tag
            visitar(entidades_de(e), tag, amb_e, tr_e, acc, prof + 1, false)
          elsif nome_da(e).empty? || tem_classificado_abaixo?(e)
            visitar(entidades_de(e), tag, amb_e, tr_e, acc, prof + 1, false)
          else
            registrar(acc, e, nil, nil, amb_e, tr)
          end
        else
          if cod_tag
            registrar(acc, e, cod_tag, "tag", amb_e, tr)
          elsif tem_classificado_abaixo?(e)
            visitar(entidades_de(e), tag, amb_e, tr_e, acc, prof + 1, false)
          else
            registrar(acc, e, nil, nil, amb_e, tr)
          end
        end
      end
    end

    def self.ambientes_do_modelo(model)
      model.entities.select { |e| espaco_marcado?(e) }.map do |g|
        { "id" => g.persistent_id.to_s, "nome" => STAND1_Memorial.nome_espaco_efetivo(g) }
      end
    end

    def self.entidade_por_pid(model, pid)
      return nil if pid.nil? || pid.to_s.empty?
      if model.respond_to?(:find_entity_by_persistent_id)
        e = model.find_entity_by_persistent_id(pid.to_i)
        return e if e && instancia?(e)
      end
      achar = lambda do |ents, prof|
        return nil if prof > LIMITE_PROFUNDIDADE
        ents.each do |e|
          next unless instancia?(e)
          return e if e.persistent_id.to_s == pid.to_s
          r = achar.call(entidades_de(e), prof + 1)
          return r if r
        end
        nil
      end
      achar.call(model.entities, 0)
    end

    # Varre o modelo e devolve {ambientes, linhas}. `raiz_pid` restringe a
    # varredura às partes de um item ("Abrir").
    def self.escanear(model, raiz_pid = nil)
      @cache_abaixo = {}
      ambientes = ambientes_do_modelo(model)
      acc = { linhas: {}, mapa: {}, ambientes_ids: ambientes.map { |a| a["id"] } }
      raiz = raiz_pid ? entidade_por_pid(model, raiz_pid) : nil
      if raiz
        visitar(entidades_de(raiz), nome_tag(raiz), nil, raiz.transformation, acc, 0, false)
      else
        visitar(model.entities, "", nil, nil, acc, 0, true)
      end
      linhas = acc[:linhas].values

      # exceção: a mesma peça classificada de formas diferentes
      por_chave = linhas.group_by { |l| l["chave"] }
      por_chave.each_value { |ls| ls.each { |l| l["excecao"] = ls.size > 1 } }

      memoria = ler_memoria
      regras  = STAND1_Memorial.regras_medicao.map(&:first)
      kw_rev  = STAND1_Memorial.palavras_revestimento
      linhas.each do |l|
        l["sug"] = l["sec"].nil? ? sugerir(l["nome"], l["tipo"], memoria: memoria, regras: regras, kw_rev: kw_rev) : nil
      end

      linhas.concat(linhas_de_materiais(model, memoria, kw_rev)) unless raiz
      @mapa = acc[:mapa]
      { "ambientes" => ambientes, "linhas" => linhas }
    end

    def self.linhas_de_materiais(model, memoria, kw_rev)
      cls = mat_secoes(model)
      STAND1_Memorial.listar_materiais_revestimentos(model).map do |m|
        nome = m["nome"].to_s
        area = m["area"].to_f
        next nil if area < 0.01
        sec = cls[nome]
        sug = sec ? nil : sugerir(nome, "mat", memoria: memoria, kw_rev: kw_rev)
        {
          "id" => "m:#{nome}", "chave" => "m:#{nome}", "nome" => nome, "tipo" => "mat",
          "dims" => "#{fmt_m(area)} m²", "qtd" => 1, "ambs" => [nil], "sec" => sec,
          "origem" => sec ? "attr" : "pend", "filhos" => 0, "abrir" => nil, "excecao" => false,
          "sug" => sug,
          # sem classificação explícita, a palavra-chave ainda lança no memorial (legado)
          "auto" => sec.nil? && !sug.nil?
        }
      end.compact
    end

    # ── memória (nome do componente → seção, entre projetos) ──────────────────

    LIMITE_MEMORIA = 3000

    def self.ler_memoria
      raw = Sketchup.read_default(DICT, "memoria_secao", "").to_s
      h = {}
      raw.split("\n").each do |ln|
        k, v = ln.split("=", 2)
        k = k.to_s.strip
        h[k] = v.to_s.strip unless k.empty? || codigo_valido(v.to_s.strip).nil?
      end
      h
    rescue
      {}
    end

    def self.gravar_memoria(pares)
      h = ler_memoria
      pares.each do |nome, cod|
        k = nome.to_s.downcase.strip
        next if k.empty? || k.include?("=") || k.include?("\n")
        if cod.nil?
          h.delete(k)
        else
          h[k] = cod
        end
      end
      h = Hash[h.to_a.last(LIMITE_MEMORIA)]
      Sketchup.write_default(DICT, "memoria_secao", h.map { |k, v| "#{k}=#{v}" }.join("\n"))
    rescue
      nil
    end

    # ── escrita ───────────────────────────────────────────────────────────────

    def self.escrever(ent, cod)
      if cod.nil?
        ent.delete_attribute(DICT, "secao") if ent.get_attribute(DICT, "secao")
      else
        ent.set_attribute(DICT, "secao", cod)
      end
    end

    def self.valida?(e)
      e.respond_to?(:valid?) ? e.valid? : true
    end

    # Classifica linhas da última varredura. `pares` = [[ids, cod], ...]; cod nil
    # limpa a classificação. Tudo numa única operação de desfazer.
    # Devolve quantas linhas foram gravadas.
    def self.classificar_pares(model, pares)
      pares = pares.map { |ids, cod| [Array(ids), cod.to_s.empty? ? nil : cod.to_s] }
      return 0 if pares.any? { |_, cod| cod && codigo_valido(cod).nil? }
      n = 0
      memoria = []
      model.start_operation("Stand1 — Classificar", true)
      begin
        mats = nil
        por_def = {}
        pares.each do |ids, cod|
          ids.each do |id|
            id = id.to_s
            if id.start_with?("m:")
              mats ||= mat_secoes(model)
              nome = id[2..-1]
              cod ? mats[nome] = cod : mats.delete(nome)
              n += 1
              next
            end
            m = (@mapa || {})[id]
            next unless m
            insts = m[:insts].select { |e| valida?(e) }
            next if insts.empty?
            if insts.first.is_a?(Sketchup::ComponentInstance)
              # decide depois, com o lote inteiro: se as linhas do lote cobrem todas
              # as cópias da definição, a classificação vai para a definição
              defs = m[:defs].select { |d| valida?(d) }
              (por_def[[defs.first, cod]] ||= []).concat(insts) if defs.size == 1
            else
              insts.each { |i| escrever(i, cod) }
            end
            memoria << [nome_da(insts.first), cod]
            n += 1
          end
        end
        por_def.each do |(d, cod), insts|
          insts = insts.uniq
          if insts.size >= d.instances.size
            escrever(d, cod)
            d.instances.each { |i| i.delete_attribute(DICT, "secao") if i.get_attribute(DICT, "secao") }
          else
            insts.each { |i| escrever(i, cod) }
          end
        end
        salvar_mat_secoes(model, mats) if mats
        model.commit_operation
      rescue => e
        model.abort_operation
        raise e
      end
      gravar_memoria(memoria) unless memoria.empty?
      n
    end

    def self.classificar_linhas(model, ids, cod)
      classificar_pares(model, [[ids, cod]])
    end

    # Classifica pela seleção do SketchUp. escopo: "todas" (definição) ou "estas" (instância).
    def self.classificar_selecao(model, cod, escopo)
      return 0 if codigo_valido(cod).nil?
      ents = model.selection.to_a.select { |e| instancia?(e) }
      return 0 if ents.empty?
      memoria = []
      model.start_operation("Stand1 — Classificar seleção", true)
      begin
        ents.each do |e|
          if e.is_a?(Sketchup::ComponentInstance) && escopo.to_s != "estas"
            d = e.definition
            escrever(d, cod)
            d.instances.each { |i| i.delete_attribute(DICT, "secao") if i.get_attribute(DICT, "secao") }
          else
            escrever(e, cod)
          end
          memoria << [nome_da(e), cod]
        end
        model.commit_operation
      rescue => e
        model.abort_operation
        raise e
      end
      gravar_memoria(memoria)
      ents.size
    end

    # Atribui peças soltas (fora de qualquer ambiente) a um ambiente. amb_pid nil = limpar.
    def self.atribuir_ambiente(model, ids, amb_pid)
      n = 0
      model.start_operation("Stand1 — Atribuir ambiente", true)
      begin
        Array(ids).each do |id|
          m = (@mapa || {})[id.to_s]
          next unless m
          limpar = amb_pid.nil? || amb_pid.to_s.empty?
          alvo = limpar ? m[:insts].select { |e| e.get_attribute(DICT, "ambiente") } : m[:sem_amb]
          alvo.select { |e| valida?(e) }.each do |e|
            if limpar
              e.delete_attribute(DICT, "ambiente")
            else
              e.set_attribute(DICT, "ambiente", amb_pid.to_s)
            end
            n += 1
          end
        end
        model.commit_operation
      rescue => e
        model.abort_operation
        raise e
      end
      n
    end

    # Linhas que correspondem à seleção atual do SketchUp (para o painel).
    def self.linhas_da_selecao(model)
      sel = model.selection.to_a.select { |e| instancia?(e) }
      ids = []
      (@mapa || {}).each do |id, m|
        ids << id if m[:insts].any? { |i| sel.include?(i) }
      end
      { "ids" => ids, "total" => sel.size,
        "nomes" => sel.map { |e| nome_da(e) }.uniq.first(6),
        "copias" => sel.map { |e| e.is_a?(Sketchup::ComponentInstance) ? e.definition.instances.size : 1 }.sum }
    end

    def self.selecionar_linha(model, id, zoom = true)
      m = (@mapa || {})[id.to_s]
      return false unless m
      ents = m[:insts].select { |e| valida?(e) }
      return false if ents.empty?
      model.selection.clear
      ents.each { |e| model.selection.add(e) }
      model.active_view.zoom(model.selection) if zoom
      true
    end

    # Marca grupos de primeiro nível como ambiente (pela seleção).
    def self.novo_ambiente_pela_selecao(model)
      grupos = STAND1_Memorial.grupos_raiz_da_selecao(model)
      return 0 if grupos.empty?
      model.start_operation("Stand1 — Novo ambiente", true)
      grupos.each { |g| g.set_attribute(DICT, "espaco", true) }
      model.commit_operation
      grupos.size
    end

    # ── usado pelo coletor do memorial (core.rb) ──────────────────────────────

    # Itens soltos atribuídos a um ambiente entram no memorial desse ambiente.
    def self.processar_atribuidos(container, secoes_raw)
      model = container.model
      return unless model
      pid = container.persistent_id.to_s
      STAND1_Memorial.com_filtro_ambiente(pid) do
        model.entities.each { |ent| STAND1_Memorial.processar_entidade(ent, secoes_raw) }
      end
    end

  end
end
