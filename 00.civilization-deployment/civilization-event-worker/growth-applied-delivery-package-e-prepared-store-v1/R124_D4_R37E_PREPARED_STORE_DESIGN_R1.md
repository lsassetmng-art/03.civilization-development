# R124 D4 R37E — 永続署名要求・署名済み操作ストア R1
2026-12-30 JST / RELEASE_GATE=HOLD / 中央設計採番未実施

## 根拠・変更範囲
- 前回 `R37E_OPERATION_PREPARATION_20261230_211710_2416.tar.gz` の REPORT と TAP を照合。221/221 PASS、97 Git blob 一致、新規8ファイル保存、コミット `27bf1979e307bce5948f19ef037d3eedaaa5a685`。GitHub compare でも親との差分は追加8件のみ。既存の操作署名準備、HTTP claim、D・IPC は変更しない。
- 新規パッケージ `growth-applied-delivery-package-e-prepared-store-v1`。既存操作契約から正規署名バイトを計算し、保存された要求の完全一致と署名検証を要求する。R37E HTTP 受付 claim と D 業務予約・発行・送信 claim は別責任のまま。署名準備ストアは実行許可ではない。

## 永続記録と権限
- Persona PG17 の独立 schema `persona_r37e_prepared`。明示承認、バージョン、UTF8、専用 NOLOGIN/NOINHERIT 3ロール、既存schemaなし、default ACLなし、事前membershipなしを確認して一括インストール。既存DB構造には変更なし。実DBロール作成・配備は別ゲート。
- `plan_v1`: 操作IDまたはgrant IDを共通PKとし、kind/deployment/expiry/actor scope、正規化済みJSON文字列、SHA256、記録時刻・XIDを保存。`proof_v1`: 同じIDをPK/FKとし、署名済みgrantまたは資格情報なしの封印済みパケットとそのSHA256を保存。重複はfalse、更新・削除・truncateは禁止。FORCE RLSと専用definer関数。スーパーユーザー/DDL所有者による管理変更まで防止する機能ではない。
- writer は `put_plan`,`put_proof`,`read_plan`,`read_proof` のみ、reader は `read_prepared` のみ。reader はgrantや未署名要求を取得できず、deployment/操作ID/7つの本人・セッション・任命・鍵フィールドとroleが完全一致し、有効期限内の封印済み通常/復旧実行記録のみ。writer は上流の専用信頼プロセスであり、HTTPクライアントには資格情報を渡さない。SQLは構造、ID、期限、ハッシュ、既存要求とgrantの一致を検査する。暗号署名・現行権限の検証は既存JS契約と認可所有者の責任、SQL単体は認可ではない。
- 接続は既存claimポート同様、固定ロール、TLS CA、DB/ログイン/PG17、限定membership、PID/XIDの一致を確認。書込みはCOMMIT応答が正常で接続終了成功の場合のみtrue/falseを返す。読取りはROLLBACK・接続終了確認。不明COMMIT後の再送/ROLLBACK要求を禁止しHOLD。通信エラー後に新規操作を自動生成しない。明示的な再照会で永続記録の存在を確認することは再送ではないが、Eでの独立再認可・確認・HTTP claimは必須。未知の実行結果をこのストアから実行成功と判定しない。

## ワークフロー
1. 信頼済み認証所有者が新鮮な context/activeReads/sessionExpires と本人情報を取得。通常 `issueNormal`、復旧承認者 `issueGrant` は既存準備契約で署名対象を生成し、署名要求のDB COMMIT確定後だけ返却。
2. 独立した鍵保管・署名者が署名。`recordGrant` は保存済みgrant要求と完全一致し、既存 `prepareRecoveryExecution` の全権限・署名・期限検証を再利用する（検証のため生成した実行draftは破棄し発行しない）。承認者本人scopeも検査し、署名済みgrantを追記する。
3. `issueExecution` は永続grantを取得して既存準備契約で再検証し、実行者本人scopeを確認して署名要求を追記。SQLも先行grantを要求する。grant消費の業務制約は既存Dの責任、新しい業務実行権は付与しない。
4. `recordOperation` は署名返却された操作と永続要求の完全一致を検査。復旧では先行署名済みgrantの完全一致も要求。既存 `seal` で現在の証拠と署名を検証し、資格情報なしの封印済みパケットを追記する。書込み確認後のみ保存済み応答。本人snapshotは信頼境界から供給され、別途実認証と期限・失効の再確認が必要。
5. `loadPrepared` はEの独立認証で得たactorと期限を検査して、readerポートからスコープ一致記録を読取り、正規JSON/SHA256、操作ID/部署/署名形式/期限を再確認し、現在の資格情報を一時メモリで `attach` する。その後既存E/Dの独立preflight、HTTP claim、D再認可へ渡す。本モジュールにはHTTP listenerも自動署名/実行機能もない。
- 記録は資格情報・秘密鍵を保存しない。構造検査は秘密情報の一般的な検知ではなく、信頼済み証拠の署名済み内容に任意の秘密が混入しないことは所有者責任。署名証拠には本人・セッション識別子を含むためアクセス制御、保存期間/容量、監査・廃棄ポリシーを本番前に確定する。

## 検証・適用制約
- ローカル Node 22.16.0、既存221件＋新規workflow22件（実Ed25519、試験用本人・鍵・ストア）＋PGクライアント模擬12件、計255/255 PASS。PG SQL の実インストール・競合・再起動・ACL/RLS・TLS実通信は未実施。新規SQLを本番に適用しない。過去のHTTP claim PG17成功とは別。
- 既存105 blob pin（97 + 前回新規8）とローカル79ソース pin を照合した後、追加のみの子ブランチに保存する。Termux HEAD/main/既存分離ブランチは変更しない。Git保存処理は既存の成功済みrunnerから導出。Git不明応答は既知refの読戻しのみで自動再送しない。孤立Git objectやCI起動の可能性は残る。新規SQLはファイルとして保存するだけ。
- 次の実行ゲートは新規ストアのPG17隔離実機試験（実DDL、独立3ロール、権限、grant/operation順序、重複競合、commit切断、再起動、クリーンアップ）。正式な署名鍵保管/本人確認、稼働Web認証接続、観測・attestation供給、専用管理画面・AWS UI総合試験は未完了。R37Eの6/10を維持、リリースHOLD。
