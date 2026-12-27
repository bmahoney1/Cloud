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

variable "zone" {
  type    = string
  default = "us-central1-a"
}

variable "node_service_account" {
  description = "Email of the node service account (created by bootstrap/gcp.sh)"
  type        = string
}

variable "project" {
  description = "Name prefix (not GCP project id)"
  type        = string
  default     = "multicloudlab"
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
