#!/usr/bin/env bash
# R37E PG17 isolated proof R3; no production access. Optional explicit dev-only pause.
set -Eeuo pipefail
set +x
umask 077
export LC_ALL=C AWS_PAGER='' AWS_CLI_AUTO_PROMPT=off GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0
mode=${1:---run}
allow_pause=0
[[ $# -le 1 && ( $mode == --run || $mode == --run-dev-pause || $mode == --resume || $mode == --self-test || $mode == --auth ) ]] || { echo HOLD=ARGUMENTS; exit 2; }
if [[ $mode == --run-dev-pause ]]; then allow_pause=1; mode=--run; fi
profile=civos-r13-stage2-checkout-inspect
prior=e0adc679-16ed-4874-b881-e0b93167c88a
fixed_target=i-09ea3200e68595379
out="$HOME/storage/downloads"; [[ -d "$out" && -w "$out" ]] || out="$HOME"
state_base="$HOME/.r124-r37e-http-claim-pg17-r1"
state="$state_base/r3"
failed_r2=c78cc104-1116-4f59-adff-0653c373d724
work=$(mktemp -d "${TMPDIR:-$HOME}/r37e-pg17.XXXXXXXX")
report="$out/R37E_HTTP_CLAIM_PG17_R3_$(date +%Y%m%d_%H%M%S)_$$.txt"
lock=''
finish(){ rc=$?; trap - EXIT; [[ -z "$lock" ]] || rmdir -- "$lock" 2>/dev/null || :; rm -rf -- "$work"; printf 'EXIT_CODE=%s\nRELEASE_GATE=HOLD\n' "$rc" >> "$report"; printf 'REPORT=%s\nRELEASE_GATE=HOLD\n' "$report"; exit "$rc"; }
trap finish EXIT
trap 'printf "HOLD=FAILED_LINE_%s\n" "$LINENO" | tee -a "$report"' ERR
trap 'exit 130' INT; trap 'exit 143' HUP TERM
mark(){ printf '%s\n' "$*" | tee -a "$report"; }
hold(){ mark "HOLD=$1"; exit 2; }
mark R37E_HTTP_CLAIM_PG17_R3
for cmd in bash node base64 tar sha256sum awk grep mktemp df; do command -v "$cmd" >/dev/null || hold "MISSING_$cmd"; done
[[ $(df -Pk "$work" | awk 'END{print $4}') -ge 20480 ]] || hold DISK
base64 -d > "$work/payload.tgz" <<'R37E_PG17_PAYLOAD'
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
2l/7a3/tr/31P3z9C/JOYCQAeAAA
R37E_PG17_PAYLOAD
payload_hash=364bd94bfd365803054c567819abac29de8caa16f8de7a621f9c7ecfae5d7e52
printf '%s  %s\n' "$payload_hash" "$work/payload.tgz" | sha256sum -c --status || hold PAYLOAD_HASH
mkdir "$work/check"; tar -xzf "$work/payload.tgz" -C "$work/check"
(cd "$work/check"; sha256sum --quiet -c MANIFEST.sha256; bash -n remote-user.sh; node --check verify.mjs; node --check claim-port.mjs; node --check wire.mjs) || hold SOURCE_CHECK
mark PAYLOAD_AND_SYNTAX=PASS
if [[ $mode == --self-test ]]; then mark SELF_TEST=PASS_STATIC_ONLY; exit 0; fi
command -v aws >/dev/null || hold AWS_CLI_MISSING
cred="$HOME/.aws/r124-deployment-session"
[[ -d "$cred" && ! -L "$cred" && -O "$cred" && -f "$cred/config" && -f "$cred/credentials" && ! -L "$cred/config" && ! -L "$cred/credentials" ]] || hold EXISTING_AUTH_DIRECTORY_MISSING
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN AWS_PROFILE AWS_DEFAULT_PROFILE AWS_ROLE_ARN AWS_WEB_IDENTITY_TOKEN_FILE AWS_ROLE_SESSION_NAME AWS_ENDPOINT_URL AWS_ENDPOINT_URL_STS AWS_ENDPOINT_URL_SSM AWS_CA_BUNDLE
export AWS_CONFIG_FILE="$cred/config" AWS_SHARED_CREDENTIALS_FILE="$cred/credentials" AWS_IGNORE_CONFIGURED_ENDPOINT_URLS=true AWS_MAX_ATTEMPTS=1
aws_source(){ aws --profile "$profile" --region ap-northeast-1 --cli-connect-timeout 10 --cli-read-timeout 30 "$@"; }
aw(){ aws --region ap-northeast-1 --cli-connect-timeout 10 --cli-read-timeout 30 "$@"; }
aws_error(){
 local phase=$1 code=OTHER
 if grep -Eiq 'AccessDenied|not authorized|UnauthorizedOperation' "$work/aws.err"; then code=ACCESS_DENIED
 elif grep -Eiq 'ExpiredToken|InvalidClientTokenId|UnrecognizedClient' "$work/aws.err"; then code=AUTH_EXPIRED
 elif grep -Eiq 'InvocationDoesNotExist|InvalidCommandId|InvalidInstanceId' "$work/aws.err"; then code=INVOCATION_UNAVAILABLE
 elif grep -Eiq 'timeout|timed out|could not connect|connection' "$work/aws.err"; then code=TRANSPORT
 fi
 mark "AWS_ERROR_CLASS=$phase:$code"
}
# Pin the same target and restrict the existing role to the exact previously approved scope.
assume_deployment_role(){
 cat > "$work/session-policy.json" <<'POLICY'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"ssm:SendCommand","Resource":["arn:aws:ssm:ap-northeast-1::document/AWS-RunShellScript","arn:aws:ec2:ap-northeast-1:309887812036:instance/i-09ea3200e68595379"]},{"Effect":"Allow","Action":"ssm:GetCommandInvocation","Resource":"*"}]}
