# frozen_string_literal: true

require_relative "test_helper"

class FiltersTest < Minitest::Test
  def render(src, assigns = {})
    r = ThemeRenderer.new(File.join(ROOT, "theme"))
    env = r.instance_variable_get(:@env)
    Liquid::Template.parse(src, environment: env).render!(assigns, registers: { money_format: "¥{{amount_no_decimals_with_comma_separator}}", locale: JSON.parse(File.read(File.join(ROOT, "theme/locales/ja.default.json"))), asset_base: "assets/", last_images: assigns["imgs"] || [] }, strict_filters: true)
  end

  def test_money_は円も_100_で割る
    assert_equal "¥1,980", render("{{ 198000 | money }}")
    assert_equal "¥15,400", render("{{ 1540000 | money }}")
    assert_equal "¥0", render("{{ 0 | money }}")
    assert_equal "¥-160", render("{{ -16000 | money }}")
    assert_equal "¥1,980 JPY", render("{{ 198000 | money_with_currency }}")
  end

  def test_image_url_は幅か高さが要る
    img = { "src" => "//cdn.example.invalid/a.svg", "width" => 1600, "height" => 1200 }
    assert_equal "//cdn.example.invalid/a.svg?width=400", render("{{ i | image_url: width: 400 }}", "i" => img)
    assert_raises(Liquid::ArgumentError) { render("{{ i | image_url }}", "i" => img) }
  end

  def test_image_tag_は_srcset_と大きさと_alt_を出す
    img = { "src" => "//cdn.example.invalid/a.svg", "width" => 1600, "height" => 1200, "alt" => "皿", "product_title" => "x" }
    html = render("{{ i | image_url: width: 1000 | image_tag: sizes: '100vw' }}", "i" => img, "imgs" => [img])
    assert_includes html, 'width="1000" height="750"'
    assert_includes html, 'alt="皿"'
    assert_includes html, 'loading="lazy"'
    assert_includes html, 'sizes="100vw"'
    assert_includes html, "a.svg?width=352 352w, //cdn.example.invalid/a.svg?width=832 832w, //cdn.example.invalid/a.svg?width=1000 1000w"
  end

  def test_t_は訳と差しこみ_無いキーは分かるように
    assert_equal "あと ¥160 で送料無料です。", render("{{ 'cart.free_shipping.remaining' | t: amount: '¥160' }}")
    assert_equal "translation missing: ja.nope", render("{{ 'nope' | t }}")
  end

  def test_json_は_script_を閉じさせない
    assert_equal %("a\\"b<\\/script>"), render("{{ s | json }}", "s" => 'a"b</script>')
  end

  def test_知らないフィルターはエラーにする
    assert_raises(Liquid::UndefinedFilter) { render("{{ 1 | no_such_filter }}") }
  end
end
