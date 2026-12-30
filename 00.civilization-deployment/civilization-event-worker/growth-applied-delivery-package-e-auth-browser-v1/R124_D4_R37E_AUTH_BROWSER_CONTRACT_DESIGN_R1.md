# R124 D4 R37E — CivilizationOS 認証所有者・ブラウザ通信契約 R1
2026-12-30 JST / 中央設計採番未実施 / RELEASE_GATE=HOLD

## 根拠
親 901258d4161a181cbc56c295fa74cf8ca62f19ae。認証原本24本、追加17/置換7の計画、284件PASS保存済み。AWSソース照合0一致/17欠落/7不一致。認証所有者の実環境への反映は未承認。原本の内容を変更しない。

Git親にある既存Web呼出元の実コード確認（AWS上の稼働バンドルと同一とは断定しない）:
- app/login/page.tsx blob 241761a8b2fca4ee4db09b929fe92351db0bd4dc: GET login queryでredirectTarget取得、POST loginにlocale等の追加field、clientSessionをlocalStorageへ保存、redirectTargetへ遷移。
- app/signup/page.tsx blob a62cfac603963538bc13eca562f795e4d2884cb2: displayName/loginIdentifier/password、規約・プライバシーのチェック。正式signupのpasswordConfirmation/legalVersionsとは異なる。
- lib/civilization-session.ts blob 02ac1d1909b32771b03e5143cf21e9cac5195b1e: logoutにrevisionなし、localStorage helperあり。
- app/api/civilization/auth/oauth/callback/[provider]/route.ts blob 30d16e4d1041d1c37e8149fca12a7d3bede785f8: HMAC Web cookie経路。新DBセッションを発行するOAuth経路としては利用不可。
- package.json blob f397532d224c4dd8de27bc83bab3d0a11884df77: pg 8.16.3, Next 15, React 19。

## 責任範囲と正式契約
認証所有者のブラウザ通信部品。旧Web UIを自動置換しない。R37E業務認可、DB、サーバーCookie、OAuth、PKCE遷移、署名鍵は別所有者。新規認証や仮ログインを作らない。正式 `auth-http-boundary.mjs` の契約をそのまま使用する。通信は固定same-origin path、no-store、redirect:error。browser localStorage/sessionStorageやtoken読み取り、秘密情報出力、外部遷移なし。

- GET session-identity: 200の限定identityとrevisionを対応させ、明示401 AUTH_SESSION_REQUIREDのみanonymous。失敗・不明な応答はunavailable、旧snapshot無効。revisionを内部に保持し、UIへDB UUID/tokenとして渡さない。
- login: 表示した最新snapshotを要求、POSTのbodyはloginIdentifier/passwordだけ、snapshotのrevisionを送信。別タブでsessionが変わっても自動再取得して送信しない。logout: 認証済みsnapshotのrevisionを要求、bodyなし。
- signup: GET registration-documentsで得た文書のcode/version/content/hashを限定し、全件への明示同意と確認用passwordを要求。表示文書のversionを固定してPOST。法務版変更時に自動同意しない。server側のlegal hash検証が責任範囲。browser側は受信形式と容量を検証、hashの再計算は実施しない。
- Mutation snapshotを送信前に消費し、自動retryなし。同一client内の並行操作を拒否。明示契約の拒否だけrejected、通信異常・503・不正成功応答はunknown。成功後にUIは明示GETで現在状態を確認する。unknownの場合は自動再送せず、本人が状態を確認。登録結果不明は所有者の正式照会/手続きへ誘導すること。明示的な新snapshot取得は新たな操作に利用できるため、永続的な重複防止はDBの責任。
- UIは文書をtextとして描画し、秘密入力を保存しない。snapshotの参照同一性を維持、accepted後/unknown後のメッセージと導線を実装する必要がある。型宣言を同梱。

## 検証と次ゲート
Nodeの実HTTP境界関数を使う20件、既存272+12件。fixture service/cookie jarによる試験で、実ブラウザ・実DB・trusted ingress・OAuth連携ではない。UIを作成/配置していないためAWSブラウザ試験未実施。
次の正式移行セットは、所有者が既存OAuth identity binding・既存session失効/再ログイン・continue/PKCE遷移・Portal/AIWorkerの契約を確定してから、正式UIとサーバー原本の統合、AWS隔離buildとUI受入試験を同時に行う。24ファイルだけをライブ環境に配置しない。R37EのMFA/署名経路は未接続。main/既存branch/稼働サービス/本番DB変更なし。
