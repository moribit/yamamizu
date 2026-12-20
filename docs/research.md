# 実装前調査と追跡結果

確認日：2026-12-20。最初の一般シェル接続にはDNS制限がありましたが、承認済みCLI経由で公開GitHubとフィードを取得できています。

## Akamata

- ローカル `/Users/mimoc/Akamata` とGitHub mainのSHAは `107ad5dbd1ada61cd26314e09aac837b9ce8ee2e`。build.zig.zonはv0.2.1、minimum_zig_version 0.17.0。
- 固定した公開v0.2.1のcommitは `2714af09fb6c910581a8397c0cb69ebe6a4eccda`。公開リリースのsrc/、LICENSE、build.zig.zonとvendorの一致を確認。アーカイブと各ファイルのSHA-256はvendor/manifest.json。ローカルの同名タグは別SHAだったため、その値を公開版の根拠には使用しない。
- コンパイラ実測はZig 0.17.1。公式download/index.jsonでも同版とLinux x86_64のチェックサムを確認しCIに固定。
- `App(.{.State=..., .routes=...})`、`endpoint`、`Path`、`Context.html/header/status`を使用。anyerrorハンドラーには `.fallback=.internal_server_error` が必要。
- wasm32-freestanding、entry無効、rdynamicでビルド。`akamata_init`から`App.serve`を呼び、公開HTTP ABI `alloc/dealloc/handle_fetch/last_response_length`をビルド時生成で利用。
- Workersの時計は`akamata_env.akamata_monotonic_ns`というi64のimport。実際のWASM importsを検査し、この1関数だけを提供。不要なDB・HTTP・R2・認証importはリンクされない。
- AkamataはWorkers用R2Storeを持つが、確認した公開StoreのputにはR2公開ポインタのETagによる条件付き更新を扱う抽象化がない。この小規模アプリでは標準R2 bindingをJSから直接使用する。Akamata本体は変更しない。
- 外部HTTPの同期APIはあるが、Workersランタイムに残るpending_fetch_countはstubである。フィード取得を既存の非同期fetchに任せ、同期WASMへ有限長のUTF-8バイト列を渡す。
- Cronのscheduledイベントを直接アプリへつなぐ完成済み公開APIは確認できなかった。YamamizuのWorker export scheduledがアダプターを呼ぶ。
- Akamataはリクエスト単位arenaを管理。独自同期は16MiBのFixedBufferAllocator、入力2MiB、最大線形メモリ64MiB、ReleaseSafe。ホスト単体テストはstd.testing、統合は実際のWASMとNode。Akamataに公開APIを推測して追加していない。

参照：https://github.com/moribit/Akamata/tree/2714af09fb6c910581a8397c0cb69ebe6a4eccda

## Yaku

ローカル `/Users/mimoc/Yaku` の `b7c75c373d59ae7e6aef347f35863e2aceecfe39` を参照。build.zig、src/worker.zig、deploy/worker/index.mjs、wasm_dispatch.mjsで、freestanding WASM、初期化、合成HTTPリクエスト、メモリコピー、応答バッファの解放を確認。Yakuの大きなJSPI/D1アダプターをコピーせず、Yamamizuで必要な同期呼び出しだけを実装した。YakuとAkamataの作業ツリーは変更していない。

## 博物館

出典はcontent/sources.json。名称・住所・電話・通常の開館時間・基本休館日は役場で確認。役場から旧公式サイトへのリンクがあり、旧URLが当該施設のものと確認できる。ただし直接取得は503。料金・駐車場・館内設備・最終入館・休館細則は検索結果の取得済み本文を参照し、来館前確認を案内する。設立年、詳しい沿革、公式英語名称、現在の交通時刻、バリアフリーの利用条件は未確認。

役場の休館案内は月曜・祝祭日・慰霊の日・年末年始。旧公式は月曜祝日の翌火曜、年末年始の日付、薫蒸なども明記。公式のお知らせには祝日の特別開館もある。これらは通常規則の簡略表記・例外の違いとして記録し、開館中という自動判定はしない。

## フィード

- `/feed`：HTTP 200、application/atom+xml; charset=utf-8、295054 bytes、Atom 1.0、30 entries。
- `/rss`：RSS 2.0、274293 bytes、30 items。
- Atomのpublished/updatedはRFC3339（+09:00）、titleはテキスト。linkにrel省略の場合がありalternateとして扱う。enclosureは画像URLなので破棄。IDはhatenablog://entry/...だが、転載せずURLを恒久識別の根拠に統一。
- 取得時の応答にはETagとLast-Modifiedなし。将来付く場合には利用できる条件付きHTTPを実装。304は合成フィクスチャで検証。
- Atomを採用する理由は更新日時を取得でき、日付処理がRSSのRFC822表記より小さくなるため。RSSの二重実装はしない。
- 実フィードを使って解析成功、30記事・4 HTMLページ（トップ+記事一覧3ページ）生成を確認。実本文は一時ファイルでのみ検証し、リポジトリにはメタデータだけを保存。
