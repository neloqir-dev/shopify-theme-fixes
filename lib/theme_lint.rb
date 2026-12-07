# frozen_string_literal: true

require "json"
Encoding.default_external = Encoding::UTF_8

# Shopify の Theme Check の代わりに、この見本で要る所だけを確かめる小さな検査。
# （本物の Theme Check は Shopify CLI に入っている。この見本では入れていない）
module ThemeLint
  SECTION_TAGS = %w[article aside div footer header section].freeze
  module_function

  def run(dir)
    problems = []
    locale = JSON.parse(File.read(File.join(dir, "locales", "ja.default.json")))
    schema_locale = JSON.parse(File.read(File.join(dir, "locales", "ja.default.schema.json")))
    lookup = ->(h, key) { key.split(".").reduce(h) { |x, k| x.is_a?(Hash) ? x[k] : nil } }

    Dir[File.join(dir, "**", "*.json")].each do |f|
      JSON.parse(File.read(f))
    rescue JSON::ParserError => e
      problems << "#{rel(dir, f)}: JSON として読めない（#{e.message[0, 60]}）"
    end

    Dir[File.join(dir, "{layout,sections,snippets}", "*.liquid")].sort.each do |f|
      src = File.read(f)
      name = rel(dir, f)
      # 1. t フィルターのキーが、ja.default.json にあるか
      src.scan(/'([a-z0-9_.]+)'\s*\|\s*t\b/).flatten.uniq.each do |key|
        problems << "#{name}: 訳が無い：#{key}" unless lookup.(locale, key).is_a?(String)
      end
      # 2. <img> を直に書かない（width・height・alt が抜けやすい。image_tag を使う）
      problems << "#{name}: <img> を直に書いている（image_url と image_tag を使う）" if src.match?(/<img\b/)
      # 3. <script> の中の Liquid の出力は json フィルターを通す
      src.scan(%r{<script[^>]*>(.*?)</script>}m).flatten.each do |js|
        js.scan(/\{\{(.*?)\}\}/).flatten.each do |expr|
          problems << "#{name}: <script> の中で json を通していない：{{#{expr}}}" unless expr.match?(/\|\s*json\s*\z/)
        end
      end
      # 4. 値段らしいものを、money を通さずに出していない
      src.scan(/\{\{([^}]*(?:price|remaining)[^}]*)\}\}/).flatten.each do |expr|
        next if expr.match?(/\|\s*(money|json|t\b)/) || name.include?("jsonld")

        problems << "#{name}: 値段を money を通さずに出している：{{#{expr}}}"
      end
      # 5. セクションの schema の形
      next unless name.start_with?("sections/")

      m = src.match(/\{%-?\s*schema\s*-?%\}(.*?)\{%-?\s*endschema\s*-?%\}/m)
      if m.nil?
        problems << "#{name}: schema が無い"
        next
      end
      begin
        schema = JSON.parse(m[1])
      rescue JSON::ParserError
        problems << "#{name}: schema が JSON として読めない"
        next
      end
      problems << "#{name}: schema の tag が決まりの外：#{schema['tag']}" if schema["tag"] && !SECTION_TAGS.include?(schema["tag"])
      ids = (schema["settings"] || []).map { |s| s["id"] }
      problems << "#{name}: 設定の id が重なっている" if ids.uniq.size != ids.size
      (schema["settings"] || []).each do |s|
        problems << "#{name}: 設定に type・id・label が要る" unless s["type"] && s["id"] && s["label"]
      end
      [schema["name"], *(schema["settings"] || []).map { |s| s["label"] }].compact.each do |label|
        next unless label.start_with?("t:")

        problems << "#{name}: schema の訳が無い：#{label}" unless lookup.(schema_locale, label.delete_prefix("t:")).is_a?(String)
      end
    end
    problems
  end

  def rel(dir, f) = f.delete_prefix("#{dir}/")
end
