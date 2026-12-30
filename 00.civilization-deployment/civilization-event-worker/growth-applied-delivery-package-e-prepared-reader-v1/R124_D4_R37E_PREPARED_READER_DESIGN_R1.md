# R124 D4 R37E — PG17実機証拠保存・署名済み操作読取専用接続 R1
2026-12-30 JST / RELEASE_GATE=HOLD / 中央設計採番未実施

## 確定証拠
- 親コミット d8da073c808f4b95d0d9b8bfc1a2610bfec63cf3、既存ストア9ファイル保存済み。
- 実機ログ原本 `evidence/pg17-report.txt` は SSM 33c17601-242e-4f7b-95f1-47ef8e632f7e / Success / 0、PG17_PREPARED_STORE=PASS_ISOLATED。通常・復旧順序、4プロセスのplan/proof競合、rollback、ACL/RLS/immutable、COMMIT確定後のクライアント応答 withheld、COMMIT前例外、TLS、再起動、サービス3本復元、隔離終了・cleanup全PASS。物理ネットワーク切断試験ではない。本番DB変更なし。AIWorkerサービスは停止中failed/exit-code、最終active/running、他2サービスPID不変。
- 成功ランナー原本 `evidence/pg17-runner.sh` のBrotliペイロードを展開、埋込SHA256、全manifest照合。SQL、prepared-pg.mjs、prepared-store.mjs、store-fixture.mjsはGit保存対象の原本とbyte一致。新規SQLは適用しない。AWS再実行不要。

## 責任分離（実装）
- v1 `createPreparedWorkflow` はwriterとreaderの両方を必須とする。Eの読取側にwriterを注入する必要がないよう、別パッケージ `growth-applied-delivery-package-e-prepared-reader-v1` を追加。既存v1とSQL/PGポートを改変しない。
- `createPreparedPgStageReader({deployment,config,clock},Client)` は実機検証済み `createPreparedPgReader` のみを作成。writer設定・portを受け取らない。`loadPrepared(actor,id,liveCredentials)` は現在のactor、operation idで既存のscope限定readを行い、読取後の時計/expiry、`unpack`の正規JSON・SHA256・資格情報混入拒否、既存 `packet` 契約による操作/復旧grant/本人/部署/期限/証拠形状/資格情報形状を再検査。操作期限はactor期限以下、発行から最大120秒。結果は既存E境界に渡せるcanonical shape。読取エラーは再送しない。
- 信頼済みサーバ側で独立に取得した資格情報だけを入力する契約。DBやbrowserから資格情報を取得・保存しない。資格情報の真正性、署名、失効、任命、manifest、実際の業務証拠は既存Dのpreflightとexecuteによる独立再認可が必須。loader単体の成功は実行許可ではない。Eから直接writer/signer/業務DBへ権限を与えない。
- 既存 `createPrivateStageBoundary` のloadPrepared portへ接続可能。今回は実セッション供給元を接続せず、HTTP listener、公開ルート、管理画面、サービス起動を追加しない。復旧時の独立2者の現在有効な資格情報供給、上流の署名鍵保管、信頼済みcontext/attestation、保存期間・容量管理が別の実装ゲート。

## 検証・保存
- Node 22.16.0。既存255件と新規17件の合計272件（試験用署名/本人・模擬DB/claim/D）を再検証。新規loaderの通常/復旧、scope、欠落/改変/失効、時刻後退、秘密情報混入、再送禁止、既存EのHTTP preview/submit/duplicate、固定読取role/rollbackを検証。AWS UI試験ではない。
- Git保存は114既存blob照合、add-only分離ブランチ、main/既存branch/Termux HEADを変更しない。成功ランナー、ログ、manifestと実装、試験、設計を一括保存。孤立Git object/CI起動の可能性あり。Git不明応答時は再送しない。リリースHOLD。実機成功証拠は今回の新規loaderのAWS実機検証と区別。
