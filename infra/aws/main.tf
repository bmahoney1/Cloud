data "aws_availability_zones" "available" {
  state = "available"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.17"

  name = "vpc-${local.name_prefix}"
  cidr = "10.20.0.0/16"

  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  private_subnets = ["10.20.1.0/24", "10.20.2.0/24"]
  public_subnets  = ["10.20.101.0/24", "10.20.102.0/24"]

  enable_nat_gateway   = true
  single_nat_gateway   = true # sprint cost control; destroy workflow should verify NAT is gone
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = local.common_tags
}

resource "aws_ecr_repository" "api" {
  name                 = "lab-api-${var.env}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = local.common_tags
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = "eks-${local.name_prefix}"
  cluster_version = var.eks_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # GitHub-hosted runners reach the API over the internet (access still requires IAM auth)
  cluster_endpoint_public_access = true

  # The role that runs Terraform (the GitHub Actions role) gets cluster admin for Helm
  enable_cluster_creator_admin_permissions = true

  # IRSA: EKS OIDC provider enables pod-level IAM roles (contrast with Azure AcrPull on kubelet identity)
  enable_irsa = true

  eks_managed_node_groups = {
    default = {
      instance_types = var.node_instance_types
      min_size       = var.node_min_size
      desired_size   = var.node_desired_size
      max_size       = var.node_max_size
    }
  }

  tags = local.common_tags
}

# Pod Identity agent add-on scaffolding (EKS Pod Identity — alternative to IRSA for new workloads)
resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name = module.eks.cluster_name
  addon_name   = "eks-pod-identity-agent"
  tags         = local.common_tags

  depends_on = [module.eks]
}

# Example IRSA role trust for a future app service account (annotated in Helm when needed)
data "aws_iam_policy_document" "app_irsa_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${replace(module.eks.cluster_oidc_issuer_url, "https://", "")}:sub"
      values   = ["system:serviceaccount:lab-workloads:lab-api"]
    }
    condition {
      test     = "StringEquals"
      variable = "${replace(module.eks.cluster_oidc_issuer_url, "https://", "")}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "app_irsa" {
  name               = "irsa-${local.name_prefix}-lab-api"
  assume_role_policy = data.aws_iam_policy_document.app_irsa_assume.json
  tags               = local.common_tags
}
