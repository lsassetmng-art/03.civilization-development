# R124 D4 R37E 本人確認共通化・復旧接続条件 R1
2027-01-02 JST / PRIVATE_SOURCE_ONLY / RELEASE_GATE=HOLD

## 1. 根拠・責任範囲
親 9a5b55f6c2b924601a1fc147da7dde029c61ebad、work/r124-d4-r37e-auth-recovery-boundary-20270101。直前の復旧境界は AWS PG17 隔離で実機PASS、Git保存28ファイル。親ブランチの GitHub 比較は一致。実機試験は繰り返さない。

GitHubから取得した blob SHA とローカル原本を照合した5件（auth-password-service、auth-credential-crypto、provider-auth、provider-auth.test、auth-recovery-boundary.sql）を original/ に凍結保存。generate.cjs は単一一致する原本アンカーから後継サービスとOAuthフロー、既存回帰試験を生成する。通常ログインと復旧の資格検証を共通化し、既存の暗号アルゴリズムを重複実装しない。配置・旧経路切替は別の承認範囲。

## 2. 実装した正式部品（未配置）
- auth-password-verification.mjs: canonical scrypt と login 用の同一 HMAC レート制限キーを使用。レート制限は資格照会より前。未知利用者は dummy scrypt。復旧向けの prove はサーバー内部専用で、account、credential ID、資格ハッシュの SHA256、確認時刻、一意 correlation、ドメイン分離した evidence hash を返す。生パスワード・生資格ハッシュ・セッションは返さない。資格照会/制限/拒否監査だけを使う。入力の trusted source は将来の実Gatewayのみから供給する。
- auth-password-service-v2.mjs: 通常ログインも同じ verifier を利用。従来の発行ポート・登録・受領・セッション機能は維持。既存セッション生成は本人確認成功後のみ。
- provider-auth-v2.mjs: 通常OAuthと復旧OAuthで署名・issuer・audience・nonce・PKCE・state消費検証を共有。復旧は別 callback `/api/civilization/auth/recovery/oauth/callback/{provider}`、目的別 browser binding、max_age=0、署名済み auth_time がフロー作成以降であることを要求する。login flow を復旧に流用しない。復旧 factory は issuer を受け取らず、セッション/tokenを発行しない。provider の実設定で max_age/auth_time が利用できるかは未検証。必須証拠が取得できなければ拒否し、時刻を推測しない。実Google/Yahoo対応を宣言しない。
- 既存の v2 recovery approval/consume に本証拠を直接接続しない。DB側再確認の責任が欠落するため。証拠の返却は private service 内部だけとする。現時点でHTTPハンドラ、DB権限、実画面、公開経路を増やしていない。

## 3. 同じ第1工程内で残る接続・完了条件
既存 `approve_account_recovery_v2` は account と確認時刻から未受領発行を固定するが、資格ID・資格変更、OAuth binding の有効性を検証する契約はない。承認時と消費時のDBトランザクションで資格の現在性を証明する後継境界が必須。承認・消費役割分離、従来権限の撤廃、旧セッションの exact attempt/session 固定、120秒、一回限り、既存アカウントロック順序維持を条件とする。証拠ハッシュをクライアント入力にしない。パスワード資格改廃/OAuth revoke/account disable との競合を試験し、未確定COMMITでは自動再送しない。

登録受領復旧は署名済み世代と永続operation markerから算出した exact signup attempt に対し、原子的な登録receiptの account と本人確認済み account の一致を確認して返す。登録済みなら再発行しない。未発行・証拠欠落・別アカウントの場合に登録済みと推測しない。未発行の確定処理は既存unissued fenceの責任範囲とし、本人確認済み結果と混同しない。世代Cookie消失時は一般のログインと exact receipt の復旧を区別する。

ブラウザ側の marker 解除、認証Cookieの状態・世代更新、復旧導線をDB証拠と一括接続する。正常な複数端末、認証前入口、登録済み/未発行/別アカウント、受領/復旧競合、Cookie消失、OAuth応答消失をAWS実画面試験に含める。未完了事項を新主要工程として追加しない。実効Gateway・資格管理・既存データ移行・本番公開は未承認。

## 4. 検証
Node v22.16.0 で42件 PASS（既存OAuth回帰27、新規パスワード7、復旧OAuth8）。実scrypt と RSA署名付きfixtureを使用。実プロバイダ通信、PG17新規SQL、AWS UIなし。Git保存は分離ブランチのみ、492既存 blob 照合、原本生成の再現性検証、42件再試験、追加ファイル限定。実装候補であり復旧完成・公開成功の証拠ではない。
