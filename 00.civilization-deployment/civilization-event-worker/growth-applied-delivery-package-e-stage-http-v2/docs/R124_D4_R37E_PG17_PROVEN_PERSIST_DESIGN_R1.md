# R124 D4 R37E — PG17実機成功証拠と分離Git保存 R1

2026-12-30 JST / RELEASE_GATE=HOLD

## 1. 確定済み実機証拠
R3 SSM 50f410b2-2a3d-43ea-9ce5-cbe580b7f85c: Success、ResponseCode=0、EXIT_CODE=0。固定SQL・専用claimポートのPG17隔離検証、4プロセス競合、期限、ロールバック、ACL/RLS/改変禁止、TLS、実COMMIT後のClient応答遮断、再起動後の全行一致がPASS。物理ネットワーク断試験とは区別する。開発用AIWorkerOS Webだけを停止し、全3サービスの復元、私有ランタイム不変、隔離資源清掃を確認。R1/R2の失敗記録は保持。実セッション、実業務との接続、ブラウザUIは未検証。本番DB未変更。

## 2. Git保存責任
参照コミット092b746c3b6ac989f8115acac13bd396dc101ec3とリモートmainが一致。端末HEADは4e2e4602704dc4f06845dfa2bc82cda67d4fcbd4で異なる。端末のcheckout/reset/merge/fetch/stash、main更新は禁止。本工程はGitHub Git Database APIで正本から未公開E部品だけを追加する分離ブランチ保存。ブランチ名work/r124-d4-r37e-http-claim-pg17-20261230。既存の依存契約とD runtime/role-dbをblob照合し、差分は新規Eパッケージのみに限定する。既存ブランチ、既存パスを上書きしない。mainの変化、依存差異、応答不明はHOLD。既知コミットのref作成が失敗した場合、refの読み取りだけを許可し、再送しない。mainにはマージしない。ブランチ作成でリポジトリ設定に応じCIが起動し得る。実行は明示の--persistのみ。設計と実機証拠はパッケージdocs/evidenceに保存し、中央設計番号の採番・登録は別ゲートとする。

## 3. 実セッション接続の責任境界
既存WebのHMAC CookieはCivilization IDの本人確認に限る。R37Dのlive-authorityは既存Persona HTTPS verifier、Persona session DB、Civilization DB actor、active appointment、manifest pin、独立した回復承認者を照合する。HTTP authenticateにはこの正本の現在の本人・両session ID・役職・appointment・操作鍵と有効期限を返す必要がある。署名済みprepared packetの作成・格納・読出しと、現在の両セッションを結合する供給元は未確定。HMAC CookieからUUIDや権限を推定しない。既存Dの書込可能IPCをWebプロセスに渡さない。署名鍵、JWT、handoff refはブラウザ操作payloadやログに含めない。今回のGit保存は公開API/ルート登録や権限付与を行わない。正本treeから関連パスのメタデータだけを同時収集し、次の実装の根拠にする。追加の無制限ソース収集やAWS再試験は行わない。

## 4. 次のGOゲート
実セッション発行・失効経路と署名済みpacket供給元を実コードで確認し、独立した最小権限の接続を設計・実装。次にDの実ランタイムとの接続、管理画面、AWS上のブラウザ試験。Git保存成功だけではリリース不可。R30原本欠落等の既存リリースゲートも維持。
