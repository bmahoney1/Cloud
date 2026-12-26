locals {
  name_prefix = "${var.project}-${var.env}"
  common_tags = merge(var.tags, { environment = var.env })
}