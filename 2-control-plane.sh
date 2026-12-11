# Run only on the control plane. After init, configure kubectl and install Calico
# as documented in README.md. Copy the full `kubeadm join` command printed in its
# output and run it as root on each worker.
# If that command is lost or expires, regenerate one on this node with:
#   sudo kubeadm token create --print-join-command
sudo kubeadm init --pod-network-cidr=10.244.0.0/16