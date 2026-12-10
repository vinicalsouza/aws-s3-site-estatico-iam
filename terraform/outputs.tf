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

# ---------------------------------------------------------------------------
# Parte 2 — EC2 / SSM
# ---------------------------------------------------------------------------
output "ec2_instance_id" {
  description = "ID da instância EC2 da Parte 2."
  value       = aws_instance.web.id
}

output "ec2_private_ip" {
  description = "IP privado da instância EC2 da Parte 2."
  value       = aws_instance.web.private_ip
}

output "ec2_public_ip" {
  description = "IP público da instância (usado só para o agente SSM sair para os endpoints AWS; nenhuma porta de entrada está aberta)."
  value       = aws_instance.web.public_ip
}

output "ssm_start_session_command" {
  description = "Comando para abrir uma sessão shell na instância via SSM Session Manager (sem SSH)."
  value       = "aws ssm start-session --target ${aws_instance.web.id}"
}

output "ec2_validacao_via_ssm" {
  description = "Validação dentro da instância, após abrir a sessão SSM: log do User Data e resposta local do servidor web."
  value       = "sudo tail -n 50 /var/log/cloud-init-output.log && curl -s http://localhost/confirmacao.html"
}