POLICY
 local creds arn extra
 creds=$(aws_source sts assume-role --role-arn arn:aws:iam::309887812036:role/CivilizationDeploymentRole --role-session-name R124D4R23Native --duration-seconds 3600 --policy "file://$work/session-policy.json" --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text 2>"$work/aws.err") || { aws_error ASSUME_ROLE; hold EXISTING_ROLE_ASSUME_FAILED; }
 read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN extra <<< "$creds"; unset creds
 [[ -n $AWS_ACCESS_KEY_ID && -n $AWS_SECRET_ACCESS_KEY && -n $AWS_SESSION_TOKEN && -z $extra ]] || hold INVALID_ROLE_CREDENTIALS
 export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
 arn=$(aw sts get-caller-identity --query Arn --output text 2>"$work/aws.err") || { aws_error ROLE_STS; hold ROLE_STS_FAILED; }
 [[ $arn == arn:aws:sts::309887812036:assumed-role/CivilizationDeploymentRole/R124D4R23Native ]] || hold ROLE_IDENTITY_MISMATCH
 mark AWS_DEPLOYMENT_ROLE_STS=PASS
}
if [[ $mode == --auth ]]; then aws_source login --remote </dev/tty || hold AWS_LOGIN; fi
arn=$(aws_source sts get-caller-identity --query Arn --output text 2>"$work/aws.err") || { aws_error SOURCE_STS; hold AWS_REAUTH_USE_AUTH_MODE; }
[[ $arn == arn:aws:iam::309887812036:user/CivilizationDeploymentOperator ]] || hold AWS_IDENTITY_MISMATCH
mark AWS_AUTH=PASS
[[ $mode != --auth ]] || exit 0
assume_deployment_role
[[ ! -e "$HOME/.r124-d4-r23-native-ssm/pending" && ! -e "$HOME/.r124-d4-r23-native-ssm/lock" ]] || hold PREVIOUS_AWS_PLAN_ACTIVE
[[ -d "$state_base" && ! -L "$state_base" && -O "$state_base" && ! -L "$state" ]] || hold PRIOR_STATE_MISSING_OR_UNSAFE
mkdir "$state_base/lock" || hold ACTIVE_LOCK
lock="$state_base/lock"
mkdir -p "$state"; [[ -d "$state" && ! -L "$state" && -O "$state" ]] || hold STATE_OWNER
for f in pending receipt target completed; do [[ ! -L "$state/$f" && ! -L "$state_base/$f" ]] || hold STATE_FILE_SYMLINK; done
# Only use the exact successful prior R37D test target, never discover arbitrary instances.
if [[ $mode == --run ]]; then
 [[ ! -e "$state/pending" && ! -e "$state/receipt" && ! -e "$state/completed" ]] || hold EXISTING_RUN_USE_RESUME_OR_REVIEW
 target=$fixed_target
 [[ -f "$state_base/pending" && -f "$state_base/receipt" && -f "$state_base/target" && ! -e "$state_base/completed" ]] || hold PRIOR_R2_STATE_MISSING
 [[ $(cat "$state_base/pending") == "$payload_hash" && $(cat "$state_base/receipt") == "$failed_r2" && $(cat "$state_base/target") == "$target" ]] || hold PRIOR_R2_STATE_MISMATCH
 aw ssm get-command-invocation --command-id "$failed_r2" --instance-id "$target" --output json > "$work/r2-final.json" 2>"$work/aws.err" || { aws_error R2_FINAL_GET; hold PRIOR_R2_TERMINAL_UNAVAILABLE; }
 node - "$work/r2-final.json" "$failed_r2" "$target" <<'R2PROOF' || hold PRIOR_R2_NOT_EXACT_PRESTART_FAILURE
