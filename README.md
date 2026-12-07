# Shopify のテーマの直し（見本・Liquid）

架空の器の店「やちむん工房 ほたる」の Shopify テーマで見つかった **5つの不具合**を直した見本です。
直す前（`before/`）と直したあと（`theme/`）を残し、同じ架空のデータで描画して、**直したことをテストで確かめています**。

> **見本です。** ストア・商品・値段・画像はすべて架空です（画像は、この見本のために描いた単純な図形）。
> **この Mac では、Shopify が出している Liquid の本体（`liquid` gem 5.14.0）で手元で描画するところまで確かめました。** 本物の Shopify のストアでは動かしていません（ストアもアカウントも作っていません）。

## デモ

`docs/index.html`（公開していません。公開したら URL をここに書きます。ファイルを直接開いても見られます）

直したことの一覧から、直す前と直したあとのページを見比べられます。

| PC | スマートフォン |
| --- | --- |
| ![直したことの一覧](docs/images/screenshot-desktop-fixes.png) | ![直す前のカート：4,840円なのに送料無料と出る](docs/images/screenshot-mobile-cart-before.png) |
| ![直したあとの予約のマグ](docs/images/screenshot-desktop-mug-after.png) | ![直したあとのカート：あと ¥160](docs/images/screenshot-mobile-cart-after.png) |

## 直したこと

| # | ファイル | 直す前に起きていたこと | 直し方 |
| --- | --- | --- | --- |
| 1 | `snippets/free-shipping-bar.liquid` | 4,840円のカートで「送料無料になりました」と出ていた | `cart.total_price` は「通貨のいちばん小さい単位」（円も 1円 = 100）。設定の金額を 100 倍してから比べ、表示は `money` に任せる |
| 2 | `sections/main-product.liquid` | 「在庫切れでも売る」設定の商品が「売り切れ」になり、予約を受けられなかった | 買えるかは `variant.available` で決める。在庫0で買えるときは「予約」と出す |
| 3 | `snippets/price.liquid` | 元の値段が今の値段と同じでも「セール」と出ていた | `compare_at_price > price` のときだけ出す |
| 4 | `snippets/product-jsonld.liquid` | 商品名に `"` があると JSON-LD が壊れていた。値段が100倍で出ていた | 文字は `json` フィルターを通す。値段は 100 で割る |
| 5 | `sections/main-product.liquid` | 幅 2000 の画像を alt・幅・高さなしで出し、最初に見える1枚目まで `loading="lazy"` にしていた | `image_url` ＋ `image_tag` で srcset・width・height・alt を出す。1枚目は遅らせない |

ちがいは `diff -ru before theme` で見られます（4つのファイルだけ。テストでも確かめています）。

## 使うとこうなる

「セールでもないのにセールと出ている」「送料無料の表示がおかしい」「予約の商品が買えない」と、お客さんから問い合わせが来ている店を例にします。
テーマの中の原因の所だけを直し、直す前と直したあとを同じデータで見比べられる形で渡すので、店の人は**どこが・なぜ変わったか**を確かめてから、本番のテーマに入れられます。
**問い合わせがどれだけ減るかは測っていません**（本物の店で使っていないため）。

## 手元で描画する仕組み

- Liquid の本体は Shopify が出している `liquid` gem（5.14.0）です
- **Shopify だけのフィルター**（`money`・`image_url`・`image_tag`・`t`・`json`・`asset_url`・`stylesheet_tag`）は、公式の文書を読んで `lib/theme_renderer.rb` に書いた**まね**です
  - `image_tag` の srcset の幅（352・832・1200・1600）は、公式に一覧が無いので、この見本で決めました
  - 値段の形は「¥{{amount_no_decimals_with_comma_separator}}」に決めています（本物では、ストアの設定で決まる）
- `{% schema %}` は読んで、設定の初期値に使います。テンプレートは JSON（`templates/*.json`）の `order` の順に、セクションを並べます
- 知らないフィルターはエラーにします（書きまちがいを見のがさないため）

## 読んだ公式の文書（2026-12-07、shopify.dev）

- Liquid のフィルター：`money`、`image_url`（width か height が要る、最大 5760、`?width=` で付く）、`image_tag`（width・height と srcset が自動で付く、下のほうの画像は lazy、alt は画像の説明か商品名）
- Liquid のオブジェクト：`variant`（`price`・`compare_at_price` は通貨のいちばん小さい単位、`available`、`inventory_policy` は `continue` か `deny`）、`cart`（`total_price` も同じ単位）
- テーマの作り：セクションの schema（`tag` に使えるもの、設定の id は重ならない、訳は `t:`）

## 検査（Theme Check の代わり）

本物の Theme Check（Shopify CLI に入っている）は使っていません。代わりに、この見本で要る所だけを確かめる `bin/check` を書きました。

- `t` の訳が `locales/ja.default.json` にあるか、schema の訳が `ja.default.schema.json` にあるか
- `<img>` を直に書いていないか
- `<script>` の中の出力が `json` を通っているか
- 値段を `money` を通さずに出していないか
- セクションの schema が JSON として読めるか、`tag` が決まりの中か、設定の id が重なっていないか

`theme/` は0件、`before/` は5件見つかります。

## できないこと

- 本物の Shopify のストアに入れること（手順は `運用の手順.md`）
- テーマの全部（このテーマは、商品のページとカートだけの小さなもの）
- 本物の Theme Check の全部の決まり

## 確かめていないこと

- **本物の Shopify のストアでは動かしていません。** Shopify のフィルター・オブジェクトは、文書を読んで作ったまねです。本物の `image_tag` が出す srcset の幅、`money` の形は、本物とちがいます
- テーマエディター（管理画面）で、設定や訳がどう見えるか
- Shopify CLI の `theme check`・`theme dev`
- 円以外の通貨、多言語

## 使い方

Ruby 4.0（作ったのは 4.0.10）と bundler。

```bash
bundle install
```

```bash
bin/test
```

```bash
bin/check
```

```bash
bin/check before
```

```bash
bundle exec bin/build-demo
```

## 作り

| ファイル | 中身 |
| --- | --- |
| `theme/` | 直したあとのテーマ（layout・sections・snippets・templates・config・locales・assets） |
| `before/` | 直す前のテーマ（比べるために残している） |
| `lib/theme_renderer.rb` | 手元で描画する仕組み（Shopify のフィルターのまね） |
| `lib/store.rb` | 架空のデータ（`fixtures/store.json`）を product・cart の形にする |
| `lib/theme_lint.rb`・`bin/check` | 検査 |
| `bin/build-demo` | デモのページを `docs/` に書き出す |
| `test/` | テスト |

## テスト

```bash
bin/test
```

minitest で 22件（フィルターのまね 6・直したこと 16）が通ることを確かめました（2026-12-07、Ruby 4.0.10）。

## 入れたもの

`liquid` 5.14.0 と、それが要る `bigdecimal`・`strscan`・`base64`。テストのときだけ `minitest` 6.0.0（と `prism`）。どれも rubygems.org の公式で、sha256 は `Gemfile.lock` にあります。

## ライセンス

MIT（`LICENSE`）
