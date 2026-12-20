# 実装・検証報告

2026-12-20の公開準備版。追加指示によりGitHubリポジトリ作成・push・Cloudflareデプロイも作業範囲に含まれた。検証と公開操作の確定結果は本ファイルを更新する。

## 実装

Zig/Akamataによる固定ページ15経路、英語案内、創作SVG、レスポンシブCSS、公式ブログの30記事のリンク一覧、Atom同期、R2のバージョン付きsnapshot、ETag CAS、30分Cron、最大60件と除外設定、履歴3世代・GC、ロールバック、0KBフロントエンドJS、CSP等を実装。転載モードfull_contentは誤って有効化するとエラー。公開管理・同期API・ユーザー入力はない。

使用版：Zig 0.17.1、Akamata v0.2.1（2714af09fb6c910581a8397c0cb69ebe6a4eccda）。Wranglerはpackage.json/lockに固定。AkamataのApp・endpoint・Path・Context・HTML/headers・Workers ABIを利用。本体の変更なし。不足するCron、非同期fetch、R2条件付き更新は小さなYamamizu側アダプターで補う。

WASMサイズ、HTML/CSS量、実フィードの時間・メモリはmeasurements-live.jsonに実測を保存。Cloudflare本番CPU、R2全体の費用、実ブラウザ/Lighthouseの結果と混同しない。JavaScriptの行数・バイト数と実デプロイ結果は最終検証で追記する。

## 確認済み

- Zig WASMビルド・安全性チェックを維持したReleaseSafe。
- ホスト単体テスト3件、Node/WASM統合テスト12件。XSS/XXE/サイズ/深度/UTF-8/URL/日付/公開モード、初回同期、304、更新、不正XML・R2失敗、競合、ロールバック、ヘッダー・経路・内部リンクを含む。
- 実Atomを取得し30記事を解析。本文・写真を保存するフィールドなし。RSSも構造と件数のみ比較しAtomを選択。
- Akamataの公開GitHubの現行mainと固定リリースを確認。vendorの138ファイルを検証。
- Wrangler dry-runのWASM/JS/Static Assetsバンドル生成。
- 専用の非公開R2バケットyamamizu-content、GitHub moribit/yamamizuを新規作成。Private vulnerability reportingを有効化。既存バケットは変更しない。

## 残る確認

Miniflareの実R2、Wranglerのローカル閲覧、6画面幅の実ブラウザ、キーボード・200%文字・スクリーンリーダー、Lighthouseと主要スクリーンショット、本番CronのCPU。ローカルの一般NodeプロセスではループバックやChromiumのMachサービスに実行制限があるため、CIにも再現スクリプトを用意している。未実行項目を合格と扱わない。

施設の設立年・詳しい沿革・公式英語名称・現交通時刻・個別バリアフリー条件は未確認。旧公式の料金・駐車場・設備・休館細則は直接503のため検索結果経由。役場の簡略休館案内と公式告知の例外を区別し、開館中を自動断定しない。

## 再実行

`npm ci && zig build test && zig build dev`。表示はlocalhost:8787。実R2互換はnpm run test:r2、ブラウザはnpm run test:browser、計測はnpm run benchmark。Cloudflareへの操作はdocs/deployment.md。運営引き継ぎと障害対応はdocs/operations.md。
