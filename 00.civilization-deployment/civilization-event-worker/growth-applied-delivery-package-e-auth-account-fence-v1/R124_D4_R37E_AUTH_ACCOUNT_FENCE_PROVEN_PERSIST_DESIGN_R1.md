# R124 D4 R37E — アカウント横断制御 成功原本保存・統合境界 R1
2027-01-01 JST / RELEASE_GATE=HOLD

## 実機証拠・保存契約
- 親: `8e76ad8682400678a8cdabe444065c7cf1bd778e` / `work/r124-d4-r37e-auth-public-entry-20270101`。GitHub比較で一致。前回392依存＋22追加の全414 blobを固定し、追加専用branch `work/r124-d4-r37e-auth-account-fence-20270101` に保存。既存branch・main・Termux HEADを変更しない。
- R2 SSM `229aacac-c88e-4678-a3f0-02c6b0b5320b`、PG17_ACCOUNT_FENCE=PASS_ISOLATED、終了0、3サービス同一PID、隔離DB停止・清掃、旧R1失敗証拠保持。R1エラー分類SIGNATURE_NOT_FOUND。R2は試験の関数引数修正であり製品SQL変更なし。
- R2実行ファイルmanifest SHA256 `5ba7b0615d124632f17d1248da094f169935fadd6ee9af8304236c285e5f65f8` をrunnerの実ファイルから再計算し一致。圧縮送信原始データそのものは回収していない。実機証拠は提供された報告に依拠し、再実行しない。
- 関連174件再試験（36+83+48+7）。既存148件は重複加算しない。前回保存819＋新規製品ポート19＝838、修正ランナーの追加試験7を別記し累積実行数845。全履歴を今回再実行したわけではない。

## 残作業5工程を維持（新規機能追加なし）
1. 認証基盤の完成: R2のDB部品を正式入口に統合。受領確認は実Cookieのサーバー側ハッシュで `createDeliveryAckPgPort.ack` を呼ぶ。Cookieを送っただけでは受領扱いにしない。ACK完了前のOS handoff・業務利用を許可しない。既存 `createOwnerCutoverRuntime` は旧 `createAtomicRecoveryPgPort` を構成するため、既存SQLの旧回復権限撤廃と同時に `createUnissuedRecoveryPgPort` へ正式切替が必要。発行済み回復は専用 `createAccountRecoveryPgPort.recoverVerifiedAccount` と新鮮な本人確認を結合し、外部からaccount UUIDを渡させない。登録済みIDの復旧と世代更新も同じ統合範囲。実行結果不明時に自動再送・無条件解除しない。
2. 公開経路の一括統合: Gateway・認証画面・秘密管理・定期保守を統合。CloudFront/Nginx実効経路、専用OSユーザー、鍵のアクセス境界、DB既存データ移行条件を確認。新SQLは既存atomic receiptまたは生存sessionのあるDBを拒否するため、推測でbackfillせず、既存データ保全の移行判断を配置前に行う。
3. 実セッション接続: Persona実認証・署名鍵・R37E接続を実証。公開匿名承認を本人証明に流用しない。
4. 管理画面の完成: R37E専用UIと操作結果表示を接続。
5. AWS総合試験・正式公開: AWS実画面から通常・競合・障害・復旧の受入試験をまとめ、明示承認後に正式切替。既存サービスを保護しrollback条件を固定。

## 現在の限界
本保存はSQL/DBポート/試験/証拠のみ。公開ACK・新鮮な本人認証による回復・登録受領・世代更新、旧ランタイム置換、既存データ移行、実Gateway、AWS UIは未実装または未検証。今回これらを完成扱いにしない。次回は工程1・2の実装をまとめるための境界として利用する。新しい製品機能は追加しない。
