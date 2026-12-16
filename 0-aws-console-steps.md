# Optional: Build the AWS infrastructure manually in the console

Do these in one region. This guide uses **US East (N. Virginia), us-east-1**. Check the region selector at the top right of the console before you start, and keep the same region for everything.

Use the names in this guide exactly, so the security group rules and the kubeadm scripts match.

> Use this only as an alternative to the Terraform workflow in the README. Do not create both sets of resources, or you will pay for both.

---

## A. VPC (your private network)

1. Search **VPC** > **Your VPCs** > **Create VPC**.
2. Resource to create: **VPC only**.
3. Name: `k8s-lab-vpc`. IPv4 CIDR: `10.20.0.0/16`. Tenancy: Default.
4. **Create VPC**.
5. Select the new VPC > **Actions** > **Edit VPC settings** > tick **Enable DNS hostnames** > **Save**.

## B. Subnets (two sections of the VPC)

1. **VPC** > **Subnets** > **Create subnet**.
2. VPC: `k8s-lab-vpc`. Availability Zone: `us-east-1a`.
3. Subnet 1: name `k8s-lab-public`, IPv4 CIDR `10.20.0.0/24`.
4. **Add new subnet** and fill in Subnet 2: name `k8s-lab-private`, IPv4 CIDR `10.20.10.0/24`, same AZ.
5. **Create subnet**.

## C. Internet gateway (the door to the internet)

1. **VPC** > **Internet gateways** > **Create internet gateway**. Name: `k8s-lab-igw`. **Create**.
2. On the new gateway: **Actions** > **Attach to VPC** > choose `k8s-lab-vpc` > **Attach**.

## D. NAT gateway (lets private machines reach out, but not be reached)

1. **VPC** > **Elastic IP addresses** > **Allocate Elastic IP address** > **Allocate**. (No name needed.)
2. **VPC** > **NAT gateways** > **Create NAT gateway**.
3. Name: `k8s-lab-nat`. Subnet: `k8s-lab-public`. Connectivity type: **Public**.
4. Elastic IP allocation ID: pick the address you just allocated.
5. **Create NAT gateway**. Wait until its status is **Available** (about 2 minutes).

## E. Route tables (the traffic rules for each subnet)

**Public route table**

1. **VPC** > **Route tables** > **Create route table**. Name: `k8s-lab-public-rt`. VPC: `k8s-lab-vpc`. **Create**.
2. Open it > **Routes** tab > **Edit routes** > **Add route**.
   Destination `0.0.0.0/0`, Target **Internet Gateway** > `k8s-lab-igw` > **Save changes**.
3. **Subnet associations** tab > **Edit subnet associations** > tick `k8s-lab-public` > **Save**.

**Private route table**

1. **Create route table**. Name: `k8s-lab-private-rt`. VPC: `k8s-lab-vpc`. **Create**.
2. **Routes** > **Edit routes** > **Add route**.
   Destination `0.0.0.0/0`, Target **NAT Gateway** > `k8s-lab-nat` > **Save changes**.
3. **Subnet associations** > **Edit** > tick `k8s-lab-private` > **Save**.

## F. IAM role (lets you open a session on each machine without SSH)

1. Search **IAM** > **Roles** > **Create role**.
2. Trusted entity type: **AWS service**. Use case: **EC2**. **Next**.
3. Search for `AmazonSSMManagedInstanceCore`, tick it. **Next**.
4. Role name: `k8s-lab-node-role`. **Create role**.

