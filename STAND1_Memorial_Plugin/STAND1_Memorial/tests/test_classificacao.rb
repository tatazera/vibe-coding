# encoding: UTF-8
# Testes do motor de classificação e do coletor — rodar fora do SketchUp:
#   ruby tests/test_classificacao.rb
$LOAD_PATH.unshift File.join(__dir__, 'stubs')
require 'sketchup'
require_relative '../core'

SK = Sketchup
C  = STAND1_Memorial::Classificacao
M  = STAND1_Memorial

$falhas = 0; $num = 0
def teste(nome)
  $num += 1
  ok = begin; yield; rescue => e; puts "   erro: #{e.class}: #{e.message}\n   #{e.backtrace.first(3).join("\n   ")}"; false; end
  puts(ok ? "  ok  #{$num}. #{nome}" : "FALHA #{$num}. #{nome}")
  $falhas += 1 unless ok
end

def pol(m); m * 39.3701; end
def comp(nome, l, p, a, tag = nil)
  d = SK::ComponentDefinition.new(nome, pol(l), pol(p), pol(a))
  [d, SK::ComponentInstance.new(d, tag)]
end
def inst_de(d, tag = nil); SK::ComponentInstance.new(d, tag); end
def sec_itens(res, secao)
  s = res.find { |x| x["secao"] == secao }
  s ? s["itens"] : []
end
def qtd_total(res, secao); sec_itens(res, secao).sum { |i| i["quantidade"].to_f }; end
def descs(res, secao); sec_itens(res, secao).map { |i| i["descricao"].to_s }; end

# ── modelo de teste ──────────────────────────────────────────────────────────
def monta
  SK.defaults.clear
  mesa_d, mesa = comp("Mesa Reunião", 2.4, 1.1, 0.75)
  piso_d, piso = comp("Piso Deck", 6, 4, 0.1, "ESTRUTURAS")           # só tag (legado)
  cad_d, cad1  = comp("Cadeira Eames", 0.46, 0.52, 0.82)
  cad2 = inst_de(cad_d); cad3 = inst_de(cad_d)
  pes_d, pessoa = comp("Pessoa 2D", 0.5, 0.01, 1.75)
  ref_d, ref = comp("Cota ref", 1, 0.01, 0.1, "4. KV")
  tot_d, totem = comp("Totem Logo", 0.8, 0.3, 2.4)
  balc_d, balcao = comp("Balcão", 2.4, 0.6, 1.05)
  parede = SK::Group.new("Parede MDF", [], nil, pol(3), pol(0.05), pol(2.7))
  solto  = SK::Group.new("Grupo sem função", [], nil, pol(1), pol(1), pol(1))
  sem_nome = SK::Group.new("", [inst_de(mesa_d)])
  # ambiente (grupo raiz marcado) com um balcão dentro
  amb = SK::Group.new("Recepção", [balcao])
  amb.set_attribute("STAND1_Memorial", "espaco", true)
  ents = [mesa, piso, cad1, cad2, cad3, pessoa, ref, totem, parede, solto, sem_nome, amb]
  model = SK::Model.new(ents)
  SK.model = model
  { model: model, mesa: mesa, mesa_d: mesa_d, piso: piso, cad: [cad1, cad2, cad3], cad_d: cad_d, pessoa: pessoa, pes_d: pes_d,
    ref: ref, totem: totem, tot_d: tot_d, balcao: balcao, balc_d: balc_d, parede: parede, solto: solto, amb: amb, sem_nome: sem_nome }
end

puts "── sugestão ──"
teste("palavra inteira, com plural") { C.sugerir("Cadeiras Eames", "comp")["s"] == "M" }
teste("não casa dentro de outra palavra (logo × catálogo)") { C.sugerir("Catálogo", "comp").nil? }
teste("painel led é equipamento, painel é estrutura") do
  C.sugerir("Painel LED 55", "comp")["s"] == "Q" && C.sugerir("Painel Fundo", "comp", regras: ["painel"])["s"] == "E"
