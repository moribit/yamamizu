# 脅威モデルと検証

守る対象は、施設案内の正確さ、公開スナップショットの完全性、Workers/R2の費用上限、運営資格情報、公式ブログの負荷。閲覧者・フィード・HTTP応答は信頼しない。

| 境界 | 対策 |
|---|---|
| 閲覧者 → Worker | GET/HEADのみ、固定の経路許可リスト、％エンコード・バックスラッシュ・重複スラッシュ拒否、内部JSON非公開、未知パス404 |
| Worker → 公式ブログ | HTTPS固定URL、redirect:manualで全redirect拒否、15秒制限、本文1MiB制限、Content-Type検証、固定User-Agent |
| XML → Zig | UTF-8検証、DOCTYPE/ENTITY等の宣言禁止、外部解決なし、マッチする終了タグと32段の上限、XML組込・数値entityだけを許可 |
| 記事 → HTML | title 1024 bytes、URL 512 bytes、カテゴリ16件/各128 bytes、記事100件、保持60件、日付実在性と時差の検証、5文字のHTMLエスケープ |
| JS → WASM | 入力2MiB、出力2MiB、出力ポインタと長さを検証、同期専用16MiB固定アロケータ、線形メモリ64MiB上限、ReleaseSafe |
| 同期 → R2 | 新prefixへの全保存成功後にETag CAS、初回create-only、古い開始時刻拒否、競合の敗者は公開しない、保存上限・GC |
| 保守 → CI | contents:read、ActionのSHA固定、PRでシークレットを使わない、手動deploy、mainのみ、必要なバケットに限る資格情報 |

CSPはdefault-src 'none'、style/img/font self、script/connect none、base/form/frame-ancestors none。全Worker応答とStatic Assetsの_headersに適用。nosniff、DENY、strict-origin-when-cross-origin、camera/microphone/geolocation無効。HSTSはPRODUCTION=true、HSTS=true、HTTPSの条件が揃った場合のみ、includeSubDomains/preloadは付けない。

構造化データはWebSite/Mimocを対象とし、博物館がこのサイトを運営するという主張をしない。CSPを緩めないためインラインscriptタグは使わず、microdataと独立JSON-LDを提供する。

テストはホスト・実WASMでXXE、entity expansion、深いネスト、不正UTF-8、不正URL、日付、巨大XML、XSS、重複、変更判定、公開モード、R2失敗、304、競合とロールバックを確認する。Miniflare実R2互換とブラウザは別テストで実行する。メモリは上限超過でエラーとなり既存ポインタを維持する。

禁止する公開機能：管理画面、同期API、アカウント、ログイン、アップロード、コメント、フォーム、任意URL fetch、R2バケット公開、分析スクリプト。資格情報はGitへ保存しない。Cloudflare OAuthのローカル設定ファイルは読み取りやログ出力の対象にせず、Wrangler経由で使用する。

SHA-256は変更検出と記事URLの識別に利用し、外部の安全性を証明する署名とは扱わない。GCや運用者の誤操作、ソース側に掲載された誤情報、Cloudflare自体の障害は完全には防げない。日付・料金は公式への確認導線と確認日で補う。

言語の自動選択はAccept-Languageを使用します。手動で選んだ日本語・英語だけをyamamizu_lang機能用Cookie（Secure / HttpOnly / SameSite=Lax、最長1年）で保存します。識別子・行動履歴は保存せず、Cookieを削除するとブラウザの言語設定に戻ります。
