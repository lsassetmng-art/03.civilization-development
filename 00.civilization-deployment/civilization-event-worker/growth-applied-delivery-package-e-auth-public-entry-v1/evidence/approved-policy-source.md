# R124 D4 R37E — 公開認証切替・配置境界確定メモ R2
2027-01-01 JST / DESIGN_PROPOSAL_NOT_APPROVED / RELEASE_GATE=HOLD

## 1. 証拠・完了判定
- 配置境界調査 R3: `R37E_AUTH_DEPLOYMENT_BOUNDARY_R3_20270101_113012_27052.txt`（同梱原本）。SSM `27384138-95e3-4dfb-94e3-fb5b62ef1e68`、ResponseCode=0、EXIT_CODE=0、R2旧受付照合PASS。`PROBE_NODE_TESTS=PASS_12`（起動・受付6件を含む）。実調査完了、再実行不要。
- AWSサービス4本・全PID不変、DBアクセスなし、環境変数値出力なし、Git変更なし。実効プロキシ構成は NOT_PROVEN。
- 認証基盤の直前保存基準: `cdd7b0acc29afbfbea20ddbc1a73be8e5d3a97ad`（前回報告、783 Node試験、分離ブランチ保存済み）。本メモでは新しいGit書き込み、DB試験、UI試験を行わない。

## 2. 確認済みの実配置
| 対象 | 報告上の事実 |
|---|---|
| Nginx | active/running、PID 58408、80/8080/8090 全インターフェース待受 |
| Web 3サービス | civilization-os-web / civilization-portal / aiworker-os-web はいずれも User=Group=civilization、active/running |
| アプリ側待受 | 3000/3010/3020 はloopback（各ポートと各unitの対応は未証明）、9020 はloopback Node |
| 秘密供給 | 3 Web unit の EnvironmentFiles=PRESENT、credentials=PRESENT（メタデータのみ、内容・実効権限未確認） |
| Nginxファイル | nginx.conf、00-civilization-portal.conf、20-aiworker-cloudfront-origin.conf、30-civilizationos-cloudfront-origin.conf。字句指標上 ingress_proof=0、realip=0、各origin設定 forwarded=3 |
| 保守配置 | 報告に該当timer/serviceは現れない。全timerの不存在とは断定しない |

全インターフェース待受はインターネットからの到達可能性と同義でない。CloudFront、SG、実効include、ヘッダ上書き、オリジン迂回可否は未証明。設定ファイルの名前・字句件数だけで接続元を信頼してはならない。同一UIDはOSレベルの秘密隔離根拠にできない（秘密漏洩が実際に発生したとの証拠はない）。

## 3. 既存正本と責任境界
Portal統合正本 `00_CIVILIZATION_PORTAL_SITE_FULLY_INTEGRATED_ALL_FILES_v2.md` 680–739行はCivilizationOSを登録・認証・Civilization ID発行の正本、Portalを入口・誘導のみと定義する。旧R1設計判断メモを維持する。
実コード `owner-cutover-http.mjs`（保存ZIPから確認）は9 browser + 4 machine routeを持ち、ログイン・登録・OAuthには署名済みepochを要求する。公開bootstrapはなく、復旧にはauthorizeRecoveryが必須。`owner-cutover-runtime-v2.mjs` は9種類の異なるDB資格情報を要求し、privateOwner.issueEpoch/recoverとpublicHttp.dispatchを分離する。`maintenance-runtime.mjs` はcoord/flowの別DB資格情報を要求し、単一インスタンス内のみ排他を保証する。これらの既存機能を重複実装しない。

