#!/usr/bin/env bash
# Run from an SSM Session Manager shell on the control plane after user-data
# bootstrap has completed. Then configure kubectl and install Calico as in README.md.
# Copy the full `kubeadm join` command from the output and run it as root on each
# worker using its own SSM Session Manager shell.
# If the join command is lost or expires, regenerate it here with:
#   kubeadm token create --print-join-command
set -euo pipefail

if ! grep -q '^complete' /var/lib/k8s-bootstrap/status 2>/dev/null; then
	echo "Node bootstrap is not complete. Check /var/log/node-userdata.log." >&2
	exit 1
fi

kubeadm init --pod-network-cidr=10.244.0.0/16