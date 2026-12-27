# R124 D4 R37D — 業務DB物理分離 R2：DBメタデータ恒久照合

2026-12-27 JST。隔離PG17.11検証限定。本番導入・実root・実鍵発行は別承認。RELEASE_GATE=HOLD。

## 根拠・失敗時復元
- R1 AWS報告 `R22_R124_D4_R37D_BUSINESS_COINSTALL_PG17_R1_9ySEz0Mm.txt` SHA256 `ac88459b407a7f230cc4cd3456a3721fd79900da5d4b32558ab22540c398c753` L239–274, L289–312。A/B回帰、スキーマ照合PASS。`ERROR_LINE=87`、両クラスタ停止、隔離cleanup PASS、サービス/RPM/IAM不変、production未アクセス。新規C分離処理未到達。
- R1 `split-fixture.sh` SHA256 `55e1d678803180c291899860fd1bc97d1c9ccd8f65ff70a049e2e25058e3fe90` L84–87：スキーマ、全行、sequence、DB metadataを順次比較。L87は `d_civ_meta > "$droot/target.meta"; cmp -s "$droot/source.meta" "$droot/target.meta"`。全行・sequenceは到達順上PASS。L40は metadata末尾に `datacl::text` を比較対象として含む。R1ログには個別差分値・クエリエラーの詳細がないため実際の不一致項目は断定しない。
- R1のCiv DB作成経路では `GRANT CREATE ... TO civilization_auth_owner` と `REVOKE CREATE ... FROM civilization_auth_owner` を実施。PG17のACLは初回GRANT/REVOKEで既定権限を明示化し得る。ダンプ復元で同じ権限がNULL(既定)となる場合、文字列表現比較は誤拒否する。配列順も権限の差ではない。根拠 https://www.postgresql.org/docs/17/ddl-priv.html および https://www.postgresql.org/docs/17/functions-info.html 。これは原因候補であり、AWSで確認する。

## 正式実装
- `db-metadata.sql` はread-only catalog snapshot。R1の全11 scalar metadataを個別名にし、ACLは `aclexplode(coalesce(datacl,acldefault('d',datdba)))` を使う。PUBLICはnull、実ロールは名前で区別。grantor・grantee・privilege_type・is_grantableの全組合せを保持する。空ACLは空として保持し既定ACLに置換しない。raw ACLのNULL表現は診断のみ。
- `db-metadata.mjs` は厳密形状、型、権限種類、重複を検査し、ACL tupleを安定順で比較する。他の全metadataは完全一致必須。不一致時は項目名だけを表示し、HOLD。NULL/明示既定の表示差と配列順以外を同一視しない。所有者・grantor・grantee・付与権限・grant option・locale等の変更は拒否。実権限を変更するSQLは追加しない。
- R1の `split-fixture.sh` を凍結し、R2はmetadata取得と照合の2箇所だけ変更。スキーマ、全行、sequence、履歴、役割依存、クラスタID、既存クラスタ移動、Cの業務処理、既存rollbackをそのまま維持。メタデータが一致するまで元Civ fixture DB/ロール削除に進まない。
- R1の22ファイルと設計SHA256をリモート・ローカル原本として固定。R2は別package `growth-applied-delivery-package-d-business-coinstall-v2` として追加のみ保存。R1のAWSランナーをSHA256固定して派生し、R2 metadataステージ3ファイルと必須marker `R37D_BUSINESS_DB_METADATA_EXACT=PASS` を加える。既存148 markerを削らない。認可・署名・停止条件やCの書込を変更しない。

## 検証・残件
25件の新規Node比較/静的SQL試験を追加。既存780回帰、全805件、149 marker欠落拒否、展開3ファイル、Git保存自己試験。実PG17でのカタログクエリ・ACL表現差・復元後の業務処理は未検証。R2 AWSで `R37D_BUSINESS_DB_ACL_NULL_REPRESENTATION_CHANGED=true/false` を報告し、実際のscalar/ACL差なら項目名を記録して停止する。R1報告は隔離cleanup済。R2も失敗した隔離環境の停止・cleanupが必須。AWS正常日、独立サービス/OSユーザー/署名者、Persona側の実業務通信断、UI、本番接続は未完了。主要進捗13/15=86.7%。
