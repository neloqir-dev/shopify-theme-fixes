# frozen_string_literal: true

require "minitest/autorun"
require "json"
require_relative "../lib/theme_renderer"
require_relative "../lib/store"
require_relative "../lib/theme_lint"

ROOT = File.expand_path("..", __dir__)
DATA = Store.load

module RenderHelpers
  def renderer(which) = (@renderers ||= {})[which] ||= ThemeRenderer.new(File.join(ROOT, which))

  def product_page(which, handle, variant_id: nil, data: DATA)
    renderer(which).render("product", "product" => Store.product(data, handle, variant_id: variant_id), "cart" => Store.cart(data), "shop" => data["shop"])
  end

  def cart_page(which, items, data: DATA)
    renderer(which).render("cart", "cart" => Store.cart(data, items), "shop" => data["shop"])
  end

  def jsonld(html) = html[%r{<script type="application/ld\+json">(.*?)</script>}m, 1]
  def line(h, v, q = 1) = { "product_handle" => h, "variant_id" => v, "quantity" => q }
end
