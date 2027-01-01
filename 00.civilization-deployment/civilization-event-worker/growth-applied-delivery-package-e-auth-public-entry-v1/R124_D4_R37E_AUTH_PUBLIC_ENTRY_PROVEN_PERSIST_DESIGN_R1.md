# R124 D4 R37E — 公開認証入口実機成功原本保存・アカウント横断制御への引継ぎ R1
2027-01-01 JST / POLICY_DIRECTION=GO / RELEASE_GATE=HOLD

## 確定した事実
- 親コミット `cdd7b0acc29afbfbea20ddbc1a73be8e5d3a97ad`。親保存報告で累積783件PASS、既存372依存照合、新規20追加。今回の依存照合対象はその20を含む392 blob。
- R3配置調査成功 `27384138-95e3-4dfb-94e3-fb5b62ef1e68` と公開方針GOの設計メモを evidence に保存。実効proxy/SG、公開配置、秘密の供給は未証明。
- `6790fe7a-5a3d-467a-887f-b2376beca143` の実機報告は `PG17_PUBLIC_ENTRY=PASS_ISOLATED`、9個のENTRY受入マーカー、環境復元・cleanup・exit 0。dev pause 0、3サービスPID維持。本番DB変更なし。実行ファイルmanifestのSHA256 `d7e23a8040e45a79c8f4f9d02047ba1b0196b496a4adf49efef3fa39578e67ab` を固定runner内のファイルから再構成して照合。送信圧縮バイト列は取得していない。
- 既存83件は関連回帰試験。新規36件のみ加算した累積試験実行数は819。重複を加算しない。今回の保存処理では119件を再実行する。既存783件全部の再実行は省略し、成功報告と親Git blobを照合する。UI試験ではない。
- 実機成功の製品原本は変更しない。追加先 `00.civilization-deployment/civilization-event-worker/growth-applied-delivery-package-e-auth-public-entry-v1`。既存main/親branch/Termux HEAD変更なし。既存Gitオブジェクト作成手順を再利用し、追加ファイルだけのtree/commitを照合後、独立branchを作成。失敗時自動再送・既存branch上書きなし。AWS呼出なし。

## 次のアカウント横断制御: 原本に基づく設計引継ぎ（未実装）
- `auth-atomic-owner.sql` の `atomic_password_v1` / `atomic_oauth_v1` は epoch のロック、既存発行、`atomic_receipt_v1` への session_id/session_hash 記録、epoch active 化を同一取引で実行する。`atomic_signup_v1` は account_id を receipt に残して retired にする。receipt 自体は変更禁止。session の account_id は既存正本のFK。現行の発行receiptにはブラウザ受領ACKは存在しない。
- `r22_r124_session_rotation.sql` の password 発行、`oauth-session.sql` の OAuth 発行・失効処理は既存アカウントロックを利用する。`login_identifier` は既存一意制約を利用。account単位の未受領状態は既存のactive sessionの有無で代用しない。
- 次回の正式設計では epoch→account の順序を全発行経路で統一し、既存アカウント行ロックとの整合を確認する。receiptに紐づく別の永続記録と明示ACK/解決記録を同じ発行取引に統合する。過去receiptの書換え禁止。未ACKの発行がある場合、別epochでの同一account発行を阻止する。通常の受領済み複数端末は維持。発行前rollbackは未受領行を残さず、COMMIT応答消失後は残す。
- OAuthは検証済みprovider/subjectを既存approved mappingでaccountに解決する。パスワードは既存credential検証済みaccountのみ。登録は既存canonical identifier/ID一意制約と登録完了証拠を利用し、ログインACKと同一視しない。登録済みIDを再発行しない。アカウントロックと登録ロックの順序、登録の本人性/受領確認は別の厳密な仕様にする。
- ACKは実セッションtokenとsession_id/receiptの一致・有効性をDBで確認し、同一証拠に対して冪等化。Cookieを発行しただけで受領扱いしない。復旧は改めて本人確認した上で、未受領の対象sessionだけを失効させる。現在の `atomic_recover_v1` が参照するepoch/attemptをブラウザ入力だけで決定しない。時間切れだけで解除しない。旧発行/復旧権限の撤廃、ログアウト/保守/管理者/OAuth失効の競合、deadlockとCOMMIT前後、別端末の維持を実機試験に含める。
- 本文は設計引継ぎであり、Bの製品SQL・HTTP・ブラウザACKは今回作っていない。公開rotate/recovery、実Gatewayと実UID/鍵供給、保守配置、実OAuth、Persona実セッション・MFA/署名鍵、管理画面、AWS UI受入が残る。公開GOは別。
