# R124 D4 R37D — 業務DB物理分離用接続経路 R1

2026-12-27 JST。隔離試験用。RELEASE_GATE=HOLD。本番導入、実root、実鍵発行は別承認。

## 根拠と範囲
- `R22_R124_D4_R37D_PHYSICAL_TRANSPORT_PG17_R1_AcVDHqFm.txt` SHA256 `986d4d6670ba16453fc5e6c69106aa859f9c1ac531de6a183963d0acab8222cd` L471–490, L514–537: 独立PG17クラスタ、TLS ACL、双方向COMMIT切断、独立再起動、cleanup PASS。既存Cは共通クラスタでの回帰であり、業務DB分離の実証ではない。
- D R1配布原本とC R3 stageを展開。既存stageの全既定SHA256検査は試験前後ともPASS。旧SQL・認可契約は変更しない。
- 実コード `live-fixture.mjs`, `seed-live-actors.mjs`, `live-stages.mjs`, `live-recovery-fixture.mjs` は共通port/socket/CAを参照。`run-live-fixture.sh`, `run-live-recovery.sh` は共通HBA、Persona側で両OSのログイン作成/削除、共通再起動を前提としていた。今回6原本をSHA256固定し、派生生成する。

## 実装
- `routes.mjs`: 隔離root `$work/d-business/{persona,civilization}/db` と各 `s` Unix socket、別port、各server.crt。固定論理DB名を使用。adminはpostgres/Unix socket限定。両admin接続のDB名、data directory、port、PG17.11、system_identifier、Unix socketを照合し、共通クラスタを拒否。照合完了前は13種のTLSログイン設定や試験Auth鍵を返さない。照合失敗でgateを閉じる。これは隔離fixtureの接続先検査であって継続的な実運用認可ではない。
- 13ログイン: Persona=control, issuer, dispatch, live_issuer, live_enroll, live_prepare, live_execute, read_persona。Civilization=peer, relay, live_civ, live_appointment_civ, read_civilization。既存passwordファイル名とroleを維持。秘密ファイルのmodeと実pathを確認し、平文や任意のDB名・role指定を許可しない。CAは各OSの証明書を使用。Auth用の別cert/keyは `$work/d-business/auth/` に配置し、3組の公開鍵と証明書が異なることを検査。DBの秘密鍵をAuthで再利用しない。
- `derive-fixtures.mjs`/`derive-shell.mjs`: 原本の完全なSHA256及び置換箇所の件数を検査。派生コードを同じstage内の別packageに出力。既存署名・証拠照合・停止拒否・件数検査は維持。2シェルではHBA書込先、ログイン作成/削除先、再起動、Node引数だけを対応するOSへ振り分ける。ログイン削除確認は両DBに拡張。旧原本の上書きは禁止。
- `shell-routes.sh`: 固定のreg/a_civルーティング、隔離パス/port/DB実体確認後のreload、独立restart。相手側postmaster開始時刻の不変と自分の変更、両system_identifier不変を検査。起動失敗時は上位ランナーの安全停止・cleanup責任。単体でDBを起動・導入しない。

## 検証
- Node v22.16.0、全765件PASS (従来731件 + 新規34件)。新規は実X.509生成を利用した接続契約、13ログインの振分、共通クラスタ・ポート・証明書・不正ファイル拒否、失敗後gate閉鎖、6派生コード一致と構文、シェル振分。DB観測は模擬入力であり実DBではない。
- 原本SHA256は試験前後一致。今回の新規packageはまだGit保存・AWS送信していない。

## 次の統合GO条件
1. 隔離AWSランナー内でA/Bの検証済み業務DBを新規独立クラスタに導入する起動/復元処理、必要ロール/extension/ACLの実配置、専用reg/a_civの設定、独立した3証明書、cleanupを作る。旧fixtureは凍結。今回の派生シェルはその環境を前提とし単独実行しない。初期データ移行を行う場合はfixtureのみ、業務署名・履歴不変、再採番や正本の複製なし。実運用の移行方式とは別に扱う。
2. 独立クラスタで既存C 24段階、全認可・停止・復旧・再起動・ACL検証を通し、Dの実TCP切断を業務書込の確定/未確定に接続。片側不明時は停止完了と判定しない。DB間ロックが切断後も保持されるとは仮定しない。
3. 独立サービス/OSユーザー・鍵アクセス分離、正常日回帰、AWS UI、本番Auth等は未完。今回のルーティングだけで業務処理や全体の安全性を認定しない。主要進捗13/15 (86.7%)。
