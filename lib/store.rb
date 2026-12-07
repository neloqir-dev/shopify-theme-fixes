# frozen_string_literal: true

require "json"
Encoding.default_external = Encoding::UTF_8 # 手元の LANG に左右されないように

# fixtures/store.json を、Liquid に渡す形（product・cart）にする
module Store
  module_function

  def load(path = File.expand_path("../fixtures/store.json", __dir__)) = JSON.parse(File.read(path))

  def product(data, handle, variant_id: nil)
    p = Marshal.load(Marshal.dump(data["products"].fetch(handle)))
    vid = variant_id || p["selected_variant_id"]
    selected = p["variants"].find { |v| v["id"] == vid } || p["variants"].find { |v| v["available"] } || p["variants"].first
    p["selected_or_first_available_variant"] = selected
    p["first_available_variant"] = p["variants"].find { |v| v["available"] }
    p["featured_image"] = p["images"].first
    p["price"] = p["variants"].map { |v| v["price"] }.min
    p
  end

  def cart(data, items = data["cart"]["items"])
    lines = items.map do |i|
      prod = product(data, i["product_handle"], variant_id: i["variant_id"])
      variant = prod["variants"].find { |v| v["id"] == i["variant_id"] }
      { "product" => prod, "variant" => variant, "quantity" => i["quantity"], "final_line_price" => variant["price"] * i["quantity"] }
    end
    {
      "currency" => data["cart"]["currency"],
      "items" => lines,
      "item_count" => lines.sum { |l| l["quantity"] },
      "total_price" => lines.sum { |l| l["final_line_price"] },
    }
  end
end
