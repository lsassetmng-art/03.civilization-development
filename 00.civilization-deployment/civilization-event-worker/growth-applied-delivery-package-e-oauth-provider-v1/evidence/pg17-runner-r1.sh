#!/usr/bin/env bash
# R37E OAuth session PG17 isolated proof R1; no production access. Optional explicit dev-only pause.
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
state="$state_base/oauth-session-pg17-r1"
prior_r3=33c17601-242e-4f7b-95f1-47ef8e632f7e
work=$(mktemp -d "${TMPDIR:-$HOME}/r37e-pg17.XXXXXXXX")
report="$out/R37E_OAUTH_SESSION_PG17_R1_$(date +%Y%m%d_%H%M%S)_$$.txt"
lock=''
finish(){ rc=$?; trap - EXIT; [[ -z "$lock" ]] || rmdir -- "$lock" 2>/dev/null || :; rm -rf -- "$work"; printf 'EXIT_CODE=%s\nRELEASE_GATE=HOLD\n' "$rc" >> "$report"; printf 'REPORT=%s\nRELEASE_GATE=HOLD\n' "$report"; exit "$rc"; }
trap finish EXIT
trap 'printf "HOLD=FAILED_LINE_%s\n" "$LINENO" | tee -a "$report"' ERR
trap 'exit 130' INT; trap 'exit 143' HUP TERM
mark(){ printf '%s\n' "$*" | tee -a "$report"; }
hold(){ mark "HOLD=$1"; exit 2; }
mark R37E_OAUTH_SESSION_PG17_R1
for cmd in bash node base64 tar sha256sum awk grep mktemp df; do command -v "$cmd" >/dev/null || hold "MISSING_$cmd"; done
[[ $(df -Pk "$work" | awk 'END{print $4}') -ge 20480 ]] || hold DISK
base64 -d > "$work/payload.tgz" <<'R37E_PG17_PAYLOAD'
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
R37E_PG17_PAYLOAD
payload_hash=0dd7240963c3018ee6684069ba54d11ac8aa5b6974903b1b86c473b960ba242e
printf '%s  %s\n' "$payload_hash" "$work/payload.tgz" | sha256sum -c --status || hold PAYLOAD_HASH
mkdir "$work/check"; node -e 'const fs=require("fs"),z=require("zlib");process.stdout.write(z.brotliDecompressSync(fs.readFileSync(process.argv[1]),{maxOutputLength:1048576}))' "$work/payload.tgz" | tar -xf - -C "$work/check"
(cd "$work/check"; sha256sum --quiet -c MANIFEST.sha256; bash -n remote-user.sh; node --check verify.mjs; node verify.mjs) || hold SOURCE_CHECK
mark PAYLOAD_AND_SYNTAX=PASS
(cd "$work/check"; node verify.mjs) | tee -a "$report"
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
shopt -s nullglob; stale=(/var/tmp/r124-r23.* /var/tmp/r37e-claim.* /var/tmp/r37e-prepared.* /var/tmp/r37e-oauth.*); shopt -u nullglob
((${#stale[@]}==0)) || stop PRIOR_REMOTE_STAGE_REVIEW_REQUIRED
[[ $(df -Pk /var/tmp | awk 'END{print $4}') -ge 3145728 ]] || stop REMOTE_DISK_GATE
allow_dev_pause=__R37E_DEV_PAUSE_PERMISSION__
[[ $allow_dev_pause == 0 || $allow_dev_pause == 1 ]] || stop DEV_PAUSE_FLAG_INVALID
initial_mem=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo)
[[ $initial_mem =~ ^[0-9]+$ ]] || stop MEMORY_PARSE
printf 'MEM_AVAILABLE_KIB=%s\nMEM_REQUIRED_KIB=393216\n' "$initial_mem"
if (( initial_mem < 393216 && allow_dev_pause == 0 )); then stop REMOTE_MEMORY_GATE_DEV_PAUSE_NOT_AUTHORIZED; fi
parent=$(mktemp -d /var/tmp/r37e-oauth.XXXXXXXX); chmod 711 "$parent"; w="$parent/fixture"; mkdir -m 700 "$w"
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
 for u in aiworker-os-web.service; do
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
node -e 'const fs=require("fs"),z=require("zlib");process.stdout.write(z.brotliDecompressSync(fs.readFileSync(process.argv[1]),{maxOutputLength:1048576}))' "$w/payload.tgz" | tar --no-same-owner --no-same-permissions -xf - -C "$w"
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
 node -e 'const fs=require("fs");const [f,target]=process.argv.slice(1);const script=fs.readFileSync(f,"utf8");if(Buffer.byteLength(script)>60000)process.exit(2);const body=JSON.stringify({DocumentName:"AWS-RunShellScript",InstanceIds:[target],Parameters:{commands:["bash <<\u0027R37E_REMOTE_SCRIPT\u0027\n"+script+"\nR37E_REMOTE_SCRIPT"],executionTimeout:["1200"]},TimeoutSeconds:1260,Comment:"R37E isolated PG17 OAuth session R1"});if(Buffer.byteLength(body)>62000)process.exit(2);console.log(body)' "$work/remote.sh" "$fixed_target" > "$work/request.json" || hold REQUEST_SIZE
mark REMOTE_REQUEST_SYNTAX_AND_SIZE=PASS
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
 [[ -f "$state_base/prepared-store-r1/completed" && -f "$state_base/prepared-store-r1/receipt" && ! -e "$state_base/prepared-store-r1/pending" && ! -L "$state_base/prepared-store-r1" && ! -L "$state_base/prepared-store-r1/completed" && ! -L "$state_base/prepared-store-r1/receipt" && $(cat "$state_base/prepared-store-r1/completed") == "$prior_r3" && $(cat "$state_base/prepared-store-r1/receipt") == "$prior_r3" ]] || hold PRIOR_STORE_STATE_MISSING_OR_MISMATCH
 aw ssm get-command-invocation --command-id "$prior_r3" --instance-id "$target" --output json > "$work/r3-final.json" 2>"$work/aws.err" || { aws_error R3_FINAL_GET; hold PRIOR_STORE_TERMINAL_UNAVAILABLE; }
 node - "$work/r3-final.json" "$prior_r3" "$target" <<'R3PROOF' || hold PRIOR_STORE_NOT_PROVEN
const fs=require('fs'),assert=require('assert/strict');const [f,id,target]=process.argv.slice(2);const r=JSON.parse(fs.readFileSync(f));assert.equal(r.CommandId,id);assert.equal(r.InstanceId,target);assert.equal(r.DocumentName,'AWS-RunShellScript');assert.equal(r.Status,'Success');assert.equal(r.ResponseCode,0);const lines=(r.StandardOutputContent||'').split(/\r?\n/);for(const m of ['AWS_INSTANCE_IDENTITY=PASS','PG17_PREPARED_STORE=PASS_ISOLATED','ISOLATED_CLUSTER_STOP=PASS','R23_DEV_SERVICES_RESTORED=PASS','PRIVATE_RUNTIME_UNCHANGED=PASS','REMOTE_CLEANUP=PASS'])assert.ok(lines.includes(m),m);
R3PROOF
 mark PRIOR_STORE_TERMINAL_AND_CLEANUP=PASS
 prior_gate=c4bf5bcb-3228-4ab8-9565-ca5ffcb0922d
 [[ -d "$state_base/deployed-auth-gate-r1" && ! -L "$state_base/deployed-auth-gate-r1" && -f "$state_base/deployed-auth-gate-r1/completed" && ! -L "$state_base/deployed-auth-gate-r1/completed" && ! -e "$state_base/deployed-auth-gate-r1/pending" && $(cat "$state_base/deployed-auth-gate-r1/completed") == "$prior_gate" ]] || hold PRIOR_DEPLOYED_GATE_STATE_MISSING
 aw ssm get-command-invocation --command-id "$prior_gate" --instance-id "$target" --output json > "$work/gate-final.json" 2>"$work/aws.err" || { aws_error GATE_FINAL_GET; hold PRIOR_DEPLOYED_GATE_UNAVAILABLE; }
 node - "$work/gate-final.json" "$prior_gate" "$target" <<'GATEPROOF' || hold PRIOR_DEPLOYED_GATE_NOT_PROVEN
const fs=require('fs'),assert=require('assert/strict');const [f,id,target]=process.argv.slice(2);const r=JSON.parse(fs.readFileSync(f));assert.equal(r.CommandId,id);assert.equal(r.InstanceId,target);assert.equal(r.DocumentName,'AWS-RunShellScript');assert.equal(r.Status,'Success');assert.equal(r.ResponseCode,0);const lines=(r.StandardOutputContent||'').split(/\r?\n/);for(const m of ['AWS_INSTANCE_IDENTITY=PASS','SERVICE_PID_AND_STATE_UNCHANGED=PASS','DEPLOYED_STATIC_INSPECTION=COMPLETE','SERVICE_CHANGE=NONE','DB_ACCESS=NONE'])assert.ok(lines.includes(m),m);
GATEPROOF
 mark PRIOR_DEPLOYED_GATE_TERMINAL=PASS
 if ((allow_pause)); then mark DEV_PAUSE_PERMISSION=YES; else mark DEV_PAUSE_PERMISSION=NO; fi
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
for marker in BASELINE_SQL_8 INSTALL_GATE_LEGACY_ROLLBACK APPROVED_MAPPING_AND_ID_PRESERVATION ISSUANCE_ROTATION_REPLAY_ACL EXISTING_HANDOFF_AND_PERSONA_LOCK TWO_PROCESS_PROOF_COLLISION ISSUE_REVOKE_SERIALIZATION REVOCATION_CASCADE_AND_OS_DENIAL DISABLED_ACCOUNT_REVOCATION RESTART_EXACT_ROWS RESTART_SESSION_STATE ISOLATED_CLUSTER_STOP AWS_INSTANCE_IDENTITY PRIVATE_RUNTIME PRIVATE_RUNTIME_UNCHANGED DEV_SERVICE_BASELINE REMOTE_MEMORY_GATE R23_DEV_SERVICES_RESTORED REMOTE_CLEANUP; do grep -Fxq "$marker=PASS" "$report" || hold "MISSING_$marker"; done
grep -Fxq 'PG17_OAUTH_SESSION=PASS_ISOLATED' "$report" || hold PG17_RESULT_MISSING
printf '%s\n' "$cid" > "$state/completed"
rm -- "$state/pending"
mark PG17_OAUTH_SESSION=PASS_ISOLATED
mark OAUTH_PROVIDER_VERIFICATION=PENDING
mark OAUTH_MIGRATION=HOLD
mark AUTH_OWNER_DEPLOYMENT=NOT_AUTHORIZED
mark REAL_SESSION_WIRING=PENDING
mark AWS_UI=NOT_RUN
mark PRODUCTION_DB_MUTATION=NONE
mark GIT_WRITE=NONE
