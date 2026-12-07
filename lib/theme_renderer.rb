# frozen_string_literal: true

require "json"
Encoding.default_external = Encoding::UTF_8 # 手元の LANG に左右されないように
require "cgi"
require "liquid"

# Shopify のテーマを、手元で Liquid（Shopify の liquid gem）で描画するための、小さな代わり。
#
# 本物の Shopify とちがう所（README の「確かめていないこと」にも書いた）：
# - Shopify だけのフィルター（money・image_url・image_tag・t・json・asset_url など）は、公式の文書を読んで
#   ここで書いたまね。とくに image_tag の srcset の幅は、公式に一覧が無いので、この見本で決めた。
# - オブジェクト（product・cart など）は、fixtures の JSON をそのまま渡しているだけ。
# - {% schema %} は読んで設定の初期値に使い、{% stylesheet %}・{% javascript %} は何も出さない。
class ThemeRenderer
  SRCSET_WIDTHS = [352, 832, 1200, 1600].freeze # この見本で決めた幅（公式の一覧ではない）

  class SchemaTag < Liquid::Raw
    def render_to_output_buffer(_context, output) = output
  end

  class SnippetFileSystem
    def initialize(dir) = @dir = dir

    def read_template_file(name)
      raise Liquid::FileSystemError, "snippet の名前がおかしい：#{name}" unless name.match?(/\A[a-z0-9_-]+\z/)

      path = File.join(@dir, "snippets", "#{name}.liquid")
      raise Liquid::FileSystemError, "snippet が無い：#{name}" unless File.file?(path)

      File.read(path)
    end
  end

  module ShopifyFilters
    # 値段は「通貨のいちばん小さい単位」で来る（円も 1円 = 100。Shopify の文書による）
    def money(amount)
      return "" if amount.nil?

      yen = (amount.to_i / 100.0).round
      fmt = @context.registers[:money_format]
      sign = yen.negative? ? "-" : ""
      fmt.gsub(/\{\{\s*amount_no_decimals_with_comma_separator\s*\}\}/, sign + yen.abs.to_s.reverse.scan(/\d{1,3}/).join(",").reverse)
    end

    def money_with_currency(amount) = "#{money(amount)} JPY"

    def image_url(image, opts = {})
      width = opts["width"]
      height = opts["height"]
      raise Liquid::ArgumentError, "image_url には width か height が要る" if width.nil? && height.nil?

      src = image.is_a?(Hash) ? (image["src"] || image.dig("featured_image", "src")) : image.to_s
      return "" if src.nil? || src.empty?

      query = []
      query << "width=#{width}" if width
      query << "height=#{height}" if height
      "#{src}#{src.include?('?') ? '&' : '?'}#{query.join('&')}"
    end

    # image_url のあとに使う。width・height・srcset・alt・loading を出す
    def image_tag(url, options = {})
      opts = options.transform_keys(&:to_s)
      image = @context.registers[:last_images]&.find { |i| url.start_with?(i["src"].to_s) } || {}
      max_w = url[/[?&]width=(\d+)/, 1]&.to_i || image["width"].to_i
      ratio = image["width"].to_f.positive? ? image["height"].to_f / image["width"].to_f : 1.0
      base = url.sub(/[?&]width=\d+/, "")
      widths = (SRCSET_WIDTHS.select { |w| w < max_w } + [max_w]).uniq
      srcset = widths.map { |w| "#{base}#{base.include?('?') ? '&' : '?'}width=#{w} #{w}w" }.join(", ")
      attrs = {
        "src" => url,
        "alt" => opts.fetch("alt", image["alt"].to_s.empty? ? image["product_title"].to_s : image["alt"]),
        "srcset" => srcset,
        "width" => max_w,
        "height" => (max_w * ratio).round,
        "loading" => opts.fetch("loading", "lazy"),
      }
      %w[sizes class fetchpriority].each { |k| attrs[k] = opts[k] if opts[k] }
      "<img #{attrs.map { |k, v| %(#{k}="#{CGI.escapeHTML(v.to_s)}") }.join(' ')}>"
    end

    def t(key, vars = {})
      text = key.to_s.split(".").reduce(@context.registers[:locale]) { |h, k| h.is_a?(Hash) ? h[k] : nil }
      return "translation missing: ja.#{key}" unless text.is_a?(String)

      vars.reduce(text) { |s, (k, v)| s.gsub(/\{\{\s*#{Regexp.escape(k.to_s)}\s*\}\}/, v.to_s) }
    end

    # <script> の中に置いても閉じられないよう、"</" はエスケープする
    def json(value) = JSON.generate(value, quirks_mode: true).gsub("</", '<\/')

    def asset_url(name) = "#{@context.registers[:asset_base]}#{name}"
    def stylesheet_tag(url) = %(<link rel="stylesheet" href="#{CGI.escapeHTML(url)}" media="all">)
  end

  attr_reader :dir

  def initialize(dir, asset_base: "assets/", money_format: "¥{{amount_no_decimals_with_comma_separator}}")
    @dir = dir
    @asset_base = asset_base
    @money_format = money_format
    @env = Liquid::Environment.build(file_system: SnippetFileSystem.new(dir), error_mode: :strict) do |e|
      e.register_tag("schema", SchemaTag)
      e.register_tag("stylesheet", SchemaTag)
      e.register_tag("javascript", SchemaTag)
      e.register_filter(ShopifyFilters)
    end
    @locale = JSON.parse(File.read(File.join(dir, "locales", "ja.default.json")))
    @settings = JSON.parse(File.read(File.join(dir, "config", "settings_data.json")))["current"]
  end

  # template（"product" など）を描画して HTML を返す
  def render(template, assigns)
    data = JSON.parse(File.read(File.join(dir, "templates", "#{template}.json")))
    body = data["order"].map do |id|
      sec = data["sections"].fetch(id)
      render_section(sec["type"], id, sec["settings"] || {}, assigns)
    end.join("\n")
    page_title = assigns.dig("product", "title") || t_key("cart.title")
    render_file(File.join(dir, "layout", "theme.liquid"), assigns.merge("content_for_layout" => body, "page_title" => page_title))
  end

  def section_schema(type)
    src = File.read(File.join(dir, "sections", "#{type}.liquid"))
    m = src.match(/\{%-?\s*schema\s*-?%\}(.*?)\{%-?\s*endschema\s*-?%\}/m)
    m ? JSON.parse(m[1]) : {}
  end

  private

  def t_key(key) = key.split(".").reduce(@locale) { |h, k| h.is_a?(Hash) ? h[k] : nil }

  def render_section(type, id, settings, assigns)
    schema = section_schema(type)
    defaults = (schema["settings"] || []).to_h { |s| [s["id"], s["default"]] }
    section = { "id" => "template--#{id}", "settings" => defaults.merge(settings) }
    html = render_file(File.join(dir, "sections", "#{type}.liquid"), assigns.merge("section" => section))
    tag = schema["tag"] || "div"
    klass = ["shopify-section", schema["class"]].compact.join(" ")
    %(<#{tag} id="shopify-section-#{section['id']}" class="#{klass}">#{html}</#{tag}>)
  end

  def render_file(path, assigns)
    template = Liquid::Template.parse(File.read(path), environment: @env, line_numbers: true)
    images = Array(assigns.dig("product", "images")).map { |i| i.merge("product_title" => assigns.dig("product", "title")) }
    registers = { money_format: @money_format, locale: @locale, asset_base: @asset_base, last_images: images }
    out = template.render!(
      { "settings" => @settings, "routes" => ROUTES }.merge(assigns),
      registers: registers, strict_variables: false, strict_filters: true,
    )
    out
  end

  ROUTES = { "root_url" => "index.html", "cart_url" => "cart.html", "cart_add_url" => "/cart/add" }.freeze
end
