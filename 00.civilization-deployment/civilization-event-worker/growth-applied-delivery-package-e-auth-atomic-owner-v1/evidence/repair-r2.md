# R124 D4 R37E — 原子的認証所有者・隔離受入修正 R2

## 1. 障害証拠・終了状態
- R1 SSM `73c1c619-80f1-4afa-a739-6610d008be5c`、Failed / 2。SQL導入・ロールバックゲートはPASS。`remote-user.sh:112` の `real-atomic-owner.mjs` 起動で停止。最初のパスワード発行成功マーカーはない。
- AWS展開manifest `e32b8263cb3e5609aad73178a2d4005d42093eb34d09229448365aade0a1fa7b` はR1ローカル自己試験の原本manifestと一致。圧縮送信バイト列は実行環境間で異なり、manifest一致を圧縮バイト列一致とは扱わない。
- 隔離cluster停止、3サービス正常復元、private runtime不変、remote cleanupはPASS。R1のpending/receipt/targetを削除・変更しない。R2は別stateで、R1を自動再送しない。

## 2. 原因のコード証拠と修正
R1 `real-atomic-owner.mjs:12` の初期データ登録は `SET ROLE civilization_auth_owner` のまま法務文書テーブルへのINSERTを実行する。R102 foundation はこのテーブルにもFORCE ROW LEVEL SECURITYを設定し、R103 runtimeのowner_insert対象にlegal_document_versionを含めない。従ってこのINSERTは拒否される。これは製品のRLSの意図通りであり、試験データ準備の責任分離違反である。AWSの旧stderrは元報告書に収録されていないため、実際の失敗箇所との一致はR2実行前にSSM GetCommandInvocationで確認する。旧試験は詳細エラーメッセージを記録しないので、stackのadmin行3と呼出行12のみを検証する。これとソースの静的根拠を区別する。違う箇所・証拠欠落なら送信せずHOLD。

修正は隔離受入ランナーだけ。認証所有者によるアカウント、資格、既存セッション、OAuth紐付け作成は維持。法務文書INSERTは所有者ロールで拒否されることを明示試験し、別のpsql接続で隔離管理者（既存ランナーでinitdbしたローカル管理者、専用socket・DB `r37e_flow`、current_user=session_user/rolsuper確認）として試験用terms/privacyだけを登録する。認証所有者や実行ロールの権限は追加しない。法務公開の本番経路を新設する作業ではない。

## 3. 再発防止・失敗診断
- R1固定payloadから展開した38既存ファイルはbyte一致。変更は実機試験本体1ファイルと失敗ゲート用2ファイルの追加、manifest・ラッパー更新のみ。
- 製品SQL SHA256 `b6883d5207fd665e3473ce6871840380c59d4d6f280915c89d8e62df5f78f3bd`、製品PGポート `f05b15825c96ccdac92261a76058c3d906ba3c2913b74cbb29ca2c85f5d93ffa` はR1と完全一致。
- R2は失敗時に固定試験段階名、分類、ソース行番号、固定DBチェック種別とSQLSTATEだけをstdoutに出力する。SQL本文、パラメータ、トークン、秘密、未加工stderrは報告しない。製品ポートの動作は変更しない。
- R1の実行ID・target・固定payload hash・失敗状態・終了コード・manifest・清掃成功・stack行を検証してから新規隔離試験を送信する。R1 stateは保全する。R2の送信不明・失敗は従来どおり自動再送しない。
- 追加PASSマーカー `ATOMIC_LEGAL_FIXTURE_ROLE_SEPARATION=PASS` は必須。R1の残り全試験と清掃・manifest照合ゲートを維持する。

## 4. 現在の検証
既存134件、R1失敗証拠ゲート8件、計142件のNode試験PASS。R2構文・原本manifest・SQL本文pin・SSM容量の自己試験PASS。旧R1と修正版の原本を別保存。本番DB・AWS・Gitへの変更は行っていない。R2 AWS実機実行は未実施。AWS旧stderr確認と新規隔離試験はユーザーのTermuxで実行。AWS UIは未実施、認証所有者公開移行は未承認。

RELEASE_GATE=HOLD / PG17_AUTH_ATOMIC_OWNER=NOT_RETESTED / AWS_UI=NOT_RUN