end
teste("memória vence as palavras") { C.sugerir("Cadeira Eames", "comp", memoria: { "cadeira eames" => "E" })["s"] == "E" }
teste("pessoa vai para Fora") { C.sugerir("Pessoa 2D", "comp")["s"] == "F" }
teste("material: fita led → Elétrica, lona → Revestimentos") do
  C.sugerir("Fita LED COB", "mat")["s"] == "L" && C.sugerir("Lona impressa", "mat", kw_rev: ["lona"])["s"] == "R" &&
    C.sugerir("Material 03", "mat", kw_rev: ["lona"]).nil?
end

puts "── leitura de classificação ──"
teste("tag vira classificação legada") do
  t = monta
  C.codigo_da_tag("ESTRUTURAS") == "E" && C.codigo_da_tag("0. OCULTAR").nil? && C.tag_ignorada?("4. KV")
end
teste("atributo da instância vence a definição") do
  t = monta
  C.escrever(t[:cad_d], "M"); C.escrever(t[:cad][0], "E")
  C.codigo_attr(t[:cad][0]) == ["E", "inst"] && C.codigo_attr(t[:cad][1]) == ["M", "def"]
end
teste("código inválido é ignorado") do
  t = monta; t[:mesa].set_attribute("STAND1_Memorial", "secao", "X"); C.codigo_attr(t[:mesa]).nil?
end

puts "── varredura (caixa de entrada) ──"
teste("pendentes: mesa, totem, grupo nomeado soltos; classificados ficam de fora da lista de pendentes") do
  t = monta
  r = C.escanear(t[:model])
  pend = r["linhas"].select { |l| l["sec"].nil? && l["tipo"] != "mat" }.map { |l| l["nome"] }.sort
  pend == ["Balcão", "Grupo sem função", "Mesa Reunião", "Cadeira Eames", "Pessoa 2D", "Totem Logo", "Parede MDF"].sort ||
    (puts("   pend=#{pend.inspect}"); false)
end
teste("tag de seção aparece como classificada (origem tag)") do
  t = monta; r = C.escanear(t[:model])
  l = r["linhas"].find { |x| x["nome"] == "Piso Deck" }
  l && l["sec"] == "E" && l["origem"] == "tag"
end
teste("tag KV nunca aparece") { r = C.escanear(monta[:model]); r["linhas"].none? { |l| l["nome"] == "Cota ref" } }
teste("grupo sem nome é atravessado (a mesa dentro dele entra na mesma linha)") do
  t = monta; r = C.escanear(t[:model])
  r["linhas"].find { |l| l["nome"] == "Mesa Reunião" }["qtd"] == 2
end
teste("cópias da mesma definição = 1 linha com quantidade") do
  r = C.escanear(monta[:model]); r["linhas"].find { |l| l["nome"] == "Cadeira Eames" }["qtd"] == 3
end
teste("ambiente: lista e peça dentro dele fica atribuída a ele") do
  t = monta; r = C.escanear(t[:model])
  r["ambientes"].map { |a| a["nome"] } == ["Recepção"] &&
    r["linhas"].find { |l| l["nome"] == "Balcão" }["ambs"] == [t[:amb].persistent_id.to_s]
end
teste("sugestão em linha pendente") do
  r = C.escanear(monta[:model]); r["linhas"].find { |l| l["nome"] == "Mesa Reunião" }["sug"]["s"] == "M"
end
teste("'Abrir': item com partes oferece o id") do
  t = monta
  t[:parede].entities << inst_de(t[:mesa_d])
  r = C.escanear(t[:model])
  l = r["linhas"].find { |x| x["nome"] == "Parede MDF" }
  l["filhos"] == 1 && l["abrir"] == t[:parede].persistent_id.to_s
end
teste("escopo aberto lista só as partes") do
  t = monta
  t[:parede].entities << inst_de(t[:mesa_d])
  r = C.escanear(t[:model], t[:parede].persistent_id.to_s)
  r["linhas"].map { |l| l["nome"] } == ["Mesa Reunião"]
end
teste("contêiner sem classificação mas com filho classificado é atravessado") do
  t = monta
  _, filho = comp("Filho", 0.1, 0.1, 0.1); C.escrever(filho, "E")
  pai_d = SK::ComponentDefinition.new("Pai", pol(1), pol(1), pol(1), [filho])
  pai = inst_de(pai_d); t[:model].entities << pai
  r = C.escanear(t[:model])
  r["linhas"].none? { |l| l["nome"] == "Pai" } && r["linhas"].any? { |l| l["nome"] == "Filho" && l["sec"] == "E" }
