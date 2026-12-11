# Manual kubeadm cluster on EC2 (simple)

Do the AWS part first in the console: see `0-aws-console-steps.md`.

Open a terminal on a machine: EC2 > select the machine > Connect > Session Manager > Connect. Then run `sudo -i`.

## Order

1. **All three machines:** paste and run `1-all-nodes.sh`.
2. **Control plane only:** paste and run `2-control-plane.sh`. When `kubeadm init` finishes, it prints commands to configure `kubectl` and a `kubeadm join ...` command for workers. In the root terminal opened with `sudo -i`, run the kubeconfig commands below.
3. **Control plane only:** install the Calico CNI using the commands in **Install the pod network (Calico)** below. Do this before joining the workers.
4. **Each worker (worker1, then worker2):** open a terminal on that worker, run `sudo -i`, paste the full `kubeadm join ...` command printed by `kubeadm init`, and press Enter. Include its token and certificate-hash options. Run it once on each worker. Do not run `kubeadm init` on a worker.
5. **Control plane:** check the nodes with `kubectl get nodes`. Wait until all three show `Ready`.

### Configure kubectl on the control plane

Run these commands on the **control plane** after `kubeadm init`. The guide uses `sudo -i`, so `$HOME` is `/root` and this configures `kubectl` for the root account:

```bash
mkdir -p $HOME/.kube
cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
chown $(id -u):$(id -g) $HOME/.kube/config
```

These are the same kubeconfig setup commands printed by `kubeadm init` (the printed version may include `sudo` before `cp` and `chown`). Run them before using `kubectl` on the control plane. Do not run them on workers.

### Install the pod network (Calico)

`kubeadm init` does not install a CNI plugin. Run these commands on the **control plane** as root after configuring `kubectl`. The Calico version and CRD manifest below follow the Calico installation guidance for Kubernetes 1.36; the Calico IP pool is set to match this cluster's `--pod-network-cidr=10.244.0.0/16`.

```bash
# 1. Install Calico CRDs and the Tigera Operator
kubectl apply --server-side -f https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests/v3_projectcalico_org.yaml
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests/tigera-operator.yaml

# 2. Download custom resources and set the pod CIDR to match kubeadm (10.244.0.0/16)
curl -fsSLO https://raw.githubusercontent.com/projectcalico/calico/v3.33.1/manifests/custom-resources.yaml
sed -i 's#cidr: 192\.168\.0\.0/16#cidr: 10.244.0.0/16#' custom-resources.yaml

# 3. Confirm the CIDR changed before applying
grep -n "cidr:" custom-resources.yaml

# 4. Apply the Calico installation
kubectl apply -f custom-resources.yaml
```

Wait for Calico to start before joining the workers. You can watch its pods with `kubectl get pods -n calico-system -w` (press Ctrl+C to stop watching). The workers may join while Calico is still starting, but nodes remain `NotReady` until networking is ready.

### If you didn't copy the worker join command

The join command printed by `kubeadm init` is the normal command to use. If you lose it or its token expires, run this on the **control plane** as root to generate a fresh command:

```bash
kubeadm token create --print-join-command
```

Copy the full command it prints and run it as root on **each worker**. This is the alternative to reusing the original command; do not run the token-generation command on a worker. If the cluster was reset or reinitialized, generate a fresh command for the new cluster.

## If a step fails

Read the message, fix the cause, and run the same step again. If `kubeadm init` fails, reset first with `kubeadm reset -f`, then run it again.

## Notes

- Calico is installed above with VXLAN; the console guide includes its worker-to-worker UDP 4789 firewall rule.
- `kubectl logs` may not work in this simple setup. Everything else does.
