# 運用・障害対応・引き継ぎ

## 定常運用

公式ブログの更新だけで職員の追加作業は不要。CronはUTCで`*/30 * * * *`。48回/日、約1440回/30日。運営者は週次でCloudflare Logsのfeed_syncを確認し、status=failed/conflictの連続、最終内容同期時刻、R2容量と操作数を確認する。サンプリングは設定値0.1なので全実行の保存は保証しない。

ログにはstatus、snapshot、duration_ms、wasm_memory_bytes、記事数またはエラー名を出す。本文、画像、資格情報はログへ出さない。duration_msは壁時計の参考値であり、Workersの課金CPU時間とは別物。

## 更新と取り下げ

- 施設情報：content/のJSON、sources、確認日、必要な英語訳を更新し、ビルド・テスト・デプロイ。レンダラーの変更は次回取得時にスナップショットを更新する。
- 記事の掲載終了：公式URLまたはIDをexclusions.jsonに追記し、デプロイ後に同期。フィードからの欠落だけでは削除しない。公開終了まで最大30分程度の間隔があるので、緊急時は運営者が即時にロールバックや配信停止を行う。
- 連絡先：site.jsonのcontact_urlを運営者が確認した実在のHTTPS URLへ。SECURITY.mdも更新する。

## 障害

| 症状 | 挙動・対処 |
|---|---|
| フィードHTTP/文字コード/XMLエラー | currentは変わらない。ログを確認し、公式側の復旧を待つ。URLを任意の代替ホストへ変えない |
| R2保存失敗 | 全生成物の保存が完了しなければ公開しない。権限・容量・Cloudflare状態を確認 |
| CAS競合 | 敗者は公開しない。次の定期同期で収束。手動で無条件のcurrent上書きをしない |
| R2読み取り障害 | トップ・記事一覧はビルド時の初期リンクへ戻る。固定案内と公式への導線を維持 |
| 1102 CPU超過 | 最後の成功情報を維持。メトリクスでCPUを調査し、Actions同期かPaidへ切り替え |
| 404 | 未存在記事や範囲外ページは404。古いページ番号を別の一覧へ黙って置換しない |

## ロールバック

保持するのは現行と履歴3世代。manifestとすべてのオブジェクトを確認したうえでCASする`worker/rollback.mjs`を使う。独立した公開HTTP操作は設けない。

S3経由の運営者用CLIを利用する場合、対象バケットだけの資格情報を環境変数に設定し、`node scripts/sync-remote.mjs --rollback <retained-snapshot-id>`。これはリモートを書き換える操作であり、ビルド・テストからは呼ばれない。対象ID、current、事前ETagを確認してから実行する。次の同期ではフィードを再確認し、ロールバック後も自動同期を永久に止めるものではない。

GCは履歴以外を24時間後に削除する。ロールバック候補がGC済みなら、バックアップしたmanifest・記事JSONから再ビルドして新snapshotとして公開する。ブログ本文・画像をバックアップしない。日常のGC失敗は公開成功を取り消さず、次回に再試行する。

## Free CPUを超える場合

1. Wranglerのtriggers.cronsを空にし、デプロイして二重取得を止める。
2. 対象の非公開R2バケットに限定したS3 read/write資格情報を発行し、GitHub `content-sync` EnvironmentのSecretsに設定する。
3. account IDとbucket名をVariablesへ。ENABLE_ACTIONS_SYNC=trueを設定する。
4. `.github/workflows/sync.yml`は同じZig WASMをNodeで実行し、R2 S3のIf-Match/If-None-Matchを利用する。S3署名はNode標準cryptoの既存AWS SigV4手順で、外部SDK依存を追加しない。
5. Actionsのscheduleは正確な実行時刻を保証しない。遅延時も前回成功データを表示する。Secret失効時は再発行・Environment更新を行う。

## 引き継ぎ

リポジトリ、Cloudflareアカウント、対象WorkerとR2、GitHub Environment設定、ドメイン管理者、公式との許諾記録、運営者連絡先、情報確認台帳を引き継ぐ。認証情報は別経路で移管し、前任者のアクセスを失効する。カスタムドメインやDNSは引き継ぎ合意後にのみ変更。依存更新は別ブランチで固定版を変更し、WASM・実R2互換・異常系・6幅ブラウザの検証を行う。

異なるレンダラー版へのsnapshotロールバックでは、対応するコードも再デプロイするか、現行版で再生成する。現行版と不一致のR2 HTMLは古いCSSへの参照を避けるため配信せず、静的ページへ戻る。