end

puts "── escrita ──"
def id_de(r, nome, sec = nil); r["linhas"].find { |l| l["nome"] == nome && (sec.nil? || l["sec"] == sec) }["id"]; end
teste("classificar linha completa grava na definição e limpa exceções") do
  t = monta; C.escanear(t[:model])
  C.escrever(t[:cad][1], "E")                       # exceção antiga
  r = C.escanear(t[:model])
  id = id_de(r, "Cadeira Eames", nil) rescue nil
  r = C.escanear(t[:model]); ids = r["linhas"].select { |l| l["nome"] == "Cadeira Eames" }.map { |l| l["id"] }
  C.classificar_pares(t[:model], [[ids, "M"]])
  C.codigo_attr(t[:cad][0]) == ["M", "def"] && C.codigo_attr(t[:cad][1]) == ["M", "def"] && t[:cad][1].get_attribute("STAND1_Memorial", "secao").nil?
end
teste("linha parcial (só algumas cópias) grava nas instâncias") do
  t = monta
  C.escrever(t[:cad][0], "E")
  r = C.escanear(t[:model])
  pend = r["linhas"].find { |l| l["nome"] == "Cadeira Eames" && l["sec"].nil? }
  C.classificar_pares(t[:model], [[[pend["id"]], "M"]])
  t[:cad_d].get_attribute("STAND1_Memorial", "secao").nil? && C.codigo_attr(t[:cad][1]) == ["M", "inst"] && C.codigo_attr(t[:cad][0]) == ["E", "inst"]
end
teste("grupo: grava na instância") do
  t = monta; r = C.escanear(t[:model])
  C.classificar_pares(t[:model], [[[id_de(r, "Parede MDF")], "E"]])
  C.codigo_attr(t[:parede]) == ["E", "inst"]
end
teste("lote com várias seções numa operação só") do
  t = monta; r = C.escanear(t[:model]); t[:model].ops.clear
  n = C.classificar_pares(t[:model], [[[id_de(r, "Mesa Reunião")], "M"], [[id_de(r, "Totem Logo")], "C"]])
  n == 2 && t[:model].ops.count { |o| o[0] == :start } == 1 && t[:model].ops.last == [:commit]
end
teste("limpar classificação (restaurar de Fora)") do
  t = monta; r = C.escanear(t[:model])
  C.classificar_pares(t[:model], [[[id_de(r, "Pessoa 2D")], "F"]])
  r2 = C.escanear(t[:model]); l = r2["linhas"].find { |x| x["nome"] == "Pessoa 2D" }
  ok1 = l["sec"] == "F"
  C.classificar_pares(t[:model], [[[l["id"]], nil]])
  ok1 && C.escanear(t[:model])["linhas"].find { |x| x["nome"] == "Pessoa 2D" }["sec"].nil?
end
teste("classificar grava a memória e a próxima sugestão usa") do
  t = monta; r = C.escanear(t[:model])
  C.classificar_pares(t[:model], [[[id_de(r, "Totem Logo")], "E"]])
  C.sugerir("Totem Logo", "comp", memoria: C.ler_memoria)["s"] == "E"
end
teste("material: classificação fica no modelo") do
  t = monta
  C.salvar_mat_secoes(t[:model], { "Lona X" => "R", "Fita Y" => "L" })
  C.mat_secoes(t[:model]) == { "Lona X" => "R", "Fita Y" => "L" }
end
teste("seleção: 'todas as cópias' grava na definição; 'só estas' na instância") do
  t = monta
  t[:model].selection.add(t[:cad][0])
  C.classificar_selecao(t[:model], "M", "todas")
  ok1 = C.codigo_attr(t[:cad][2]) == ["M", "def"]
  t[:model].selection.clear; t[:model].selection.add(t[:cad][2])
  C.classificar_selecao(t[:model], "E", "estas")
  ok1 && C.codigo_attr(t[:cad][2]) == ["E", "inst"] && C.codigo_attr(t[:cad][1]) == ["M", "def"]
