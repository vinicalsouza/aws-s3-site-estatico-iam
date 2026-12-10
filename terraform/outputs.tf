output "bucket_name" {
  description = "Nome do bucket S3 criado."
  value       = aws_s3_bucket.site.id
}

output "bucket_arn" {
  description = "ARN do bucket S3."
  value       = aws_s3_bucket.site.arn
}

output "website_endpoint" {
  description = "Endpoint de website do S3 (URL pública do site estático)."
  value       = aws_s3_bucket_website_configuration.site.website_endpoint
}

output "website_domain" {
  description = "Domínio do endpoint de website do S3."
  value       = aws_s3_bucket_website_configuration.site.website_domain
}

output "iam_role_name" {
  description = "Nome da IAM Role de leitura do bucket."
  value       = aws_iam_role.site_reader.name
}

output "iam_role_arn" {
  description = "ARN da IAM Role de leitura do bucket."
  value       = aws_iam_role.site_reader.arn
}

output "instance_profile_name" {
  description = "Nome do Instance Profile (para associar à EC2 na Parte 2)."
  value       = aws_iam_instance_profile.site_reader.name
}
