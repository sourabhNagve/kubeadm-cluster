output "control_plane_instance_id" {
  description = "EC2 instance ID for the control plane."
  value       = aws_instance.control_plane.id
}

output "control_plane_private_ip" {
  description = "Private IP of the control plane."
  value       = aws_instance.control_plane.private_ip
}

output "worker_instance_ids" {
  description = "EC2 instance IDs for the workers."
  value       = aws_instance.worker[*].id
}

output "worker_private_ips" {
  description = "Private IP addresses assigned to the workers."
  value       = aws_instance.worker[*].private_ip
}

output "ssm_connection_hint" {
  description = "Open Systems Manager > Fleet Manager in the configured region; connect to each Online node."
  value       = "Systems Manager > Fleet Manager > select an Online node > Node actions > Connect"
}