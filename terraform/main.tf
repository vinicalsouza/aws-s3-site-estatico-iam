data "aws_caller_identity" "current" {}

locals {
  # Nome globalmente único: prefixo do projeto + ID da conta AWS.
  bucket_name = "${var.project_name}-site-${data.aws_caller_identity.current.account_id}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Source      = "AWS User Groups - Projeto A"
  }

  site_dir = "${path.module}/../site"
}
