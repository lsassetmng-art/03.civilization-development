# R124 D4 R37E — 原子的ログアウト・ブラウザ世代退役設計 R1

## 状態・根拠
- 2026-12-31 JST。親原本 `0617df643c789dda15160479f0a87c5b8da9f2bd`、GitHub `work/r124-d4-r37e-auth-owner-cutover-20261231` と一致。
- 保存報告 `R37E_AUTH_OWNER_CUTOVER_R1_20261231_200317_18487.tar.gz` の REPORT.txt: 724 Node試験実行、346依存原本、7追加ファイル、EXIT_CODE=0、公開未配置。
- 既存R3の atomic_receipt_v1 / atomic_lock_v1 / atomic_finish_v1 / revoke_session、R2の epoch authority、既存 session revision HTTP 契約を再使用する。旧原本を変更しない。

## 責任範囲と正式実装
- `auth-atomic-logout.sql` は `civilization_auth_owner` 所有の SECURITY DEFINER `atomic_logout_v1(text,uuid)` を追加。DBに保存された発行証拠のセッションハッシュで対象ブラウザ世代・attempt・session_idを決定し、ブラウザ行を発行・復旧と同じ順序でロックする。
- 既存の権威ある revoke_session を呼び、指定セッションの有効状態が残らないことを確認し、同一取引で atomic_finish_v1 により retired / session_hash=NULL とする。別セッションを更新しない。退役済み再実行は false を返す（HTTP 409契約）。期限切れ等で実際に失効更新されなかった場合も、行が非有効と証明できた場合に限り退役。HTTP入口は既存のセッション解決とrevision照合を先に行う。期限切れ・管理失効による自動退役は今回の対象外。
- session_hash の一意部分索引を追加し、発行証拠の曖昧な検索を禁止。旧 revoke_session のアプリ runtime への実行権限を取り消す。owner 内部の復旧関数は従来どおり呼出可能。
- PG17、明示承認、元関数3本の本文・所有者・SECURITY DEFINER・search_path、旧ACL、再導入拒否をゲートとする。現行有効セッションに発行証拠がない場合は導入拒否。既存セッション移行は未承認。実際の本番切替には全経路の停止/排他・既存セッション整合と運用承認が必要。
- `owner-support-v2-pg.mjs` は固定9関数のallowlistのうち旧失効を新原子的失効に置換し、旧公開repository契約を保つ。固定SQL引数、TLS、PG17、単一ロール、transaction ID・PID、無条件再試行なしを維持。旧失効権限が混入するとACL照合で停止する。既存 `owner-support-pg.mjs` は履歴原本として不変。
- `owner-cutover-runtime-v2.mjs` は既存一括切替runtimeの接続先をv2へ変更した候補（構文検査のみ、配置・実際のmodule統合は未検証）。保存時は既存owner-cutover-runtimeと同じパッケージ、v2 portは既存owner-supportパッケージと同じディレクトリに配置する。SQLとruntimeは一括切替必須。
- ログアウトに世代Cookieを新たに必須としない。正式セッショントークンから不変の発行証拠を選ぶ。独立承認のない新規世代発行は許可しない。承認発行元、本人確認、公開導線は引き続き未確定。

## 検証
- 既存関連211件 + v2固定DBポート8件 + SQL原本／破損拒否7件 = 226件のローカル実行。SQL静的検査は実DB構文解析の代替ではない。
- AWS隔離PG17では既存SQL導入、承認なし拒否、全DDLロールバック、再導入拒否、旧grant混入・不正TLS拒否、実パスワードセッションの既存HTTPハンドラによるrevision不一致・ログアウト、Persona/AIWorker handoff失効、無関係セッション維持、承認済み世代更新、precommit rollback、実COMMIT応答の意図的な非返却、復旧との同時実行、再起動後状態を検証する。既存R2実機証拠をSSMから独立照合する。OAuthの新規失効経路の実機試験、実画面操作は今回未実施。
- AWS実機で未検証のためリリースHOLD。試験は隔離DBのみ。メモリ不足時だけ明示許可によりAIWorkerOS開発サービスを停止し終了時復元。他の2サービス不変性確認、隔離DB停止・清掃、SSM終端・報告marker確認。失敗時自動再送なし。

## 送信・障害記録
- 初回と2回目のローカル自己試験は226件合格後に SSM REQUEST_SIZE で停止。AWSへの送信なし、環境変更なし。成功済みR2試験の重複実行を除去し、ラッパー全体をBrotli圧縮。ローカル展開のバイト一致と、AWSで展開後SHA256一致を確認してからbashへ供給する。最終送信ラッパー56,561 bytes、既存サイズ上限を変更せずPASS。送信ラッパーのAWS実動作は未確認。
- 最終ローカル自己試験 PASS_STATIC_ONLY。PG17の実行済み証拠とは区別する。

## 残条件
公開承認発行主体、実Gateway接続、OAuth実プロバイダ・ID移行、期限切れ等の退役、秘密管理・定期削除、Persona実認証と署名鍵、R37E管理画面、AWS UI総合試験、本番承認。今回の作業は新しい実装と隔離受入準備まで。Git書込なし。
