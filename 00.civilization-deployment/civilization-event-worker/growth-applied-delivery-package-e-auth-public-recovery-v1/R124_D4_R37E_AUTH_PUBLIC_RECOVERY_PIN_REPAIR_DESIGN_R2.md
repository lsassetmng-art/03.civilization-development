# R124 D4 R37E 公開認証復旧統合・依存参照恒久修正 R2

## 原因・根拠
R1は98件のローカル試験と6件の保存検証機構試験に合格した後、REMOTE_DEPENDENCY_MISMATCHで停止（EXIT_CODE=2、AWS_CALL=NONE、PRODUCTION_DB_MUTATION=NONE）。基準commit 0f7d04cce173233347c2b0e4d27f821a467dad99 のworker tree 991d501d6283c1579392492d9a3e9678d10eae18（truncated=false）を読み取り確認した。

パスワード復旧の次の4原本は、正式パッケージ直下ではなく、同パッケージ内の `evidence/frozen/growth-applied-delivery-package-e-auth-password-recovery-v1/` に保存されている。

- password-recovery.test.mjs: 1a4ff2be90e59c16e9a158dc1c9e4d983fd76199
- real-password-recovery.mjs: 261166b6cf68040a340acf01d268ea49fc48cf28
- repair-r2.test.mjs: c410e233011ba13b99e5f4cd041de9a7bb7a793b
- verify-password-recovery.mjs: d4143d9922907dbd7dbb45d53888f0d04e71091a

全4件でfixtureのGit Blobハッシュと固定基準commitの凍結証拠Blobが一致。依存参照56件の期待SHAは変更しない。

## 恒久修正と検証
依存マニフェストの4件のみ、ローカルfixtureの論理パス（fixturePath）とGit上の保管パス（path）を明示的に分離する。自動探索、ハッシュの追認、依存除外、検査緩和は禁止。4件のローカルBlob再計算を追加。全56件は引き続きリモートTreeで型とSHAを照合し、不一致時は対象パス・期待SHA・実際のSHAまたは欠落を出力して書込み前に停止する。既存の親/main固定・追加専用Tree・既存Tree保持・commit親・ref検証を維持。R1設計と23個の実装/試験ファイルは無変更。R1失敗レポートと本修正メモを追加保存する（計31ファイル）。

## 公開条件
今回の修正は保存機構のみ。AWS SQL、実プロバイダー、実セッション、AWS実画面は未検証。本番変更・AWS呼出なし。RELEASE_GATE=HOLD。
