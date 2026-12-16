#!/usr/bin/env bash
# EC2 cloud-init user data: prepare an Ubuntu node for kubeadm.
set -Eeuo pipefail

LOG_FILE=/var/log/node-userdata.log
STATUS_DIR=/var/lib/k8s-bootstrap
STATUS_FILE="$STATUS_DIR/status"
mkdir -p "$STATUS_DIR"
exec > >(tee -a "$LOG_FILE") 2>&1

on_error() {
  local exit_code=$?
  printf 'failed (exit %s) at %s\n' "$exit_code" "$(date --iso-8601=seconds)" > "$STATUS_FILE"
}
trap on_error ERR

K8S_VERSION=v1.36

echo "Starting Kubernetes node bootstrap at $(date --iso-8601=seconds)"

# Disable swap now and persist that setting across reboots.
swapoff -a
sed -i '/[[:space:]]swap[[:space:]]/ s/^[^#]/#&/' /etc/fstab

# Configure kernel modules and networking required by Kubernetes.
cat > /etc/modules-load.d/k8s.conf <<'EOF'
overlay
br_netfilter
EOF
modprobe overlay
modprobe br_netfilter
cat > /etc/sysctl.d/k8s.conf <<'EOF'
net.bridge.bridge-nf-call-iptables=1
net.bridge.bridge-nf-call-ip6tables=1
net.ipv4.ip_forward=1
EOF
sysctl --system

# Install and configure containerd with the systemd cgroup driver.
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates containerd curl gpg
install -d -m 0755 /etc/containerd
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl enable --now containerd
systemctl restart containerd

# Install kubelet, kubeadm, and kubectl from the Kubernetes v1.36 package repo.
install -d -m 0755 /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
chmod 0644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/ /" \
  > /etc/apt/sources.list.d/kubernetes.list
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl
systemctl enable --now kubelet

printf 'complete at %s\n' "$(date --iso-8601=seconds)" > "$STATUS_FILE"
trap - ERR
echo "Node bootstrap completed successfully."

