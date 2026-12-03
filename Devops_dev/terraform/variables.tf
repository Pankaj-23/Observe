variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "ap-south-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string
  default     = "devops-eks-cluster"
}

variable "ecr_repository" {
  description = "Name of the (existing) ECR repository the pipeline pushes to."
  type        = string
  default     = "observability-app"
}

variable "github_repository" {
  description = "GitHub repository (owner/name) allowed to assume the CI/CD role."
  type        = string
  default     = "Pankaj-23/Observe"
}

variable "github_branches" {
  description = "Branches / GitHub environments allowed to deploy."
  type        = list(string)
  default     = ["dev", "staging", "master"]
}

variable "create_github_oidc_provider" {
  description = "Set to false if the account already has the token.actions.githubusercontent.com OIDC provider (only one is allowed per account)."
  type        = bool
  default     = true
}
