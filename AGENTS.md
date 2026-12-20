# Yamamizu development

この作業環境では @/Users/mimoc/.codex/RTK.md に従い、シェルコマンドを `rtk` 経由で実行する。
他環境のビルドはこの絶対パスに依存させない。

- Zig 0.17.1、Akamata v0.2.1、Wrangler 4.176.0を固定する。vendor/manifest.jsonで原本を検証する。
- Akamata本体・他のローカルリポジトリは変更しない。不足機能は本リポジトリのアダプターへ。
- Zigを優先し、JavaScriptはプラットフォームのI/Oと開発ツールに限定。フロントエンドJSは追加しない。
- 同期はCronから実行し、閲覧リクエストからフィードを取得しない。公開同期APIを作らない。
- 外部入力はエスケープする。DTDは禁止。各サイズ制限、固定アロケータとReleaseSafeを維持する。
- link_only以外はエラーにする。転載許諾なしに本文・画像を保存、fixture化、公開しない。
- 施設の事実を変更したらcontent/sources.jsonと各項目の確認日も更新。不明な事項を推測しない。
- zig fmt build.zig src content/data.zig、zig build test、node scripts/check-vendor.mjsで検証する。
- 不正XML・競合・R2失敗を扱う変更にはその異常系をテストする。
- 本番デプロイ、DNSや既存Cloudflareリソース変更、remote作成、pushはユーザーの明示指示が必要。
- 性能目標と実測を区別する。ブラウザを起動できない場合はスクリーンショットを捏造しない。
