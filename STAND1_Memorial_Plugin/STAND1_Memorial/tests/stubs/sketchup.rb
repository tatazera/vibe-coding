# encoding: UTF-8
# Dublê mínimo da API do SketchUp para testar o motor fora do programa.
$LOADED_FEATURES << 'sketchup.rb'
module Sketchup
  @defaults = {}
  def self.read_default(sec, key, padrao = nil); @defaults.fetch("#{sec}/#{key}", padrao); end
  def self.write_default(sec, key, v); @defaults["#{sec}/#{key}"] = v; end
  def self.defaults; @defaults; end
  def self.active_model; @model; end
  def self.model=(m); @model = m; end
  def self.send_action(*); end
  def self.register_extension(*); end
  class Transformation
    def initialize(a = nil); @a = a || [1.0,0,0,0, 0,1.0,0,0, 0,0,1.0,0, 0,0,0,1.0]; end
    def to_a; @a; end
    def *(o); o; end
  end
  class Layer; attr_reader :name; def initialize(n); @name = n; end; end
  class Color; def initialize(*); end; end
  class Material
    attr_reader :name; def initialize(n); @name = n; end
    def display_name; @name; end
    def color; Struct.new(:red, :green, :blue).new(10, 10, 10); end
  end
  class Face; attr_accessor :area, :material, :back_material; end
  class Bounds; attr_reader :width, :height, :depth; def initialize(w, h, d); @width, @height, @depth = w, h, d; end; end
  class Entity
    @@pid = 100
    attr_accessor :layer, :material
    attr_reader :persistent_id
    def initialize; @attrs = {}; @persistent_id = (@@pid += 1); @layer = nil; @valid = true; end
    def get_attribute(d, k, padrao = nil); @attrs.fetch([d, k], padrao); end
    def set_attribute(d, k, v); @attrs[[d, k]] = v; end
    def delete_attribute(d, k); @attrs.delete([d, k]); end
    def valid?; @valid; end
    def visible?; true; end
  end
  class ComponentDefinition < Entity
    attr_accessor :name, :entities
    def initialize(name, w, h, d, ents = [])
      super(); @name = name; @entities = ents; @b = Bounds.new(w, h, d); @instances = []
    end
    def bounds; @b; end
    def instances; @instances; end
  end
  class ComponentInstance < Entity
    attr_reader :definition, :transformation
    def initialize(defn, tag = nil)
      super(); @definition = defn; @transformation = Transformation.new
      @layer = Layer.new(tag) if tag; defn.instances << self
    end
  end
  class Group < Entity
    attr_accessor :name, :entities
    attr_reader :definition, :transformation
    def initialize(name, ents = [], tag = nil, w = 39.37, h = 39.37, d = 39.37)
      super(); @name = name; @entities = ents; @transformation = Transformation.new
      @definition = ComponentDefinition.new("", w, h, d, ents); @layer = Layer.new(tag) if tag
    end
    def model; Sketchup.active_model; end
  end
  class Selection
    def initialize; @l = []; end
    def to_a; @l.dup; end
    def clear; @l.clear; end
    def add(e); @l << e; end
    def each(&b); @l.each(&b); end
    def include?(e); @l.include?(e); end
  end
  class View; def zoom(*); end; end
  class Model
    attr_reader :entities, :selection, :active_view, :ops
    def initialize(ents); @entities = ents; @selection = Selection.new; @active_view = View.new; @attrs = {}; @ops = []; end
    def get_attribute(d, k, p = nil); @attrs.fetch([d, k], p); end
    def set_attribute(d, k, v); @attrs[[d, k]] = v; end
    def start_operation(n, *); @ops << [:start, n]; end
    def commit_operation; @ops << [:commit]; end
    def abort_operation; @ops << [:abort]; end
    def active_path; nil; end
    def title; "Teste"; end
    def path; ""; end
    def layers; []; end
  end
end
module UI
  class Command; def initialize(*); end; %w[tooltip= status_bar_text= menu_text= small_icon= large_icon=].each { |m| define_method(m) { |*| } }; end
  class Toolbar; def initialize(*); end; def add_item(*); end; def restore; end; end
  class Menu; def add_item(*); end; end
  def self.menu(*); Menu.new; end
  def self.messagebox(*); end
  def self.start_timer(*); end
  class HtmlDialog; end
end
def file_loaded?(*); false; end
def file_loaded(*); end