(Creating a role for EC2 also creates an instance profile with the same name. You'll select it when launching machines.)

## G. Security groups (firewall rules)

Create two groups. In **EC2** > **Security groups** > **Create security group**:

1. Name `k8s-lab-cp`, description `control plane`, VPC `k8s-lab-vpc`. Leave the default outbound rule. **Create**.
2. Name `k8s-lab-worker`, description `workers`, VPC `k8s-lab-vpc`. **Create**.

Then add the inbound rules. Open each group > **Inbound rules** > **Edit inbound rules** > **Add rule**. For **Source**, choose **Custom** and type the group name (for example `k8s-lab-worker`) in the box, then pick it from the list.

**Inbound rules for `k8s-lab-cp`**

| Type | Protocol | Port | Source |
|---|---|---|---|
| Custom TCP | TCP | 6443 | `k8s-lab-worker` |
| Custom TCP | TCP | 6443 | `k8s-lab-cp` |
| Custom TCP | TCP | 2379-2380 | `k8s-lab-cp` |
| Custom TCP | TCP | 10250 | `k8s-lab-cp` |
| Custom TCP | TCP | 10250 | `k8s-lab-worker` |
| Custom UDP | UDP | 4789 | `k8s-lab-cp` |
| Custom UDP | UDP | 4789 | `k8s-lab-worker` |
| Custom TCP | TCP | 5473 | `k8s-lab-cp` |
| Custom TCP | TCP | 5473 | `k8s-lab-worker` |

**Inbound rules for `k8s-lab-worker`**

| Type | Protocol | Port | Source |
|---|---|---|---|
| Custom TCP | TCP | 10250 | `k8s-lab-cp` |
| Custom TCP | TCP | 10250 | `k8s-lab-worker` |
| Custom UDP | UDP | 4789 | `k8s-lab-cp` |
| Custom UDP | UDP | 4789 | `k8s-lab-worker` |
| Custom TCP | TCP | 5473 | `k8s-lab-cp` |
| Custom TCP | TCP | 5473 | `k8s-lab-worker` |
| Custom TCP | TCP | 30000-32767 | Custom `10.20.0.0/16` |

Do not add SSH (port 22). You don't need it.

## H. Launch the three machines

**EC2** > **Instances** > **Launch instances**. Repeat three times.

**Machine 1: control plane**

| Setting | Value |
|---|---|
| Name | `k8s-lab-cp` |
| Application and OS image | **Ubuntu Server 24.04 LTS**, 64-bit (x86) |
| Instance type | `t3.medium` |
| Key pair (login) | **Proceed without a key pair** |
| Network settings > VPC | `k8s-lab-vpc` |
| Subnet | `k8s-lab-private` |
| Auto-assign public IP | **Disable** |
| Advanced network configuration > Primary IP | `10.20.10.10` |
| Firewall (security groups) | Select existing > `k8s-lab-cp` |
| Storage | 30 GiB, gp3, **Encrypted** (on by default) |
| Advanced details > IAM instance profile | `k8s-lab-node-role` |
| Advanced details > Metadata version | **V2 only (token required)** |
| Advanced details > Metadata response hop limit | `1` |
| Advanced details > User data | paste the contents of `node-userdata.sh` |

**Machines 2 and 3: workers** (`k8s-lab-worker1` and `k8s-lab-worker2`)

Same as above, with these changes:

| Setting | Value |
|---|---|
| Name | `k8s-lab-worker1` (then `k8s-lab-worker2`) |
| Firewall (security groups) | Select existing > `k8s-lab-worker` |
| Advanced network configuration > Primary IP | leave as **Auto-assigned** |

Launch all three.

## I. Check that the machines can be reached

1. Wait 3 to 5 minutes. Then open **Systems Manager** > **Fleet Manager**. All three machines should show **Online**.
2. To open a terminal on a machine: **EC2** > select the machine > **Connect** > **Session Manager** tab > **Connect**.
3. In the terminal, type `sudo -i` to become root.

Wait for the user-data bootstrap to finish. In an SSM session on each node, check that `sudo cat /var/lib/k8s-bootstrap/status` starts with `complete`; if it failed, inspect `/var/log/node-userdata.log`. Then follow the cluster initialization steps in the README using **SSM Session Manager only**: run `kubeadm init` on the control plane, configure kubectl and install Calico, then run the printed `kubeadm join ...` command as root on both workers. If the join command expires, create a fresh one on the control plane using `kubeadm token create --print-join-command`, and run it on both workers. No SSH login is required.

---

## Cleaning up (to stop the charges)

Do these in this order, because each one depends on the one before:

1. **EC2** > **Instances**: select all three > **Instance state** > **Terminate**. Wait until they are gone.
2. **VPC** > **NAT gateways**: delete `k8s-lab-nat`. Wait until it is **Deleted**.
3. **VPC** > **Elastic IP addresses**: release the address.
4. **VPC** > **Security groups**: delete `k8s-lab-cp` and `k8s-lab-worker`. Remove their inbound rules first if the delete fails.
5. **VPC** > **Internet gateways**: detach from the VPC, then delete `k8s-lab-igw`.
6. **VPC** > **Subnets**, **Route tables**: delete the two subnets and the two custom route tables.
7. **VPC** > **Your VPCs**: delete `k8s-lab-vpc`.
8. **IAM** > **Roles**: delete `k8s-lab-node-role`. Its instance profile is removed with it.

The biggest ongoing cost is the NAT gateway and the Elastic IP, so delete those first if you need to stop spending quickly.