end
teste("atribuir peça solta a um ambiente e limpar") do
  t = monta; r = C.escanear(t[:model])
  id = id_de(r, "Totem Logo")
  C.atribuir_ambiente(t[:model], [id], t[:amb].persistent_id)
  ok1 = C.escanear(t[:model])["linhas"].find { |l| l["nome"] == "Totem Logo" }["ambs"] == [t[:amb].persistent_id.to_s]
  C.atribuir_ambiente(t[:model], [id], nil)
  ok1 && C.escanear(t[:model])["linhas"].find { |l| l["nome"] == "Totem Logo" }["ambs"] == [nil]
end
teste("novo ambiente pela seleção marca o grupo") do
  t = monta
  M.define_singleton_method(:grupos_raiz_da_selecao) { |_m| [t[:solto]] }
  C.novo_ambiente_pela_selecao(t[:model]) == 1 && C.espaco_marcado?(t[:solto])
end

puts "── coletor do memorial (core.rb) ──"
teste("modo padrão: atributo manda, Fora some, tag legada continua") do
  t = monta
  C.escrever(t[:cad_d], "M"); C.escrever(t[:totem], "C"); C.escrever(t[:pessoa], "F"); C.escrever(t[:parede], "E")
  res = M.coletar_dados(t[:model])
  qtd_total(res, "MOBILIÁRIO") == 3 && qtd_total(res, "COMUNICAÇÃO VISUAL") == 1 &&
    descs(res, "ESTRUTURAS").any? { |d| d.include?("Piso Deck") } && descs(res, "ESTRUTURAS").any? { |d| d.include?("Parede MDF") } &&
    res.flat_map { |s| s["itens"].map { |i| i["descricao"] } }.none? { |d| d.include?("Pessoa") || d.include?("Cota ref") } ||
    (puts("   #{res.inspect}"); false)
end
teste("peça sem classificação não entra no memorial") do
  t = monta; res = M.coletar_dados(t[:model])
  res.flat_map { |s| s["itens"].map { |i| i["descricao"] } }.none? { |d| d.include?("Mesa Reunião") }
end
teste("grupo classificado usa o nome do grupo e a medida") do
  t = monta; C.escrever(t[:parede], "E")
  d = descs(M.coletar_dados(t[:model]), "ESTRUTURAS").find { |x| x.include?("Parede MDF") }
  d && d.include?("3.00") || (puts("   #{d.inspect}"); false)
end
teste("exceção por instância: 2 cópias M e 1 E") do
  t = monta; C.escrever(t[:cad_d], "M"); C.escrever(t[:cad][2], "E")
  res = M.coletar_dados(t[:model])
  qtd_total(res, "MOBILIÁRIO") == 2 && descs(res, "ESTRUTURAS").any? { |d| d.include?("Cadeira") }
end
teste("multi-ambiente: conteúdo do grupo + peça solta atribuída") do
  t = monta
  C.escrever(t[:balc_d], "E"); C.escrever(t[:totem], "C")
  C.atribuir_ambiente(t[:model], [], nil)
  t[:totem].set_attribute("STAND1_Memorial", "ambiente", t[:amb].persistent_id.to_s)
  r = M.coletar_dados_multi_espaco(t[:model])
  r.size == 1 && r[0]["espaco"] == "Recepção" && descs(r[0]["secoes"], "ESTRUTURAS").any? { |d| d.include?("Balcão") } &&
    qtd_total(r[0]["secoes"], "COMUNICAÇÃO VISUAL") == 1 || (puts("   #{r.inspect}"); false)
end
teste("multi-ambiente: peça solta não atribuída fica de fora") do
  t = monta; C.escrever(t[:balc_d], "E"); C.escrever(t[:totem], "C")
  r = M.coletar_dados_multi_espaco(t[:model])
  qtd_total(r[0]["secoes"], "COMUNICAÇÃO VISUAL") == 0
end
teste("multi-ambiente: o filtro não vaza para a coleta seguinte") do
  t = monta; C.escrever(t[:totem], "C")
  t[:totem].set_attribute("STAND1_Memorial", "ambiente", t[:amb].persistent_id.to_s)
  M.coletar_dados_multi_espaco(t[:model])
  M.instance_variable_get(:@filtro_ambiente).nil? && qtd_total(M.coletar_dados(t[:model]), "COMUNICAÇÃO VISUAL") == 1
end

puts
puts($falhas == 0 ? "Tudo certo (#{$num} testes)." : "#{$falhas} FALHA(S) em #{$num} testes.")
exit($falhas == 0 ? 0 : 1)
