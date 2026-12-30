# R124 D4 R37E — OAuth永続認証要求ストア・PG17受入設計 R1
2026-12-31 JST / RELEASE_GATE=HOLD / AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED

## 確認済み起点
`b84840bed7c725287a96025f9396a833f0f50097` のOAuthパッケージ保存レポートは終了コード0、215依存原本、392 Node試験、15新規ファイルの分離ブランチ保存PASS。GitHub比較では前段 `e9e567dda97029f9b0c635ec98d397f8a5159238` から1コミット・15追加・分岐なし。既存のprovider-auth.mjs（blob `aeca9922a0e1c7322c01e3c5f081f9b24e79c323`）及びoauth-session.sql（blob `3c2a1f09cb67605106f2f9a2c86f82d28388789a`）をGitHubの実原本とローカルのバイト列で照合した。前段PG17 SSM `51522d09-8f0f-43bc-8b6d-d77f0a6b48a9` は実機PASS_ISOLATED。成功した原本に変更を加えない。

## 責任範囲
CivilizationOS認証所有者専用。OAuth本人証明検証部品の既存 put/take 契約に対し、別スキーマ `civilization_oauth_flow` と別NOLOGIN所有者・別実行ロールを追加する。既存 `civilization_auth` とOAuthセッション発行ロールに権限追加しない。公開ルート、既存ログイン画面、DBセッション発行原本は変更しない。

## 永続制御
- DB時刻と作成時刻差を0〜30秒に制限、認証要求は300秒で失効。state SHA256を主キー、providerとbrowser_bindingで限定する。raw state、rawセッショントークン、OAuthクライアント秘密、署名鍵はDBに保存しない。
- nonce/verifierはAES-256-GCMで暗号化。ランダム96bit IV、128bitタグ、AADに全メタデータとkey_idを含める。設定で現行鍵と最大4鍵の復号鍵を明示し、鍵素材はDB・レポートに含めない。鍵管理・配布・ローテーションは正式運用で別途承認し、未期限切れの要求を読める期間は旧鍵を保持する。
- putは一意挿入のみ、上書きなし。takeは行ロックの取得後にDB時刻で有効性を再確認し、消費時刻を記録し暗号化payloadをNULLにする。同一stateに対する同時takeは1回のみ成功。誤ったscopeでは消費しない。消費後に署名検証や復号が失敗しても再取得しない。明示的COMMIT成功と終了確認前に結果を返さない。COMMIT応答不明の場合は自動再送禁止。
- 期限から24時間経過した行に対する owner-only purge_v1 (最大1000行、SKIP LOCKED) を実装。消費済みpayloadの論理削除でありWAL・バックアップの物理消去とは異なる。定期purge実行、バックアップ保持・鍵廃棄、容量上限と入口レート制限は公開前ゲートである。
- 既存OAuth証明部品は前回Git原本をそのまま試験に使用。正式HTTP接続は次工程。現行auth-trusted-ingressの認証経路allowlist、正式セッションrevision、OAuthコールバックとOS継続先の固定・認証要求との紐付け、別タブやパスワード認証との競合、未認証状態の並行発行、既存ID移行は別途統合検証する。未接続の部品を公開しない。

## 実機受入
既存PG17隔離ランナーに基づき、前回成功SSMの終了・清掃・サービス復元証拠を必須とする。固定インスタンス内の独立PG17.11、既存Node pg、localhost TLS、試験用ロール・生成鍵のみ使用。8本の既存SQLと成功済みOAuth SQLをそのまま隔離DBに導入。新規SQLの承認なし導入拒否、再導入拒否、実TLS暗号化往復、scope拒否と一回消費、4プロセス競合、失敗ロールバック、実COMMIT後にクライアント側で応答を握りつぶす試験、誤CA拒否、期限切れと限定purge、ACL/RLSと所有者分離、再起動前後全行比較と消費状態検証を行う。物理的ネットワーク切断試験ではない。異常時も隔離クラスタ停止・開発サービス復元・原本不変確認を行う。メモリ不足時のAIWorker開発サービスの一時停止のみ明示許可制。本番DBへの接続・Git書き込みなし。

## 事前結果
新規store/pg port単体28件、provider原本との暗号化store接続27件の計55件がPASS。既存8 SQL blob、10関数本文、新規2関数本文、保存済み2原本blob、shell/SSMサイズ自己試験PASS。模擬DBを用いたNode試験であり、PG17実行・実OAuth・UI試験の結果ではない。`PG17_OAUTH_FLOW=NOT_RUN`。試験後、成功証拠と今回原本をまとめて分離Gitブランチへ保存する。中央設計書採番・本番反映・公開切替は未実施。
