output "ecr_repository_url" {
  value = aws_ecr_repository.api.repository_url
}

output "eks_cluster_name" {
  value = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "github_actions_role_arn" {
  value = try(aws_iam_role.github_actions[0].arn, null)
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "lab_name_prefix" {
  value = local.name_prefix
}