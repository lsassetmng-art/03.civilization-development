# R124 D4 R37E 公開認証復旧統合設計 R1

## 1. 基準・責任範囲
- 基準コミット `0f7d04cce173233347c2b0e4d27f821a467dad99`、main `092b746c3b6ac989f8115acac13bd396dc101ec3`。既存パッケージは改変せず後継パッケージを追加。公開・デプロイ・本番DB変更は本作業の対象外。
- 既存のパスワード/OAuth認証復旧R2のAWS隔離PG17合格証拠を維持。実プロバイダー通信は未検証。
- Gatewayは入口・署名付き受付証明、Ownerは本人確認/承認、Executorは承認済み復旧の実行、DBは対象固定/競合制御、Browserは操作記録と表示のみ。復旧経路は新規アカウント・セッション・handoffを発行しない。

## 2. 公開契約
`/api/civilization/auth/recovery/` 配下の POST password、POST unissued、POST oauth/start、GET oauth/callback/google、GET oauth/callback/yahoo、POST oauth/result。通常経路は既存Gatewayへ委譲。Origin・Sec-Fetch-Site、固定メソッド、サイズ制限、署名済み入口証明、既存受付上限を維持。復旧用の受付回数は既存 login/signup/oauth_start/oauth_callback/session バケットを共有し上限を増やさない。
- パスワード本人確認は既存Owner/Executorを使用。操作対象は既存署名付きepochと操作IDから導出し、ブラウザ指定のaccount/approvalは受け付けない。
- OAuth復旧は通常ログインとは別コールバック。固定された対象を新しいDBスコープに永続化し、一回限り取得。state・provider・browser binding・epoch・有効期限を照合。署名済みHttpOnlyコンテキストと結果を使用。再生成されたOwnerでも永続スコープを参照。承認秘密をブラウザに返さない。
- 未発行操作はDBロック内で既存操作と照合。未着信操作は同一トランザクションで対象を固定し既存復旧処理に委譲。登録受領の本人確認が必要な場合は記録を保持する。操作ID不一致・結果不明・期限切れは再送せず停止。

## 3. DB・秘密管理
`auth-oauth-recovery-scope.sql`：専用schema、RLS/FORCE RLS、owner、runtime、maintenance権限。put/take/purge の3関数。`auth-public-unissued-recovery.sql`：既存関数を置換せず2関数を追加、専用実行role、依存関数本文MD5/owner/security属性を照合。TLS、PG17、専用ログイン、固定role、関数本文とACL検査、同一トランザクションの確認。COMMIT応答不明時は再送しない。maintenanceは別プロセス、定期起動設定は対象外。導入順、role/schema事前作成、ロールバック、全既存roleへの権限波及はAWS隔離試験で検証する。

## 4. UI
ログイン・登録画面に復旧専用操作を追加。既存Web Locksと同じ排他範囲、操作記録を新規発行せず既存IDを使用、資格情報はストレージに保存しない。DB確定結果かつ操作記録一致時だけ対象記録を解除。OAuth復旧結果は明示確認。通常入口とセッション制御は維持。旧画面試験は後継V3の READY/RETIRED/BLOCKED 契約に対応（旧 PRESENT は現行Ownerで返らない）。

## 5. 検証と公開判定
新規Node試験37件（HTTP 16、browser 13、DB契約8）、既存復旧46件、現行入口契約対応画面回帰15件。HTTPは署名付きGoogle/Yahoo fixtureと模擬DBポート、ブラウザは模擬fetch/storage/locks、DB契約はSQL静的本文ピンと模擬PG Client。TSX構文確認は別途3ファイル。SQL実行、role導入、TLS実機、実プロバイダー通信、実効proxy、Owner runtimeの実接続、Next.js実画面のAWS総合試験は未実施。AWS UI試験ではログイン・登録の既存導線、未発行、本人確認、復旧結果確認、誤対象、複数タブ、応答消失、Owner再起動、既存セッション維持を確認。署名鍵管理/保守起動/実セッション接続も未完了。今回のGit保存は実装原本の隔離保存であり、AWS合格証明ではない。RELEASE_GATE=HOLD。

## 6. 保存
親/main固定、依存Blob照合、追加専用Tree、既存Tree不変、commit親照合、独立branch新規作成。既存branchの上書きなし、結果不明のref作成を再送しない。旧原本はfixtureとして同梱し、Git追加先では重複する既存UIライブラリを除外。新規パッケージには後継UI overlayのみ追加する。
