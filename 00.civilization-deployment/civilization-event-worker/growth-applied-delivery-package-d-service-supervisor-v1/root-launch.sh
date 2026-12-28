# Sourced only by the approved root AWS wrapper. The root release is built from a pinned module closure.
broot=''; broker_pid=''; broker_log=''; broker_closed=0
cleanup_supervisor(){
 local rc=0 i
 [[ -n $broot ]] || return 0
 [[ $broot == /var/tmp/r37d-broker.* && -d $broot && ! -L $broot && $(realpath -e "$broot") == "$broot" && $(stat -c '%u' "$broot") == 0 ]] || return 1
 if [[ -n $broker_pid ]]; then
  if kill -0 "$broker_pid" 2>/dev/null; then kill -TERM "$broker_pid" 2>/dev/null || true; fi
  for ((i=0;i<80;i++)); do kill -0 "$broker_pid" 2>/dev/null || break; sleep 1; done
  if kill -0 "$broker_pid" 2>/dev/null; then echo R37D_SUPERVISOR_BROKER_STOP=HOLD; return 1; fi
  wait "$broker_pid" || rc=$?
  if [[ -f $broker_log ]]; then grep -E '^R37D_SUPERVISOR_(BROKER_(READY|CLOSED|HOLD)|REASON=)' "$broker_log" || true; fi
  if ((rc==0)) && grep -Fxq R37D_SUPERVISOR_BROKER_CLOSED "$broker_log"; then broker_closed=1; fi
  broker_pid=''
 fi
 # A stale supervisor lock, or any of its reserved UIDs still active, must not be cleared by this wrapper.
 [[ ! -e /run/lock/r37d-service-supervisor-v1 && ! -L /run/lock/r37d-service-supervisor-v1 ]] || return 1
 if ! node -e 'const fs=require("fs");for(const n of fs.readdirSync("/proc")){if(!/^\d+$/.test(n))continue;let s;try{s=fs.readFileSync("/proc/"+n+"/status","utf8")}catch(e){if(["ENOENT","ESRCH"].includes(e.code))continue;throw e}const a=s.match(/^(Uid|Gid|Groups):[^\n]*/gm);if(!a||a.length!==3||a.some(r=>r.split(/\s+/).slice(1).some(x=>Number(x)>=31301&&Number(x)<=31309)))process.exit(1)}'; then return 1; fi
 rm -rf --one-file-system -- "$broot" && [[ ! -e $broot ]] || return 1
 broot=''; echo R37D_SUPERVISOR_HOST_CLEANUP=PASS
}
start_supervisor(){
 [[ $(id -u) == 0 && -x /usr/bin/setpriv ]] || stop R37D_SUPERVISOR_ROOT_REQUIRED
 /usr/bin/setpriv --help | grep -F -- '--pdeathsig' >/dev/null || stop R37D_SUPERVISOR_PDEATHSIG_REQUIRED
 [[ ! -e /run/lock/r37d-service-supervisor-v1 && ! -L /run/lock/r37d-service-supervisor-v1 ]] || stop R37D_SUPERVISOR_STALE_LOCK
 local nodebin npmbin d23 psha lsha release pin i
 nodebin=$(realpath -e "$(command -v node)"); npmbin=$(realpath -e "$(command -v npm)")
 [[ -f $nodebin && -x $nodebin && $(stat -c '%u' "$nodebin") == 0 && -f $npmbin && $(stat -c '%u' "$npmbin") == 0 ]] || stop R37D_SUPERVISOR_TOOL_OWNER
 broot=$(mktemp -d /var/tmp/r37d-broker.XXXXXXXX); chmod 755 "$broot"; release="$broot/release"; mkdir -m 755 "$release"; mkdir -m 750 "$broot/control"; chown "0:$gid" "$broot/control"
 @@R37D_ROOT_RELEASE@@
 # Dependency input belongs to the exact source bundle verified before root execution. Never load modules from the civilization worktree.
 d23="$stage/input/repo/00.civilization-deployment/civilization-event-worker/persona-admin-normal-appointment-v1-pg18-compatibility"
 psha=0c262a25c3b1099ca7fe450d7a0e4cc02abd8d16fff1f3a85ba05b14fa5649d5
 lsha=0d758772fcf58acfd4eab3e1af30a2a6f4901f664728e3e0aa3efbfa42ee9f8f
 printf '%s  %s\n' "$psha" "$d23/package.json" "$lsha" "$d23/package-lock.json" | sha256sum --quiet -c - || stop R37D_SUPERVISOR_LOCK_PIN
 cp -- "$d23/package.json" "$d23/package-lock.json" "$release/"
 mkdir -m 700 "$broot/npm-home" "$broot/npm-cache"
 # No host RPM change; no package scripts; isolated cache/home; exact registry lock and integrity.
 (cd "$release"; env -i PATH="$PATH" HOME="$broot/npm-home" LC_ALL=C "$npmbin" ci --cache="$broot/npm-cache" --prefer-offline --registry=https://registry.npmjs.org/ --strict-ssl=true --ignore-scripts --no-bin-links --no-audit --no-fund --no-progress --fetch-retries=1 --fetch-timeout=30000 --loglevel=error) > "$broot/npm.log" 2>&1 || stop R37D_SUPERVISOR_NPM_LOCKED_FAILED
 printf '%s  %s\n' "$psha" "$release/package.json" "$lsha" "$release/package-lock.json" | sha256sum --quiet -c - || stop R37D_SUPERVISOR_LOCK_DRIFT
 [[ -z $(find "$release" -xdev \( -type l -o ! -user root \) -print -quit) ]] || stop R37D_SUPERVISOR_RELEASE_LINK_OR_OWNER
 (cd "$release"; sha256sum --quiet -c CODE.sha256) || stop R37D_SUPERVISOR_CODE_DRIFT
 find "$release" -xdev -type d -exec chmod 755 {} +; find "$release" -xdev -type f -exec chmod 644 {} +
 (cd "$release"; find . -type f ! -name RELEASE.sha256 -printf '%P\0' | sort -z | xargs -0 sha256sum > RELEASE.sha256)
 chmod 644 "$release/RELEASE.sha256"; pin=$(sha256sum "$release/RELEASE.sha256" | awk '{print $1}')
 broker_log="$broot/broker.log"; export R37D_SUPERVISOR_SOCKET="$broot/control/s"
 /usr/bin/setpriv --pdeathsig SIGTERM -- "$nodebin" "$release/growth-applied-delivery-package-d-service-supervisor-v1/fixture-broker.mjs" "$release" "$pin" "$R37D_SUPERVISOR_SOCKET" "$gid" > "$broker_log" 2>&1 & broker_pid=$!
 for ((i=0;i<15;i++)); do [[ -S $R37D_SUPERVISOR_SOCKET ]] && grep -Fxq R37D_SUPERVISOR_BROKER_READY "$broker_log" && break; kill -0 "$broker_pid" 2>/dev/null || stop R37D_SUPERVISOR_BROKER_START; sleep 1; done
 [[ -S $R37D_SUPERVISOR_SOCKET ]] && grep -Fxq R37D_SUPERVISOR_BROKER_READY "$broker_log" || stop R37D_SUPERVISOR_BROKER_NOT_READY
 echo R37D_SUPERVISOR_ROOT_RELEASE=PASS
}
