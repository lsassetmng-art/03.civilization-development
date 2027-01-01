# R124 D4 R37E 認証受領・世代入口 統合設計 R1
2027-01-01 JST / RELEASE_GATE=HOLD / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED

## 1. 前回の実機・保存証拠
親コミット `b303fff1d1b0f31db0a9f4a87007b223388ec133`、branch `work/r124-d4-r37e-auth-account-fence-20270101`。前回報告の PG17_ACCOUNT_FENCE=PASS_ISOLATED_REPORT_EVIDENCE、GIT_PERSISTENCE=PASS_ISOLATED_BRANCH、EXIT_CODE=0 を確認。既存436 blob（414依存＋22追加）の固定と、実際に使用する31ローカル原本のGit blob SHA-1一致を確認する。親コミットとmain参照を確認し、別branchへの追加のみ。既存原本、AWS、DB、本番を変更しない。過去の隔離PG17結果を再試験したと扱わない。

## 2. 正式後継実装と責任範囲
- owner-cutover-http-v3.mjs: 既存13経路と専用認証・OAuth・handoffを維持。session-identityおよび妥当なcontinueの実Cookieを正規hashSessionTokenでハッシュし、既存の専用account ACK portに送る。ACKがDB COMMIT確認後trueであり、再resolveで同一sessionIdを確認した場合だけidentity/handoffを許可。書いたSet-Cookieだけでは受領にしない。logoutではACKを行わない。GETの利用に伴うサーバ側の冪等な受領証拠記録という設計判断（外部から任意のhashを送る操作APIは作らない）。受領不能は503、証拠なしを匿名の成功と誤認させない。
- password成功応答に既存sessionRevisionの値をヘッダで返す。生sessionId、Cookie値、秘密、アカウントUUIDを公開応答に加えない。
- owner-cutover-runtime-v3.mjs: DB接続10種類。旧atomic recoveryを実機PASS済みunissued portへ置換、issued session復旧結果を旧経路で受けない。専用deliveryAck portを追加し、全DB同一host/port/database/CA、個別user/password。独立承認者にepoch signing keyを渡さない。privateOwner.inspectPredecessorは正規署名済みCookieのハッシュだけを返す。private typed callであり、外部ルートではない。プロセス分離・RPCは配置統合で実証する。
- browser-operation-v2.mjs: 同じWeb Locks/操作記録領域を使用。旧version1のunknown markerを保持。受理応答に有効なrevisionがある場合のみversion2 markerへ移行し、同じrevisionのsession-identity成功（DB ACK完了）でのみ除去する。リロードでもexact revision一致が必要。unknown issueを再送しない。別セッションの結果、紛失したrevision、偽・不正markerでは除去しない。通常の登録・logoutは既存操作契約を維持。login/signup実画面からこのモジュールを呼ぶ変更は未接続。
- public-entry-v2.mjs: 同じ2つのentry routeと既存分散admission/approval/consume SQLを利用。first/rotate/replace_readyというmodeはブラウザの意図のみ。120秒challengeをmode・接続元・正規旧Cookieのpredecessorに拘束。rotateは署名付き旧Cookieが必須、DBがretiredであると確認してから消費。first時に有効な旧CookieがあればPRESENTを返すだけでDBのready状態を証明したとは扱わない。replace_readyは明示操作のみ、同じfirst challengeが残存、元の承認がconsumed、DBがunused readyである場合に限る。元の承認証拠から正確なsuccessorを得て置換。生のepoch IDやapproval secretをブラウザへ渡さない。発行済みsession回復やrotated successorの応答消失回復ではない。古いchallenge v1とv2は混用しない。Gateway proofは既存経路を維持、modeヘッダは信頼証拠ではない。
- public-entry-runtime-v2.mjs: 独立承認者がadmission/approvalの2専用接続のみを構成。consumer鍵/資格情報を持たない。private owner inspectionとconsumerへの実IPC・鍵保管は工程2。
- epoch-entry-browser.mjs: 正常なfirst/rotateの2段階操作、明示的replace_ready、応答失敗時unknown。自動再送・自動復旧・CookieのJS読取なし。通常画面の入口準備、登録後・logout後の世代更新との結合は未接続。PRESENTはreadyと同じ意味ではない。

## 3. 検証
Node v22.16.0で最終一括 `node --test --test-reporter=tap owner-next/*.test.mjs`: 68 PASS/0 fail（既存試験構成を再利用したHTTP・runtime回帰42件＋追加26件）。HTTP/ブラウザ/entryの実コードに対する模擬DB/模擬provider/模擬ブラウザfetchであり、新規SQLなし。実PG17での今回の接続、実ブラウザ、Next.js全体build、AWS UI、外部OAuth providerは未実施。保存スクリプトは同じ試験を一括再実行し、親コミットの全436依存blobを照合し、追加以外のtree差分を拒否する。

## 4. 残作業5工程の固定
1. 認証基盤の完成: 今回は受領・旧復旧権限置換・世代入口の後継コードを検証。実ログイン画面・OAuth起動・登録/ログアウト後世代更新の結合、発行済みsessionの新鮮な本人確認を伴う復旧、登録受領復旧が残る。既存DB `recover_account_delivery_v1(uuid,uuid)` は独立した本人確認の結果を前提とし、生UUIDを公開復旧に直接接続できない。password照合とOAuthの承認済みbindingから対象を確定し、fresh proofを使い回せない契約が必要。今回その処理を模擬・暫定公開しない。
2. 公開経路の一括統合: Gateway/CloudFront/Nginx実効経路、専用ユーザー/鍵、定期保守、既存データ移行。DBポートやHTTPファクトリの単体試験で配置済みとは扱わない。
3. 実セッション接続: Persona認証・署名鍵・R37E実接続。
4. 管理画面の完成。
5. AWS総合試験・正式公開。

作業項目追加0。今回の設計は既存SQL変更を避けるために受領確認を既存session-identity/continueで行う方式を採用した。実機未検証の後継をmainや本番に適用しない。公開復旧未完了のためRELEASE_GATE=HOLDを維持。工程1を完了と表示しない。
