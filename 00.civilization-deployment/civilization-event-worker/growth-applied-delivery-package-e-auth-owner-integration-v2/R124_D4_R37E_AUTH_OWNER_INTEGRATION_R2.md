# R124 D4 R37E — 認証所有者・既存画面統合変更セット R2
2026-12-31 JST / 分離保存対象 / 中央設計採番未実施 / RELEASE_GATE=HOLD

## 1. 原本と変更範囲
親は 561401b2af768219cb379c0940d089504c289bcc。前回実行報告で既存304件、ref照合10件、157原本、Git保存PASS。認証原本24本、既存ブラウザ契約、R102/R103/R104/R115/R119/R124各SQLを実ファイルで確認。既存 login/signup は旧形式、signup は受付実装なし。旧ログインは localStorage と旧署名Cookie を利用する。回収済み正式認証はDBセッションとrevisionを使用する。

`overlay/` は将来CivilizationOS webの同名パスに適用する正式な変更セット（既存画面2本・正式認証原本24本・ブラウザクライアント2本・遷移契約2本・dispatch型宣言1本、計31本）。原本24本のうち22本はbyte一致、2本は継続時revision検証のため変更。既存ブラウザ契約は `handoffRevision` を追加、原本は不変。既存画面構成AppShell/HandoffPanel/localeを再利用。保存先は開発worker内の新規パッケージのみ。実webパスを変更しない。並行する公開認証ルートや仮ログインではない。既存原本と統合候補の区別を維持する。

- login：正式session-identityを読んでからlogin/logout。成功応答だけで本人を確定しない。表示されたDBセッションで明示継続。異常応答は自動再送せずセッション再確認。資格情報はlocalStorageに書かない。
- signup：サーバが返した法務文書本文・バージョンを表示し、すべての文書同意とパスワード確認を要求。未知結果では同画面から再送しない。別画面・再訪での人間による再試行までは禁止できない。
- 継続：CivilizationOSの既知メニュー、Persona/AIWorkerの既存state/PKCE経路に限定。URL任意指定、旧Aerial tokenの伝搬、未確認の他OS導線は拒否。旧callerの別経路/locale/return先は未統合。既存の全導線を維持したとはいえない。
- handoff：画面で確認したrevisionを既存GET continueの5番目の必須項目 `session_revision` に追加。受信Cookieを正式resolveで照合し、不一致・失効時はissueを呼ばない。同じCookie tokenで既存issue_os_handoff SQLがaccount/sessionのロックと期限・失効を再検証する。revisionは認可資格ではなく比較用識別子。queryに入るためAWS ingress/access logにstate/challenge/revisionが記録されない設定の確認が必須。既存trusted ingressはGETの全queryを署名対象とする。continueを直接呼ぶ既存callerは新契約へ同時移行する必要あり。server-to-server exchange/inspectionの応答と独立key契約は維持。
- `overlay-plan.json` は固定親のGit treeから現webパスのpreimage blobと候補blobを列挙する。AWSのpreimageとは別。適用/上書き機能は持たない。先の承認済みDB/API境界を一括で公開することはしない。

## 2. OAuth正式移行の残ゲート（今回未実装）
旧callbackは userinfoのsub/id/user_id と SHA256(provider + ':' + subject) の先頭32桁による旧IDを発行。正式R102はoauth_bindingに完全hash、accountへの外部キー、active/revokedを持つが、R103はowner_readのみでbindingの登録/更新を許す正式関数・RLS policyなし。sessionはlogin_methodのみでbinding_idを保持しない。resolve_session/issue_os_handoff/consume_os_handoff等はaccount/sessionの状態を使う。単にoauth_bindingをSELECTしてsessionを発行するだけでは、紐付け解除後の既存セッションの失効を保証できない。

次の所有者変更セットの要件：
1. 既存DBにおける既存正式binding、旧IDと各OS参照の対応を所有者が確認。旧IDの無条件UUID化、短縮hash/email/displayNameによる自動結合、旧Cookieからの無条件正式発行禁止。0300908 canonical identity issuance truthはCivilizationOS civic identity domain。承認済み既存bindingと新規ID発行の責任を分離。
2. 既存bindingに対する正式セッション発行/ローテーションと、bindingの登録・失効を所有者APIとして設計。binding別session provenanceと失効を原子的に維持し、発行/失効/consume/resolve/Persona binding lockの相互競合を検証。既存binding hashの方式は実データ照合前に断定しない。ID対応と所有者の移行判断は未確定のため、SQL変更を捏造しない。
3. Google/Yahoo callbackを公式仕様・provider本人証明・state/PKCE/nonce・リプレイ・正規redirect URIと照合し、正式DB発行へ統合。旧callbackは今回変更しない。このためoverlayは単独公開不可。既存OAuthの無効化や削除も行わない。Google/Yahooの画面リンクも正式接続完了時に統合する。
4. Portalの実persona start/callback原本は固定Git refで取得不能（404）。AIWorker start/callbackの既存原本は固定refで確認できたが、AWS稼働版との全一致未確認。各callerの新continue契約と失効/ログアウト連携も同時に確認する。既存のlegacy localStorage利用・旧認可ガード全体は未移行。

## 3. 検証・受入
- 旧回帰304件。新規31件（純粋遷移契約と実HTTPハンドラ・実handoff SQL呼び出しアダプタをfixture DB/認証で接続）、変更後ブラウザ契約の20件再試験、計355実行。新規独立シナリオ数は31。TSX2本の構文診断、API route10本のstrict TypeScript型確認（アプリ全体の型確認ではない）。Node22.16、TypeScript5.8.3。
- AWS UIは未実施。全体Next typecheck/build、TLS/ACL/RLS・実DB、実OAuth、実MFA、旧ユーザー移行・他OS導線、別タブの変更/失効/再送拒否、R37E操作画面と6段階通常/復旧のブラウザ受入が必要。UI合格条件をNodeの試験で代用しない。
- 本番認証DB・稼働サービス・main・Termux HEADは変更しない。隔離branchのみ追加。保存が不明応答なら自動再送しない。Git上で新規branch CIが発火する可能性あり。後日の実反映は新規branchからの選択、AWS隔離コピーのpreimage確認、バックアップ/復元試験、失敗時のロールバック、別GOを必須とする。
- R37全体14/15、R37E 6/10の従来工程数基準は据え置く。公開準備の残工数を表すものではない。SIGNING_CUSTODY=PENDING、REAL_SESSION_WIRING=PENDING。
