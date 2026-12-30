# R124 D4 R37E — OAuth本人紐付け・セッション失効 SQL R1 / PG17隔離受入
2026-12-31 JST | 保存先・中央採番未確定 | RELEASE_GATE=HOLD

## 1. 起点と正式原本
- 前回の保存結果: `e9e567dda97029f9b0c635ec98d397f8a5159238` / `work/r124-d4-r37e-auth-owner-integration-20261231`。報告書、304件・51件のTAP、overlay計画を確認。保存先は隔離パッケージのみ、Web実パス・main・AWSは未変更。R37E統合候補31ファイル、保存41ファイル。
- R102/R103/R104/R115/R119/R124ハンドオフrevision/R124セッションrotationおよびD1 identity-bindingの8SQLを、回収時のSHA256および前回Git依存blobで照合。実SQLを受入試験に使用。D1 persona-bridgeも回収原本SHA256照合済みだが今回の試験対象外。
- R103既存runtimeの許可関数は厳密なリスト。新しいOAuth発行権限をruntimeに足さない。既存関数の本文・ACL・既存アカウントIDの変更をしない。既存関数10本のprosrc MD5と所有者を導入ゲートに固定。

## 2. 責任範囲と永続契約
- CivilizationOS認証所有者が本人紐付けを承認する。`approve_oauth_binding_v1` は既存account UUID・完全一致Civilization ID・provider・完全64桁subject hash・承認証拠digest・correlationを要求。既存行の所有者を変更しない。新しい紐付け行の作成は、所有者が既存accountとの対応を承認済みの場合だけ。既存の同一紐付け行も承認記録がなければ発行不可。短縮ハッシュ、メール、表示名による自動結合、アカウントの新規生成、既存IDの自動UUID化は実装しない。
- `oauth_binding_approval_v1` / `oauth_binding_revocation_v1` / `oauth_login_proof_v1` は追記専用、FORCE RLS、所有者のみread/insert。発行ロール `civilization_auth_oauth_issuer_v1` はNOLOGIN/NOINHERIT、専用発行関数1本だけ。既存runtimeおよびPUBLICへ新規権限を付与しない。稼働用login roleへの接続は未実施。
- `rotate_oauth_session_v1` は承認済み紐付け、active account、検証証拠digest、検証時刻120秒以内、TTL 60〜86400秒、correlation、新token hash、提示された旧token hash（任意）を検査。既存rotateと同じ旧セッションの競合拒否を利用。sessionにbinding_idを追加し、binding/account/provider複合FKで固定。証拠digestとcorrelationの重複拒否、証拠とsessionの複合FK、発行・監査・旧session失効は同一トランザクション。SQLの入力証拠は信頼済み専用発行者が外部provider検証後に供給する契約であり、SQL自体がGoogle/Yahooの証明を暗号検証するわけではない。証拠digestの計算仕様、外部provider本人証明、state/nonce/PKCE、発行者資格情報は別途正式接続が必要。
- `revoke_oauth_binding_v1` は認証所有者専用。account lockを先に取得し、失効証拠を記録してbindingを一方向に失効。トリガーが関連する未失効session（期限切れも含む）をすべて同じトランザクションで失効・監査記録。直接のbinding更新にも証拠を要求。別providerやpassword sessionは対象外。accountがdisabledであれば既存guardで再有効化できないことを前提に失効を許す。既存resolve/handoff/Persona lockは変更せず、session失効を利用する。
- 既存OAuth session行が1件でもあるDBは自動移行しない。過去行の由来を推測して列を埋めない。旧OAuthの実DB mappingや各OS参照の移行台帳が未確定であり、導入を本番に許可する条件ではない。既存の紐付けが無効であると一律に判断もしない。
- 既存運用での無条件再有効化・再紐付けは認めない。所有者自体はDDL権限を持つ信頼境界。管理者証拠の真正性、権限委任、実データの承認を本SQLが代替しない。

## 3. 今回の受入ランナー
- 既存PG17成功ランナーのAWS認証、固定インスタンス、SSM単発送信、prior store/稼働照合のterminal証拠、共有ロック、メモリ条件、私的RPM/バイナリのマニフェスト確認、復元・cleanupを維持。新しい状態ディレクトリを使用。--run-dev-pause の明示時だけ既存AIWorker開発サービス1本を一時停止可能。既存稼働サービス・本番DBへの認証接続はしない。isolated unix socketのみ、TCP listenerなし、試験ユーザー・試験データのみ。失敗時は隔離cluster停止、既存service復元、状態証拠保持、不明SSM送信の自動再送禁止。
- `BASELINE_SQL_8`: 正本8本を新規隔離DBに適用。
- `INSTALL_GATE_LEGACY_ROLLBACK`: 未承認拒否、旧OAuth sessionありの別隔離DBの導入拒否/列未追加、承認導入、再適用拒否。
- `APPROVED_MAPPING_AND_ID_PRESERVATION`: 未承認binding拒否、既存ID保持、別accountへの付替え拒否、ID不一致拒否。
- `ISSUANCE_ROTATION_REPLAY_ACL`: Google/Yahoo試験sessionの発行・rotation・旧session拒否、証拠再利用/期限超過/競合rollback、runtimeとissuerの権限分離。
- `EXISTING_HANDOFF_AND_PERSONA_LOCK`: 既存persona/aiworker handoff issue・consume・Persona lock。
- `TWO_PROCESS_PROOF_COLLISION`: 2独立psqlプロセスの同一証拠、1件のみcommit。
- `ISSUE_REVOKE_SERIALIZATION`: account lock保持中の新規発行と別接続のbinding失効、関連sessionの失効確認。
- `REVOCATION_CASCADE_AND_OS_DENIAL`: 既存resolve/consume/Persona lock拒否、無関係password/Yahoo session維持、失効再実行拒否、証拠なし失効拒否、TRUNCATE拒否。
- `DISABLED_ACCOUNT_REVOCATION`: disabled accountでも関連sessionを失効。
- `RESTART_EXACT_ROWS` / `RESTART_SESSION_STATE`: 6テーブルの行集合digestと失効状態を再起動後照合。
- 今回の新規試験はまだ実行していない。ローカルにはpostgres/psqlなし。shell構文、Nodeの原本blob照合8本、prosrc照合10本、SQL静的範囲、payload hash、SSM生成/容量、自身の--self-testはPASS。SQLの構文・DB意味検証はAWS隔離試験で行う。既存355件はアップロードされたTAPでPASSを確認、新規実装後に再試験していない。UIの検証とは区別。

## 4. 残ゲート
PG17合格後にSQL・試験コード・成功証拠のGit保存を行う。Google/Yahooの実provider callback、既存IDの実データ対応、実OAuth新規登録と本人紐付け承認、正式鍵保管、実Persona MFA、正式画面・各OS導線、Next全体型/ビルド、AWS UI受入は未実施。OAuthで発行した他OS側sessionが失効後に実際に拒否されるかはそのOSの実装・UIで検証が必要。SQLのhandoff拒否だけで他OSの全セッション失効を保証しない。今回Git・本番DBは書き込まない。公開切替は別GO。R37E 6/10の従来工程基準を据え置く。
