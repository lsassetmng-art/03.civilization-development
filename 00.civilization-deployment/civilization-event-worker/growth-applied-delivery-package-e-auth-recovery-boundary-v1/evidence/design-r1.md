# R124 D4 R37E 認証状態照会・復旧対象固定設計 R1
2027-01-01 JST / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED / RELEASE_GATE=HOLD

## 1. 根拠・責任境界
親コミット `7a212d774112d27cb0f0476afbbc2cfe62667a32`（work/r124-d4-r37e-auth-screen-20270101）の一致をGitHub比較で確認。アップロードされた画面保存アーカイブ REPORT.txt は LOCAL_SOURCE_BLOBS=PASS_50、LOCAL_SCREEN_CLIENT_TESTS=PASS_15、DEPENDENCY_BLOBS=PASS_451、NEW_FILES=13、GIT_PERSISTENCE=PASS_ISOLATED_BRANCH、EXIT_CODE=0。画面実配置・AWS UIは未実施。既存アカウント排他実機証拠は SSM 229aacac-c88e-4678-a3f0-02c6b0b5320b、PG17_ACCOUNT_FENCE=PASS_ISOLATED、REMOTE_EXECUTED_MANIFEST_SHA256=5ba7b0615d124632f17d1248da094f169935fadd6ee9af8304236c285e5f65f8、清掃・サービス復元PASS。既存原本を変更せず、後継パッケージとして設計。主要工程は既存5工程を維持する。

## 2. 既存世代状態の照会
- `civilization_auth_coord.browser_status_v1(text)` は限定3値 ready/retired/blocked のみ返す。DBのphase、期限、後継世代発行証拠、attempt上限を確認。存在しない、期限切れ、消費済み前世代、pending/running/active/uncertainなどはblocked。readyは観測時点の状態であり、後続発行の予約・保証ではない。既存のDB排他が最終判断する。
- 独立読取用 `civilization_auth_epoch_status_v1` はテーブル直接操作権限なし。`epoch-status-owner.mjs` は署名済みHttpOnly Cookieから内部epochを導出し、公開入力のepochを受け付けない。origin、method、path、sec-fetch-site、セッションCookieなしを検査。鍵はowner内に保持する。既存の独立approver/Gatewayは状態照会の限定結果だけを受ける。
- 既存 `epoch/challenge` の署名・admission境界を再利用し、既存Cookieがあるときに状態を返す。AUTH_ENTRY_READYならフォームを有効化、AUTH_ENTRY_RETIREDなら明示的更新を許可、AUTH_ENTRY_BLOCKEDなら停止。新規のbootstrap/rotate/replace_readyの承認・消費は既存DB処理を維持。状態照会でCookie再発行・復旧・marker解除を行わない。
- `public-entry-v3.mjs`, `public-entry-runtime-v3.mjs`, `epoch-status-owner.mjs`, overlayのepoch-entry-browser.mjs/.d.mtsとAuthEntryControls.tsxが後継候補。既存画面を維持するため、保存済みscreen overlayの該当3ファイルだけ上書きする。実Gateway、owner、approverのprivate IPC・秘密管理は工程2の正式配置で一体接続する。今回未配置。

## 3. 復旧対象固定・承認の一回性
既存 `recover_account_delivery_v1(uuid,uuid)` は実行時の未解決行を選ぶため、本人確認後に対象が変わると別発行を失効させる危険がある。後継migration `auth-recovery-boundary.sql` では次を採用する。
- 承認者専用 `civilization_auth_recovery_approval_v2` と消費者専用 `civilization_auth_account_recovery_v1` を分離。前者の `approve_account_recovery_v2` は信頼された呼出元の本人確認済みaccount・evidence hash・approval hash・確認時刻を受け、account行ロック下で未解決発行の正確なattemptを固定する。本人確認より後に発行された行を承認しない。確認時刻から120秒、証拠hash/承認hashの重複拒否。
- `recovery_approval_v2` / `recovery_consumption_v2` はRLS強制、更新・削除・TRUNCATE拒否、専用ロールにテーブル直接権限なし。消費はapproval hashのトランザクションロック、対象epoch（liveの場合）、account、正確なsession照合の順。対象が解決済みならfalse、他の発行へ移らない。既存 `atomic_recover_v1` を使い、対象の失効証拠・resolution・消費証拠を同一取引にする。旧account UUIDのみの直接実行grantを撤廃し、旧ポートはfail closedになる。既存ack・未発行復旧・発行処理の本文は変更しない。
- 承認は本人認証そのものではない。今回の承認DB試験は隔離fixtureの本人確認済み入力を使用する。実パスワード/Google/Yahooの検証済み証拠を生成・再検証する専用経路、資格情報改廃との競合対策、登録受領の復旧、端末markerの正式解除、公開復旧画面は未接続。承認者ロールを一般HTTP処理に付与しない。公開復旧はこれらの完成後のみ許可する。証拠の保管・長期容量設計も本番運用の既存保守工程で確認する。

## 4. 検証・運用
- 既存ソース17 blob一致、SQL新規3関数の本文MD5を接続コードと照合。構造検査のみであり、SQL構文・実行の最終判定は実PG17。TSX transpile構文検査1件PASS（型検査・Next.js buildではない）。新規16件＋後継入口回帰13件、合計29件PASS。初回の試験期待値不一致2箇所（認証ゲートは取引開始前、rotate試験の退役fixture不足）は試験側を修正し、製品コード原本を維持した。Node試験は模擬DB/通信。
- AWSは前回成功のSSM受付・実機清掃証拠を照合し、同じ隔離PG17 runnerを再利用。既存全機能の回帰再実行はせず、依存DDL・rollback検査と新規の状態・対象固定・古い証拠・ACK競合・COMMIT前後・再起動・ACL/TLSの検証に限定する。前回の本番データを読まず、隔離fixtureのみ。新規SQL導入失敗時は隔離DBを停止・清掃し、再送しない。既存サービスのPID・状態を保全し、メモリ不足の場合だけ既存の許可条件に従い開発AIWorkerの一時停止・復元を行う。
- 一括自己試験終了コード0、REMOTE_WRAPPER_BYTES=51073、REMOTE_REQUEST_SYNTAX_AND_SIZE=PASS。実AWSの新規PG17試験は未実施。Git保存・本番DB・既存サービス・Nginxへの変更なし。AWS実画面試験・正式配置・公開は未承認。

## 5. 残作業固定
1. 認証基盤の完成：状態照会コード・復旧対象固定DB候補を今回実装。実機PG17検証、実本人証拠と復旧導線・登録受領の接続が残る。
2. 公開経路の一括統合：Gateway・秘密管理・定期保守・旧経路切替・実効構成確認。
3. 実セッション接続：Persona実認証・署名鍵・R37E接続。
4. 管理画面の完成。
5. AWS総合試験・正式公開。
既存の主要工程数を増やさない。新規機能追加なし。公開はHOLD。