const fs=require('fs'),assert=require('assert/strict');
const [f,id,target]=process.argv.slice(2);const x=JSON.parse(fs.readFileSync(f));
assert.equal(x.CommandId,id);assert.equal(x.InstanceId,target);assert.equal(x.DocumentName,'AWS-RunShellScript');assert.equal(x.Status,'Failed');assert.equal(x.ResponseCode,2);
assert.match(x.StandardOutputContent||'',/^AWS_INSTANCE_IDENTITY=PASS\r?\nHOLD=REMOTE_MEMORY_GATE\r?\n?$/);
R2PROOF
 mark PRIOR_R2_TERMINAL_PRESTART=PASS
 mark R2_STATE_PRESERVED=YES
 if ((allow_pause)); then mark DEV_PAUSE_PERMISSION=YES; else mark DEV_PAUSE_PERMISSION=NO; fi
 aw ssm get-command-invocation --command-id "$prior" --instance-id "$target" --output json > "$work/prior.json" 2>"$work/aws.err" || { aws_error PRIOR_GET; hold PRIOR_AWS_INVOCATION_UNAVAILABLE; }
 node - "$work/prior.json" "$prior" "$target" <<'PROOF' || hold PRIOR_TARGET_NOT_VERIFIED
const fs=require('fs'),crypto=require('crypto'),zlib=require('zlib'),assert=require('assert/strict');
const [file,id,target]=process.argv.slice(2);const r=JSON.parse(fs.readFileSync(file));
assert.equal(r.CommandId,id);assert.equal(r.InstanceId,target);assert.equal(r.DocumentName,'AWS-RunShellScript');assert.equal(r.Status,'Success');assert.equal(r.ResponseCode,0);
const m=/^R23_LOG_SHA256=([a-f0-9]{64})\r?\nR23_LOG_GZIP_B64=([A-Za-z0-9+/=]{1,22000})\r?\nR23_REMOTE_EXIT=0\r?\nR23_WRAPPER_END=YES\r?\n?$/.exec(r.StandardOutputContent||'');assert.ok(m);
const bytes=Buffer.from(m[2],'base64');assert.equal(bytes.toString('base64'),m[2]);const raw=zlib.gunzipSync(bytes,{maxOutputLength:512*1024});assert.equal(crypto.createHash('sha256').update(raw).digest('hex'),m[1]);
const lines=raw.toString('utf8').split(/\r?\n/);for(const m of ['AWS_INSTANCE_IDENTITY=PASS','R37D_STOP_SYMMETRIC_RESTART_EXACT_43=PASS','R37D_SUPERVISOR_HOST_CLEANUP=PASS','R29_TEST_CLUSTER_CLEANUP=PASS','R23_DEV_SERVICES_RESTORED=PASS','R26_R24_RUNTIME_UNCHANGED=PASS','R27_CONTRIB_RUNTIME_UNCHANGED=PASS','FINAL_RESULT=PASS_R37D_PG17_BUSINESS_SERVICE_ISOLATED_FIXTURE_ONLY','PRODUCTION_DB=NOT_ACCESSED','RELEASE_GATE=HOLD'])assert.ok(lines.includes(m),m);
PROOF
 mark PRIOR_AWS_TARGET=PASS
 # Compare the actual remote ref without fetching or changing HEAD.
 repo="$HOME/03.civilization-development"
 if command -v git >/dev/null && [[ -d "$repo" ]]; then
   local_head=$(git -C "$repo" rev-parse HEAD 2>/dev/null || printf UNKNOWN)
   remote_head=$(git -C "$repo" ls-remote origin refs/heads/main 2>"$work/git.err" | awk 'NR==1{print $1}' || :)
   printf 'LOCAL_HEAD=%s\nREMOTE_MAIN=%s\nREFERENCE_COMMIT=092b746c3b6ac989f8115acac13bd396dc101ec3\n' "$local_head" "${remote_head:-UNAVAILABLE}" >> "$report"
   if [[ -n "$remote_head" && "$remote_head" == "$local_head" ]]; then mark GIT_REMOTE_ALIGNMENT=PASS; else mark GIT_REMOTE_ALIGNMENT=HOLD; fi
 fi
 # Build one SSM command from hash-pinned payload. No secrets embedded.
 cat > "$work/remote.sh" <<'REMOTE'
