#!/usr/bin/env bash
# Reproduce characterization in an isolated Linux root test environment only.
# Does not execute either distribution script, connect to AWS, or use PostgreSQL.
set -Eeuo pipefail
umask 077
export LC_ALL=C
[[ $# == 2 && $(id -u) == 0 ]] || { echo 'HOLD=NEED_ISOLATED_LINUX_ROOT_AND_TWO_ORIGINAL_SCRIPTS'; exit 2; }
base=$(cd -- "$(dirname -- "$0")" && pwd)
r1=$(realpath -- "$1"); r3=$(realpath -- "$2")
for t in node setpriv getent tar base64 sha256sum sed; do command -v "$t" >/dev/null; done
pin(){ printf '%s  %s\n' "$1" "$2" | sha256sum --quiet -c -; }
pin 54cb97f63f69e7a1774fdb4791187ca356244145df5587358ace9f32f782cc5d "$r1"
pin d0a6d98c5e07d1b36ac206840ed8c66c240a0689891b0e80bd4a5d5e7a50244a "$r3"
if [[ -f "$base/MANIFEST.sha256" ]]; then (cd "$base"; sha256sum --quiet -c MANIFEST.sha256); fi
w=$(mktemp -d /tmp/r37d-boundary-source.XXXXXXXX)
trap 'rm -rf -- "$w"' EXIT
sed -n '20,/^R37D_PAYLOAD$/p' "$r1" | sed '$d' | base64 -d > "$w/r1.tgz"
pin f37119c4fe3b448420e9f44f305d7ac286747623b5ae59c3f7ce9e54f175b793 "$w/r1.tgz"
tar -xzf "$w/r1.tgz" -C "$w" ./stage
sed -n '/^base64 -d > "\$w\/bundle.tgz"/,/^R3_PAYLOAD$/p' "$r3" | sed '1d;$d' | base64 -d > "$w/r3.tgz"
mkdir "$w/r3"
tar -xzf "$w/r3.tgz" -C "$w/r3"
(cd "$w/r3"; sha256sum --quiet -c MANIFEST.sha256)
pin 7cb8c4ef553115b3ac67434a893bd51b60a3edf1830c2e1afb641a22b9b30b3e "$w/stage/MANIFEST.sha256"
(cd "$w/stage"; sha256sum --quiet -c MANIFEST.sha256)
p="$w/stage/growth-applied-delivery-package-d-service-transport-v1"
pin 12d0522e9dfa036787aee7c17546988fcc289162bbdc7461709b4eaccda5deb6 "$p/coordinator.mjs"
pin 2dabaa4014fc29d6a08ca1627b3194d92f32b7b812da868b70ccd59dedd25408 "$w/r3/pkg/role-ipc.mjs"
cp "$w/r3/pkg/role-ipc.mjs" "$p/role-ipc.mjs"
cp "$base/role-fault-fixture.mjs" "$base/fault-boundary.test.mjs" "$p/"
# Test fixture files only: the R3 derivation is hash-pinned in the bundle.
node "$w/r3/pkg/derive-test.cjs" "$p"
chmod -R a+rX "$w/stage"
umask 022
node --test --test-concurrency=1 "$p/fault-boundary.test.mjs" "$p/process.test.mjs" "$w/stage/growth-applied-delivery-package-c-destination-fence-v1/fence.test.mjs"
