# R124 D4 R37E — OAuth provider proof / issuer connection R1
2026-12-31 JST | RELEASE_GATE=HOLD | AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED

## 1. 確定済み原本・試験証拠
起点 `e9e567dda97029f9b0c635ec98d397f8a5159238`。GitHub compareで前回41追加・1コミット・分岐なしを確認。前回174 blobと追加41 blobの合計215を固定し、次の新規パッケージだけを分離ブランチに保存する。
SSM `51522d09-8f0f-43bc-8b6d-d77f0a6b48a9` は Success/response 0、`PG17_OAUTH_SESSION=PASS_ISOLATED`。SQLは成功ランナーに埋め込まれたBrotliペイロードから抽出し、同一バイト・manifest・既存8 SQLのblob・10関数prosrc MD5を照合。`REMOTE_TEST_ERROR_LINE=63` は意図した競合拒否のwait（set +eではERR trapが解除されない）で、次行のduplicate key検査と実行後の1 proof/1 session確認が合格。原証拠を変更しない。今後のランナーでは `if wait "$a"; then ra=0; else ra=$?; fi` と同様のb分岐で期待拒否を明示し、不要なERR表示を避ける。今回は実機試験済みランナーを再実行・変更しない。

## 2. OAuth認証所有者の責任分離
`provider-auth.mjs` はサーバー専用。Google/Yahoo! JAPAN の authorization code、S256、300秒のflow、独立したstate/nonce/verifier、固定HTTPS token/JWKS endpoints、RSA-SHA256署名、kidの一意性、iss/aud/azp/sub/nonce/iat/exp、nbf/at_hash/c_hash（存在時）を検証する。認証用scopeはopenidのみ。メールや表示名で本人を統合しない。旧実装と同じ完全SHA256(provider + ':' + sub)を既存承認済み紐付けへ渡す。証拠digestは署名確認済みnonceとprovider/client IDをdomain separatedなJSON配列で固定し、同一flowの再利用をSQLでも拒否。生のID/access token、code、provider secretは永続保存・報告しない。ブラウザからDB発行パラメータは受領しない。
`flowStore.put/take` は信頼済み所有者専用port。`take` の契約は provider/browser binding/state hashの完全一致を原子的に一度だけ消費し、commit確認後にflowを返すこと。異なるbrowserの要求は別flowを消費できないこと。失効判定と期限後の機密データ削除、保存上限、停止時復元、照合不能時のfail closedが実ストアで必須。今回はその実ストア・Cookie/HTTP ingress配線は未実装。模擬storeはテスト内だけ。start/finishは現在のDBセッションtokenをserver-sideで取り出す境界に限定し、そのdigestをstart時に保存してcallback時に比較。本人証明から発行まで所有者内で実行し、COMMIT不明を再送せず、正常COMMIT確認後だけserver-only session tokenを返す。正式HTTPでは既存 `__Host-civilization_auth_session_v1` HttpOnly Secure SameSite属性、同一認証所有者の信頼済みorigin/ingressで発行する。query重複・callback error・Cookie欠落・旧OAuthとの混在はHTTP境界で別途拒否。
`oauth-pg-issuer.mjs` は専用login role、NOINHERIT/唯一のSET membership、PG17/TLS/DB名、専用SQL実行権のみ、実機原本のrotate関数prosrc MD5、同一tx/backendを確認。認証runtimeや所有者ロールへの権限付与なし。pre-COMMIT失敗のみrollback、COMMIT不明・接続終了不明ではtokenを返さない。DBのproof digestだけで外部本人証明としない。DB portは信頼済み所有者合成内のprivate port。実DBの専用login role/TLS配線は未検証。

## 3. 参照仕様
- Google OpenID Connect https://developers.google.com/identity/openid-connect/openid-connect
- Yahoo! JAPAN ID Token https://developer.yahoo.co.jp/yconnect/v2/id_token.html
- Yahoo! JAPAN discovery https://auth.login.yahoo.co.jp/yconnect/v2/.well-known/openid-configuration （issuer末尾スラッシュなし、RS256、S256）
- Yahoo! JAPAN authorization https://developer.yahoo.co.jp/yconnect/v2/base/authorization/
既存Git `lib/oauth-provider-config.ts` blob 603c96f1d4a0aa3c3bb26d882bc01af5385ab5cc を照合。Googleはclient_secret_post、Yahooはclient_secret_basic。外部token endpointは実接続未実施。

## 4. 検証・残ゲート
新規37 Node tests: RSA実署名の模擬HTTPS応答、異なる署名/issuer/aud/nonce/期限/鍵/PKCE、同時callback、旧セッション変化、応答消失、固定DBロール/tx/ACL/TLS設定とrollback/COMMIT不明の模擬Client。実provider、実ネットワーク、実DB port、実ブラウザは未検証。旧355 Node試験の再実行・215 blobの照合を保存スクリプトに含める。原本をGitに保存してもWeb配置・サービス再起動・DB導入を行わない。
残り: 原子的flow store/owner HTTP ingress/callbackの正式実装、実providerの登録済みredirectとclient IDの整合、既存アカウント紐付け承認台帳、新規OAuth登録、各OS失効連携、Persona MFA/署名鍵管理、R37E管理画面、Next全体build、AWS UI中心受入、公開GO。R37E従来の6/10据え置き。中央設計採番未実施。
