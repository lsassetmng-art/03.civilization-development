# R124 D4 R37E — 認証所有者・原子的発行証拠と復旧 R1

## 1. 原本・責任範囲
親コミット `c2549d65f0863f31d67dffaf36d49b1ab11792f2`（Gateway保存報告 EXIT_CODE=0、543件のテスト実行、249依存blob照合）。今回GitHubの親ブランチ一致と auth-coordination.sql / coordination-pg.mjs / oauth-session.sql の3 blob一致を確認した。先行AWS隔離PG17実機試験 SSM `8aa4016d-c11e-489c-9da5-271593526b22` の終端・清掃を次の実行前に独立確認する。正式DB認証所有者 CivilizationOS が発行・失効・登録を担当する。R37Eや他OSには認証所有権を移さない。既存9関数を上書きしない。今回の対象はSQLとサーバー専用PGポート、隔離実機試験であり、公開HTTP/ブラウザ/実プロバイダー/署名鍵管理は含まない。

## 2. SQL契約
`auth-atomic-owner.sql` は1トランザクションで実施。PG17、明示承認GUC、管理者、4専用NOLOGINロール（無権限・無メンバー）、既存7関数の本文・所有者・設定・ACL、ブラウザ世代及び操作台帳が空であることを導入条件とする。稼働中の旧経路を停止・排出する実運用ゲートは別途必須（DB移行単独実施不可）。旧世代が存在する場合は手動削除を許可しない。本番では既存データの正式移行設計が必要。試験ランナーで削除するのは隔離DBの意図的に挿入した1テスト世代のみ。

- coord owner の `atomic_lock_v1` は browser 行をロックし、固定attempt、kind、世代、期限、READ COMMITTEDを検証する。実行時は running のみ。復旧は running/uncertain/active/retired を許容するが、pending/ready は拒否する。
- `atomic_password_v1` / `atomic_oauth_v1` は既存の正式発行関数を呼び、同一DB取引で追記専用receipt（attempt/epoch/種別/correlation/session ID/session hash）を挿入し active に遷移する。従来セッションの暗黙置換はしない。生token、パスワード、OAuth code はreceiptに保存しない。
- `atomic_signup_v1` は既存正式登録関数を呼び、account IDをreceiptに記録して世代をretiredとする。アカウント登録と証拠を同じ取引に固定。新たなログインには正式に発行した別世代が必要。
- `atomic_recover_v1` は同一行ロックで発行と直列化する。証拠がない running/uncertain は fence receipt と retired を同時保存して後発の発行を阻止する。session receipt がある場合、active側のhash・正式session IDとhashを照合し、既存失効関数を呼び、失効または期限終了をDBで確認してretiredとする。登録証拠があれば `registered` を返す。復旧結果は `fenced_no_issue` / `session_inactive` / `registered` の3値のみで、ID、hash、tokenを返さない。世代の存在・一致が未証明なら復旧しない。復旧要求の本人性・ブラウザ所有証明・再認証のHTTP設計は未実装。
- 旧runtimeの直接登録・直接password発行、旧OAuth issuerの直接発行、旧lifecycleの独立settle/retire権限を取り消す。旧PGポートのACL pinと互換ではないため、全経路の新ポート対応を公開前に必須とする。既存の解決・失効・handoffの関数本文は維持する。旧Cookie、旧発行経路へのfallbackなし。今回の切替SQLは隔離試験限定。
- receiptはRLS強制・owner読取/追記のみ、UPDATE/DELETE/TRUNCATE拒否。ログには識別情報を出力しない。receiptの正式保存期間・アーカイブ・容量監視は未確定。期限切れの既存coord purgeとは別責任とし、今回無期限の記録削除を自動実行しない。retired世代が削除された場合は古いepochを再発行してはならない。

## 3. PGポート
`atomic-owner-pg.mjs` に専用password/oauth/signup/recoveryおよび改訂lifecycleポート。固定TLS/PG17、ログインと専用SET ROLE、権限、関数本文（新旧公開8本と依存9本）、取引PID/XID、厳密な入力・戻り値を検証する。コミット応答不明時には自動再試行・再発行しない。生tokenはポート入力に含めない。認証済みcredentialの判定、法務文書選択、OAuth本人検証、秘密管理は既存ownerサービスの責任。結果不明時の正式復旧をユーザー要求に結び付ける実サービス統合は次工程。

## 4. 受入・ロールバック
新規模擬DBテスト24件、既存flow55件、coord/gateway55件（合計134件、重複回帰あり）。既存SQL blob8本・関数10本等の既存gate、新規依存pinを再実行。ローカルにPG17サーバーがないためSQL実行試験は未実施。次のAWS隔離試験では承認無し/旧epochあり/再導入拒否、正式password/OAuth/登録、異なるattempt拒否、発行前fence、COMMIT前ロールバック、実COMMIT応答をクライアントで破棄する試験、4接続競合、発行対復旧直列化、TLS不正CA、旧ACL除去、receipt不変、再起動後復旧、無関係な既存session保持を確認。HTTP/API公開・本番DB書換・Git書込なし。実機試験不合格時は隔離cluster停止・作業ディレクトリ削除、停止した開発サービス復元。既存SSM送信の自動再送禁止を維持。固定tarヘッダ、ソースmanifest SHA256とAWS展開manifest照合を追加。物理回線切断ではなくCOMMIT成功応答の受領を試験クライアント内で抑止する。実機PASS後に新規SQL・ポート・成功証拠をGitへ保存する。

RELEASE_GATE=HOLD / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED / AWS_UI=NOT_RUN。
