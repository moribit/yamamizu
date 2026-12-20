# 最終実装・公開報告

確認日：2026-12-20。ユーザーの追加承認に基づきGitHub作成・push・Cloudflare公開を実施した。後続指示に従い、写真・Googleマップ・英語版の共通レイアウト・ブラウザ言語判定を追加。ブラウザによる表示検証はユーザー指定で省略し、表示確認はユーザーが行う。

| 項目 | 結果 |
|---|---|
| 1. 実装 | 日本語・英語27経路。写真、開館・料金・展示・施設・アクセス・公式ブログ一覧・言語切替 |
| 2. 構成 | Akamataで事前生成したStatic Assets、同期時のZig WASM、非公開R2、30分Cron、スナップショットCAS |
| 3. 固定版 | Zig 0.17.1、Akamata v0.2.1 / 2714af09fb6c910581a8397c0cb69ebe6a4eccda。Wrangler 4.176.0をpackage-lockで固定 |
| 4. Akamataの利用 | App、endpoint、Path、Context、HTML・ヘッダー・status、Workers HTTP ABI、request arena |
| 5. 不足機能 | Cron、非同期fetch、R2条件付き公開ポインタをYamamizu側で補完。本体・Yakuの変更なし |
| 6. JSグルー | worker/の6ファイル、306行 / 20,821 bytes。I/O、配信、WASM橋渡し、CAS、言語判定。任意のS3アダプターは別途60行。フロントエンドJSは0 |
| 7. WASM | 1,874,234 bytes、gzip参考値 573,025 bytes。ReleaseSafe、線形メモリ上限64MiB |
| 8. HTML・CSS | トップ 9,900 + CSS 12,376 = 22,276 bytes。gzip参考合計 6,895 bytes。写真は別に750px版85,702 / 1500px版355,124 bytes |
| 9. 実フィード計測 | 295,054 bytes / 30記事、25回。Node壁時計中央値 6.08ms、p95 7.63ms。プロセスCPU中央値 9.89ms、p95 22.68ms。WASM線形メモリ 18,481,152 bytes。本番CPU・live heapとは異なる |
| 10. テスト | ホスト単体3件、Node/WASM統合14件成功。CIでも実Miniflare R2の初回write・ETag CAS・304を確認 |
| 11. セキュリティ | XSS、XXE、entity expansion、サイズ・深度・UTF-8・URL・日付、不正XML、R2失敗、競合、ロールバック、公開ヘッダー、経路、言語Cookieを検証 |
| 12. Lighthouse | 未計測。ユーザー指定でブラウザ検証を省略。95/100等は目標であり達成値として報告しない |
| 13. 費用 | リクエスト・R2量から月0 USDの範囲を見込む。本番CPUと他リソースの利用量は未計測。10ms Cronに適合する保証なし。Actions定期同期の代替実装あり |
| 14. 出典 | content/sources.json。役場・公式ブログ・旧公式検索結果。設立年、詳しい沿革、公式英語名称、交通時刻、個別バリアフリー条件は未確認 |
| 15. スクリーンショット | 最終版のスクリーンショットは未取得。ユーザーが表示確認するとの指示により省略。初期のCI表示検証は未完了のまま合格扱いしない |
| 16. 残存事項 | 本番Cron CPUの実測、Free適合判断、旧公式の料金等の最終再確認、カスタムドメイン。全文転載は未実装・明示拒否 |
| 17. ローカル | npm ci、zig build、zig build test、zig build dev。localhost:8787。Wranglerはローカル固定版を優先 |
| 18. 公開 | 下記URLへデプロイ済み。独自ドメイン・検索公開は未設定、noindexプレビュー。手順はdeployment.md |

## 公開結果

- サイト：https://yamamizu-preview.mimoc-maker.workers.dev/
- 英語版：https://yamamizu-preview.mimoc-maker.workers.dev/en/
- GitHub：https://github.com/moribit/yamamizu （public / main）
- Worker：yamamizu-preview
- R2：新規専用のyamamizu-content。バケット公開は行っていない。
- 最終アプリ版：4b43fc14-5305-406f-a876-0d41c47e7a68
- 公開CLIには端末のWrangler 4.120.0を使用。プロジェクトとCIは4.176.0。互換日付は2026-12-16。既存DNSや他のバケットは変更していない。

公開URLで200、内部JSON=404、POST=405、CSP等、CSS・写真の長期キャッシュ、写真の配信バイト一致、Googleマップリンク、日英の構成をHTTPで確認。実R2への初回snapshot、変更なしのETag CAS、更新snapshotの切り替えを運営者用のローカルCron経路から確認した。この経路は本番の公開HTTP APIではない。

英語優先のAccept-Languageでは302で対応する/en/パスへ。明示的な日本語選択は303後に日本語を表示し、機能用Cookieで維持する。Secure・HttpOnly・SameSite=Lax、最長1年。識別子や閲覧履歴は保存しない。英語版の写真・構造・CSS・案内項目は共通テンプレートを使用し、ブログ記事自体は日本語のまま。

## 権利・情報

外観写真はユーザーが提供し掲載を明示指示したもの。写真はMITの対象外。公式ブログの本文・画像は保存・転載していない。実Atom/RSS本文は一時ファイルで構造と解析だけを検証し、Gitにはメタデータのみ保存した。旧公式は直接503のため、一部の料金・設備・休館細則は検索結果の取得済み情報。来館前の公式確認を案内している。

## 運用資料

architecture.md、security.md、content-policy.md、design.md、operations.md、deployment.md、research.md、performance.md、measurements-live.jsonを参照。GitHub Issuesで訂正を受け付け、Private vulnerability reportingを有効化済み。
