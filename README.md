# Yamamizu

A community-maintained museum website for Higashi Village, Okinawa, powered by Akamata and Cloudflare.

東村立山と水の生活博物館の情報を、公式サイトに接続できない場合にも届けるための、Mimocによる非公式情報サイトです。博物館・東村役場の運営ではありません。広告・収益化・トラッキングはありません。

## 構成と採用理由

Zig 0.17.1 + Akamata v0.2.1を採用しています。Akamataの型付きHTTPルーティング、Context.html / header / status、Workers HTTP ABIとリクエスト単位のarenaを実際に使用し、同じレンダラーをビルドと同期で共有します。フロントエンドフレームワークや公開管理画面はありません。

```text
公式Atom → 30分ごとのCron → 最小のWorker I/Oアダプター → Zig WASM
                                                       ↓ 検証・正規化・HTML生成
                                             非公開R2スナップショット → current.jsonのCAS
閲覧者 → Worker → Static Assets / 現行R2 HTML（スナップショット単位のCDNキャッシュ）
```

固定ページはビルド時にAkamataで生成。通常の閲覧でWASM実行や公式ブログへのアクセスは発生しません。D1、KV、Durable Objects、常時稼働サーバーは不要です。R2の公開アクセスは無効のまま利用します。

## 開発

Zigは[公式配布](https://ziglang.org/download/)の **0.17.1**、Nodeは **24.19.0** を使用してください。AkamataのWorkers用ソースはvendorに固定してあり、Zig部分は依存ダウンロードなしでビルドできます。開発ツールのバージョンはpackage.jsonとpackage-lock.jsonに固定します。

```sh
npm ci
zig build             # WASM + dist/の静的ページ
zig build wasm        # WASMのみ
zig build test        # ホスト単体 + Node/WASM統合・セキュリティ・リンク検証
zig build dev         # http://127.0.0.1:8787 (ローカルR2)
```

グローバルのWranglerを利用する場合もpackage.jsonの指定版と合わせてください。`zig build dev`はnode_modules/.binを優先します。npmのインストールは開発時のみ必要で、配信ページにJavaScriptは含まれません。

書き込み制限のある環境では `ZIG_GLOBAL_CACHE_DIR=/tmp/yamamizu-zig-cache zig build test` を使えます。標準起動ではCloudflareアカウントは不要です。

```sh
node scripts/sync-local.mjs --fixture tests/fixtures/atom.xml  # 架空記事、ローカルR2のみ
node scripts/sync-local.mjs --live                            # 実フィード、ローカルR2のみ
npm run test:r2                                             # Miniflareの実R2 API互換性
npm run test:browser                                        # 起動中のWranglerに対して6画面幅
npm run benchmark                                          # 架空フィードの参考値
node scripts/check-vendor.mjs
```

fixtureはすべて創作です。公式記事本文・写真を含みません。fixtureを本番に同期しないでください。ローカルのデータは `.wrangler/` 以下に保持され、Git管理対象外です。

## ページ

トップ、博物館紹介、来館案内、3つの展示案内、施設紹介、アクセス、博物館だよりとページネーション、サイト案内、英語版を実装しています。`/journal/:id` は転載しないため公式記事へ転送します。初回R2同期前も、確認済みの30記事のリンクと固定情報を表示します。

## コンテンツ更新

`content/` の日本語・英語JSONを編集し、各出典と確認日を更新して再ビルドします。公式ブログの写真と博物館ロゴは使用していません。トップの外観写真はユーザー提供・掲載指示済みで、MITの対象外です。トップは施設名・開館時間・所在地とGoogleマップへの直接リンクを優先しています。公式ブログはAtomのタイトル・日付・カテゴリ・URLのみを自動取得します。本文・summary・画像URLは解析中に捨て、R2にもGitにも保存しません。

`content/exclusions.json` に記事URLまたはSHA-256のIDを指定すると、次の同期から除外します。記事がフィードの30件枠から外れただけでは削除しません。保持上限は60件です。削除・非公開化の確認は運営者が行い、必要に応じて除外設定を更新します。

`content/site.json` のorigin、production、contact_urlが公開設定です。連絡先を捏造せず、未設定時は準備中と表示します。現在はnoindexのプレビュー設定です。`full_content` は許諾前の誤公開を防ぐため明示的にエラーにします。

## デプロイと運用

[デプロイ手順](docs/deployment.md)、[運用・復旧](docs/operations.md)を参照してください。アカウント・バケット・Worker・ドメインは設定で変更可能です。必要なバケットを準備し、設定・テスト・`wrangler deploy --dry-run`を確認した後、明示的な公開承認に基づきデプロイします。GitHub Actionsには手動実行のデプロイと、必要時の定期同期の代替経路があります。

FreeのCron CPU上限は10msです。ローカルの参考値を本番CPU実測と扱わないでください。実フィードを取得できる環境で計測し、超過する場合はActions同期かWorkers Paidへ切り替えてください。[制限・費用評価](docs/performance.md)に計算条件と未検証事項を記載しています。

## 検証・調査

- [Akamata / Yaku / 情報源調査](docs/research.md)
- [アーキテクチャ](docs/architecture.md)・[脅威モデル](docs/security.md)
- [権利・情報管理方針](docs/content-policy.md)・[デザイン](docs/design.md)
- [実装・検証報告](docs/report.md)
- [出典台帳](content/sources.json)

主要な一次情報は[東村役場の施設案内](https://www.vill.higashi.okinawa.jp/kanko_bunka_sports/kankouspot/967.html)、[観光案内](https://www.vill.higashi.okinawa.jp/kanko_bunka_sports/kankouspot/1087.html)、[公式ブログ](https://yamamizuh.hatenablog.com/)です。旧公式サイトのURLは役場からのリンクで確認していますが、直接取得が503になるため、料金・設備等の一部は検索結果に残る案内を参照しています。詳細は台帳をご覧ください。

## ライセンス

Yamamizuのソースと独自SVGはMIT。Akamataはvendor内のMITライセンスを維持します。公式ブログや他者の著作物には本リポジトリのMITを適用しません。

言語の自動選択はAccept-Languageを使用します。手動で選んだ日本語・英語だけをyamamizu_lang機能用Cookie（Secure / HttpOnly / SameSite=Lax、最長1年）で保存します。識別子・行動履歴は保存せず、Cookieを削除するとブラウザの言語設定に戻ります。
