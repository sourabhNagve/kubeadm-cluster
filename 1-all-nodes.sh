  #!/usr/bin/env bash
  # Node preparation is performed automatically at first boot by node-userdata.sh.
  # Connect with SSM Session Manager and check:
  #   sudo cat /var/lib/k8s-bootstrap/status
  # Continue only when the status starts with "complete".
  set -euo pipefail

  if [[ ! -r /var/lib/k8s-bootstrap/status ]]; then
    echo "Bootstrap status is not available yet. Check cloud-init and /var/log/node-userdata.log." >&2
    exit 1
  fi

  cat /var/lib/k8s-bootstrap/status
  grep -q '^complete' /var/lib/k8s-bootstrap/status || {
    echo "Node bootstrap has not completed successfully. Check /var/log/node-userdata.log." >&2
    exit 1
  }

  kubeadm version -o short
