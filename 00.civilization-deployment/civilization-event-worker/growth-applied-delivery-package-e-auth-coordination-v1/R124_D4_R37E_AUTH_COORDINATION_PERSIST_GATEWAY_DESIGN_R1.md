# R124 D4 R37E — 認証競合制御の原本保存・入口署名生成 R1

## 責任範囲と証拠
親コミット `0f1ad47ade3ff55a1820e25e3050972692bcfd04`。既存OAuth HTTPパッケージ19ファイルは変更せず、依存blobへ追加する。AWS隔離PG17実機試験 SSM `8aa4016d-c11e-489c-9da5-271593526b22` は PASS_ISOLATED。成功ログと先行再認証停止ログ、未変更ランナー、固定原本マニフェスト、SQL・試験原本を保存する。実機成功ログの送信SHA256は `4570f18fe6a783796cb77ce077d11882898d6c67a93b4c98279a6b8bd17057ad`、先行停止は `6398600858b4e953bfd871fd1e7d483f13a23cb0dc76b6db0a8782f9b41102b1`。元ランナーは実行時にcp、tar生成、Brotli圧縮を行い、tarヘッダの時刻等を固定していない。差の原因を個別バイトで確定することはできない。固定埋込原本 SHA256 `c3da89492666d3a09906315cc105ea68d8d68d8814238944f2295e93c254d500` と展開manifest、保存対象12ファイル、既存flow原本を照合。成功時の実送信バイト列は未回収。送信SHA一致や独立AWS再照会を主張しない。次回ランナーで決定的アーカイブ形式、ファイル一覧ハッシュを記録する。

## 入口署名生成
`gateway-proof.mjs` は凍結済み `ingress-admission.mjs` のv2プロトコルと接続。固定HTTPS origin、実メソッド・完全な生のpath/query、信頼済みtransportから渡されたpeerAddress、秒時刻、乱数nonceを使用。source HMAC鍵と署名HMAC鍵は別の32バイト鍵。IPv4-mapped IPv6とIPv4、IPv6表記差を正規化。クライアントのヘッダ・body・queryをsourceにしない。正規化でtargetが変わる要求は拒否。既存検証関数を用いて許可ルートを自己検証し、v1/v2既存証明を上書き（追加ではない）。署名、source、nonceをログに記録しない。実gatewayの呼出元は信頼境界内である必要がある。ロードバランサ配下では直接socketがLBになる場合があるため、検証済み接続元の導出・private owner経路の制限・header除去・リクエスト正規化・鍵配布とrotationは実環境設計で確定する。source鍵を同時に変えるとsource rate bucketが分裂するので無計画なrotation禁止。実プロキシや外部経路の公開は含まない。

## 次の統合上の阻害要因
`auth-coordination.sql` settle_v1 は running からの遷移のみ、retire_v1 は active と厳密なsession_hashのみ受理。uncertain の解決機能は未実装。HTTP 400/503やCookie欠落を no_effect として扱ってはならない。認証所有者の実セッション発行と同一DB取引で attempt ID、結果、session hash の相関証拠を永続化し、その証拠だけを用いる専用照合経路を設計・実装する必要がある。既存発行SQLと回収済みowner runtimeの契約を変更する場合は新しい版で追加、既存9関数を上書きしない。ブラウザ世代の初回発行・複数タブ・旧Cookie排除・ログアウト確証・lost responseはAWSブラウザ受入前の必須条件。定期削除timerの正式配置とアラートも未実施。公開切替や本番DB変更は承認しない。

## 検証
既存488件、新規競合32件、入口生成23件を再実行（543件のテスト実行、重複回帰含む）。保存用ブランチのみ追加、親tree全ファイル保持、既存249依存blob一致、ref再検査、失敗時既存ref変更なし、応答不明時自動再送なし。実ブラウザ・実プロバイダー・認証所有者の実DB接続は未実施。RELEASE_GATE=HOLD。
