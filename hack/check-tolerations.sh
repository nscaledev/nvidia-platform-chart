#!/usr/bin/env bash
# Fails when any workload the chart renders does not tolerate every taint. NKS has no schedulable
# control-plane nodes, so a pod that tolerates less stays Pending once the workers are tainted, and
# a Pending hook Job stalls the whole release.
set -euo pipefail

cd "$(dirname "$0")/.."

# Pod-bearing objects, plus the operator CRs whose tolerations become their operand pods'.
offenders='
select(.spec.template.spec.containers or .spec.jobTemplate.spec.template.spec.containers
    or .kind == "Pod" or .kind == "ClusterPolicy" or .kind == "GPUCluster"
    or .kind == "NVIDIADriver" or .kind == "NicClusterPolicy")
| select([(.spec.template.spec.tolerations // .spec.jobTemplate.spec.template.spec.tolerations
          // .spec.tolerations // .spec.daemonsets.tolerations // [])[]
    | select(.operator == "Exists" and (has("key") | not) and (has("effect") | not))] | length == 0)
| .kind + "/" + .metadata.name
'

status=0

check() {
  local name=$1 found
  shift
  found=$(helm template chart "$@" | yq -N "$offenders")
  if [[ -n $found ]]; then
    sed "s|^|$name: |" <<<"$found" >&2
    status=1
  fi
}

check classic --set nvsentinel.enabled=true --set gpu-operator.dcgm.enabled=true
check dra -f chart/values-dra.yaml --set nvsentinel.enabled=true \
  --api-versions resource.k8s.io/v1/DeviceClass

exit "$status"
