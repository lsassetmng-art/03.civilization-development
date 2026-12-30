# R124 D4 R37E — PG17 HTTP受付永続性・隔離検証設計 R1

2026-12-30 JST / RELEASE_GATE=HOLD

## 原本
- 受領した R37E_DURABLE_HTTP_CLAIM_CHECKPOINT_R1.zip SHA256: f09e67520a2aacc27ca2675bd4558984476ca2d48c6ddc19b8191873ea69a594
- MANIFEST.sha256 42/42、PRIOR_MANIFEST.sha256 検証済み。Node v22.16.0 で v2 全123件再試験PASS。A〜D、E v2原本変更なし。
- Termux main=4e2e4602704dc4f06845dfa2bc82cda67d4fcbd4、実装参照=092b746c3b6ac989f8115acac13bd396dc101ec3、R37関連パス0件。リモートmainとの差異を読み取り専用で追加確認する。リポジトリに書き込まない。

## 責任境界
- 実SQL persona-http-claim.sql と claim-port.mjs, wire.mjs を変更せず、ハッシュ固定した検証ペイロードに含める。
- 既存AWSの成功済みR37D SSMコマンドから対象インスタンスを一意に照合。既存DeploymentOperatorのSTS照合必須。新規IAM・パッケージ導入・サービス停止・本番DB接続・既存DBファイル操作なし。
- 新規一時ディレクトリ内にPG17クラスタを作成。loopback/TLS、隔離DB、専用ロールと一時生成パスワード。試験後クラスタ停止・一時ディレクトリ削除。停止状態不明なら削除せずHOLD。テスト用ロールは隔離クラスタのみに存在する。
- 同じoperation_idの4プロセス競合、別deployment重複、全行値、ACL/RLS/追記制御、期限と競合待ち、ロールバック、再起動後の行一致・重複拒否を検証する。実COMMIT成功後にClient層で応答を遮断する試験は、物理ネットワーク遮断ではない。COMMIT送信前のClient層障害、誤CAも試験対象。
- SSM送信前にpending記録、受領ID保存、--resumeで同じコマンドを照会。不明送信は再送しない。新規実行は既存pending/receipt/completedを拒否。既存R37D実行中も拒否。失敗時は別の本番作業へ進まない。
- 実行結果の短いマーカーのみ報告。秘密鍵・パスワード・認可トークンを報告しない。

## 検証範囲
- 実施済み: 原本42件照合、123件回帰、シェル・Node構文、内包ペイロードハッシュ、模擬AWS CLIで送信応答不明時の再送防止。
- 未実施: AWS実行、PG17実DB、実セッション/権限接続、署名済みprepared packetの実取得、実Dランタイム接続、管理画面AWS UI試験、Git保存、リリース。
- 残存制約: Termuxと参照コミットの不一致。既存HMACセッション単独ではdual session/MFA/appointmentの認可を満たさない。正式な実接続の原本と配置を確定するまでルート公開禁止。
