# STEP 12: Values printed after apply (the scripts use these)
output "region" {
  value = var.region
}

output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "ecr_repository_urls" {
  value = {
    frontend = aws_ecr_repository.frontend.repository_url
    backend  = aws_ecr_repository.backend.repository_url
  }
}

output "db_host" {
  value = aws_db_instance.postgres.address
}

output "db_secret_arn" {
  value = aws_db_instance.postgres.master_user_secret[0].secret_arn
}

output "public_subnet_cidrs" {
  value = aws_subnet.public[*].cidr_block
}

output "jenkins_instance_id" {
  value = aws_instance.jenkins.id
}
