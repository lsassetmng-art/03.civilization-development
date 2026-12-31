# R124_D4 / R37E — ブラウザ世代承認 SQL 恒久修正 R2

## 1. 障害証拠と復元
- R1: SSM `0048a807-29bf-4300-a3c3-43b413ab90fb`、Failed / response 2。
- `auth-epoch-authority.sql:44: ERROR: syntax error at or near "DECLARE"`。
- 実行ファイルマニフェスト `243c5e41278cecd0368a58ba4710dffaa7843d32e83de9d2eb9ab1ad4b1f2c56` は送信側とAWS展開側で一致。
- 既存SQL導入・原子的発行SQL導入ゲートはPASS。新規世代発行SQLは未導入。隔離クラスタ停止、清掃、3サービス同一PID、private runtime 不変。DEV_PAUSE_COUNT=0。
- 本番DB変更なし。R1のローカル状態、receipt、pending、原本は変更しない。R2は別の状態ディレクトリ。実際のR1 SSM終了証拠を照合後のみ新規隔離実行する。

## 2. 実コード原因
R1のSQL43行目は正規表現の末尾から consume_epoch_v1 の宣言に連結されている。44–65行目に消費関数本文が混入し、66–72行目に権限設定とCOMMITが混入。73行目以降に本来の inspect 本文残部と消費関数が続く。JavaScriptの置換文字列で `$'` がマッチ後の文字列へ展開される挙動と整合する。生成器の当該履歴自体は保存されていないので、生成経路の推定と原本上の確定した破損を区別する。
旧検証は最初に取得した関数本文ハッシュだけを照合し、末尾COMMITの存在を確認していたため、同時に生成した不正本文のハッシュを受理した。R2では実原本から重複断片を除去し、正規表現と inspect 本文を復元した。生成器の置換は関数形式に統一。

## 3. 変更範囲と責任
- `auth-epoch-authority.sql`: inspect の本文修復、重複断片除去、approve/consumeの元本文維持、inspect の PUBLIC 権限剥奪と承認ロール限定付与を一回だけ配置。20個のトップレベル文、一回のBEGIN/COMMIT、3関数を固定。
- `epoch-authority-pg.mjs`: 修復した inspect の本文MD5 `4edf4545caacc0f733f8ff840583e06c` に更新。他の接続・権限チェックは不変。
- `remote-user.sh`: 本来の導入前、最終COMMITだけROLLBACKへ置換した全DDLリハーサルを実行。テーブルと3関数の不存在・旧open権限維持を確認し、その後に正式な隔離導入・既存試験を実行。失敗時は元のクラスタ終了・清掃を利用。
- 新規 `verify-epoch-structure.mjs` と試験: SQL全体の固定SHA256、引用符・dollar quote・コメントを認識した文構造、関数名と順序、余分なDECLARE・DDL・COMMIT、inspect本文を検査。R1の実破損原本を拒否。これはPostgreSQL構文解析器ではない。
- 新規 `verify-epoch-r1-failure.cjs` と試験: SSM command/instance/document/status/response、元の展開マニフェスト、構文エラー、サービスPID、清掃を照合。証拠不一致時に再送しない。
- それ以外の既存SQL、Node実装、依存原本、実機シナリオは維持。ACL緩和なし。

## 4. 検証
- 従来193件 + SQL構造9件 + 障害証拠9件 = 211件 PASS（Node v22.16.0）。
- SQL固定SHA256 `5cb3a46b94f894c4996449c3904aa71eb0674ad726fe41afafe1333abc556d93`。
- R2自己試験、原本ハッシュ、SSM送信容量・シェル構文 PASS。
- 修正後PG17実行未確認、実公開経路未配置、AWS UI未実施。RELEASE_GATE=HOLD。

## 5. 実行
`bash ~/storage/downloads/R37E_AUTH_EPOCH_AUTHORITY_PG17_R2.sh --run-dev-pause`
既存AWS認証が必要。メモリ不足時のみ既承認開発AIWorkerサービスを停止・復元。隔離DBのみ。新規Git書き込み・本番DB変更なし。終了後R2のTXTレポートを確認する。
