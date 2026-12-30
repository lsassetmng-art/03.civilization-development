# R124 D4 R37E — 認証所有者の統合・移行ゲート設計 R1
2026-12-30 JST / 設計案・中央採番未実施 / RELEASE_GATE=HOLD

## 1. 最新の確認結果
- R37E_AUTH_BROWSER_R2_20261230_231227_20400.tar.gz 内の REPORT.txt と tests.tap を確認。304/304 PASS、ブランチ照合10/10 PASS、依存157/157 PASS、新規7件、Git保存PASS、終了0。
- 保存コミット 561401b2af768219cb379c0940d089504c289bcc、branch work/r124-d4-r37e-auth-browser-20261230。main不変、AWS_CALL=NONE、PRODUCTION_DB_MUTATION=NONE。
- AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED、REAL_SESSION_WIRING=PENDING、SIGNING_CUSTODY=PENDING、AWS_UI=NOT_RUN。
- AWS稼働ソース照合は R37E_DEPLOYED_AUTH_GATE_R1 の証拠により、正式24本に対して一致0/欠落17/不一致7。これはソース配置先の比較であって、実行中ビルドの内部動作や本番DBの状態の証明ではない。

## 2. 正式原本と責任範囲
- `0300908_CIVILIZATION_IDENTITY_ISSUANCE_RECORD_MODEL`（統合設計書 Part02、738182–738233行、Part05、121188–121236行付近）: 発行真実はCivilizationOS civic identity domain、発行記録の自然キーはidentity_scope/issuance_ref。旧IDの自動移行方法は規定されていない。
- Git親 561401b2... の `01.civilization-os/civilization-os-web/app/api/civilization/auth/oauth/callback/[provider]/route.ts` blob 30d16e4d1041d1c37e8149fca12a7d3bede785f8。旧callbackはprovider userinfoのsub/id/user_idを採用し、SHA256(provider + ':' + subject) の先頭32桁から `oauth:<provider>:<32 hex>` を生成。旧cookie・localStorageの経路を使用する。これは旧実装の説明であり新規の正当な本人証明に利用しない。
- 回収済み `lib/civilization-identity-issuer.mjs`: password-registration:v1の新規候補はUUID v4、正式発行はDB登録のCOMMIT。`r22_r103_civilization_auth_runtime.sql` のregister_password_accountはoauth:接頭辞を拒否する。
- `r22_r102_civilization_auth_foundation.sql`: account.civilization_id UNIQUE、oauth_binding(provider_code,provider_subject_hash) UNIQUE、binding_status active/revoked、session.login_methodはcivilization/google/yahooを許容。回収した正式SQL7本の発行・回転関数はpassword用。oauth_bindingテーブルの存在だけではOAuthセッション発行・既存ユーザー移行が可能とはいえない。
- Persona認証、AAL2、Civilization handoff参照、R37のappointment/key/actor照合は各所有者の既存契約を利用。R37EはID発行・OAuth本人紐付け・署名秘密鍵の所有者ではない。

## 3. 推奨する正式移行方針（未承認）
1. 既存アカウントのCivilization IDおよび他OSの参照を無断変更しない。旧OAuth IDは照合用の識別子として扱い、旧cookie、短縮hash、メール、表示名だけでアカウントを自動結合しない。
2. 既存の正式に承認されたbindingが存在する場合のみ、そのaccountを利用。provider側の現在の本人証明と完全なsubject hashを照合し、active account/binding/セッション失効をDBで再確認する。hash方式・既存bindingの整合性・失効時のセッション処理は所有者承認後に確定する。
3. bindingがない旧ユーザーは、正式な既存ユーザー移行・本人再確認手続の対象とする。新規ユーザーのID発行はCivilizationOSの発行記録・法務同意と一体化する。既存IDをUUIDへ無条件に置換しない。既存IDを正式IDとして保持するか、既存参照を保護する永続対応表を設けるかは、実データと設計所有者の判断が必要。実DBの件数・対応表・孤立参照は未確認。
4. OAuth callbackは正式DBセッションを発行する所有者経路へ移行。旧cookieから新cookieへの無条件変換禁止、旧localStorageを認可に使わない、既存handoff/PKCE・Portal・AIWorker・Persona導線を保持。切替時の旧セッション扱いと利用者の再ログイン手順を確定する。
5. 新規パスワード/登録/ログアウト画面は保存済みbrowser contractを利用。正式APIへ24本を単純上書きしない。既存 OAuth の state・token exchange・provider userinfo 検証を設計に取り込み、provider/OAuth設定・nonce/PKCE要件・リプレイ・token失効・callback異常を検証する。公式仕様との照合と実装は未実施。
6. 署名保管と承認（通常1者・復旧独立2者）は別責任・別GO。鍵をWebに渡さない。R37E公開は実認証と署名経路が確定しAWS UI受入を通過してから。

## 4. 次の一括実装セットと受入ゲート
- 認証所有者: OAuth binding/移行設計・DB port・セッション発行/回転・既存セッション失効・法務同意・既存利用者の移行。既存正式SQLと24原本を保存し、別branchで実変更セットを作成する。
- Web所有者: 既存ログイン/登録/ログアウト/継続遷移を正式APIに統合。Portal/AIWorker/Personaの既存導線も同一変更セットで検証。Next全体typecheck/build。既存画面を壊さない。
- AWS隔離環境: 実DB/TLS/ACL/RLS、trusted ingress、ブラウザでパスワード・Google/Yahoo・登録・既存ユーザー移行・別タブrotation・失効・ログアウト・OS間遷移を検証。実外部OAuthの試験資格情報がなければ当該試験はHOLDとする。fixtureのみで合格扱いしない。
- R37E: 上流の実セッション/署名経路と既存E/D接続、専用管理画面、AWSブラウザで通常6段階と復旧6段階、他者アクセス・期限切れ・失効・重複・不明応答時再送拒否。
- 本番移行は別GO。対象と事前原本、DBバックアップ/復元試験、サービス停止影響、rollback手順を明確化。失敗した変更セットを戻し、記録を保全。既存の成功証拠は再取得不要。

## 5. 今回の範囲
本メモは保存結果・実コード・既存設計書からの設計判断。新規実装、試験、AWSアクセス、Git書込、本番DB接続は実施していない。次の統合工程で解消すべき設計上の未決事項を記録したもの。過去の回帰304件は今回ユーザーが実行したログに基づく。進捗は従来のR37E 6/10=60%、R37全体14/15=93.3%据え置き。後者は工程数であり残作業量や公開可能性の推定ではない。
