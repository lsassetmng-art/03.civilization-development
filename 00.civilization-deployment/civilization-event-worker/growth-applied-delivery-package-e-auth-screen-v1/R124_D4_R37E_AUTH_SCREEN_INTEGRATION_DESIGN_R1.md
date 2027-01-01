# R124 D4 R37E 認証画面接続設計 R1
2027-01-01 JST / RELEASE_GATE=HOLD / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED

## 1. 保存済み根拠
親コミット a3b51a7ec358d8c7763f77965e7e9ac797d488d7 / work/r124-d4-r37e-auth-receipt-entry-20270101、main 092b746c3b6ac989f8115acac13bd396dc101ec3。今回のアップロード REPORT.txt に LOCAL_SOURCE_BLOBS=PASS_31、LOCAL_NODE_TESTS=PASS_68、DEPENDENCY_BLOBS=PASS_436、NEW_FILES=15、TREE_EXACT_ADDITIONS=PASS、GIT_PERSISTENCE=PASS_ISOLATED_BRANCH、EXIT_CODE=0 を確認。GitHub比較で親ブランチ・main一致、前回15追加ファイルのblob照合一致。前回試験の再実行を行ったとは扱わない。今回の保存では既存451 blob（436+15）とローカル50ソースを照合する。

## 2. 正式な画面責任範囲
- 既存 auth-owner-integration-v2/overlay/app/login/page.tsx と signup/page.tsx を後継 overlay に置換する候補。元の AppShell、HandoffPanel、usePortalContext、言語・handoff navigation、法定文書契約を維持。
- auth-screen-client.mjs は画面制御のみ。owner browser V2 の共有Web Locksと永続操作記録、epoch entry browser の2段階通信を使用。独立したセッション発行・本人認証・DB操作を持たない。正規セッション読取と同一revisionの受領確認が終わるまで画面を authenticated として利用しない。古い v1 unknown marker や別revisionの場合、セッション読取が成功しても新規発行・更新・handoffを許可しない。マーカーを消す独自処理なし。実Cookieは読まない。
- ログイン、登録、正常なログアウト後の明示的世代更新、初回未使用入口の明示的復旧、Google/Yahoo開始の既存POST契約を接続。OAuthは固定2 provider・固定相対action・安全な既存navigation検証・Web Locksの下でnative form POSTを開始。外部providerの実ログイン・復旧結果はまだ検証していない。自動再送なし。
- 入口はユーザー操作で準備。AUTH_ENTRY_READY の確認時だけ資格情報フォームを有効にする。既存 public-entry-v2 の AUTH_ENTRY_PRESENT は署名済みCookieの存在のみでDB phase=readyの証明ではない。そのため PRESENT を READY と同一視しない。退役済みなら明示的 rotate、初回未使用の応答消失なら明示的 replace_ready（既存DB判断を利用）。再読込した未使用ready世代の正規状態照合は未接続。現行のまま公開しない。
- ブラウザ用 canonical client と navigation は親 overlay のものを維持（重複保存しない）。browser-operation-v2.mjs/.d.mts は receipt-entry-v1 原本のimport先を同じlib内へ移すのみ。epoch-entry-browser.mjs/.d.mts は byte同一。verify-overlay.cjs でこの契約を確認する。新packageのoverlayは旧正式overlay全体を置き換えるものではなく、旧overlayを適用した上で明示された変更ファイルを上書きする。旧API route runtime は本番に反映しない。Gateway/owner runtime の正式接続と一体で配置する。

## 3. 残る本人確認済み復旧（既存工程1、追加工程なし）
実SQL auth-account-fence.sql の recover_account_delivery_v1(uuid,uuid) は account UUID から現在の未受領行を選び、対象sessionを失効させる。入力が本人確認の結果であることは呼び出し側の責任で、DB入力に正確な対象attemptを受け付ける契約はない。公開画面からUUID、attempt、任意の証明を受け取ってそのまま渡さない。
正式公開前に、(a)既存password credential検証・rate制限または既存OAuthの検証済みprovider bindingで本人を確定、(b)復旧対象と新鮮な証明を一回限りに束縛し、遅延/replayで新しい未受領発行を失効させない、(c)ACKと競合時も正確な対象だけ解決、(d)登録済みIDの結果照合と端末markerの安全な解除、(e)署名済みCookieのDB世代状態の確認を統合する。無条件marker解除・Cookie削除による復旧・旧直接発行経路は不可。今回はこの復旧SQL/公開HTTPを実装したとは扱わない。

## 4. 検証・保存
Node実コードの通信模擬試験15件（入口未準備、既存Cookie存在のみ、明示更新、応答消失、受領同一revision、異revision、他タブ、登録・ログアウト・OAuth）。3 TSXファイルのTypeScript transpile構文検査。React実画面の操作試験・Next.js全体build・AWS実UIは未実施。ユーザーのAWS UI方針に従い、本番反映ではなく既存保護を確認した隔離AWS環境で受入試験する。前回68件成功証拠は維持し、今回再実行しない。既存451 blob照合、新規13ファイルの追加専用Git branch（work/r124-d4-r37e-auth-screen-20270101）。AWS/DB/既存Git branch/main/Termux HEADは変更なし。

## 5. 残作業5工程の固定
1. 認証基盤の完成: DB実機PASS、受領・入口・画面コード接続候補。残る本人確認済み復旧、登録受領復旧、既存世代の状態確認、AWS実機での画面接続確認。
2. 公開経路の一括統合: Gateway、秘密管理、定期保守、既存データ保全、既存route正式切替。
3. 実セッション接続: Persona実認証・署名鍵・R37E接続。
4. R37E管理画面の完成。
5. AWS総合試験・正式公開。
新しい製品機能や主要工程は追加しない。今回のUIコードは未配置・未公開。設計上の未完事項が解決されるまでRELEASE_GATE=HOLDを維持。
