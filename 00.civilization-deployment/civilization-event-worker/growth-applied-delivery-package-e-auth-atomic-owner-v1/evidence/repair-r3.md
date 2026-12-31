# R124_D4_R37E — 原子的認証所有者・依存関数照合恒久修正 R3

## 根拠・障害履歴
- R1 SSM 73c1c619-80f1-4afa-a739-6610d008be5c: 法務文書fixture登録位置で停止。R2で当該試験PASS。
- R2 SSM 99dc8fca-8863-4fea-aacf-107ffe89536f: 142件事前PASS、導入・法務fixture分離PASS。`ATOMIC_TEST_FAILURE_STAGE=PASSWORD|CLASS=PORT_HOLD|LOC=8:73,9:28,18:28|TRACE=DEPENDENCIES:42501`。
- R2の実ファイルを照合すると行8:73は reserve の lifecycle.open。正式パスワード発行関数の実行前。
- R2ログのmanifestとAWS展開manifestは一致（a2655ec5c27eb4db914d9e6641434d59306ab581da139308390c833ed715dfe3）。隔離DB停止、3サービス復元、private runtime不変、cleanup PASS。R1/R2の失敗receipt/pendingを保持。

## 設計原因と責任範囲
`atomic-owner-pg.mjs` の固定依存照合は、専用ロールの下で `to_regprocedure(e.sig)` による名前解決を行う。依存9関数は文明認証・競合制御の異なるスキーマに属する。各ロールは自分のスキーマのみUSAGEを持つため、相手スキーマへの名前解決は権限不足となる構造。R2のSQLSTATEと一致する。実機で旧方式を同条件で再現するまでは、この具体的因果はソースからの診断である。

R3は依存照合だけを pg_catalog.pg_proc / pg_namespace / pg_roles の結合へ変更。スキーマ名、関数名、正確な引数型列（固定のtimestamptzはtimestamp with time zone表記に正規化）、所有者、関数種別、SECURITY DEFINER、search_path、本文MD5、照合件数9をすべて維持。通常のポートACL、実行関数の厳密な許可一覧、TLS、トランザクションidentity、失敗時のロールバック、COMMIT不明時の再送禁止も維持。認証SQL、既存権限、SQL関数本文、RLSは変更しない。新たなGRANTも追加しない。製品ポートはカタログ照合の1箇所のみ変更。

## AWS隔離受入
- R1/R2の固定SSM失敗ID・manifest・cleanup・停止証拠と端末状態を送信前照合。不一致なら停止。失敗receiptは上書きしない。
- 5専用ロールごとの実TLS接続で、旧依存照合の42501をSAVEPOINT内で再現しロールバック、新照合で9件一致を検証。引数型、所有者、本文ハッシュをそれぞれ1件変更した場合の拒否も確認する。試験専用Clientでのみ旧照合を再実行する。
- 5ロールのマトリクスPASSを最終成功条件に追加。R2の発行・登録・復旧、競合、前後COMMIT障害、再起動、旧発行経路拒否、無関係セッション維持の全受入条件を維持。
- 既存のAWS隔離ランナーを使用する。メモリ不足時のみ明示許可されたAIWorkerOS開発サービス停止と復元。本番DB/Git/公開経路には変更なし。実行失敗時には隔離環境を終了し、自動再送しない。

## このターンの検証
Node: 既存134件 + カタログ照合5件 + R1障害ゲート8件 + R2障害ゲート10件 = 157件全PASS。独立一括試験およびスクリプト自己試験で確認。固定原本検証・構文・SSM送信容量もPASS。PG17はローカルに存在しないため、新しい照合SQL自体の実DB実行とR3のAWS結果は未確認。UI変更なし、AWS UI未実施。旧R2アーカイブは保持。正式リリースHOLD。
