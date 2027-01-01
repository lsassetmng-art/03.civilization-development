# R124 D4 R37E — 公開認証入口の正式統合設計 R1
2027-01-01 JST / POLICY_DIRECTION=GO / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED / RELEASE_GATE=HOLD

## 1. 承認・正本・現状
- 本チャットの「GO なるべくまとめて。」により、公開認証切替設計メモ R2 の A+B 責任分離方針を採用。公開・本番DB変更・サービス切替の承認ではない。
- 親保存コミット `cdd7b0acc29afbfbea20ddbc1a73be8e5d3a97ad`、ブランチ `work/r124-d4-r37e-auth-inactive-retirement-20261231` は GitHub 比較で identical。保存済み累積783件は前回証拠。今回新規36件・関連回帰83件を実行した。両者を重複計上しない。
- R3配置調査SSM `27384138-95e3-4dfb-94e3-fb5b62ef1e68` 成功、実効CloudFront/SG/Nginxヘッダ信頼境界は未証明。Web 3 unit は共通UID。鍵の実配置は行わない。
- 既存SQL `auth-coordination.sql` の admit_v1 は8種類の操作分類（9 browser経路）だけを許可する。entryを既存分類へ偽装しない。既存 `epoch-cookie-owner.mjs` は independent approval の受領と consumer の commit 後のCookie発行のみを担当する。

## 2. 今回実装するA（匿名入口、first限定）
| 部品 | 正式責任 |
|---|---|
| entry-proof.mjs | Gatewayの新しい専用署名、2経路限定、30秒鮮度・5秒先行許容、正規接続元のHMAC。既存source HMAC domainを維持してIPv4 mapped IPv6も同一分類 |
| gateway-entry-dispatch.mjs | 生targetと正規URLの一致、既存9経路と新規2経路の振分け、旧/偽proofおよびforwarded除去、公開側からmachine4経路拒否。信頼済みpeerAddressは別のtransport引数で渡す |
| auth-public-entry.sql | 専用admissionロールを追加。既存global 60/分・既存proof replay表を共有。challenge 5/分/source、bootstrap 3/分/source。既存関数・表・権限を変更しない。新規関数は固定owner/SECURITY DEFINER/search_path、PUBLIC権限撤廃 |
| entry-admission-pg.mjs | 既存固定role/TLS/ACL/PID/XID/COMMIT契約を踏襲した新しいrole専用PG port。旧経路や任意SQLを許可しない |
| public-entry.mjs | 独立承認者が、同一origin・same-origin fetch・空body・匿名Cookie条件を確認。120秒のHttpOnly/Secure/SameSite=Strict challengeを発行し、source署名と結び付ける。承認証拠digestはchallenge値から導出。DBのevidence_hash UNIQUEと既存approver/consumerを再利用。承認secretはprivate callだけを通り、公開responseはCookie/状態のみ |

公開入口は POST `/api/civilization/auth/epoch/challenge`、POST `/api/civilization/auth/epoch/bootstrap` の2本。query・既存session/epoch・重複Cookie・任意approval/predecessor・bodyを拒否。既存challengeが残る場合、勝手に置換しない。challenge期限120秒、DB承認300秒、既存epoch 24時間。DB失敗/COMMIT応答不明ではCookieを返さず、同一challengeでの再承認・再消費をしない。正常なブラウザも接続元変更時は拒否される。sourceは識別補助であって本人証明ではない。

匿名入口の新規発行は、旧epochの不存在証明ではない。Cookie/端末storageの完全消失時は新規匿名ブラウザと区別不能。今回のコードはfirstのみで、既存のrotate/replace_ready/recoverを公開しない。承認者・consumerを同一実プロセスに置くものではない。Requestベースのprivate call契約を提供するが、Unix socket/実UID/鍵供給・実Gatewayの接続は別途検証が必要。ユーザーのブラウザ/本番公開経路には未配置。

