variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes minor version, for example 1.36. Pick one in EKS standard support to avoid extended-support charges."
  type        = string
}

variable "vpc_id" {
  description = "VPC to create the cluster in."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for nodes and pods."
  type        = list(string)
}

variable "control_plane_subnet_ids" {
  description = "Subnet IDs for the control plane ENIs (intra subnets)."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API publicly. If true, it is limited to endpoint_public_access_cidrs. The private endpoint is always on."
  type        = bool
  default     = false
}

variable "endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint, for example your office or VPN egress IP as a /32."
  type        = list(string)
  default     = []

  validation {
    condition = !var.endpoint_public_access || (
      length(var.endpoint_public_access_cidrs) > 0 &&
      !contains(var.endpoint_public_access_cidrs, "0.0.0.0/0")
    )
    error_message = "With a public endpoint, set endpoint_public_access_cidrs to specific CIDRs (not 0.0.0.0/0)."
  }
}

variable "log_retention_days" {
  description = "Retention for EKS control-plane logs in CloudWatch Logs."
  type        = number
  default     = 90
}

variable "system_node_instance_types" {
  description = "Instance types for the managed system node group."
  type        = list(string)
  default     = ["m6i.large"]
}

variable "system_node_min_size" {
  description = "Minimum nodes in the system node group."
  type        = number
  default     = 2
}

variable "system_node_max_size" {
  description = "Maximum nodes in the system node group."
  type        = number
  default     = 3
}

variable "system_node_desired_size" {
  description = "Desired nodes in the system node group."
  type        = number
  default     = 2
}

variable "karpenter_chart_version" {
  description = "Karpenter Helm chart version. Check compatibility with the Kubernetes version before changing."
  type        = string
  default     = "1.15.4"
}

variable "karpenter_spot_cpu_limit" {
  description = "Total vCPU the Spot NodePool may provision."
  type        = number
  default     = 64
}

variable "karpenter_on_demand_cpu_limit" {
  description = "Total vCPU the On-Demand NodePool may provision."
  type        = number
  default     = 32
}

variable "karpenter_instance_categories" {
  description = "EC2 instance categories Karpenter may choose from (c = compute, m = general, r = memory)."
  type        = list(string)
  default     = ["c", "m", "r"]
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
