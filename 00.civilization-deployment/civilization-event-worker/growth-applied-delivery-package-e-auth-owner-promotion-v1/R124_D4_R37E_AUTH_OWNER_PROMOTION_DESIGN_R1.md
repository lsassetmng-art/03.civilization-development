# R124 D4 R37E — 認証基盤所有者への正式反映計画 R1
2026-12-30 JST / RELEASE_GATE=HOLD / 中央設計採番未実施

## 確定証拠・判断
- 親コミット cdb65c6fce83a6a0422b7cfdf43b096c0477c538。既存R37E 272試験、HTTP受付claimと署名要求/永続ストアのPG17隔離実機PASS、読取専用接続・IPC実装保存済み。R37Eの公開ルート・実認証・署名鍵保管・AWS UIは未完了。
- AWS SSM c4bf5bcb-3228-4ab8-9565-ca5ffcb0922d / Success / 0。CivilizationOSの回収原本24ファイルと稼働サービスのソース配置先比較: 一致0、未配置17、異なる7。3サービスPID・状態不変、DB接続・原本本文出力・Git更新なし。`.next` ルート存在のみで実行中バンドルの内部動作は断定しない。
- 正式認証の責任範囲はCivilizationOS認証所有者。Persona MFA・セッションはPersona認証所有者、鍵管理と人間の署名意図は署名者/鍵管理所有者。R37Eは本人/セッション/任命/鍵/期限の再確認と受付・実行のみ。旧HMAC Web cookieやセッションrevisionをDB session UUID、消費済みhandoff ref、Persona AAL2 proofの代替にしない。
- 本工程では24原本を既存ソースと別の `evidence/recovered-web/` にbyte不変で保存し、17追加/7置換の正確な候補マップを作る。これは実装候補の保全であり、Webへの配置・反映承認ではない。正式運用用の別認証実装や暫定ログインは追加しない。過去のSQL 9本は既存Git保存済み。crypto原本のSHAは回収アーカイブ由来、過去成功ランナー由来ではない。Git上の原本と稼働AWSの双方が同じとは断定しない。

## 所有者の移行順序・必須ゲート
1. 既存Web/Portal/AIWorkerのOAuth/パスワード/ログアウト/登録/ハンドオフUIと移行候補の差分を所有者が承認。既存ユーザーID対応、既存セッション失効/再ログイン、OAuth bindingの維持を設計。現行の認証routeを無条件に置換しない。`auth-http-boundary` のloginは `x-civilization-session-revision-v1` 必須(anonymousまたは現行revision)、bodyはloginIdentifier/passwordのみ。logoutも現行revision必須。旧UI互換性は未確認。`auth-db-runtime` のpg、型宣言、Next build、legal contentの実ファイル、trusted ingress署名者、TLS/11関数のACLを確認する。24ファイルは全アプリのビルド完全性を証明しない。
2. AWS隔離候補のコピーで現行baselineの24パスを照合。`auth-promotion-plan.cjs --verify-baseline <quiescent-copy>` は読み取りのみ。期待17パスの不存在と7ファイルのSHA一致以外は拒否。ライブtreeの同時変更に対するTOCTOU安全性は保証しない。このツールはcopy/deploy/DB操作を実装しない。実際の変更は所有者承認・隔離リリース手順・事前バックアップ・復元試験の後。
3. AWS隔離環境に正式認証SQLを適用し、実PostgreSQL TLS/RLS/ACL、trusted ingress、登録/法務/パスワード/rotation/revoke、Persona/AIWorker向けPKCE handoff、OAuth既存連携を検証。UI中心: 登録、正常/失敗ログイン、cookie/revision、別タブでのrotation、logout、失効後戻る操作、Personaへの遷移、期限/再送/別ユーザー拒否、既存Portal/AIWorkerの画面と導線。実際のブラウザでAWS環境の画面と通信結果を確認。UIのないNode試験はUI acceptanceに代用しない。
4. Persona所有者が実AAL2・現在有効なtoken/sessionと消費済みCivilization handoff refを安全なサーバ側に供給。R37の既存SQL/認可で生UUIDと本人binding/appointment/keyを独立照合。recoveryは独立2者を同一cookieや単一資格情報で代用しない。鍵保管/署名承認は別ゲート。実credentialsの保存・ログ・browser body混入禁止。未接続ならHOLD。
5. R37E専用管理画面と専用APIを既存E/D/reader/claim/IPCに接続。AWSブラウザで正常6段階、復旧6段階、別権限・期限・重複・失効・結果保留・失敗時の再送禁止と既存3サービス回帰を検証。実行・鍵/DB・公開リリースは明示のGOと復元手順が必須。各失敗時は変更セットを戻し証拠を保全する。

## 今回の検証と制限
- 24ファイルSHA256、17/7 plan、原本改変/不完全証拠/別baseline/リンク/パストラバーサル拒否、実scrypt/opaque token/revision、既存login/logout/session/Persona handoff HTTP境界を試験。HTTPサービス/DBはfixture、実ブラウザ/実DB/auth-runtime起動は未実施。環境にpgがなく、Next全体のbuild/typecheck未実施。秘密鍵や実トークンなし。単純な秘密鍵/トークンパターン検査だけでは完全な秘密検出を保証しない。
- Gitは親121依存blob照合、新規パッケージへのadd-only、既存branch/main/Termux HEADの変更なし。分離branch作成に伴うCI/孤立Git objectの可能性あり。Git不明応答を自動再送しない。正式認証所有者の反映とAWS UIは未承認/未実施。本番環境に触れない。進捗は既存6/10基準据え置き。