## 3. B：本人確認後のアカウント単位の制御（今回の設計範囲、未実装）
正常な複数端末ログインは許容する。単なる active session の存在をもって別端末を拒否しない。一方、ブラウザ世代ごとの排他だけでは、別世代で同一アカウントの結果不明操作を再実行できる。公開前に以下の契約を実装・実機検証する必要がある。
- パスワード検証済みaccount_id、OAuth検証済みprovider/subjectの正式account mapping、登録識別子のcanonical一意制約を利用する。未検証の入力文字列を本人証明に使わない。OAuthの自動リンクなし。
- 原子的発行と同じ取引内でaccount単位の発行証拠と配達未確認状態を保存する。epochロック→accountロックの固定順序で同一accountの未確定発行を直列化し、再発行は拒否する。既存receipt/session/account正本と整合を取る。別の通常端末の確定済みsessionは維持。
- 配達確認は新規session tokenの本人性・session ID・receipt対応をDBで検証した明示ACKで行う。ACK自体の応答不明は同じ証拠に対する読み取り/冪等ACKで確定。サーバーのCOMMIT成功をブラウザ受領済みと見なさない。ACK期限だけで未確認発行を解除しない。
- Cookie消失時は改めて本人証明を取り、正式復旧権限で対象の未確認sessionのみを失効させる。別端末の正常sessionは維持。登録済みIDの再発行は禁止し、登録完了証拠を確認する。登録の配達確認/本人性、accountロック実装、OAuth mapping、管理者失効/期限切れとの順序は次の正式設計・実コード照合で確定する。今回このBを動作済みとは扱わない。
- 公開rotateは既存署名済みepochとDB上retired状態の正式照合が必要。紛失復旧は独立本人証明・承認記録を必要とする。firstの経路へ退役や復旧を混在させない。

## 4. 配置受入（未実施）
実効 `nginx -T` の固定routeとCloudFrontのviewer/origin header policy・SG到達範囲・direct origin拒否を照合する。既存R3の静的棚卸しは再実行しない。Gateway proofKey/sourceKey/entryProofKey、承認challengeKey、consumer epochKeyは個別に管理。既存共通UIDのWebプロセスへ認証DBの秘密を供給しない。承認者・認証所有者・Gateway・保守は独立UID/最小GID/資格情報。private IPCの所有権、起動・停止、保守timerの多重実行、旧ルートの撤廃、失敗時の原状復元を正式受入に含める。CloudFront/SG確認不足では公開HOLD。

## 5. 検証と実行
新規Node36件（入口20、Gateway6、固定PG port10）、既存83件（coord/Gateway55、epoch28）。親Git blob6本・新規SQLの関数本文/構造・全payload manifest照合、Bash構文、SSM送信容量、wrapperの圧縮展開同一性確認。SQL構文の実PG17解析は未実施。
`R37E_AUTH_PUBLIC_ENTRY_PG17_R1.sh --run-dev-pause` は既存保存のR3配置成功・inactive PG17成功のSSM receipt/terminal証拠を確認。既存AWS認証方式、固定instance、session policy、R23ロック、隔離DB、復元手順を利用。AWSに既存基盤DDLを隔離導入するが、旧試験全部は繰り返さない。新規DDLロールバック、役割分離、4接続、shared replay/source/global上限、TLS拒否、precommit rollback、実COMMIT応答withheld、再起動後の証拠維持を実行する。既存サービスはメモリ不足時のみ許可済みAIWorker開発serviceを停止し、終了時復元。公開本番DB、既存アプリ、Nginx、Gitに変更なし。実機試験の結果は未取得。--auth / --resume は既存方式を維持。未知のSSM受付は再送しない。

## 6. 残工程・状態
Aのfirstのみ候補実装・ローカルPASS。Bのaccount制御、公開rotate/recovery、実Gateway/UID/secret/maintenance配置、実OAuth、Persona実セッション/MFA・鍵custody、R37E画面、AWS UI総合試験は未完了。UIに変更を加えていないため今回のRequest試験をUI受入とは扱わない。R37=93.3%, R37E=60%（従来基準据置）。正式公開のGOは別。RELEASE_GATE=HOLD。
