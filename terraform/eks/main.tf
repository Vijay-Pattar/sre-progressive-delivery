# OPTIONAL: a minimal, cost-guarded Amazon EKS cluster.
#
# Purpose: prove the exact same manifests that run on kind also run on a REAL
# managed Kubernetes cluster in AWS. This is an "apply -> screenshot -> destroy"
# artifact, NOT something to leave running.
#
# COST WARNING (read before apply):
#   - EKS control plane bills ~$0.10/hour (~$2.40/day) and is NOT free-tier.
#   - Worker nodes: this uses ONE t3.small (free-tier-ish but not free for EKS).
#   - Run `terraform destroy` the moment you have your screenshots.
#   - Rough cost for a 1-2 hour demo: well under $1. Leaving it up for a month:
#     ~$70+. DESTROY IT.
#
# Uses the community terraform-aws-modules so this stays short and correct.

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "sre-demo"
  azs  = slice(data.aws_availability_zones.available.names, 0, 2)
  tags = {
    Project   = "sre-progressive-delivery"
    ManagedBy = "terraform"
    Ephemeral = "true" # a reminder: this is meant to be destroyed
  }
}

# --- Networking: a small VPC across two AZs -------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${local.name}-vpc"
  cidr = "10.0.0.0/16"
  azs  = local.azs

  private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]
  public_subnets  = ["10.0.101.0/24", "10.0.102.0/24"]

  enable_nat_gateway = true
  single_nat_gateway = true # one NAT = cheaper (fine for a demo)

  # Tags required so EKS/Load Balancers can discover the subnets.
  public_subnet_tags  = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = 1 }

  tags = local.tags
}

# --- The EKS cluster + a tiny managed node group --------------------------
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = local.name
  cluster_version = var.cluster_version

  cluster_endpoint_public_access = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  eks_managed_node_groups = {
    default = {
      # Intentionally tiny to keep cost down.
      instance_types = [var.node_instance_type]
      min_size       = 1
      max_size       = 2
      desired_size   = var.node_count
    }
  }

  # Let the identity running terraform administer the cluster.
  enable_cluster_creator_admin_permissions = true

  tags = local.tags
}
