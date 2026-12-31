# R124 D4 R37E — 期限切れ・管理失効・OAuth失効の世代退役 R1

## 基準・証拠
2026-12-31 JST。前回保存REPORT: `R37E_AUTH_ATOMIC_LOGOUT_PERSIST_R1_20261231_222150_26625.tar.gz`。`TOTAL_NODE_TEST_RUNS=PASS_750`、`REF_GATE_SELFTEST=PASS_20`、`DEPENDENCY_BLOBS=PASS_353`、`NEW_FILES=19`、`GIT_PERSISTENCE=PASS_ISOLATED_BRANCH`、`EXIT_CODE=0`。親 `424998c0d10e68e3ed8ed75f81c9eb036de396e4`、GitHub上の `work/r124-d4-r37e-auth-atomic-logout-20261231` と identical を確認。原子的ログアウト隔離PG17成功 `216e69e0-08de-4068-a149-9b1e971adfa9`。前回送信圧縮バイト列は引き続き未回収、マニフェスト一致は前回保存証拠。今回の製品変更は別パッケージ候補、Git/AWS書き込みなし。

## 現行実装の責任範囲
- `baseline/r22_r103_civilization_auth_runtime.sql`: `disable_account` は管理主体がアカウントを disabled に変更し監査記録を保存する。`resolve_session` は active account・有効期限・未失効を確認する。`revoke_session` は有効な対象セッションを失効する。
- `oauth-session.sql`: `revoke_oauth_binding_v1` と cascade trigger は OAuth binding と関連セッションを失効し監査する。これらの管理経路はブラウザ世代を更新しない。
- `auth-atomic-logout.sql`: 固定発行証拠から対象セッションを確認し、ブラウザ行ロックの後に正本失効を行い世代を retired に更新する。期限切れ・既失効のセッションに対しても世代退役を証明する。今回再利用する。旧直接失効関数のWeb実行権限は戻さない。
- `auth-coordination.sql`: `purge_v1` は古い ready/pending/retired のみ削除。active/running/uncertain を時間だけで消さない。`auth-atomic-owner.sql` の正式復旧には独立承認が必要。今回の定期処理で running/uncertain を解除しない。

## 正式実装候補
`auth-inactive-retirement.sql` は一括切替後に適用する追加DDL。PG17・superuser・明示承認・依存関数の本文/所有者/SECURITY DEFINER/search_pathを確認。既存製品関数の置換なし。旧公開ロールに追加権限なし。

1. 認証所有者だけが session/account/receipt を読む `retire_if_inactive_v1(epoch,attempt,hash)` を追加。ブラウザ行の正本ロックを先に取り、exact receipt と対象 session が一致することを確認。期限切れ、既失効、または disabled account の場合のみ既存 `atomic_logout_v1` を呼び、retired を再確認。正常セッションは false、証拠矛盾はエラー。管理者無効化やプロバイダ失効をこの関数から実行しない。
2. 認証調整所有者が `browser_v1.maintenance_due`（初期0、非負）と active の部分インデックスを所有し、`retire_inactive_batch_v1(integer)` で期日順に最大100行を `FOR UPDATE SKIP LOCKED` で処理。正常行は次回確認を60秒後とすることで同一先頭行の固定化を避ける。返却は examined/retired の件数のみ。保守ロールは batch/purge のみ。認証所有者の内部 helper は調整所有者だけに実行を許可し、保守ログインは直接呼べない。個別セッションの任意失効、権限拡張、承認なしの世代発行なし。
3. `coord-maintenance-v2-pg.mjs` は既存専用PGポートから保守責任だけを抽出し、purge/retire 2関数の固定TLS、role membership、実行ACL、関数本文・owner pin、PID/XID、commit結果確認を維持。cross-schema helper は公開システムカタログで本文を照合し、保守ロールから直接実行不可であることも確認。COMMIT結果不明時の同一呼出し再送なし。旧 `createCoordMaintenancePgPort` は追加ACLを拒否するので正式配置時にV2へ同時切替が必要。
4. `maintenance-job-v2.mjs` は retire→coord purge の順。退役処理HOLD時は同じ実行周期でcoord purgeを開始しない。flow purgeは独立。1周期の退役処理は1回。新規timer/systemd配置は今回なし。100件/60秒は今回の設計値で、実際のスケジュール周期、負荷、SLO、保守証拠保存は公開前に受入試験で確定する。これは管理者操作と同一トランザクションではなく、管理操作自体の認証拒否を維持した上での後続整合処理。遅延上限は定期実行間隔、負荷、ロック競合にも依存する。DB失効済みでも世代退役までに遅延があり得る。

## 試験・証拠
- 既存226件と新規24件（専用PGポート11、定期ジョブ7、SQL全体/固定本文/破損拒否6）を一括自己試験。PASS_250。Bash/Node構文、payload manifest、SSMラッパー圧縮往復、容量検査PASS。ローカルPG17実行なし。SSM wrapper 58,603 bytes（既存60,000バイト上限、request 検査もPASS）。初回 fixture 生成は原本import順不一致で停止、製品原本変更なし。原本を直接確認して fixture を作成。前回製品SQLはバイト不変。
- AWS受入: 前回ログアウトSSM終端・復元・マニフェストを確認してから新規隔離DBを作成。全DDLロールバック、未承認/再導入拒否、保守ACL/TLS/件数上限、実60秒期限切れ、管理者disabled、OAuth mapping失効、正常/実行中世代保護、precommit rollback、COMMIT応答意図的非返却、複数保守・ログアウト競合、正式更新、PG17再起動後の状態維持。旧機能の原本導入は再度検証するが、以前のログアウト受入シナリオを重複して実行しない。AWS隔離PG17未実行。本番DB、既存公開経路、Git変更なし。
- SQL SHA256 `3bdaeae63c64ee9372092a0b50177e6c1de2016ba86110e3c04be6144f565758`。helper MD5 `efa2701356b34dcff39e8d709804876a`、batch MD5 `44ae0f0127245dbc5ac6b7ba362017b0`。実機での構文解析はDDL rehearsalで初めて行う。静的試験のPASSと分離する。

## 公開に向けた停止条件
初回ログイン前の承認証拠発行主体は未確定。Portal統合設計の1300004およびCivilizationOS identity 0300908は認証/IDの正本責任を示すが、ブラウザ世代を発行する前認証承認の根拠にはならない。本人認証とブラウザ操作許可を区別し、正式な独立承認主体と証拠・私設経路を確定するまで公開しない。新規承認の無条件発行、旧認証経路へのフォールバックは行わない。

公開承認、Gateway、実画面・OAuth live/移行、秘密管理・定期実行、Persona実認証と署名鍵、管理画面、AWS UI総合試験は未完了。RELEASE_GATE=HOLD。進捗率は従来の14/15と6/10主要項目基準で据え置き。実機PASS後に原本・証拠の保存と公開経路統合の設計判断を行う。
