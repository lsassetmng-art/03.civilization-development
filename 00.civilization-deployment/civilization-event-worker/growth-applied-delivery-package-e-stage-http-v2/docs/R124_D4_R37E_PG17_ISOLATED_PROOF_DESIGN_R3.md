# R124 D4 R37E — PG17隔離検証ランナー R3 設計メモ

2026-12-30 JST / RELEASE_GATE=HOLD

## 1. R2の実行結果
- AWS_AUTH、AWS_DEPLOYMENT_ROLE_STS、PRIOR_AWS_TARGET、AWS_INSTANCE_IDENTITY: PASS。
- SSM ID: c78cc104-1116-4f59-adff-0653c373d724。Failed / ResponseCode=2 / HOLD=REMOTE_MEMORY_GATE。
- R2のリモート原本では空きメモリ393216 KiB (384 MiB)未満を、隔離ディレクトリ作成より前に拒否している。報告に実測値はない。試験DB未作成。DBロールバック対象なし。
- REMOTE_MAIN=REFERENCE_COMMIT=092b746c3b6ac989f8115acac13bd396dc101ec3。Termux HEADは4e2e4602704dc4f06845dfa2bc82cda67d4fcbd4。Git整合性HOLDは継続。
- 過去R37D成功ログではMemAvailable=369692 KiB、必要393216 KiB、1サービス停止後412924 KiB、3サービス停止後573680 KiB。全3サービスの状態復元PASS。これは今回R2の実測値ではない。

## 2. R3の恒久対応
- R2の失敗状態・受領ID・対象・ペイロードハッシュを保全する。既存端末ロックを共用。R3の状態は既存状態ディレクトリ配下のr3に分離する。
- AWSのR2最終応答を再照合し、対象、CommandId、DocumentName、Failed、ResponseCode=2、試験開始前メモリ拒否の標準出力が完全一致する場合に限り新規試験へ進む。未知の送信結果は再送しない。--resumeは既知受領IDのみ照会する。
- R2と同じAWS認可、対象、PG17.11私有ランタイム、SQL、Node検証コードを維持。メモリ下限393216 KiBを変更しない。実測値をREPORTに残す。
- --run（既定）では既存サービスを停止しない。メモリ不足はHOLD。
- --run-dev-pauseは一時停止を明示的に許可する実行モード。過去承認済みの開発用3サービスのみ、必要な件数だけ停止する。対象はaiworker-os-web.service、civilization-os-web.service、civilization-portal.service。必要量に達したら追加停止しない。開発画面の一時利用不能があり得る。
- R37D既存サービス状態機械を再利用。cgroup v2、起動状態、MainPID/ControlPID、子プロセスの静止、遷移状態を確認。停止要求前に記録し、元から停止していたサービスは起動しない。試験終了・通常のエラー・捕捉可能なシグナル時に復元を試みる。全復元確認と隔離環境清掃を成功条件に追加。復元失敗時はHOLD、作業ディレクトリを保持し、自動再実行しない。強制終了・ホスト障害での復元は保証しない。
- 試験実行は240秒でTERM、40秒後に強制終了の上限を設定。外側のSSM上限1200秒で停止・復元処理の余裕を確保。残存試験DBがある場合、固有の隔離パスと所有者等の一致後に停止を試みる。失敗時は証拠を保持。
- IAM、EC2構成、swap、本番DB、Git、既存A〜Dの実装変更なし。実セッション接続・AWS UI総合試験は未実施。

## 3. 検証範囲
- ローカル構文、ペイロードと原本ハッシュ一致、両モードのリモート構文: PASS。
- 模擬サービス状態機械7件: メモリ充足、最小停止、許可なし、全停止後も不足、停止失敗時の復元、復元失敗HOLD、元から停止中のサービスを起動しない: PASS。
- 模擬AWS CLI 6件: 停止なしモード、明示許可モード、R2証拠不一致拒否、送信不明後再送拒否、既知ID再開、復元マーカー欠落拒否: PASS。
- 実AWS、実サービス復元、PG17実機試験、AWS UIは未実施。模擬検証を本番・AWS成功と扱わない。
- R2/R3内包ペイロードSHA256: 364bd94bfd365803054c567819abac29de8caa16f8de7a621f9c7ecfae5d7e52
- R3スクリプトSHA256: acadf34cc48660a8297b61977084fe9a69f296816c060b7388e9ee02fd1084f8

## 4. 実行
ダウンロードしたSHをTermuxで実行する。開発サービス一時停止を許可する場合のみ --run-dev-pause を付ける。出力REPORTを保全。通信中断時は既知IDの --resume のみ。失敗時はREPORTを確認してから次の作業を決定する。
