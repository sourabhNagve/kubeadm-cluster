variable "aws_region" {
  description = "AWS region for the lab."
  type        = string
  default     = "ap-south-1"
}

variable "availability_zone" {
  description = "Availability Zone for both subnets. Must belong to aws_region."
  type        = string
  default     = "ap-south-1a"
}

variable "name_prefix" {
  description = "Prefix used for names and tags."
  type        = string
  default     = "kubeadm-lab"
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the cluster VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidr" {
  description = "IPv4 CIDR for the public subnet containing the NAT gateway."
  type        = string
  default     = "10.20.0.0/24"
}

variable "private_subnet_cidr" {
  description = "IPv4 CIDR for the private subnet containing the nodes."
  type        = string
  default     = "10.20.10.0/24"
}

variable "control_plane_private_ip" {
  description = "Static private IPv4 address for the control plane, within the private subnet."
  type        = string
  default     = "10.20.10.10"
}

variable "instance_type" {
  description = "EC2 instance type used for all Kubernetes nodes."
  type        = string
  default     = "c7i-flex.large"
}

variable "worker_count" {
  description = "Number of worker nodes to create."
  type        = number
  default     = 2

  validation {
    condition     = var.worker_count >= 1 && var.worker_count <= 10
    error_message = "worker_count must be between 1 and 10."
  }
}

variable "root_volume_size" {
  description = "Encrypted gp3 root volume size in GiB for each node."
  type        = number
  default     = 10
}