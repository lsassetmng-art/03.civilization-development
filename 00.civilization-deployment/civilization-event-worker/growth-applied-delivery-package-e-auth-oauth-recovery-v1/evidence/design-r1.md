# R124 D4 R37E — OAuth復旧の本人確認・DB境界統合 R1
2027-01-02 JST / 未配置・AWS隔離試験待ち / RELEASE_GATE=HOLD

## 1. 基準と責任範囲
基準コミット a90abcb52525f3e4ede691c9b03cbae1a7b7acee（OAuth fresh-proof 保存済み）、親のパスワード復旧 a3cdac36c72b7d08c1a68b61af0bbd42692d8854。前回のAWS隔離試験 c7af7d3b-3e4a-468c-be18-7bbcf45c6529 の成功・清掃・マニフェストを送信前に確認する。前回の受付記録は変更しない。
GitHubの保存済みファイルと凍結原本をGit blob SHAで照合：provider-auth-v2.mjs 4a2989e0359b53acbb1aed76017e7790e630a7f9、auth-password-recovery.sql 766da68b8f4c027403fd09bf52a898093d404668、password-recovery-pg.mjs 4dbc9e285ea7d6a18891b51134d8fb7efd285316。

## 2. 新規実装（既存工程内）
パッケージ growth-applied-delivery-package-e-auth-oauth-recovery-v1。既存の署名・issuer・audience・nonce・PKCE・state消費・auth_time検証は provider-auth-v2.mjs に委譲する。oauth-recovery-owner.mjs は非公開ownerであり、信頼済みbrowser binding、purpose、epoch、attempt をドメイン分離ハッシュに固定する。callbackは同じスコープが必要。外部からアカウントIDや証拠ハッシュを受け取らない。承認と消費のDBポートは別々の専用権限、TLS、関数本文pin、単一トランザクション、同一接続・同一xidを確認する。発行・ログインの権限は付与しない。

DBはproviderとsubject hashから既存承認済みbindingとaccountを解決する。アカウントロック下でbindingの現在性を承認・消費時に再確認する。OAuth取消と同じアカウントロックで直列化する。登録済みの受領は exact signup receipt と本人確認accountの一致を要求する。未受領ログインは既存のaccount recovery v2 に委譲し、書込み後に別SQL文で対象・account・証拠を照合する。120秒、単回消費、追記専用証拠、対象固定、既存セッション発行なし。承認時と消費時で対象を変更しない。未確定COMMITはunknown、自動再送しない。時刻は既存署名検証の秒精度を維持し、証拠時刻より後のreceiptは拒否する。

未発行登録は既存recover_unissued_v1の責任範囲であり、同じ隔離DBでfenced_no_issueと登録済みの分離を試験する。登録済みとのDB判定を本人確認済み受領として公開しない。公開Gateway、durable callback scopeの回収、ブラウザmarker消去、Cookie状態遷移、実セッション接続、画面mount、実効proxy、保守scheduler、署名custodyはまだ未接続。実Google/Yahooによるauth_time対応も未検証。

## 3. 試験・実行境界
ローカル：旧パスワード25件、新規OAuth境界13件（同梱runnerで38件）、既存fresh-proof42件は別途再実行してPASS。Git blob照合3件と新SQL関数本文pin3件はPASS（SQLは静的確認のみ）。署名付きfixtureは実RSA署名を使うが実プロバイダ通信ではない。
AWS：既存PG17.11隔離実行枠、固定インスタンス、専用ロール、前回成功確認、SSM受付記録保持、再送禁止、隔離DB停止・清掃、既存サービス保護を継承。試験は新SQL承認拒否・導入・rollback・再導入拒否、ACL/TLS、登録受領、対象固定・複数端末、OAuth取消、未発行登録fence、COMMIT応答消失、ACK競合、証拠不変性、再起動復旧。初回ローカル送信容量gate失敗（67,493 bytes）、未送信。旧パスワード実機試験の再送対象を削減し、SQL導入とローカル25件回帰を維持。修正後wrapper 59,177 bytes、往復・サイズgate PASS。

実機試験は未実行。SQL導入・DB試験の結果は未確認。本番DB変更、Git書込み、公開Gateway・UI変更はこのrunnerでは行わない。既存サービス停止は--runでは許可しない（メモリ不足時は安全停止）。検証後は実行原本と証拠を別の後継パッケージとして保存する。公開判定HOLD。
