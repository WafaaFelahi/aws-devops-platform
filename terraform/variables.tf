variable "region" {
  type    = string
  default = "us-east-1"
}

variable "cluster_name" {
  type    = string
  default = "eks-shopops"
}

# The PDF asks for 1.30, which EKS no longer offers.
variable "cluster_version" {
  type    = string
  default = "1.35"
}

variable "admin_cidr" {
  description = "Your public IP as x.x.x.x/32, allowed to reach Jenkins (SSH and UI)"
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "admin_cidr must be a valid CIDR and must not be 0.0.0.0/0."
  }
}

variable "key_name" {
  description = "Key pair that already exists in the Learner Lab"
  type        = string
  default     = "vockey"
}
