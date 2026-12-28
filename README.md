# kubeadm cluster on AWS EC2

Terraform creates the AWS infrastructure, and Ansible provisions Kubernetes on the private EC2 nodes over AWS Systems Manager (SSM). This repository's current automation is the supported setup path.

## Architecture

- One Ubuntu 24.04 control-plane node and 1–10 Ubuntu 24.04 worker nodes in a private subnet.
- A NAT gateway provides outbound access for package installation and SSM.
- Nodes have no public IP addresses or SSH access. Ansible connects using SSM; S3 is used for temporary Ansible file transfers.
- Terraform creates the VPC, security groups, IAM roles, SSM transfer bucket, and EC2 instances. Ansible installs containerd and Kubernetes, initializes the control plane, installs Calico, joins workers, and waits for all nodes to become Ready.
- The default cluster uses Kubernetes 1.38 and pod CIDR `192.168.0.0/16`. Calico is configured for VXLAN; the Terraform security groups allow required intra-cluster traffic.

The NAT gateway and its Elastic IP incur ongoing AWS charges while provisioned.

## Prerequisites

- Terraform 1.5 or later.
- AWS CLI and an authenticated AWS profile/credential chain. The caller needs permissions to manage the Terraform resources (VPC, EC2, IAM, SSM, and S3) and to use EC2/SSM and the S3 transfer bucket from the Ansible controller.
- Python 3, pipx, and Ansible installed with pipx. The playbook has been checked with Ansible Core 2.22.1.
- AWS Session Manager plugin installed on the controller.
- Network connectivity from the controller and instances to AWS SSM and S3 endpoints. EC2 instances need the SSM Agent (included with the selected Ubuntu AMI) and outbound internet access.

If Ansible is not installed yet, install it with pipx. Then inject the AWS SDK dependencies into that same pipx environment and install the pinned AWS collection from the repository root:

```bash
pipx install ansible
pipx inject ansible -r ansible/requirements.txt
ansible-galaxy collection install -r ansible/requirements.yml
```

If Ansible is already installed with pipx, skip `pipx install ansible` and run the `pipx inject` and `ansible-galaxy` commands. The Python requirements file contains the boto3/botocore dependencies needed by the AWS inventory and SSM plugins.

The Ansible controller's AWS identity must be able to discover instances (`ec2:DescribeInstances`), start/use SSM sessions (`ssm:StartSession`, `ssm:ResumeSession`, `ssm:TerminateSession`, `ssmmessages:CreateControlChannel`, `ssmmessages:CreateDataChannel`, `ssmmessages:OpenControlChannel`, and `ssmmessages:OpenDataChannel`), and access the transfer bucket (`s3:GetBucketLocation`, `s3:ListBucket`, `s3:GetObject`, `s3:PutObject`, and `s3:DeleteObject`). Follow least privilege and scope permissions to the lab resources where possible. Terraform creates an EC2 instance role for SSM management and grants it scoped access to the transfer bucket; the controller also needs its own S3 permissions because it manages the Ansible transfer.

## 1. Create the infrastructure

From the repository root:

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Review the plan before confirming `apply`. By default it creates one control plane, two workers, private networking, and an SSM transfer bucket. Customize Terraform variables as needed; `worker_count` supports 1–10 workers. Do not commit local `*.tfvars` files or Terraform state.

## 2. Configure Ansible's AWS context

After Terraform succeeds, from the `ansible` directory export values directly from Terraform outputs. Set `AWS_PROFILE` if using a named AWS profile:

```bash
cd ../ansible
export AWS_PROFILE=your-aws-profile # optional; omit when using the default credential chain
export AWS_REGION="$(terraform -chdir=../terraform output -raw aws_region)"
export KUBEADM_PROJECT_TAG="$(terraform -chdir=../terraform output -raw project_tag)"
export ANSIBLE_AWS_SSM_BUCKET_NAME="$(terraform -chdir=../terraform output -raw ssm_bucket_name)"
```

The inventory selects only **running** EC2 instances with the Terraform `Project` tag, then groups nodes using the `Role` tag (`control_plane` and `worker`). Keep these shell variables set when running inventory or playbook commands. AWS credentials are read through the normal AWS SDK credential chain; do not put access keys in inventory or playbooks.

Check what Ansible will target before making changes:

```bash
ansible-inventory -i aws_ec2.yml --graph
ansible-inventory -i aws_ec2.yml --list
```

Confirm exactly one host appears under `control_plane` and the expected workers under `worker`. If the inventory is empty, check that Terraform has completed, the AWS profile and region are correct, and the `Project` and `Role` tags are present.

## 3. Provision Kubernetes

```bash
ansible-playbook -i aws_ec2.yml cluster.yml --syntax-check
ansible-playbook -i aws_ec2.yml cluster.yml
```

The playbook disables swap, configures kernel networking and containerd, installs kubelet/kubeadm/kubectl, initializes the control plane, applies Calico, joins the workers, and waits for every node to be Ready. To inspect the result, open an SSM session to the control-plane node and run:

```bash
sudo kubectl --kubeconfig=/etc/kubernetes/admin.conf get nodes -o wide
```

The Ansible playbook is designed to be rerun: completed control-plane initialization and worker joins are guarded against being repeated. If a partially initialized cluster needs a reset, perform that deliberately on the affected nodes before rerunning; resetting a cluster is destructive. Do not run the playbook against unrelated EC2 instances.

## Troubleshooting

- **No inventory hosts:** Verify `AWS_REGION`, `KUBEADM_PROJECT_TAG`, AWS credentials, EC2 tags, and the `ec2:DescribeInstances` permission.
- **SSM connection errors:** Confirm the Session Manager plugin is installed, nodes are Online in Systems Manager, the controller can use SSM, and `ANSIBLE_AWS_SSM_BUCKET_NAME` names the Terraform-created bucket in the same region.
- **S3 transfer failures:** Verify the controller's bucket permissions and connectivity to S3. The bucket blocks public access, uses server-side encryption, and expires temporary objects after one day.
- **Provisioning failures:** Inspect the failed Ansible task and SSM/instance status before rerunning. Package operations require the instances' NAT egress.

## Cleanup

From the `terraform` directory, destroy the lab when it is no longer needed:

```bash
terraform destroy
```

Review and confirm the destroy plan. The NAT gateway and other resources are removed along with the instances and SSM transfer bucket. Terraform state is local by default and may contain sensitive infrastructure metadata; keep it private and never commit `terraform.tfstate*`.

## Screenshots

Example output from an earlier run showing the control plane and two workers Ready, and the corresponding EC2 instances:

![kubectl get nodes showing the control plane and two workers Ready](screenshots/cluster-status.svg)

![AWS EC2 console showing the lab instances, including three running instances](screenshots/aws-instances.svg)
