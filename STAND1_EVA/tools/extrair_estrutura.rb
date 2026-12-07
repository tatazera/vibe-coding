# encoding: UTF-8
# Extrai a ESTRUTURA do modelo aberto no SketchUp (sem geometria, sem texturas) para um .json
# pequeno: hierarquia de grupos/componentes com tag e medidas, cenas, e as cotas que já existem.
# Serve para calibrar as cotas automáticas do EVA sem precisar mandar o .skp inteiro.
#
# Como usar (SketchUp, com o projeto aberto):
#   1. Janela > Console Ruby
#   2. Cole a linha abaixo, trocando o caminho pelo deste arquivo, e dê Enter:
#        load 'C:/caminho/extrair_estrutura.rb'
#   3. O arquivo "<nome do projeto>_estrutura.json" é salvo na mesma pasta do .skp
#      (ou na Área de trabalho, se o projeto ainda não foi salvo). Mande esse arquivo.
#
# Só lê o modelo: não altera nada, não cria operação, não salva o .skp.

require 'json'

module EvaExtrair
  M2M = 0.0254          # polegada -> metro
  MAX_PROF = 5          # níveis de grupo/componente dentro de grupo/componente
  MAX_NOS = 8000        # teto de nós registrados
  MAX_COTAS = 1500      # teto de cotas lidas

  def self.m(v)
    (v * M2M).round(3)
  end

  def self.pt(p)
    [m(p.x), m(p.y), m(p.z)]
  end

  def self.caixa(defn, tr)
    bb = defn.bounds
    return nil if bb.empty?
    pts = (0..7).map { |i| bb.corner(i).transform(tr) }
    xs = pts.map(&:x); ys = pts.map(&:y); zs = pts.map(&:z)
    { min: [m(xs.min), m(ys.min), m(zs.min)], max: [m(xs.max), m(ys.max), m(zs.max)],
      dim: [m(xs.max - xs.min), m(ys.max - ys.min), m(zs.max - zs.min)] }
  rescue
    nil
  end

  def self.conta(ents)
    { faces: ents.grep(Sketchup::Face).size, arestas: ents.grep(Sketchup::Edge).size,
      grupos: ents.grep(Sketchup::Group).size, componentes: ents.grep(Sketchup::ComponentInstance).size }
  rescue
    {}
  end

  def self.varrer(ents, tr, prof, ctx)
    ents.each do |e|
      next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      return if ctx[:nos].size >= MAX_NOS
      etr = tr * e.transformation
      defn = e.definition
      filhos = e.is_a?(Sketchup::Group) ? e.entities : defn.entities
      no = {
        prof: prof, tipo: e.is_a?(Sketchup::Group) ? 'grupo' : 'componente',
        nome: e.name.to_s, definicao: defn.name.to_s, tag: (e.layer ? e.layer.name : nil),
        visivel: (e.visible? && (e.layer ? e.layer.visible? : true)),
        caixa: caixa(defn, etr), conteudo: conta(filhos)
      }
      ctx[:nos] << no
      varrer(filhos, etr, prof + 1, ctx) if prof < MAX_PROF
    end
  end

  def self.cotas(ents, tr, prof, ctx)
    ents.each do |e|
      return if ctx[:cotas].size >= MAX_COTAS
      if e.is_a?(Sketchup::DimensionLinear)
        a = e.start; b = e.end
        a = a[1] if a.is_a?(Array); b = b[1] if b.is_a?(Array)
        next unless a && b
        a = a.transform(tr); b = b.transform(tr)
        ctx[:cotas] << { de: pt(a), ate: pt(b), valor_m: m(a.distance(b)), texto: e.text.to_s,
                         tag: (e.layer ? e.layer.name : nil), visivel: e.visible? }
      elsif prof < 3 && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
        filhos = e.is_a?(Sketchup::Group) ? e.entities : e.definition.entities
        cotas(filhos, tr * e.transformation, prof + 1, ctx)
      end
    end
  end

  def self.cenas(model)
    model.pages.map do |pg|
      cam = pg.camera
      {
        nome: pg.name, paralela: !cam.perspective?, altura_quadro_m: (cam.perspective? ? nil : m(cam.height)),
        direcao: cam.direction.to_a.map { |v| v.round(3) }, olho: pt(cam.eye), alvo: pt(cam.target),
        tags_ocultas: (pg.layers.map(&:name) rescue [])
      }
    end
  rescue
    []
  end

  def self.rodar
    model = Sketchup.active_model
    ctx = { nos: [], cotas: [] }
    raiz = model.entities
    varrer(raiz, Geom::Transformation.new, 0, ctx)
    cotas(raiz, Geom::Transformation.new, 0, ctx)
    saida = {
      arquivo: File.basename(model.path.to_s), sketchup: Sketchup.version, unidade_interna: 'metros no json',
      raiz: conta(raiz), tags: model.layers.map(&:name), cenas: cenas(model),
      nos_registrados: ctx[:nos].size, cotas_lidas: ctx[:cotas].size,
      nos: ctx[:nos], cotas_existentes: ctx[:cotas]
    }
    pasta = model.path.to_s.empty? ? File.join(ENV['USERPROFILE'] || Dir.home, 'Desktop') : File.dirname(model.path)
    base = model.path.to_s.empty? ? 'modelo' : File.basename(model.path, '.skp')
    destino = File.join(pasta, "#{base}_estrutura.json")
    File.write(destino, JSON.pretty_generate(saida), encoding: 'UTF-8')
    puts "EVA: estrutura salva em #{destino} (#{ctx[:nos].size} peças, #{ctx[:cotas].size} cotas, #{saida[:cenas].size} cenas)"
    destino
  rescue => e
    puts "EVA: falhou (#{e.class}: #{e.message})"
    nil
  end
end

EvaExtrair.rodar
