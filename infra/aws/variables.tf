variable "env" {
  type = string
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "project" {
  type    = string
  default = "multicloudlab"
}

variable "eks_version" {
  type    = string
  default = "1.31"
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_desired_size" {
  type    = number
  default = 1
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 2
}

variable "github_oidc_provider_arn" {
  description = "Existing IAM OIDC provider ARN for token.actions.githubusercontent.com (create once per account)"
  type        = string
  default     = ""
}

variable "github_oidc_subject" {
  description = "GitHub OIDC sub claim (repo:ORG/REPO:environment:ENV)"
  type        = string
  default     = ""
}

variable "tags" {
  type = map(string)
  default = {
    managed_by = "terraform"
    lab        = "multi-cloud"
  }
}