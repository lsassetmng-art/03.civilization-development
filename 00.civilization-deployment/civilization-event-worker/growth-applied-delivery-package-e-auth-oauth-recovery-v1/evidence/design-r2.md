# R124 D4 R37E — OAuth認証復旧 PG17 R2 障害修正設計メモ
2027-01-02 JST / AWS再試験前 / RELEASE_GATE=HOLD

## 1. 実測証拠
R1 SSM `b4c550dd-1e9c-47d6-9014-9efb7cdd4cd1`、Failed、ResponseCode=2。実行manifest SHA256 `18162e038f6fe4053db8789433ed3e356a87bbada81343dcb40ddc3dedf4e992`。SQL導入・rollback・ACL/TLSはPASS。失敗は `SIGNUP|CLASS=ASSERTION|LOC=33:436|TRACE=FALSE`。隔離DB停止、清掃、既存3サービスの前後PID一致、private runtime不変、サービス停止0を確認。R1の実行原本を展開し、内部manifest全件照合。

## 2. 確認した不整合と修正
`real-oauth-recovery.mjs` 33:436は別アカウント登録受領の拒否を期待するassert.equal。旧 `oauth-recovery-pg.mjs` の依存関数検査 `dependencySql` は全7関数を `p.prosecdef=true` と要求するが、既存 `oauth-session.sql` の `civilization_auth.revoke_oauth_binding_v1(uuid,uuid,text,uuid)` は明示的 SECURITY INVOKER。新SQLの導入時ゲートはこの関数だけinvokerを要求しており、接続時ゲートと矛盾する。依存関数検査がfalseの場合はポートがrollbackしてownerがunknownを返すため、拒否期待と一致しない。この欠陥は原本から確定。R1のTRACEはFALSEのみで、実際にfalseとなった個別SQLの特定まではできていない。

R2では完全一致の関数シグネチャに限って `p.prosecdef=(e.sig<>'civilization_auth.revoke_oauth_binding_v1(uuid,uuid,text,uuid)')` とする。その他6関数はSECURITY DEFINERのまま、所有者・本文MD5・search_path・関数種別・引数型等の検査は維持。承認の拒否条件、SQL定義、ロール付与、本人確認、セッション権限、既存Git原本は変更なし。実機試験のtraceは固定分類（DEPENDENCY_FALSE、ACL_FALSE、LOGIN_FALSE、MEMBERSHIP_FALSE、APPROVAL_FALSE等）に限定し、認証値は出力しない。

## 3. 検証・実行境界
既存38件＋修正8件=46件PASS（Node。実PGは未実行）。修正8件は7関数のDDL・本文pin・security mode照合、拒否falseのcommit、承認true、消費registered、invoker/definer改変・本文・所有者変更のrollback/業務SQL未到達。カタログ応答は模擬であり実PGの代替ではない。R1終端・清掃・サービス不変のゲートは実レポートを元にした模擬SSM応答5件PASS。R2 self-test、SQL本文pin3件、Git保存原本3件および旧依存12件、wrapper往復、構文・送信サイズPASS（wrapper 59265 bytes）。差分はポート、実機試験trace、追加回帰試験、manifestのみ（payload内）。

R1 pending/receipt/targetは保持し、R2専用受付ディレクトリを使用。旧成功パスワードR2および旧失敗OAuth R1のAWS応答を送信前に再確認。R1のcleanup、サービス前後同一、manifest、失敗位置、応答コードが一致しない場合は停止。既存サービス停止を許可しない --run を使用。失敗時の隔離DB停止・清掃、未知送信の再送禁止を継承。本番DB/Git/UI変更なし。実プロバイダ、AWS UI、公開経路は未検証。新機能追加0件。
