# アーキテクチャ

## 責務

`src/feed.zig`は厳格なAtomサブセット、URL・日付検証、XML entityデコード、HTMLエスケープ、SHA-256、重複除去、最大60件のマージ。`src/render.zig`は日本語・英語の共通レイアウトと固定ページ・記事一覧。`src/main.zig`はAkamata HTTPルートと同期WASM ABI。

JavaScriptはfetch、R2 binding、Cron、Static Assets、Cache API、WASMメモリコピーと競合制御を担当。ビジネス上の記事解析・正規化・HTML生成はZigで行う。任意URL取得はなく、公開リクエストでは外部fetchをしない。

## ビルド

Workers backendの公開Akamataソースをそのままモジュールとして取り込み、native DB/C関連のビルドは要求しない。リリースファイルの整合性を別途チェックする。CSS・SVGの内容ハッシュをbuild.zigと生成スクリプトで同じSHA-256から求め、HTMLに埋め込む。標準の安全性チェックを維持するReleaseSafeビルド。

Nodeは生成時にAkamataへ合成HTTP GETを渡す。固定ページはdist/へ出力し、デプロイ後に同じ処理を毎リクエスト実行しない。記事リンクの初期データもビルド時生成に含める。

## R2

```text
current.json                 # id, fingerprint, history, started_at, validators, checked_at
snapshots/{uuid}/manifest.json
snapshots/{uuid}/articles.json
snapshots/{uuid}/rendered/home.html
snapshots/{uuid}/rendered/journal/index.html
snapshots/{uuid}/rendered/journal/page/{n}.html
```

current.jsonは内部データで公開経路を作らない。同期状態を別オブジェクトへ分散せず、ポインタと一緒にCASして整合性を保つ。

1. currentとETagを読む。
2. 固定フィードを条件付きで取得。リダイレクト禁止、15秒、1MiB上限。
3. 新規WASMインスタンスへJSONをコピー。32段、100記事、title 1024 bytes等の上限を検証。
4. 新しい記事で既存を更新し、欠落分は保持。除外設定を適用し、日時とIDで安定ソートして60件へ制限。
5. 記事JSON・テンプレート・施設データ・公開設定からfingerprintを生成。同じ場合はHTML生成を省略。
6. 新UUIDのprefixへJSON・すべてのHTML・manifestを順に保存。
7. 既存ポインタはIf-Match（引用符付きETag）、初回はIf-None-Match:*でcurrentを更新。失敗した処理は公開しない。
8. 公開後にGC。現行+履歴3世代を保護し、それ以外は24時間猶予後に削除。日英のHTMLを同じsnapshotへ保存する。1実行最大1000オブジェクト、失敗時は次回へ。

scheduledTimeが既存started_at以下の処理は開始しない。競合の敗者は自分の未公開オブジェクトを削除。成功ポインタを上書きして再試行しない。履歴の有効なsnapshotだけをCASでロールバックできる。

## 配信

固定ページとハッシュ付き素材はASSETS。デプロイ後のレンダラー版とR2版が異なる間は現行の静的ページを配信し、旧HTMLが削除済みのCSSハッシュを参照することを防ぐ。次回の同期が成功するとR2表示へ戻る。トップ・記事一覧はcurrent参照後にR2 HTMLを配信。Cache APIのキーにはsnapshot UUIDを含め、ポインタ切り替え後のキャッシュ汚染を避ける。ブラウザのHTMLは必ず再検証。R2障害時は固定の初期リンク一覧へ戻り、公式ブログへの経路を保つ。同期失敗時は既存のR2を変更せず最後の成功情報をそのまま提供する。

304はポインタのchecked_atだけをCAS更新し、記事JSONとHTMLを再生成しない。HTMLには最終「内容」同期を表示する。HTTPで確認しただけの時刻は非公開のchecked_atで区別する。

## 制約

フィードは過去記事の完全な状態を証明しない。削除・非公開化は自動判定せず、運営者が確認して除外する。転載モードfull_contentは未実装で、指定すれば同期を失敗させる。Cronの本番CPU適合は本番計測が必要。必要時はActionsから同じWASMを実行し、NodeのS3アダプターで同じCASを利用する。
