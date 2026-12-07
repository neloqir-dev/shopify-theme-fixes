# frozen_string_literal: true

require_relative "test_helper"

# 直す前（before）と直したあと（theme）を同じデータで描画し、直したことを確かめる
class ThemeTest < Minitest::Test
  include RenderHelpers

  # 直し1：送料無料まであといくら（cart.total_price は 1円 = 100）
  def test_送料無料まで_直したあとは正しい残りの金額
    html = cart_page("theme", [line("bowl", 4201), line("mug", 4301)]) # 1,980 + 2,860 = 4,840円
    assert_includes html, "あと ¥160 で送料無料です。"
    assert_includes html, "¥4,840"
  end

  def test_送料無料まで_直す前は届いていないのに送料無料と出ていた
    html = cart_page("before", [line("bowl", 4201), line("mug", 4301)])
    assert_includes html, "送料無料になりました。"
  end

  def test_送料無料まで_こえたとき・空のとき・設定が0のとき
    assert_includes cart_page("theme", [line("plate", 4102), line("bowl", 4201)]), "送料無料になりました。"
    assert_includes cart_page("theme", []), "あと ¥5,000 で送料無料です。"
    data = Marshal.load(Marshal.dump(DATA))
    r = ThemeRenderer.new(File.join(ROOT, "theme"))
    r.instance_variable_get(:@settings)["free_shipping_threshold"] = 0
    refute_includes r.render("cart", "cart" => Store.cart(data, [line("bowl", 4201)]), "shop" => data["shop"]), "free-shipping"
  end

  # 直し2：セールの表示
  def test_セール_元の値段が同じなら出さない
    refute_includes product_page("theme", "mug"), "badge--sale"
    assert_includes product_page("before", "mug"), "badge--sale"
  end

  def test_セール_本当に安いときは両方とも出す
    %w[theme before].each do |w|
      html = product_page(w, "bowl")
      assert_includes html, "badge--sale"
      assert_includes html, "<s class=\"price__was\">¥2,640</s>"
    end
  end

  # 直し3：買えるかどうか（variant.available）
  def test_在庫0でも予約を受けるなら買える
    html = product_page("theme", "mug")
    assert_match(/<button type="submit" name="add" class="button">カートに入れる/, html)
    assert_includes html, "予約"
    before = product_page("before", "mug")
    assert_match(/<button type="button" class="button" disabled>売り切れ/, before)
  end

  def test_本当の売り切れは両方とも買えない
    %w[theme before].each do |w|
      html = product_page(w, "dachibin")
      assert_match(/disabled>売り切れ/, html)
      refute_includes html, 'name="add"'
    end
  end

  def test_色ちがいの売り切れは選べない
    html = product_page("theme", "plate")
    assert_match(%r{<option value="4101"\s+disabled>\s*青（売り切れ）}, html)
    assert_match(/<option value="4102" selected>/, html)
  end

  # 直し4：JSON-LD
  def test_JSON_LD_直したあとは読める_値段は円
    ld = JSON.parse(jsonld(product_page("theme", "bowl")))
    assert_equal 'マカイ "うりずん" 茶わん', ld["name"]
    assert_equal 1980.0, ld["offers"]["price"]
    assert_equal "JPY", ld["offers"]["priceCurrency"]
    assert_equal "https://schema.org/SoldOut", JSON.parse(jsonld(product_page("theme", "dachibin")))["offers"]["availability"]
  end

  def test_JSON_LD_直す前は商品名の引用符で壊れ_値段は100倍だった
    assert_raises(JSON::ParserError) { JSON.parse(jsonld(product_page("before", "bowl"))) }
    assert_equal 286000, JSON.parse(jsonld(product_page("before", "mug")))["offers"]["price"]
  end

  # 直し5：画像
  def test_画像_1枚目は遅らせず_大きさと_alt_がある
    imgs = product_page("theme", "plate").scan(/<img [^>]+>/)
    assert_equal 2, imgs.size
    assert_includes imgs[0], 'loading="eager"'
    assert_includes imgs[0], 'fetchpriority="high"'
    assert_includes imgs[0], 'width="1200" height="900"'
    assert_includes imgs[0], 'alt="青い唐草の5寸皿を、上から見たところ"'
    assert_includes imgs[1], 'loading="lazy"'
    assert_includes imgs[1], 'alt="やちむん 5寸皿"', "alt が空の画像は商品名"
    imgs.each { |i| assert_includes i, "srcset=" }
  end

  def test_画像_直す前は_alt_も大きさも無く_1枚目まで遅らせていた
    img = product_page("before", "plate")[/<img [^>]+>/]
    refute_includes img, "alt="
    refute_includes img, " width=\""
    assert_includes img, 'loading="lazy"'
    assert_includes img, "width=2000"
  end

  # そのほか
  def test_商品名の_HTML_は文字として出す
    data = Marshal.load(Marshal.dump(DATA))
    data["products"]["bowl"]["title"] = "<script>alert(1)</script>"
    html = product_page("theme", "bowl", data: data)
    assert_includes html, "<h1 class=\"product__title\">&lt;script&gt;alert(1)&lt;/script&gt;</h1>"
    refute_includes jsonld(html), "</script>"
  end

  def test_セクションの設定の初期値は_schema_から
    assert_equal 3, renderer("theme").section_schema("main-product")["settings"].first["default"]
  end

  def test_検査_直したあとは0件_直す前は5件
    assert_empty ThemeLint.run(File.join(ROOT, "theme"))
    assert_equal 5, ThemeLint.run(File.join(ROOT, "before")).size
  end

  def test_直す前と直したあとのちがいは5つのファイルだけ
    changed = Dir.chdir(File.join(ROOT, "theme")) { Dir["**/*"].select { |f| File.file?(f) } }
                 .reject { |f| File.read(File.join(ROOT, "theme", f)) == File.read(File.join(ROOT, "before", f)) }
    assert_equal %w[sections/main-product.liquid snippets/free-shipping-bar.liquid snippets/price.liquid snippets/product-jsonld.liquid], changed.sort
  end
end
