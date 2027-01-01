# R124 D4 R37E — アカウント横断未受領発行制御 R1
2027-01-01 JST / DESIGN_GO_ONLY / RELEASE_GATE=HOLD

## 1. 根拠・既存正本
- 前回公開入口保存報告 `R37E_AUTH_PUBLIC_ENTRY_PERSIST_R1_20270101_125945_24689.tar.gz` の REPORT: 392依存照合、22追加、累積819試験成功、分離保存 `8e76ad8682400678a8cdabe444065c7cf1bd778e`。GitHub compare で `work/r124-d4-r37e-auth-public-entry-20270101` と一致。main、既存branch、Termux HEAD不変更。
- 公開入口隔離PG17の SSM `6790fe7a-5a3d-467a-887f-b2376beca143` は成功済み。今回の実行前にその完了・清掃・実行manifestを照合する。前回の入口競合実機試験は重複実施しない。
- 前回ランナーの圧縮payloadを展開して全MANIFEST照合。GitHubの実コードblob 4本（atomic SQL/PG port、epoch PG port、public-entry SQL）を実ファイルと照合。既存原本を変更しない。既存の password issue と OAuth issue が同一 account 行を `FOR NO KEY UPDATE` することを確認。原子的発行は epoch→account→session→receipt→epoch finish の順。既存 receipt は変更禁止。

## 2. 今回の恒久実装
- `auth-account-fence.sql`: `atomic_receipt_v1` の AFTER INSERT trigger で password/OAuth の正本 session_id/token_hash を照合し、同じ account ロック下で未解決の delivery がないことを確認。発行、監査、receipt、delivery を同一取引で処理。競合時はSQL例外によって先行する発行作業も全てrollback。新規セッションを別の発行経路で作らない。signup/fence receipt は別契約のため login delivery に混入しない。
- `account_delivery_v1` と `account_delivery_resolution_v1` は append-only。FORCE RLS、owner限定読取/挿入、UPDATE/DELETE/TRUNCATE拒否。account index と attempt PK を使う。受領済み既存セッションは新規発行を妨げない。未受領の失効・期限経過だけではフェンス解除しない。
- `ack_account_delivery_v1`: 実Cookieのサーバー側hashを受ける私設ポート。receipt、epoch、account、session を照合し、epoch→account→session の順でロックする。active sessionのみ受領を記録、同一証拠の既受領ACKは冪等。Cookieを返した事実だけではACKとしない。ハッシュをブラウザが直接指定する公開APIは不可。
- `recover_account_delivery_v1`: 私設の専用回復ロールだけ。新鮮な本人認証から導出した account UUID を信頼できる呼出元が渡す。公開ブラウザ入力の account/epoch/attempt を信用しない。account の未解決receiptをDBで選択し、live なら epoch→account→既存atomic_recover を実行。該当sessionだけを無効化した証拠を確認して解決。別端末の受領済みsessionを維持。既に失効済みまたは期限切れの場合は正本sessionの非活性を確認し、accountロック下で明示的解決を記録。期限で自動解除しない。旧epochがpurge済みでも同じ非活性証拠で回復可能な設計。残存active表示の旧epochの退役は既存保守に委ねる。
- `recover_unissued_v1`: 旧 recovery ロールから直接 `atomic_recover_v1` を撤廃し、発行なし・登録済み・fence receiptのみ許可する専用入口へ切り替える。発行済みのsession receiptに旧入口を使用できない。登録は既存login_identifier/civilization_idの一意性を維持、登録済みIDを再発行しない。公開登録受領/本人確認済みの復旧UIは別契約で未実装。
- `account-fence-pg.mjs`: R3固定TLS/role/transaction契約から新しい3役割の固定ポートを作成。旧APIの任意SQLは不許可。catalogによる関数本文・所有者・固定search_path照合、triggerの存在と有効状態照合、PID/XID一致、COMMIT応答不明時は再送せず失敗。新しい回復ポートは本人性を検証する装置ではない。本人確認結果を捏造できる任意公開プロキシを作らない。

## 3. 配置・移行責任境界
- 新規SQLは明示承認、PG17、superuser、専用NOLOGINロール2本、旧関数本文/回復ACL照合が必要。既存session receiptまたは生存sessionがある場合に導入拒否。既存データに受領状態を推測してbackfillしない。全DDL導入/rollback rehearsal、不承認拒否、再導入拒否を隔離PG17で実施。既存認証SQLファイルは不変、追加DDL/権限変更のみ。旧回復ポートを撤廃するため正式ランタイムとの一括移行必須。
- 本人認証の新鮮性、OAuth proof再利用拒否、本人確認済み回復の実HTTP接続、ACK経路へのGateway署名/CSRF/rate制御、ブラウザ受領確認・UI再送/復旧、発行前のtrigger構成の本番検証は未実装。専用回復ロールをブラウザ入口/通常認証HTTPへ渡さない。発行済みセッションの利用開始とACKの順序を公開切替前に確定する。本人確認の根拠を持たないaccount UUIDは承認にならない。
- ログアウト、管理者無効化、OAuth失効、期限切れ等の無効化は既存処理を維持。新しい回復は別の未受領accountだけを対象とする。今回の実機セットは通常ログアウト後の明示解決、正常セッション維持を含む。新規SQLを通した管理者/OAuth失効、purge後の回復、長期間蓄積時の検索負荷、既存データ移行は別途検証が必要。DBのロックで競合時fail closed、短期再試行は行わない。公開条件を緩和しない。

## 4. 受入試験・証拠
- 新規Node 19件: 固定3ロール、厳格入力、接続・ACL・依存・trigger・PID/XID・異常応答・COMMIT応答不明・closeの拒否、正常false/不正結果拒否。関連既存148件（公開入口36、関連83、原子的DBポート29）を再実行、合計167件。819は前回保存報告の累積であり今回の再実行は重複加算しない。19新規は未保存。
- AWS実機: SQL導入/rollback、固定TLS・権限、登録一意性、4接続別epochのpassword/OAuth競合、ACK後の複数端末、発行/ACK/回復のCOMMIT前後、ACK/回復競合、ログアウト後の明示解決、immutable ledger、旧回復入口拒否、再起動後の未受領維持。実機fixtureの account UUID は試験で作成した正本を使う。実際の本人認証HTTPをテストしたとは扱わない。
- 既存AWS隔離ランナーを再利用、送信前のpayload/manifest/容量照合、SSM prior terminal gate、unknown send no resend、隔離環境停止/清掃、メモリ不足時のみ既存AIWorkerOS dev pauseと復元。AWS上のUI試験は未実施。Git書込なし、本番DB変更なし。
- 本環境にPG17サーバーなし。SQL構造/ハッシュ照合とNode試験、Bash構文、送信ラッパー往復・容量まで。新規SQLの実PG17動作は実行報告を受領するまで未検証。今回のGOは設計方針の承認のみ。
