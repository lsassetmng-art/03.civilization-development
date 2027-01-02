# R124 D4 R37E — OAuth認証復旧 R2 実機証明の正式保存
2027-01-02 JST / RELEASE_GATE=HOLD

## 正本・実測
親コミット `a90abcb52525f3e4ede691c9b03cbae1a7b7acee`、親ブランチ `work/r124-d4-r37e-auth-fresh-proof-20270102`。main pin `092b746c3b6ac989f8115acac13bd396dc101ec3`。新規後継ブランチ `work/r124-d4-r37e-auth-oauth-recovery-20270102`。AWS R2 SSM `65cb1ed7-98fd-470e-b893-4a762ae95c90`、Success、ResponseCode=0、PG17_OAUTH_RECOVERY=PASS_ISOLATED。原本の自己試験46件、AWS実行マニフェストとTAR SHA256が一致。R1失敗・清掃・旧受付保持、既存3サービス前後PID一致、DEV_PAUSE_COUNT=0、PRODUCTION_DB_MUTATION=NONE。外部実プロバイダ未試験。

## 保存責任
新規パッケージ `growth-applied-delivery-package-e-auth-oauth-recovery-v1` にR2原本7ファイル（SQL、owner、PG port、実機fixture/runner、Node試験2ファイル）を追加。設計・R1/R2レポート・送信runner・manifest・remote-user・親保存証拠を同梱。既存ソースは変更しない。親の12依存blob＋明示3ファイルの一致、親branchとmainの固定、全祖先treeの兄弟エントリ同一性と新規パッケージ完全一致を確認してから新規refを作成する。既存ref上書きなし、未知のPOST再送なし、候補tree/commitはref公開前に検証。候補生成に失敗しても既存refは変更しない。ref生成後の読戻し失敗はHOLD、再送禁止、既存ref自動削除なし。実行はTermuxのghを用いる。AWS呼出しなし。

## 公開経路統合の設計境界
既存 `public-entry-v3.mjs` と `public-entry-runtime-v3.mjs` は入口承認・epoch発行を担当し、アカウント証明・復旧・セッション発行権限を追加しない。`epoch-status-owner.mjs` は指定入口POSTとCookie/Origin制約の範囲、`epoch-entry-browser-v3.mjs` は二段階入口プロトコルのみでHttpOnly Cookieを読めない。`AuthEntryControls.tsx` の既存recoverUnusedは未使用入口復旧であり登録受領復旧とは別操作。OAuth ownerのstart/authorizeは信頼済みscope（browserBinding,purpose,epoch,attempt）を同じハッシュへ固定し、callback側が同一scopeを永続flow状態から復元する必要がある。承認と消費は別専用PG port、未知COMMITは再送しない。未発行登録DBのfence成功とブラウザmarker消去成功を混同しない。次段階で現行flow store、HTTP owner、実session、Cookie marker責任を確認し、復旧経路を別責任として結合する。既存8ファイル＋fresh proofの実装3ファイル＋password復旧3ファイルを親コミットからblob検証付きで取得し、レポートに同梱。公開gateway、画面mount、実プロバイダ、UI試験は未実装／未実施。追加機能0件。
