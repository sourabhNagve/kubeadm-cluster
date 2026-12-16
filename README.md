# kubeadm cluster on AWS EC2

Terraform manages the AWS infrastructure. For a manual console-based alternative, see [0-aws-console-steps.md](0-aws-console-steps.md).

## Screenshots

The cluster verification below shows the control plane and both workers in `Ready` state. The AWS EC2 view shows the lab instances and their status checks.

### Working Kubernetes cluster

![kubectl get nodes showing the control plane and two workers Ready](screenshots/cluster-status.svg)

### AWS EC2 instances

![AWS EC2 console showing the lab instances, including three running instances](screenshots/aws-instances.svg)

## Provision the infrastructure

Requirements: Terraform 1.5+ and AWS credentials with permissions to create VPC, EC2, IAM, and Systems Manager resources.
From the repository root, run:

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Review the plan before confirming `apply`. It creates one control plane and two workers in a private subnet, with a NAT gateway for outbound access. All instances use Ubuntu 24.04, encrypted 10 GiB gp3 volumes, and SSM Session Manager; no SSH key or public instance IP is created. The EC2 user data in `node-userdata.sh` automatically disables swap, configures containerd and kernel networking, and installs kubelet, kubeadm, and kubectl on every node. Changing that script replaces the instances when you apply the Terraform plan. The NAT gateway and its Elastic IP incur ongoing AWS charges while provisioned.

After apply, open **Systems Manager** > **Fleet Manager** in the configured region. Wait until all three nodes show **Online**, then select a node and choose **Node actions** > **Connect**. To remove the lab and its resources, run `terraform destroy` from the `terraform` directory and confirm the plan. Terraform state is local by default; keep it private and do not commit it.

## Initialize the Kubernetes cluster

Use **Systems Manager Session Manager only** to access nodes: EC2 > select the instance > Connect > Session Manager > Connect. No SSH access is configured or needed. Wait for all nodes to show **Online** in Systems Manager, then verify the bootstrap on each node from its SSM session:

```bash
sudo cat /var/lib/k8s-bootstrap/status
```

Continue when the output starts with `complete`. Bootstrap output is logged to `/var/log/node-userdata.log` if troubleshooting is needed.

## Order

1. **Control plane:** open an SSM session and run `sudo -i`, then run `kubeadm init --pod-network-cidr=10.244.0.0/16`. Do not run `kubeadm init` on workers.
2. **Control plane:** configure `kubectl` using the commands below, then install Calico using the commands in **Install the pod network (Calico)**.
3. **Each worker (worker1, then worker2):** open an SSM session, run `sudo -i`, and run the complete `kubeadm join ...` command printed by `kubeadm init`. Include its token and certificate-hash options. Run it once on each worker.
4. **Control plane:** check the nodes with `kubectl get nodes`. Wait until all three show `Ready`.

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
