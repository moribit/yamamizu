# 性能・無料枠評価

確認日：2026-12-20。計測値はmeasurements.json（架空2記事）とmeasurements-live.json（実Atom30記事）を参照。macOS arm64 / Node 24.19.0で、25回のWASMインスタンス化・解析・生成を計測した。ネットワークや実R2保存は含まない。WASMメモリは線形メモリの確保量で、使用中ヒープのピークとは区別する。プロセスRSSはV8等も含む。

初期HTML+CSSは約22KB（非圧縮）、gzip相当は約7KBで、100KB以下という目標を満たす。実際のHTTP転送時の圧縮方式はCloudflareの応答で別途確認する。CSS/SVGはハッシュ付き・1年immutable、HTMLは再検証。フロントエンドJavaScript、外部フォント、追跡スクリプトは0。

実フィードでは壁時計の中央値約6.1ms、p95約7.6ms、NodeプロセスCPUの中央値約9.9ms、p95約22.7ms、WASM線形メモリ約18.5MBという参考値を得た。最初の単発ではCPU約31msだった。これらはWorkersのCPU測定値ではない。Free Cronでの継続運用はまだ保証できない。Cloudflare Metrics / Logsでcold startと通常同期を計測し、10ms超過が続くならActions同期へ切り替える。

## 公式制限

[Workers limits](https://developers.cloudflare.com/workers/platform/limits/)：Freeは100,000リクエスト/日、HTTP CPU 10ms、Cron CPU 10ms、メモリ128MB、subrequest 50/実行、同時外向き接続6、Cron設定5/アカウント。待機時間はCPUに含まれない。30分間隔でもFree Cronが大きなCPU枠になるとは扱わない。

[R2 pricing](https://developers.cloudflare.com/r2/pricing/)：Standardの無料枠は10GB-month、Class A 100万回/月、Class B 1000万回/月、外向き転送無料。他のバケットを含めたアカウント全体の使用量に注意する。

[Workers pricing](https://developers.cloudflare.com/workers/platform/pricing/)：Paidの最低料金は月5 USD。条件と最新価格は公開時に再確認する。ドメイン費用は含めない。

## 30日の概算

同期1440回、最大60記事、現行+履歴3世代（さらに24時間のGC猶予で最大約48世代）を仮定。1 snapshotは記事JSON・日英最大14HTML・manifestで数百KB以下。猶予分を含めても通常は数十MB以下の見込みで、無料ストレージ10GBに対し余裕がある。これは定常的にGCが成功する前提。

毎回更新があっても同期のputは1回あたり最大17程度（snapshot16 + pointer1）、list最大4、概算Class A月3万回前後。内容不変時はpointer更新とGCだけ。配信はcurrent読み取り1回/リクエスト、HTMLはsnapshot単位のCache API miss時にR2を読むので、月10万閲覧でClass B約10万〜20万回が目安。CSS等もrun_worker_firstでWorkerを通り、Workersの無料リクエスト数を消費する。

以上の量ならリクエスト・R2は無料枠内で月0 USDが見込めるが、本番CPUと同アカウントの既存利用量は未確認。課金が0になることを保証しない。CPU超過時はActions（公開リポジトリの標準ホスト対象）かWorkers Paidの月5 USD以上を検討する。

Lighthouse目標はPerformance≥95、Accessibility=100、CLS≤0.1、LCP≤2.5s。CIでChromeを用い、artifacts/lighthouseへJSON/HTMLを保存する。実測結果が得られる前は達成値として報告しない。
