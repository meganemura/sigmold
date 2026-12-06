# sigmold

Ruby のクラスを、先に RBS のシグネチャとテストで形づくり、コードはあとから流し込みます。
sigmold はその鋳型を調べます。
`sig/` もテストも `lib/` も、書くのはコーディングエージェントです。
人は `sig/` とテストだけをレビューし、`lib/` がその鋳型に収まっているかは sigmold が調べます。

## 進め方

1. エージェントが `sig/` にシグネチャを書き、テストを書きます。本体はそれぞれ `Sigmold.hole("名前")` にしておきます。人は `sigmold review` でそれをレビューします。
2. `sigmold holes` が、穴ごとになるべき型と、そこで使える変数をエージェントに教えます。
3. 穴が埋まったら、`sigmold check` が通る必要があります。コードを鋳型に合わせて調べます。
   - **holes**: 穴が残っていない。
   - **strict**: コードが型をすり抜ける道がない。
   - **surface**: `sig/` が `lib/` の public なメソッドをすべて、それだけを見せている。
   - **calls**: テストが通り、`sig/` にあるものだけを呼び、そのすべてを呼んでいる。
4. `sigmold pour` は、鋳型がコードを決めきっているかを確かめます。ファイルを隠し、エージェントに `sig/` とテストだけから書き直させ、元のコードと各書き直しに同じ乱数の呼び出しを流します。分かれた所が、持ち主への問いです。Ruby の呼び出しと、各版が何をしたかで出ます。約束にする(答えごとのテストが報告に出るので、エージェントがそれを足し、持ち主がレビューする)か、自由にするかを決めます。

## コマンド

- `sigmold check [DIR]` は、`sigmold.yml` の通りに holes、strict、surface、calls を走らせます。

  ```yaml
  namespace: Shop                     # sig/ が形づくるモジュール
  test: ruby -Ilib test/cart_test.rb  # テストを走らせるコマンド
  # require: shop                     # lib/ から読み込む名前が違うとき
  # sig: [sig]                        # シグネチャのフォルダ
  ```

- `sigmold holes [DIR]` は、穴ごとに Steep が求める型と、そこで使えるローカル変数を出します。
- `sigmold strict [DIR]` は、どのレベルの Steep の診断も、型コメントの `untyped`、`steep:ignore`、public なシグネチャの `untyped` も出します。Steepfile の既定では `case/in`(UnsupportedSyntax)はヒントとしか出ず、その中身を Steep は検査しません。シグネチャの `untyped` がわざとなら、`%a{sigmold:untyped}` を付けます。
- `sigmold surface NAMESPACE` は、`lib/` では public なのに `sig/` にないメソッドと、`sig/` では public なのに `lib/` では private なメソッドを出します。rbs-inline は `private_class_method :name` を読まないので、後者は起こります。
- `sigmold calls NAMESPACE -- テストのコマンド` は、テストを走らせ、テストが呼んだのに `sig/` が public と言っていない NAMESPACE のメソッドと、どのテストも呼んでいない宣言済みのメソッドを出します。テストの要らないものには `%a{sigmold:untested}` を付けます。
- `sigmold pour FILE --sig SIG --agent CMD --into DIR --test CMD --const CLASS [--times N]` は、FILE を N 回(既定は 2 回)書き直させます。毎回、FILE を除き SIG を公開面だけにしたチェックアウトの写しを使います。CMD は指示を標準入力と `SIGMOLD_BRIEF` で受け取ります。エージェントは、自分のコードの非公開の部分を SIG の `private` 行のあとに書いてよく、それでコードが `strict` を通ります。公開の部分を変えた書き直しは数えません。テストが通った書き直しを、`gaps` と同じように比べます。元のコードと比べますが、FILE がまだ穴だけなら書き直し同士で比べます。
- `sigmold gaps --const CLASS original=PATH rewrite=PATH...` は、どの版にも同じ乱数の呼び出しを流し、分かれた所をまとめます。呼び出しはシグネチャから作ります。まず `new`、次に public なインスタンスメソッドと特異メソッドを、引数の型から作った値で呼びます(モジュールは自分のメソッドだけ)。返ってきた名前空間のオブジェクトは、その読み出しメソッドが返す値で比べます。エラーはクラスで比べます。メッセージも比べるときは `--messages` を付けます。自由にする所はシグネチャに書くので、レビューする人は約束と並べて見られます。クラスの上に `%a{sigmold:free: new -> raises ArgumentError}`、メソッドに `%a{sigmold:free: returns}` と書きます。`--free FILE` にも、キーか所を 1 行ずつ書けます。`--explorer E.rb` を渡すと、作った呼び出しの代わりに自分の呼び出しを使います。
- `sigmold review [BASE [HEAD]] [--sig DIR]... [--tests DIR]...` は、BASE(既定は `HEAD`)から HEAD(既定は作業中のファイル)までの間で、人がレビューするものを見せます。`sig/` の公開部分とテスト(既定は `test/` と `spec/`)の差分です。公開のシグネチャが名前を出す依存が増減したら、`+ Shop::Cart -> Shop::Coupon` のように出します。`lib/` の変わったファイルと、非公開部分だけが変わったシグネチャは、名前だけを出します。
- `sigmold deps [--sig DIR]...` は、クラスごとに、公開のシグネチャが名前を出す他のクラスを並べます。C++ のヘッダーで include を読むのと同じです。依存が循環していれば 1 で終わります。
- `sigmold hide FILE --sig SIG --into DIR` は、`pour` がエージェントに渡す写しを作り、指示を出します。

