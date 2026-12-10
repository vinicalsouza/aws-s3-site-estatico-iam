# ---------------------------------------------------------------------------
# Bucket S3 do site estático
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "site" {
  bucket = local.bucket_name

  tags = {
    Name = local.bucket_name
  }
}

# Versionamento: protege contra exclusão/substituição acidental dos objetos.
resource "aws_s3_bucket_versioning" "site" {
  bucket = aws_s3_bucket.site.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Criptografia padrão em repouso (SSE-S3 / AES256), sem custo de chave KMS.
resource "aws_s3_bucket_server_side_encryption_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

# ACLs desativadas: o dono do bucket é dono de todos os objetos e o acesso
# é controlado apenas por políticas (bucket policy / IAM), nunca por ACL.
resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Bloqueio de acesso público — configuração coerente com site estático
# servido pelo endpoint de website do S3:
#   - ACLs públicas: bloqueadas (não usamos ACL em hipótese alguma);
#   - Bucket policy pública: PERMITIDA, porque é ela que libera a leitura
#     somente dos objetos do site (ver aws_s3_bucket_policy abaixo).
# Em produção, o recomendado é bucket 100% privado atrás de CloudFront
# com Origin Access Control (OAC) — ver docs/arquitetura.md.
resource "aws_s3_bucket_public_access_block" "site" {
  bucket = aws_s3_bucket.site.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

# Configuração de hospedagem de site estático (website endpoint).
resource "aws_s3_bucket_website_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  index_document {
    suffix = var.index_document
  }

  error_document {
    key = var.error_document
  }
}

# Leitura pública SOMENTE dos objetos (conteúdo do site), nada além disso:
# sem escrita, sem listagem do bucket, sem acesso a outros recursos.
resource "aws_s3_bucket_policy" "site_public_read" {
  bucket = aws_s3_bucket.site.id

  # A policy pública só pode ser aplicada depois do ajuste do
  # bloqueio de acesso público acima.
  depends_on = [aws_s3_bucket_public_access_block.site]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "PublicReadSiteObjects"
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.site.arn}/*"
      }
    ]
  })
}

# Higiene de custo: versões antigas expiram e uploads multipart
# incompletos são abortados automaticamente.
resource "aws_s3_bucket_lifecycle_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# ---------------------------------------------------------------------------
# Conteúdo do site (arquivos da pasta ../site)
# ---------------------------------------------------------------------------
resource "aws_s3_object" "index" {
  bucket       = aws_s3_bucket.site.id
  key          = var.index_document
  source       = "${local.site_dir}/${var.index_document}"
  content_type = "text/html; charset=utf-8"
  etag         = filemd5("${local.site_dir}/${var.index_document}")
}

resource "aws_s3_object" "error" {
  bucket       = aws_s3_bucket.site.id
  key          = var.error_document
  source       = "${local.site_dir}/${var.error_document}"
  content_type = "text/html; charset=utf-8"
  etag         = filemd5("${local.site_dir}/${var.error_document}")
}
