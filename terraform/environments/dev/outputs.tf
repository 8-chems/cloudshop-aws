output "app_url" {
  description = "Open this in a browser once the first deployment has finished."
  value       = "http://${module.ec2.public_ip}"
}

output "dashboard_url" {
  value = "http://${module.ec2.public_ip}/dashboard/"
}

output "api_docs_url" {
  value = "http://${module.ec2.public_ip}/api/docs"
}

output "instance_id" {
  value = module.ec2.instance_id
}

output "public_ip" {
  value = module.ec2.public_ip
}

output "instance_architecture" {
  description = "Build your Docker images for this architecture."
  value       = module.ec2.architecture
}

output "ecr_registry" {
  value = module.ecr.registry
}

output "ecr_repository_urls" {
  value = module.ecr.repository_urls
}

output "data_bucket" {
  description = "S3 bucket for backups/ and deploy/."
  value       = module.backups.bucket_name
}

output "github_role_arn" {
  description = "Store in the GitHub repository variable AWS_ROLE_ARN."
  value       = module.iam.github_role_arn
}

output "ssm_session_command" {
  description = "Open a shell on the server without SSH."
  value       = "aws ssm start-session --target ${module.ec2.instance_id} --region ${var.region}"
}
