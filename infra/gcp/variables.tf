variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "env" {
  type = string
}

variable "region" {
  type    = string
  default = "us-central1"
}

variable "project" {
  description = "Name prefix (not GCP project id)"
  type        = string
  default     = "multicloudlab"
}

variable "github_repository" {
  description = "GitHub repo for WIF (ORG/REPO)"
  type        = string
  default     = ""
}

variable "github_oidc_environment" {
  description = "GitHub Environment name bound to WIF attribute (e.g. gcp-dev)"
  type        = string
  default     = ""
}

variable "node_count" {
  type    = number
  default = 1
}

variable "machine_type" {
  type    = string
  default = "e2-medium"
}

variable "labels" {
  type = map(string)
  default = {
    managed_by = "terraform"
    lab        = "multi-cloud"
  }
}