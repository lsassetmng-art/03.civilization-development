# R124 D4 R37E 認証状態照会・復旧境界 実機成功原本保存 R1
2027-01-01 JST / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED / RELEASE_GATE=HOLD

## 1. 実機成功証拠・保存範囲
- 親コミット `7a212d774112d27cb0f0476afbbc2cfe62667a32`、親ブランチ `work/r124-d4-r37e-auth-screen-20270101`、main `092b746c3b6ac989f8115acac13bd396dc101ec3` は GitHub 比較で一致。直前の画面パッケージ13 blobも GitHub 取得値とローカル値を全件照合した。
- 実機報告 `R37E_AUTH_RECOVERY_BOUNDARY_PG17_R1_20270101_234859_21281.txt`。SSM `6e9725f0-f4e6-475b-911e-503ff66b01a1`、PG17_RECOVERY_BOUNDARY=PASS_ISOLATED、EXISTING_EPOCH_STATUS_DB=PASS_ISOLATED、ACCOUNT_RECOVERY_EXACT_TARGET=PASS_ISOLATED_FIXTURE_PROOF_ONLY。SQL導入/rollback、ACL/TLS、状態照会、対象固定、COMMIT証拠、ACK競合、古い証拠拒否、不変性、再起動、清掃、サービスPID維持、EXIT_CODE=0を確認。開発サービス停止なし。
- AWS展開ファイル一覧のSHA256 `61fb7c7fd27f861e94b1a48227c68af67709c9b631a83ca7dde66327fe7f4d1f` を保存原本から再計算し、実機報告と一致。runner の既存ペイロードから抽出したファイルの一致を検証する。実行時送信圧縮物のSHA256 `9daf5b28f07f3cdfd63a7f8f7e7a9cfff4a1bd330fee41efe00b8de38855fc60` は報告証拠として保存。元の送信圧縮物そのものは未回収。手元の再圧縮結果は `69afddbd892543fd64595087d08f9c7112cc522ea9962571ba59352897ba0fec` で相違しており、送信物のバイト一致とは主張しない。展開ファイルの一致とは別扱い。
- 保存先 `growth-applied-delivery-package-e-auth-recovery-boundary-v1`、新規分離ブランチ `work/r124-d4-r37e-auth-recovery-boundary-20270101`。元の後継コード・テスト・overlay 21ファイルと実機証拠等を追記。既存464 blob、全新規ツリー差分、親/main refを検証。既存ツリー変更なし、Termux HEAD変更なし。送信結果不明時の再送・既存ブランチ上書き禁止。
- runner内のテスト29件（新規16、関連13）を一括再実行する。実機試験そのものは繰り返さない。PG17実機成功・模擬DB/通信試験・実公開UI試験を別々の証拠として扱う。実機ランナーは evidence 内に保存し、検証用の元のディレクトリ構造を内包ペイロードから再現する。保存用スクリプトは必ず `--self-test` を明示して起動する。AWS操作、DB接続、公開、既存サービス変更は行わない。

## 2. 設計境界と残りの認証完成条件（既存工程1の残件）
- 世代状態は署名済みCookie由来のepochのみを照会し、ready/retired/blockedの限定応答を採用。後続の排他は既存DB制御が正本。実際の画面mount・公開Gateway接続は未検証。
- `approve_account_recovery_v2(uuid,text,text,timestamptz)` と `consume_account_recovery_v2(text,uuid)` を使う承認者・消費者の分離を維持。承認は120秒、一回限り、対象attempt固定、古い証拠拒否。現段階の実機証拠は本人確認済みfixtureのみで、公開本人認証の証明ではない。
- 次の実装範囲は本人確認証拠の生成・復旧導線・登録受領復旧の統合に限定する。パスワード/OAuthの既存資格検証、証拠取得時点の資格状態と発行対象の一致、資格情報改廃との競合、実ブラウザの未確定marker解除と新世代発行の整合を確認し、すでに保存された承認・消費DBを再利用する。ブラウザからaccount UUIDや証拠hashを信頼してはならない。単なる再ログイン成功やCookie有無で復旧を許可しない。検証不能な復旧は停止する。
- 通常ログイン、新規登録、OAuth、複数端末、未確定発行の受領/本人確認済み復旧、世代更新を実際の画面から試すAWS UI総合試験が必要。今回の保存は新規機能・新規SQL・本人確認接続の実装を含まない。次の一括統合で必要な範囲のみ改修する。

## 3. 主要工程（変更なし）
1. 認証基盤の完成：状態照会/対象固定DB実機PASS。実本人確認・登録受領復旧・公開導線が残る。
2. 公開経路の一括統合：Gateway・秘密管理・保守・旧経路切替・実効構成・既存データ移行。
3. 実セッション接続：Persona実認証・署名鍵・R37E接続。
4. 管理画面の完成。
5. AWS総合試験・正式公開。
従来の進捗率は変更しない。未承認の公開や既存データ変更は行わない。
