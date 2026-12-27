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
  default = "1.36"
}

# c7i-flex.large is allowed on the AWS Free plan (t3.medium is not)
variable "node_instance_types" {
  type    = list(string)
  default = ["c7i-flex.large"]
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

variable "tags" {
  type = map(string)
  default = {
    managed_by = "terraform"
    lab        = "multi-cloud"
  }
}
