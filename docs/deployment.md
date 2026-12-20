# Cloudflareへのデプロイ

## 事前条件

Zig 0.17.1、Node 24.19.0、package-lockで固定したWrangler。CloudflareアカウントのWorkers/R2利用が有効であること。本リポジトリは自動的に既存リソースを移行・削除しない。今回の作業では、ユーザーから追加メッセージでGitHub作成・push・デプロイの承認を受けている。

`wrangler.toml`のWorker名、bucket_name、workers_dev、Cron、varsを確認。バケットは公開せず、r2.dev・カスタムドメインをバケットに設定しない。

```sh
npm ci
zig build test
npm run test:r2
npx --no-install wrangler deploy --dry-run
```

## プレビュー

`content/site.json`のproduction=false、WranglerのPRODUCTION=falseとHSTS=falseを維持する。robotsのDisallowとHTML/HTTPのnoindexを併用。実際のworkers.dev URLを取得したらsite.jsonのoriginへ設定して再ビルドする。非公式サイトの注意書きと公式へのリンクを確認する。

```sh
npx --no-install wrangler login
npx --no-install wrangler r2 bucket create yamamizu-content
npx --no-install wrangler deploy
```

バケット作成は初回に対象名が存在しないことを確認してから。既存バケットがあれば内容と所有用途を確認し、勝手に転用しない。今回は新規専用バケットを作成した。Wranglerが出すURLでGET/HEAD、404、POST=405、セキュリティヘッダー、CSS・SVGを確認する。初回同期前も静的な公式記事リンクと施設案内が表示される。

## 本番の検索公開

1. 運営者が管理する実在のcontact_urlをsite.jsonとSECURITY.mdへ記載する。
2. 施設情報を電話等で最終確認し、出典台帳を更新する。転載許可なしに本文や画像を追加しない。
3. 希望のHTTPSドメインと運営者を確定し、originを設定。DNS変更の承認後にのみCloudflareへ設定する。
4. 実機・6幅ブラウザ・Lighthouseと本番CronのCPUを確認する。
5. production=true、PRODUCTION=trueを整合させる。HTTPSが常時提供されることを確認後にHSTS=trueへ。ローカルとプレビューでは有効化しない。
6. `zig build test`とdry-run後、承認した設定をデプロイする。

生成スクリプトは本番設定でoriginが.invalid、または連絡先未設定なら失敗する。プレースホルダーのメールアドレスやドメインは生成しない。

## GitHub Actions

CIはcontents:read、SHA固定のcheckout/setup-node/upload-artifactを使用。Zig本体は公式URLと固定SHA-256で検証する。PRのCIではCloudflareの資格情報を使わない。

Deployはmainのworkflow_dispatchでconfirm=DEPLOYを入力した場合のみ実行。GitHubのproduction Environmentに必要なら承認者を設定し、Secretsに最小権限のCLOUDFLARE_API_TOKEN、VariablesにCLOUDFLARE_ACCOUNT_IDを設定する。トークンは対象アカウントのWorkers Scripts Edit、必要なR2操作に絞り、DNS管理権限を常時与えない。今回のWrangler OAuthはローカル端末の既存ログインを使用する。

Actionsによる定期同期はデフォルトで無効。Free CPUに収まらないと判断したときだけoperations.mdに沿って有効化する。S3用資格情報は対象バケットのみに限定。ソースへシークレットを書かない。

## ローカルでの同期検証

`zig build dev`と別ターミナルで`node scripts/sync-local.mjs --fixture tests/fixtures/atom.xml`。同じローカルR2へ保存する。`--live`は固定の公式Atomのみを取得する。公開同期エンドポイントはない。Wrangler開発サーバーに組み込まれたローカルscheduledテスト経路は本番Workerの経路ではなく、インターネットへ公開しない。
