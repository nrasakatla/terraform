variable "project" {
  description = "Project name, used as the name prefix for everything."
  type        = string
  default     = "platform"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR (/16)."
  type        = string
  default     = "10.10.0.0/16"
}

variable "az_count" {
  description = "Availability zones to use."
  type        = number
  default     = 3
}

variable "single_nat_gateway" {
  description = "One shared NAT gateway (cheaper) instead of one per AZ."
  type        = bool
  default     = true
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version."
  type        = string
  default     = "1.36"
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API publicly, restricted to admin_cidrs."
  type        = bool
  default     = true
}

variable "admin_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API, for example your VPN egress IP as a /32."
  type        = list(string)
  default     = []
}

variable "system_node_instance_types" {
  description = "Instance types for the system node group."
  type        = list(string)
  default     = ["t3.large"]
}

variable "system_node_min_size" {
  description = "Minimum system nodes."
  type        = number
  default     = 2
}

variable "system_node_max_size" {
  description = "Maximum system nodes."
  type        = number
  default     = 3
}

variable "system_node_desired_size" {
  description = "Desired system nodes."
  type        = number
  default     = 2
}

variable "karpenter_chart_version" {
  description = "Karpenter Helm chart version."
  type        = string
  default     = "1.15.4"
}

variable "karpenter_spot_cpu_limit" {
  description = "vCPU cap for the Spot NodePool."
  type        = number
  default     = 32
}

variable "karpenter_on_demand_cpu_limit" {
  description = "vCPU cap for the On-Demand NodePool."
  type        = number
  default     = 16
}

variable "data_lake_zones" {
  description = "Data lake zones (one bucket each)."
  type        = list(string)
  default     = ["raw", "curated"]
}

variable "log_retention_days" {
  description = "CloudWatch retention for EKS control-plane and VPC flow logs."
  type        = number
  default     = 30
}

variable "enable_cloudtrail" {
  description = "Create the account CloudTrail trail from this environment."
  type        = bool
  default     = true
}

variable "enable_config" {
  description = "Enable AWS Config in this account and region from this environment."
  type        = bool
  default     = true
}

variable "record_global_resources" {
  description = "Record global (IAM) resources in AWS Config from this region."
  type        = bool
  default     = true
}

variable "audit_log_retention_days" {
  description = "Days to keep CloudTrail and AWS Config history."
  type        = number
  default     = 365
}

variable "force_destroy" {
  description = "Let terraform destroy remove non-empty buckets. Handy in dev; keep false in prod."
  type        = bool
  default     = true
}