どのコマンドも、何か見つけたら終了コード 1 なので、CI で「なし」を求められます。

## 例

`examples/shop` は `sigmold check` が通る鋳型です。
2 つのエージェントが、ここから `lib/shop.rb` を流し込みました。

```
$ sigmold pour lib/shop.rb --sig sig/shop.rbs --agent "claude -p --permission-mode acceptEdits" \
    --into /tmp/pour --test "ruby -Ilib test/cart_test.rb" --const Shop::Cart
rewrite1: written, tests pass (/tmp/pour/rewrite1/lib/shop.rb)
rewrite2: written, tests pass (/tmp/pour/rewrite2/lib/shop.rb)

2000 runs, 56 differ, 1 questions

1. What should the last line do? 56 runs part here.
     cart = Shop::Cart.new
     cart.add(Shop::Item.new(name: "b", price: 7), 8)
     cart.add(Shop::Item.new(name: "b", price: -1), 12)
     cart.total
   original: => -20
   rewrite1, rewrite2: => 44
   the rewrites agree and the original differs: check the original
   To make one the contract, a test:
     like original:
       cart = Shop::Cart.new
       cart.add(Shop::Item.new(name: "b", price: 7), 8)
       cart.add(Shop::Item.new(name: "b", price: -1), 12)
       assert_equal(-20, cart.total)
     like rewrite1, rewrite2:
       cart = Shop::Cart.new
       cart.add(Shop::Item.new(name: "b", price: 7), 8)
       cart.add(Shop::Item.new(name: "b", price: -1), 12)
       assert_equal(44, cart.total)
   To leave it free, write this above the class in sig/:
     %a{sigmold:free: total -> returns}
```

シグネチャには「カートにある品を足すと数が増える」とありましたが、「同じ品」が何かは書いていませんでした。
元のコードは名前で行をまとめて最新の値段を使い、2 つのエージェントは品全体でまとめました。
持ち主はエージェントの読み方を選びました。
エージェントがそれをシグネチャに書き、報告にあったテストを足し、持ち主は `sigmold review` でそれをレビューしました。
そのあと 3 回書き直させると、3000 回の呼び出しすべてで元のコードと一致しました。
この鋳型は、このクラスを決めきっています。

## コードの中で

```ruby
# @rbs (Array[Item], Integer?) -> Integer
def total(items, coupon)
  Sigmold.hole("total")      # Steep: ::Sigmold::Hole は ::Integer にできない
end

# @rbs (Circle | Rect | Tri) -> Integer
def area(shape)
  case shape
  when Circle then shape.r * shape.r * 3
  when Rect then shape.w * shape.h
  else Sigmold.absurd(shape) # Steep: ::Tri は bot に渡せない
  end
end
```

`raise NotImplementedError` は Steep を黙って通ります。
穴は型を教えてくれます。
Steep 2.1 は `case/in` を型検査しないので、全部の場合を書く分岐は `case/when` と `Sigmold.absurd` で書きます。

## 入れ方

```ruby
# Gemfile
gem "sigmold", require: false
gem "steep", require: false
```

```ruby
# Steepfile
target :lib do
  signature "sig"
  check "lib"
  library "sigmold" # the type of Sigmold.hole; the gem ships its signatures
end
```

`Sigmold.hole` を呼ぶコードには `require "sigmold/hole"` が要ります。
これは他に何も読み込みません。

## 必要なもの

Ruby 3.3 以上。
`holes`、`strict`、`check` は Steep の型検査の仕組みを読むので、プロジェクトのバンドルに `steep` が要ります。
`surface`、`calls`、`gaps` は `rbs` を使います。Steep と一緒に入ります。
sigmold 自体は実行時の依存を持ちません。

## ライセンス

MIT
