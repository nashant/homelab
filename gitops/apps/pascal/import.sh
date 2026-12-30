#!/usr/bin/env bash
# Replace the cluster's Pascal data with a snapshot of a local Pascal data directory.
# The local editor can stay open: SQLite's online backup gives a consistent copy. Anything saved
# locally afterwards is not in it, so for the final cutover stop the local editor and MCP first.
# The data it replaces stays on the volume in /data/previous-<timestamp>.
#   KUBE_CONTEXT=home ./import.sh [~/.pascal/data]
set -euo pipefail
src=${1:-$HOME/.pascal/data}
k() { kubectl --context "${KUBE_CONTEXT:?set KUBE_CONTEXT}" -n pascal "$@"; }
image=$(k get deploy pascal -o jsonpath='{.spec.template.spec.containers[?(@.name=="mcp")].image}')

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cleanup() {
  rm -rf "$tmp"
  k delete pod pascal-import --ignore-not-found --interactive=false >/dev/null
  k scale deploy/pascal --replicas=1
}

# The database first: it can only refer to artifacts that were already written.
python3 - "$src" "$tmp" <<'PY'
import hashlib, os, shutil, sqlite3, sys
src, dst = sys.argv[1:]
s = sqlite3.connect(f"file:{src}/pascal.db?mode=ro", uri=True)
d = sqlite3.connect(f"{dst}/pascal.db")
s.backup(d)
d.execute("pragma journal_mode=delete")
assert d.execute("pragma integrity_check").fetchone() == ("ok",), "snapshot is corrupt"
for sub in ("pascal.db.artifacts", "thumbnails"):
    if os.path.isdir(f"{src}/{sub}"):
        shutil.copytree(f"{src}/{sub}", f"{dst}/{sub}")
arts = f"{dst}/pascal.db.artifacts"
for f in os.listdir(arts) if os.path.isdir(arts) else ():
    assert hashlib.sha256(open(f"{arts}/{f}", "rb").read()).hexdigest() == f, f"bad artifact {f}"
for row in d.execute("select s.id, s.name, s.version, count(r.version) from scenes s"
                     " left join scene_revisions r on r.scene_id = s.id group by s.id"):
    print("snapshot:", *row, "revisions")
PY
(cd "$tmp" && find . -type f -exec sha256sum {} + > "$tmp.sums" && mv "$tmp.sums" SHA256SUMS)

# After the cutover the cluster copy is the real one, so do not put an older laptop copy over it.
newest='try { const {DatabaseSync} = require("node:sqlite")
  console.log(new DatabaseSync("/data/pascal.db").prepare("select max(updated_at) m from scenes").get().m ?? "")
} catch {}'
cluster=$(k exec deploy/pascal -c mcp -- node --no-warnings -e "$newest")
snapshot=$(python3 -c 'import sqlite3, sys; print(sqlite3.connect(sys.argv[1]).execute("select max(updated_at) from scenes").fetchone()[0] or "")' "$tmp/pascal.db")
if [[ "$cluster" > "$snapshot" && -z "${FORCE:-}" ]]; then
  echo "cluster data is newer ($cluster) than the snapshot ($snapshot); set FORCE=1 to replace it" >&2
  exit 1
fi

trap cleanup EXIT
k scale deploy/pascal --replicas=0
k wait --for=delete pod -l app.kubernetes.io/instance=pascal --timeout=120s
k apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: pascal-import
spec:
  restartPolicy: Never
  terminationGracePeriodSeconds: 1
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    runAsGroup: 1000
    fsGroup: 1000
    seccompProfile: {type: RuntimeDefault}
  containers:
  - name: import
    image: $image
    command: [sleep, "3600"]
    securityContext:
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
    volumeMounts:
    - {name: data, mountPath: /data}
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: pascal-data}
YAML
k wait --for=condition=Ready pod/pascal-import --timeout=180s
# Unpack and verify beside the live files, then swap.
# shellcheck disable=SC2016
tar -C "$tmp" -cf - . | k exec -i pascal-import -- sh -euc '
  rm -rf /data/incoming; mkdir /data/incoming; cd /data/incoming
  tar -xf -; sha256sum -c SHA256SUMS >/dev/null; rm SHA256SUMS
  old=/data/previous-$(date +%Y%m%d%H%M%S); mkdir "$old"
  for f in pascal.db pascal.db-wal pascal.db-shm pascal.db.artifacts thumbnails; do
    [ ! -e "/data/$f" ] || mv "/data/$f" "$old/"
  done
  mv /data/incoming/* /data/; rmdir /data/incoming
  echo "imported, checksums match; previous data in $old"'