#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export LC_ALL=C PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
stop(){ echo "HOLD=$1"; exit 2; }
[[ $(id -u) == 0 && $(uname -s) == Linux && $(uname -m) == x86_64 ]] || stop REMOTE_ROOT_REQUIRED
for c in curl runuser getent flock stat realpath sha256sum sort xargs find node df systemctl timeout cmp; do command -v "$c" >/dev/null || stop "MISSING_REMOTE_$c"; done
token=$(curl --noproxy '*' -fsS --connect-timeout 2 --max-time 4 -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' http://169.254.169.254/latest/api/token 2>/dev/null) || stop IMDSV2_UNAVAILABLE
instance=$(curl --noproxy '*' -fsS --connect-timeout 2 --max-time 4 -H "X-aws-ec2-metadata-token: $token" http://169.254.169.254/latest/meta-data/instance-id 2>/dev/null) || stop IMDSV2_INSTANCE_UNAVAILABLE
unset token
[[ $instance == i-09ea3200e68595379 ]] || stop INSTANCE_MISMATCH
echo AWS_INSTANCE_IDENTITY=PASS
IFS=: read -r user _ uid gid _ home shell < <(getent passwd civilization)
[[ $user == civilization && $uid =~ ^[1-9][0-9]*$ && $gid =~ ^[0-9]+$ && $home == /home/civilization && -d $home && ! -L $home && $(stat -c %u "$home") == "$uid" ]] || stop EXISTING_EXECUTION_USER_NOT_VERIFIED
[[ $(grep -E '^ID=' /etc/os-release) == 'ID="amzn"' && $(grep -E '^VERSION_ID=' /etc/os-release) == 'VERSION_ID="2023"' ]] || stop OS_NOT_AL2023
exec 9>/run/lock/r124-d4-r23.lock
flock -n 9 || stop REMOTE_R23_LOCKED
[[ -d /var/tmp && ! -L /var/tmp && $(stat -c %d /var/tmp) == $(stat -c %d /) ]] || stop VAR_TMP_PATH
shopt -s nullglob; stale=(/var/tmp/r124-r23.* /var/tmp/r37e-claim.*); shopt -u nullglob
((${#stale[@]}==0)) || stop PRIOR_REMOTE_STAGE_REVIEW_REQUIRED
[[ $(df -Pk /var/tmp | awk 'END{print $4}') -ge 3145728 ]] || stop REMOTE_DISK_GATE
allow_dev_pause=__R37E_DEV_PAUSE_PERMISSION__
[[ $allow_dev_pause == 0 || $allow_dev_pause == 1 ]] || stop DEV_PAUSE_FLAG_INVALID
initial_mem=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
[[ $initial_mem =~ ^[0-9]+$ ]] || stop MEMORY_PARSE
printf 'MEM_AVAILABLE_KIB=%s\nMEM_REQUIRED_KIB=393216\n' "$initial_mem"
if (( initial_mem < 393216 && allow_dev_pause == 0 )); then stop REMOTE_MEMORY_GATE_DEV_PAUSE_NOT_AUTHORIZED; fi
parent=$(mktemp -d /var/tmp/r37e-claim.XXXXXXXX); chmod 711 "$parent"; w="$parent/fixture"; mkdir -m 700 "$w"
base=/opt/civilization-pg17-rehearsal; prefix=/opt/civilization-pg17-rehearsal-contrib-v1; verified=0
stage="$parent"; stopped=(); baseline_ready=0; bin=""; ldpath=""
parent_inode=$(stat -c '%d:%i' "$parent")
mem(){ awk '/^MemAvailable:/{print $2}' /proc/meminfo; }
# Bounded state-machine validation, not a single ActiveState equality.
# Only the three approved units may be changed; never kill PIDs or reset-failed.
units=(aiworker-os-web.service civilization-os-web.service civilization-portal.service)
declare -A initial_state initial_group
read_unit(){
 local u=$1 raw key val; local -A props=()
 raw=$(systemctl show --no-pager -p LoadState -p ActiveState -p SubState -p MainPID -p ControlPID -p ControlGroup -p Result "$u") || return 1
 while IFS='=' read -r key val; do
  case $key in LoadState|ActiveState|SubState|MainPID|ControlPID|ControlGroup|Result) ;; *) return 1;; esac
  [[ ! ${props[$key]+present} ]] || return 1
  props[$key]=$val
 done <<< "$raw"
 for key in LoadState ActiveState SubState MainPID ControlPID ControlGroup Result; do [[ ${props[$key]+present} ]] || return 1; done
 [[ ${props[LoadState]} == loaded && ${props[ActiveState]} =~ ^[a-z-]+$ && ${props[SubState]} =~ ^[a-z-]+$ && ${props[MainPID]} =~ ^[0-9]+$ && ${props[ControlPID]} =~ ^[0-9]+$ && ${props[Result]} =~ ^[a-z-]+$ ]] || return 1
 U_STATE=${props[ActiveState]}; U_SUB=${props[SubState]}; U_MAIN=${props[MainPID]}; U_CTL=${props[ControlPID]}; U_GROUP=${props[ControlGroup]}; U_RESULT=${props[Result]}
 [[ -z $U_GROUP || ( $U_GROUP =~ ^(/[a-zA-Z0-9_.@-]+)+$ && $U_GROUP != *'/../'* && $U_GROUP != */.. && $U_GROUP != *'/./'* && $U_GROUP != */. ) ]] || return 1
}
log_unit(){ printf 'DEV_SERVICE_STATE|%s|%s|%s|%s|main=%s|control=%s|result=%s\n' "$1" "$2" "$U_STATE" "$U_SUB" "$U_MAIN" "$U_CTL" "$U_RESULT"; }
# cgroup v2 populated=0 covers descendants, not just the systemd main PID.
group_empty(){
 local g=$1 d v
 [[ -n $g && $g =~ ^(/[a-zA-Z0-9_.@-]+)+$ && $g != *'/../'* && $g != */.. && $g != *'/./'* && $g != */. ]] || return 1
 d="/sys/fs/cgroup$g"
 if [[ ! -e $d && ! -L $d ]]; then return 0; fi
 [[ -d $d && ! -L $d && $(realpath -e "$d") == "$d" && -r $d/cgroup.events ]] || return 1
 v=$(awk '$1=="populated"{print $2}' "$d/cgroup.events") || return 1
 [[ $v == 0 ]]
}
unit_quiet(){
 local u=$1 old=${initial_group[$1]:-}
 [[ $U_STATE == inactive || $U_STATE == failed ]] || return 1
 [[ $U_MAIN == 0 && $U_CTL == 0 && -n $old ]] || return 1
 group_empty "$old" || return 1
 if [[ -n $U_GROUP && $U_GROUP != "$old" ]]; then group_empty "$U_GROUP" || return 1; fi
}
unit_running(){ [[ $U_STATE == active && $U_SUB == running && $U_MAIN =~ ^[1-9][0-9]*$ && $U_CTL == 0 && -n $U_GROUP ]]; }
wait_unit(){
 local u=$1 target=$2 i stable=0
 for ((i=0;i<15;i++)); do
  if read_unit "$u"; then
   if { [[ $target == quiet ]] && unit_quiet "$u"; } || { [[ $target == running ]] && unit_running; }; then
    stable=$((stable+1)); if ((stable>=2)); then log_unit "$u" "$target"; return 0; fi
   else stable=0; fi
  else stable=0; fi
  sleep 2
 done
 if read_unit "$u"; then log_unit "$u" "${target}_timeout"; else printf 'DEV_SERVICE_QUERY_FAILED=%s\n' "$u"; fi
 return 1
}
snapshot_services(){
 local u
 [[ $(stat -fc %T /sys/fs/cgroup) == cgroup2fs ]] || stop CGROUP_V2_REQUIRED
 for u in "${units[@]}"; do
  read_unit "$u" || stop SERVICE_STATE_QUERY_FAILED
  log_unit "$u" before
  case $U_STATE in
   active) unit_running || stop DEV_SERVICE_NOT_RUNNING_BASELINE; initial_state[$u]=active; initial_group[$u]=$U_GROUP;;
   inactive|failed) [[ $U_MAIN == 0 && $U_CTL == 0 ]] || stop DEV_SERVICE_BASELINE_HAS_PID; if [[ -n $U_GROUP ]]; then group_empty "$U_GROUP" || stop DEV_SERVICE_BASELINE_HAS_PROCESSES; fi; initial_state[$u]=$U_STATE; initial_group[$u]=$U_GROUP;;
   *) stop DEV_SERVICE_TRANSITIONAL_STATE;;
  esac
 done
 echo DEV_SERVICE_BASELINE=PASS
}
ensure_memory(){
 local want=$1 m u
 m=$(mem); [[ $m =~ ^[0-9]+$ ]] || stop MEMORY_PARSE
 printf 'MEM_GATE_KIB=%s|%s\n' "$m" "$want"
 if ((m>=want)); then return 0; fi
 ((allow_dev_pause==1)) || stop REMOTE_MEMORY_GATE_DEV_PAUSE_NOT_AUTHORIZED
 for u in "${units[@]}"; do
  [[ ${initial_state[$u]:-} == active ]] || continue
  read_unit "$u" || stop SERVICE_STATE_QUERY_FAILED
  if unit_quiet "$u"; then continue; fi
  unit_running || stop DEV_SERVICE_TRANSITIONAL_STATE
  # Record before requesting stop, including a partially completed stop.
  if [[ ! " ${stopped[*]} " == *" $u "* ]]; then stopped+=("$u"); printf '%s\n' "$u" >> "$stage/stopped-units"; fi
  printf 'DEV_SERVICE_STOP=%s\n' "$u"
  if ! timeout 75 systemctl stop "$u"; then read_unit "$u" && log_unit "$u" stop_command_failed; stop DEV_SERVICE_STOP_FAILED; fi
  wait_unit "$u" quiet || stop DEV_SERVICE_NOT_QUIESCENT
  m=$(mem); [[ $m =~ ^[0-9]+$ ]] || stop MEMORY_PARSE
  printf 'MEM_AFTER_STOP_KIB=%s\n' "$m"
  if ((m>=want)); then return 0; fi
 done
 stop MEMORY_GATE_AFTER_AUTHORIZED_STOP
}
restore_services(){
 local i u bad=0
 # Restore every originally active approved unit, including dependency effects.
 # No-op before a baseline snapshot or if a unit already remains running.
 for ((i=${#units[@]}-1;i>=0;i--)); do
  u=${units[i]}; [[ ${initial_state[$u]:-} == active ]] || continue
  if read_unit "$u" && unit_running; then continue; fi
  if timeout 75 systemctl start "$u" && wait_unit "$u" running; then echo "DEV_SERVICE_RESTORED=$u"; else echo "DEV_SERVICE_RESTORE_FAILED=$u"; bad=1; fi
 done
 for u in "${units[@]}"; do
  [[ ${initial_state[$u]+present} ]] || continue
  if ! read_unit "$u"; then bad=1; continue; fi
  log_unit "$u" final
  if [[ ${initial_state[$u]} == active ]]; then unit_running || bad=1
  else [[ $U_STATE == "${initial_state[$u]}" && $U_MAIN == 0 && $U_CTL == 0 ]] || bad=1; fi
 done
 return "$bad"
}
baseline_unchanged(){
 local u
 for u in "${units[@]}"; do
  read_unit "$u" || return 1
  log_unit "$u" final
  if [[ ${initial_state[$u]} == active ]]; then unit_running || return 1
  else [[ $U_STATE == "${initial_state[$u]}" && $U_MAIN == 0 && $U_CTL == 0 ]] || return 1; if [[ -n $U_GROUP ]]; then group_empty "$U_GROUP" || return 1; fi
  fi
 done
}
parent_valid(){ [[ -d $parent && ! -L $parent && $(realpath -e "$parent") == "$parent" && $(stat -c %u "$parent") == 0 && $(stat -c '%d:%i' "$parent") == "$parent_inode" ]]; }
cleanup_cluster(){
 local dat="$w/db" f="$w/db/postmaster.pid"
 [[ ! -e $f && ! -L $f ]] && return 0
 parent_valid && [[ -d $w && ! -L $w && $(realpath -e "$w") == "$w" && -d $dat && ! -L $dat && $(realpath -e "$dat") == "$dat" && $(stat -c %u "$dat") == "$uid" && -f $f && ! -L $f && $(stat -c %u "$f") == "$uid" && $(sed -n '2p' "$f") == "$dat" && -n $bin && -n $ldpath ]] || return 1
 runuser -u civilization -- env -i HOME="$w" PATH="$PATH" LD_LIBRARY_PATH="$ldpath" "$bin/pg_ctl" -D "$dat" -m fast -w -t 30 stop >/dev/null 2>&1 || return 1
 [[ ! -e $f && ! -L $f ]]
}

verify_runtime(){
 local p=$1 stem=$2
 [[ -d $p && ! -L $p && $(realpath -e "$p") == "$p" && $(stat -c %u "$p") == 0 ]] || return 1
 [[ -z $(find "$p" -xdev \( ! -user root -o \( ! -type l -a -perm /022 \) \) -print -quit) ]] || return 1
 for f in "${stem}_RUNTIME.env" "${stem}_FILES.sha256" "${stem}_LINKS.tsv"; do [[ -f $p/$f && ! -L $p/$f ]] || return 1; done
 (cd "$p"; find . -type f ! -path "./${stem}_FILES.sha256" ! -path "./${stem}_LINKS.tsv" -print0 | sort -z | xargs -0 sha256sum) > "$parent/runtime-files" || return 1
 cmp -s "$parent/runtime-files" "$p/${stem}_FILES.sha256" || return 1
 (cd "$p"; find . -type l -printf '%p|%l\n' | sort) > "$parent/runtime-links" || return 1
 cmp -s "$parent/runtime-links" "$p/${stem}_LINKS.tsv" || return 1
}
cleanup(){
 rc=$?; trap - EXIT ERR INT TERM HUP; set +e
 # Do not remove evidence or ignore failed cleanup. Restore originally running dev units even on test failure.
 safe=1
 if ! cleanup_cluster; then echo HOLD=CLUSTER_CLEANUP_FAILED; safe=0; rc=99; fi
 if ((baseline_ready)); then
  if ((${#stopped[@]})); then
   if restore_services; then echo R23_DEV_SERVICES_RESTORED=PASS; else echo HOLD=DEV_SERVICE_RESTORE_FAILED; safe=0; rc=99; fi
  else
   if baseline_unchanged; then echo R23_DEV_SERVICES_RESTORED=PASS; else echo HOLD=DEV_SERVICE_BASELINE_DRIFT; safe=0; rc=99; fi
  fi
 fi
 if ((verified)); then
  if verify_runtime "$base" R24 && verify_runtime "$prefix" R27 && [[ $(sha256sum "$base/R24_FILES.sha256" "$prefix/R27_FILES.sha256") == "$runtime_before" ]]; then echo PRIVATE_RUNTIME_UNCHANGED=PASS; else echo HOLD=PRIVATE_RUNTIME_DRIFT; safe=0; rc=2; fi
 fi
 if ((safe)) && parent_valid; then
  rm -rf --one-file-system -- "$parent" && [[ ! -e $parent ]] && echo REMOTE_CLEANUP=PASS || rc=99
 else
  printf 'REMOTE_STAGE_RETAINED=%s\n' "$parent"; rc=99
 fi
 exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT; trap 'exit 143' TERM HUP
trap 'echo "REMOTE_WRAPPER_ERROR_LINE=$LINENO"' ERR
verify_runtime "$base" R24 && verify_runtime "$prefix" R27 || stop PRIVATE_RUNTIME_MANIFEST_DRIFT
[[ $(cat "$prefix/R27_BASE_MANIFEST.sha256") == $(sha256sum "$base/R24_FILES.sha256" | awk '{print $1}') ]] || stop PRIVATE_RUNTIME_BASE_MISMATCH
[[ $(cut -f1 "$prefix/R27_CONTRIB_RPM.tsv") == 'postgresql17-contrib|0|17.11|1.amzn2023.0.1|x86_64' ]] || stop PRIVATE_RUNTIME_PROVENANCE
runtime_before=$(sha256sum "$base/R24_FILES.sha256" "$prefix/R27_FILES.sha256"); verified=1
bin="$prefix/usr/bin"; ldpath=''
for d in "$prefix/usr/lib64/pgsql" "$prefix/usr/pgsql-17/lib" "$prefix/usr/lib64" "$prefix/usr/lib"; do
 if [[ -d $d && $(realpath -e "$d") == "$prefix/"* ]]; then ldpath=${ldpath:+$ldpath:}$d; fi
done
[[ -n $ldpath ]] || stop PRIVATE_LIBRARY_PATH_MISSING
mkdir "$w/pgbin"
for t in postgres initdb pg_ctl psql; do
 [[ -x $bin/$t && $(realpath -e "$bin/$t") == "$prefix/"* ]] || stop PRIVATE_TOOL_PATH
 v=$(runuser -u civilization -- env -i HOME="$home" PATH="$PATH" LD_LIBRARY_PATH="$ldpath" "$bin/$t" --version) || stop PRIVATE_TOOL_VERSION
 [[ $v =~ ^${t}[[:space:]]+\(PostgreSQL\)[[:space:]]+17\.11([[:space:]].*)?$ ]] || stop PRIVATE_TOOL_VERSION_DRIFT
 printf '#!/bin/bash\nexport LD_LIBRARY_PATH=%q\nexec %q "$@"\n' "$ldpath" "$bin/$t" > "$w/pgbin/$t"
 chmod 500 "$w/pgbin/$t"
done
echo PRIVATE_RUNTIME=PASS
base64 -d > "$w/payload.tgz" <<'REMOTE_PAYLOAD'
REMOTE
 base64 "$work/payload.tgz" >> "$work/remote.sh"
 printf '\nREMOTE_PAYLOAD\nprintf "%%s  %%s\\n" "%s" "$w/payload.tgz" | sha256sum -c --status\n' "$payload_hash" >> "$work/remote.sh"
 cat >> "$work/remote.sh" <<'REMOTE'
tar --no-same-owner --no-same-permissions -xzf "$w/payload.tgz" -C "$w"
(cd "$w"; sha256sum --quiet -c MANIFEST.sha256)
rm "$w/payload.tgz"
chown -R "$uid:$gid" "$w"
snapshot_services
baseline_ready=1
# Preserve original active states as root-owned evidence before any stop.
for u in "${units[@]}"; do printf '%s|%s|%s\n' "$u" "${initial_state[$u]}" "${initial_group[$u]}"; done > "$parent/service-baseline.tsv"
ensure_memory 393216
printf 'DEV_PAUSE_COUNT=%s\n' "${#stopped[@]}"
echo REMOTE_MEMORY_GATE=PASS
timeout --signal=TERM --kill-after=40 240 runuser -u civilization -- env -i HOME="$w" TMPDIR="$w" USER=civilization LOGNAME=civilization PATH=/usr/local/bin:/usr/bin:/bin LC_ALL=C bash "$w/remote-user.sh" "$w"
REMOTE
 sed -i "s/__R37E_DEV_PAUSE_PERMISSION__/$allow_pause/" "$work/remote.sh"
 bash -n "$work/remote.sh" || hold REMOTE_SHELL_SYNTAX
 node -e 'const fs=require("fs");const [f,target]=process.argv.slice(1);const script=fs.readFileSync(f,"utf8");if(Buffer.byteLength(script)>44000)process.exit(2);console.log(JSON.stringify({DocumentName:"AWS-RunShellScript",InstanceIds:[target],Parameters:{commands:["bash <<\u0027R37E_REMOTE_SCRIPT\u0027\n"+script+"\nR37E_REMOTE_SCRIPT"],executionTimeout:["1200"]},TimeoutSeconds:1260,Comment:"R37E isolated PG17 HTTP claim R3"}))' "$work/remote.sh" "$target" > "$work/request.json" || hold REQUEST_SIZE
 printf '%s\n' "$target" > "$state/target"
 printf '%s\n' "$payload_hash" > "$state/pending"
 # Record pending before send. An unknown send is not automatically repeated.
 if ! aw ssm send-command --cli-input-json "file://$work/request.json" --query Command.CommandId --output text > "$work/receipt" 2>"$work/aws.err"; then aws_error SEND; hold UNKNOWN_SUBMISSION_NO_RESEND; fi
 cid=$(cat "$work/receipt"); [[ $cid =~ ^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$ ]] || hold UNKNOWN_COMMAND_ID
 printf '%s\n' "$cid" > "$state/receipt"
else
 [[ -f "$state/pending" && -f "$state/receipt" && -f "$state/target" && $(cat "$state/pending") == "$payload_hash" ]] || hold NO_RESUMABLE_RECEIPT_NO_RESEND
 cid=$(cat "$state/receipt"); target=$(cat "$state/target")
 [[ $cid =~ ^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$ && $target == "$fixed_target" ]] || hold INVALID_RECEIPT
fi
mark "SSM_COMMAND_ID=$cid"
status=Pending
for ((i=0;i<275;i++)); do
 if aw ssm get-command-invocation --command-id "$cid" --instance-id "$target" --output json > "$work/invocation.json" 2>"$work/aws.err"; then
  status=$(node -e 'const r=require(process.argv[1]);if(r.CommandId!==process.argv[2]||r.InstanceId!==process.argv[3]||r.DocumentName!=="AWS-RunShellScript")process.exit(2);console.log(r.Status)' "$work/invocation.json" "$cid" "$target") || hold SSM_RESPONSE_IDENTITY_INVALID
  case "$status" in Success|Failed|Cancelled|TimedOut) break;; Pending|InProgress|Delayed|Cancelling) ;; *) hold UNKNOWN_STATUS_USE_RESUME;; esac
 else
  aws_error POLL
  if grep -Eiq 'AccessDenied|not authorized|UnauthorizedOperation|ExpiredToken|InvalidClientTokenId' "$work/aws.err"; then hold SSM_POLL_AUTH_USE_RESUME; fi
 fi
 [[ $i != 0 && $((i%10)) != 0 ]] || mark "SSM_STATUS=$status"
 sleep 5
done
case "$status" in Success|Failed|Cancelled|TimedOut) ;; *) hold RUN_NOT_TERMINAL_USE_RESUME;; esac
node -e 'const x=require(process.argv[1]); console.log("SSM_STATUS="+x.Status);console.log("SSM_RESPONSE_CODE="+x.ResponseCode);process.stdout.write(x.StandardOutputContent||"");if(x.StandardErrorContent)console.log("STDERR_PRESENT=YES")' "$work/invocation.json" >> "$report"
mark "SSM_FINAL_STATUS=$status"
[[ $status == Success ]] || hold REMOTE_FAILED_NO_RESEND
node -e 'if(require(process.argv[1]).ResponseCode!==0)process.exit(2)' "$work/invocation.json" || hold REMOTE_RESPONSE_CODE
for marker in INSTALL_GATE_AND_ROLLBACK COMMITTED_AND_GLOBAL_DUPLICATE EXACT_ROW FOUR_PROCESS_COLLISION ROLLBACK_REACQUIRE ACL_RLS_IMMUTABLE EXPIRY_BOUNDS EXPIRY_DURING_CONFLICT REAL_COMMIT_CLIENT_ACK_WITHHELD BEFORE_COMMIT_CLIENT_FAILURE WRONG_TLS_CA PG17_PHASE_ONE RESTART_EXACT_ROWS_AND_DUPLICATE ISOLATED_CLUSTER_STOP AWS_INSTANCE_IDENTITY PRIVATE_RUNTIME PRIVATE_RUNTIME_UNCHANGED EXISTING_NODE_PG DEV_SERVICE_BASELINE REMOTE_MEMORY_GATE R23_DEV_SERVICES_RESTORED REMOTE_CLEANUP; do grep -Fxq "$marker=PASS" "$report" || hold "MISSING_$marker"; done
grep -Fxq 'PG17_HTTP_CLAIM=PASS_ISOLATED' "$report" || hold PG17_RESULT_MISSING
printf '%s\n' "$cid" > "$state/completed"
rm -- "$state/pending"
mark PG17_HTTP_CLAIM=PASS_ISOLATED
mark REAL_SESSION_WIRING=PENDING
mark AWS_UI=NOT_RUN
mark PRODUCTION_DB_MUTATION=NONE
mark GIT_WRITE=NONE
