# sigmold

Ruby のクラスを、先に RBS のシグネチャとテストで形づくり、コードはあとから流し込みます。
sigmold はその鋳型を調べます。
まだ書かれていないコードの場所、シグネチャが本当の入口を示しているか、そして形がまだコードの振る舞いを決めきれていない所です。

人が `sig/` とテストを書いてレビューし、コーディングエージェントが `lib/` を書く、という進め方のための道具です。

## コマンド

- `sigmold holes [DIR]` は、コードに残った `Sigmold.hole("名前")` ごとに、Steep が求める型と、そこで使えるローカル変数の型を出します。穴が残っている間は終了コード 1 なので、CI で「穴なし」を求められます。
- `sigmold surface NAMESPACE` は、`lib/` では public なのに `sig/` にないメソッドと、`sig/` では public なのに `lib/` では private なメソッドを出します。rbs-inline は `private_class_method :name` を読まないので、後者は起こります。
- `sigmold hide FILE --sig SIG --into DIR` は、FILE を除いてチェックアウトを写し、SIG を公開面だけにして、シグネチャとテストだけから FILE を書き直すエージェントへの指示を出します。
- `sigmold gaps --explorer E.rb --root MOD --const CLASS original=PATH rewrite=PATH...` は、元のコードと各書き直しに同じ乱数の操作を流します。分かれた所は、シグネチャとテストが言っていない振る舞いです。違いは縮めてまとめるので、1 つのまとまりが 1 つの問いになります。約束にする(テストを足す)か、自由にする(そのキーを `--free FILE` に書く)かを決めます。書き直し同士が一致して元だけが違うときは、元のコードを疑います。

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

`raise NotImplementedError` は Steep を黙って通ります。穴は型を教えてくれます。
Steep 2.1 は `case/in` を型検査しないので、全部の場合を書く分岐は `case/when` と `Sigmold.absurd` で書きます。

## 必要なもの

Ruby 3.3 以上。`sigmold holes` は Steep の型検査の仕組みを読むので、プロジェクトのバンドルに `steep` が要ります。sigmold 自体は実行時の依存を持ちません。
