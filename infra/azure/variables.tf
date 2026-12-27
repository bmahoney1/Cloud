variable "env" {
  description = "Environment name (e.g. dev, sprint-001)"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "project" {
  description = "Short project prefix for resource names"
  type        = string
  default     = "multicloudlab"
}

variable "aks_node_count" {
  description = "Default node pool size for sprint clusters (keep small)"
  type        = number
  default     = 1
}

variable "aks_vm_size" {
  type    = string
  default = "Standard_D2s_v5"
}

variable "tags" {
  type = map(string)
  default = {
    managed_by = "terraform"
    lab        = "multi-cloud"
  }
}
