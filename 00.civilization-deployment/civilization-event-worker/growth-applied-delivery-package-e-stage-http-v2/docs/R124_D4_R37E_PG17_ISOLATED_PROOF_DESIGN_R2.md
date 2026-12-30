# R124 D4 R37E — PG17隔離検証ランナー R2 設計メモ

2026-12-30 JST / RELEASE_GATE=HOLD

## R1停止の事実
- 端末報告: PAYLOAD_AND_SYNTAX=PASS、AWS_AUTH=PASS、HOLD=PRIOR_AWS_INVOCATION_UNAVAILABLE、EXIT_CODE=2。
- 停止位置は新規SSM送信より前。R1によるAWS上の試験環境作成なし。R1は旧版として保全し、適用済みDB変更のロールバックは不要。
- R1の事前照会はOperatorの認証成功をSSM利用権限と同一視し、list-command-invocationsを使っていた。AWSからの生のエラーはR1報告に残らないため、拒否理由の断定はしない。

## 恒久対応
- 成功済みR37D実装原本の既存DeploymentRole引受手順と対象限定セッションポリシーを踏襲。Operator/Roleの双方をSTS照合し、既存権限の変更・追加はしない。
- 過去の成功済みR37Dコマンドを対象固定のget-command-invocationで照会し、CommandId、InstanceId、DocumentName、終了コード、圧縮ログSHA256、成功・清掃・非本番マーカーを検証する。不一致時は送信しない。
- AWS側はIMDSv2で対象を再確認し、旧R37Dとの共通排他、既存PG17.11のR24/R27私有ランタイムの完全性・由来を検証。試験専用ディレクトリ内のラッパー経由で使用し、試験終了時にランタイムの再照合を行う。
- 既存node-pgは明示的な配置候補と許容バージョン（8.16.3/8.23.1）のみを確認。見つからない場合はHOLD。新規パッケージ導入なし。実ホストの配置は未検証。
- R1と同じ端末側状態領域を利用し、不明送信を再送しない。既知のSSM受領IDのみ--resumeで再照会。AWSエラー分類を短く報告し、認証情報をログに残さない。
- 本番DB・既存サービス・Git・IAM・本番公開は変更しない。実セッション接続とAWS UI試験は別の未実施工程。

## 原本と検証
- R1内包のSQL、claim-port.mjs、wire.mjs、verify.mjs の4ファイルはバイト単位で一致。変更対象は実行ランナーと隔離環境の設定のみ。
- R2のbash/Node構文、ペイロードSHA256、マニフェスト照合: PASS。
- 模擬AWS CLI検証9ケース: 正常経路、Role拒否、過去照会拒否、過去ログ改変、対象不一致、送信不明、ポーリング認証失効、送信不明後の再送拒否、既知受領IDによる再開: PASS。
- 模擬環境はAWS操作・PG17実DB動作・AWS UIを証明しない。PG17実DB試験は端末から実行後に報告で確認する。
- R2スクリプトSHA256: 231c30f5fc083d7a05cba58bad1f5d0a004f0950148b6473aa51efd0f8e92967
