# ---------------------------------------------------------------------------
# IAM Role de menor privilégio para leitura do bucket
#
# Caso de uso: uma instância EC2 ou serviço que precise LER o conteúdo do
# site (ex.: sincronizar os arquivos, servir o conteúdo ou auditar objetos)
# assume esta role via Instance Profile — sem access keys fixas e sem
# nenhuma permissão de escrita.
# A instância EC2 em si entra na Parte 2 da trilha (Launch Template /
# User Data / SSM); aqui fica pronta a role e o instance profile.
# ---------------------------------------------------------------------------

# Política de confiança: somente o serviço EC2 pode assumir a role.
resource "aws_iam_role" "site_reader" {
  name = "${var.project_name}-s3-site-reader"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowEC2AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-s3-site-reader"
  }
}

# Permissões mínimas: listar o bucket específico e ler seus objetos.
# Nenhuma ação de escrita (Put/Delete) é concedida.
resource "aws_iam_policy" "site_reader" {
  name        = "${var.project_name}-s3-site-readonly"
  description = "Leitura (List + GetObject) apenas no bucket do site estatico do Projeto A."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ListSiteBucket"
        Effect = "Allow"
        Action = [
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]
        Resource = aws_s3_bucket.site.arn
      },
      {
        Sid    = "ReadSiteObjects"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion"
        ]
        Resource = "${aws_s3_bucket.site.arn}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "site_reader" {
  role       = aws_iam_role.site_reader.name
  policy_arn = aws_iam_policy.site_reader.arn
}

# Instance Profile: é ele que será associado à EC2 na Parte 2 da trilha.
resource "aws_iam_instance_profile" "site_reader" {
  name = "${var.project_name}-s3-site-reader"
  role = aws_iam_role.site_reader.name
}
