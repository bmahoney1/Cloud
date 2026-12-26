locals {
  name_prefix = "${var.project}-${var.env}"
  labels      = merge(var.labels, { environment = var.env })
}