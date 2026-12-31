# R124 D4 R37E — 原子的ログアウト実機成功原本保存・HTTP接続 R1

## 根拠
2026-12-31 JST。親 `0617df643c789dda15160479f0a87c5b8da9f2bd`。保存済み724 Node試験実行、346依存原本・7追加ファイル。親作業ブランチはGitHub compareでidentical。AWS隔離PG17 SSM `216e69e0-08de-4068-a149-9b1e971adfa9`、終了0。受入ログ、元ランナー、製品SQL・専用DBポート、試験原本を保存する。

- 原子的失効、世代退役と正式更新、専用ACL、precommit rollback、COMMIT応答の意図的非返却、復旧競合、再起動を隔離DBで実行済み。開発3サービス復元、清掃、private runtime不変、製品DB無変更。AIWorkerのみPID更新。
- 実行ファイルマニフェスト SHA256 `e324e362e5f9fb18e7487a7d50afa350f7831d8d86df7e9fba41877a1a856288` は原本から再構築した値と一致。AWS送信Brotliデータの報告ハッシュは `23adbe795e1604bd6615e48bf2fe267bb33487d6ce3773fbf398a3c1e093e591`、こちらの再生成は `a36ed81cb18583c1bbe53a6b792feb5df73c83e30cc3d9bda9317d2c7d75fcfd` で不一致。送信バイト列自体は未回収であり、ファイル一致と区別する。

## 責任範囲と接続
- 既存Git原本は変更せず、新規 `growth-applied-delivery-package-e-auth-atomic-logout-v1` に原本と後継runtimeをまとめる。前回設計は既存2パッケージへの追加配置を想定したが、今回の保存では単独の追加パッケージとし、既存パッケージのHTTP dispatcherをimportし、同パッケージのv2 support portを参照する。原本候補との差分は2本のimportのみ。元候補も証拠として保存。
- `auth-atomic-logout.sql` と `owner-support-v2-pg.mjs` は実機試験原本とバイト一致。旧失効関数を直接呼ぶ権限の混入は拒否。既存revision契約、入口署名、専用DBロール、トランザクション境界を維持。セッション失効成功のコミット確認後のみ既存HTTPがCookieを消去する。失敗・応答不明時の自動再送なし。別セッションの失効や、承認無しの世代発行は行わない。
- 新しいruntimeは実際の既存dispatcherとDB portを使用し、模擬pg Clientで契約を検証。旧runtime構成回帰7件、追加のHTTP→v2 DB port 4件（正常・改訂番号不一致・ACL拒否・応答消失、いずれも旧関数の直接呼び出しなし）。既存724実行+今回原本15実行+runtime11実行=750実行（7件は新runtimeに対する既存契約再試験）。実DBでの新runtime全体受入およびAWS UIは未実施。公開配置なし。
- 実機試験を再実行しない。Git保存前に原本・マニフェストを検査し、既存全353依存blobを固定照合。新規分離ブランチのみを作る。main/既存ブランチ/ローカルHEAD/AWS/本番DBは変更しない。

## 残条件
公開承認発行主体・根拠、Gatewayと公開認証画面、実OAuth検証・移行、期限切れ／管理失効時の世代退役、秘密管理・定期削除、Persona実認証／署名鍵、R37E管理画面、AWS UI、公開承認。今回の新runtimeは部品統合であり、本番切替は未承認。リリースHOLD。
