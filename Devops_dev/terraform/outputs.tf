output "cluster_name" {
  value = aws_eks_cluster.devops_cluster.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.devops_cluster.endpoint
}

output "vpc_id" {
  value = aws_vpc.devops_vpc.id
}

output "github_actions_role_arn" {
  description = "Save this as the AWS_ROLE_ARN secret in the GitHub repository."
  value       = aws_iam_role.github_actions.arn
}

output "configure_kubectl" {
  description = "Run this to point kubectl at the cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${aws_eks_cluster.devops_cluster.name}"
}
