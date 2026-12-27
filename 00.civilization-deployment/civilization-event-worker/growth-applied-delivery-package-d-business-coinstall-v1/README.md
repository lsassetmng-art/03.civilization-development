# R124 D4 R37D — 業務DB物理分離・統合検証 R1

2026-12-27 JST。隔離検証限定。本番導入・実root・実鍵発行は別承認。RELEASE_GATE=HOLD。

## 既存証拠
- D physical R1 実AWS PG17.11 `R22_R124_D4_R37D_PHYSICAL_TRANSPORT_PG17_R1_AcVDHqFm.txt` SHA256 `986d4d6670ba16453fc5e6c69106aa859f9c1ac531de6a183963d0acab8222cd` L471–490, L514–537: 独立クラスタ、TLS ACL、実COMMIT要求/応答切断、独立再起動、cleanup、C共通クラスタ回帰 PASS。
- D physical設計 `0601296_R124_D4_R37C_PACKAGE_D_PHYSICAL_TRANSPORT_PROBE_DESIGN_R1.md` Git blob `354b02302044682ac15ff99f05e8c8343a6227b2`、SHA256 `42fc38a628da99613f0a089611f9afe2186b63c99a44b93c7546df556b4b81fb`。旧D配布原本・依存を凍結。
- D routing R1の12ファイルを同時保存。`growth-applied-delivery-package-d-business-routing-v1/README.md` は前回設計原本。既存C R3の4 Node + 2 shell原本を固定し、13ログインとTLS証明書、DB、ポートをOS別に振分。今回の実装はその派生コードを再利用。

## 責任範囲
Personaの承認・任命・鍵・永続発行・消費・完了の正本を維持。Civilizationの本人binding・配送元証拠・停止フェンスを別クラスタに配置。新しい業務正本や署名形式は作らない。Cの既存業務DDL/認可関数は変更しない。AWS上の合成fixtureのみ、既存開発サービス、IAM、RPM、本番DB、実Authを変更しない。

## 実装・移行
1. 検証済みA/Bの共通隔離クラスタを一時的な初期化元とする。Persona側は過去のXID証拠を持つため物理クラスタIDを維持、Civilization側だけ新規initdb・論理復元。これは隔離試験の移行方式であり、本番の移行手順ではない。
2. `split-fixture.sh` はprivate work、PG17.11、既存履歴、client backend不在、DB一覧、固定5 Civ NOLOGINロール、限定membership、依存ロール、namespace、外部表・独自tablespace・DB role settings・XID型/関連列不存在、空き容量/メモリを検査する。pg_dump/pg_restoreは検証済み固定ランタイムの同バージョン実体のみ。欠落ならHOLD。パッケージの追加導入はしない。
3. Civilizationのスキーマ、全表行の正規化SHA256・件数、sequenceのlast_value/is_called、DB metadata/ACLを取得。専用隔離ディレクトリへcustom dumpを保存し、元クラスタ停止後にPersonaデータディレクトリを移動。Civ新規initdb、3組の独立TLS鍵（両DB・Auth HTTPS）。必要な5ロールと統計観測membershipのみ生成し、パスワード移行なし。pg_restore --createで復元。
4. `schema-compare.mjs` はpg_dumpのランダムな対のrestrict tokenのみ正規化し他のすべての行の完全一致を要求。元/先スキーマ、全表行・sequence・DB metadata、PersonaのA/B履歴を照合。成功後に限り元の使い捨てCiv DBおよびCiv専用5ロールをPersonaから削除。両DB/正本/roleの交差不存在を検査。異常なら隔離fixtureの両クラスタ停止・cleanup。停止未確認は作業領域を保持する。実運用DBへの適用禁止。
5. 既存C R3のDDL、永続発行・送信・現任命・HTTPS fixture・24段階・停止・回復・ACL・独立再起動を、分離ルーティングで実行。旧物理probeも同一AWS実行内で再検証。
6. `commit-cut.mjs` と `derive-fault.cjs` は既存合成権限シナリオのCivilization source writeで、従来のCOMMIT応答模擬破棄をTLS透過の実TCP応答遮断に置換。relay専用接続1本のCOMMITでだけ遮断を発動し、遮断バイト、応答未取得、通信例外、UNKNOWN、別接続の確定観測、再送禁止を検査。元Cの24段階件数を変更しない。実業務COMMIT要求切断とPersona側実業務切断は今回未統合。専用試験表での両OS・両方向切断は既存D probeを再実行する。

## 検証とGO
- 単体/回帰・展開・必須marker欠落拒否・Git保存自己試験を配布前に実行。実PG17復元・Cの別クラスタ上の動作はAWSの実行結果のみで判定。移行ツール存在、スキーマ/全行の実一致、両クラスタ停止は未確認時にPASSとしない。
- `R37D_BUSINESS_SCHEMA_EXACT=PASS`、`R37D_BUSINESS_SPLIT_HISTORY=PASS`、`R37D_BUSINESS_REAL_RELAY_COMMIT_CUT=PASS`、`R37D_BUSINESS_SPLIT_WORKFLOW=PASS`、`R37D_BUSINESS_CLUSTER_CLEANUP=PASS` を既存143必須markerに加える。全148 markerおよび終了コード0、隔離cleanup、既存サービス不変を要求。欠落時HOLD。
- 独立OSユーザー/プロセス/実署名者の物理分離、実業務要求切断/Persona障害、片側停止競合の全組合せ、正常日回帰、AWS UI、本番Auth、本番移行は未完。独立クラスタは同一ホストの隔離fixtureであり独立ホスト/信頼サービスの完成とはしない。13/15主要工程=86.7%。