## 4. 採用提案（未承認）
A: 匿名入口の許可と本人認証を分離する。CivilizationOS独立承認者が短期・一回限りの入口challenge証拠を発行し、既存epoch consumerのみが承認を消費してCookieを返す。Portal・Gatewayは承認者にならない。匿名challengeは本人証明でも過去のepoch不存在証明でもない。Cookie消失で既存の結果不明操作を解除しない。
B: 本人証明後の境界で、未確定操作の対象アカウント/登録識別子等を正式に照合する。登録識別子の一意性と同一操作の重複防止は別の契約として扱う。正常な別端末セッションの可否、操作結果不明時のaccount横断の禁止・復旧ルールを確定するまで、横断制御を実装済みとは扱わない。複数端末の正常ログインを一律禁止する設計は提案しない。
推奨: Aを匿名入口の正式責任範囲とし、Bは本人証明後の業務境界で設計・実機検証する。現行の独立承認・世代退役・復旧条件を緩和しない。匿名入口許可の追加は既存公開経路への単純なmountではなく、新規の正式ポリシー決定を伴う。

## 5. 配置提案（未配置・未承認）
- 現行Nginxを公開入口として維持。CloudFrontからoriginへの正規経路と直接到達制限、実効ヘッダ上書きを証明した後にのみ、Gatewayが接続元を信頼して署名する。証明できなければHOLD。X-Forwarded-For等の無条件信頼は不可。
- 認証所有者・Gateway・承認者・保守・署名鍵custodyを責任範囲別に分離する。既存3 Webサービスの共通UIDに認証DB資格情報や署名秘密を配らない。独立UID/GID、必要最小限の資格情報供給、固定内部transportを候補とし、既存private IPC契約・実効OS権限との整合を配置前に確認する。承認者とconsumerのDBロールを分離。秘密値をGit/ログへ出力しない。
- public dispatcherは既存13経路の契約を維持。machine 4経路は内部信頼境界を別にする。bootstrap/復旧の正式経路は方針承認後に設計する。旧発行・旧失効経路が使える状態で新経路を同時公開しない。
- 保守は独立資格情報・OSレベルの多重起動制御を追加してから正式timerへ配置。時間間隔は負荷受入に基づき決定。単一プロセスの排他だけで全体の排他とは扱わない。

## 6. 次の一括工程と受入条件
1. 公開承認方針のGO（A+B責任分離、本人証明後の未確定操作と複数端末の正式契約）。本番配置GOとは別。
2. 統合パッチのpreflightで実効Nginx/CloudFront/SG、unit実行権限、固定内部経路、秘密供給、旧公開routeを限定照合する。既済R3の静的棚卸し・既済PG17試験は繰り返さない。不一致・権限不足は停止し、本番構成変更を行わない。AWS実効境界確認が残る点を明示。
3. 隔離開発環境で正式な承認・Gateway・HTTP・ブラウザ・保守を統合。既存原本を凍結し、旧経路の切替を含む正式な移行・回復手順を設計。パッチ失敗時は検証済み復元手順で戻す。既存ID移行・実OAuth providerの受入も必要。
4. AWSブラウザ受入: 初回、登録、ログイン、OAuth、複数タブ/端末、Cookie消失、結果不明、ログアウト、期限切れ、OS間復帰、旧経路・偽装ヘッダ拒否、異常時復元。UI実画面を対象とし、模擬DB試験だけでは合格としない。
5. Persona実セッション/MFA・署名鍵custody、R37E専用管理UIを統合し、実画面総合受入後に正式リリースGO。

## 7. 状態
- DEPLOYMENT_BOUNDARY_EVIDENCE=COLLECTED
- EFFECTIVE_PROXY_CONFIG=NOT_PROVEN
- PUBLIC_EPOCH_APPROVAL_POLICY=PROPOSED_NOT_APPROVED
- AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED
- MAINTENANCE_SCHEDULER=PENDING / REAL_SESSION_WIRING=PENDING / SIGNING_CUSTODY=PENDING
- AWS_UI=NOT_RUN / PRODUCTION_DB_MUTATION=NONE / GIT_WRITE=NONE / RELEASE_GATE=HOLD
- 進捗は従来工程基準 R37 14/15=93.3%、R37E 6/10=60%据置。新規調査項目数・テスト件数で完成率を増やさない。
