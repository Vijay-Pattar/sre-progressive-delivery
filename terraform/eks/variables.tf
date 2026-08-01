variable "region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "ap-south-1"
}

variable "cluster_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.30"
}

variable "node_instance_type" {
  description = "EC2 instance type for worker nodes (keep small for cost)"
  type        = string
  default     = "t3.small"
}

variable "node_count" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 1
}
