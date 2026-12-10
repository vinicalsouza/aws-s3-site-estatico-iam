# Arquitetura — Projeto A (S3 + IAM Role)

## Visão textual

```
                 ┌────────────────────────────────────────────┐
                 │              Amazon S3 (bucket)            │
                 │  aws-ug-projeto-a-site-<id-da-conta>       │
                 │                                            │
  Visitante ───► │  Website endpoint (HTTP)                   │
  (navegador)    │    └─ GET /            → index.html        │
                 │    └─ GET /inexistente → error.html        │
                 │                                            │
                 │  Versionamento: Enabled                    │
                 │  Criptografia padrão: SSE-S3 (AES256)      │
                 │  ACLs: desativadas (BucketOwnerEnforced)   │
                 └────────────────────────────────────────────┘
                              ▲
                              │ leitura (GetObject / ListBucket)
                              │ SOMENTE neste bucket
                 ┌────────────┴───────────────────────────────┐
                 │  IAM Role: aws-ug-projeto-a-s3-site-reader │
                 │  + Instance Profile (mesmo nome)           │
                 │  Assume: ec2.amazonaws.com (Parte 2)       │
                 └────────────────────────────────────────────┘
```

## Decisão: bloqueio de acesso público em site estático

Um site estático servido **diretamente pelo website endpoint do S3**
precisa que os objetos sejam legíveis publicamente. As opções eram:

| Opção | Resultado |
|---|---|
| Bloquear tudo (`block_public_policy = true`) | Site inacessível pelo endpoint de website (403 para visitantes). Inviável neste desenho. |
| Liberar ACLs públicas | Funciona, mas ACL é mecanismo legado e difícil de auditar. Descartado. |
| **Bloquear ACLs + permitir bucket policy pública de leitura (escolhida)** | Leitura pública **somente** de objetos (`s3:GetObject` em `bucket/*`), sem listagem, sem escrita. Auditoria simples em um único ponto: a bucket policy. |

Configuração aplicada em `aws_s3_bucket_public_access_block`:

- `block_public_acls = true` e `ignore_public_acls = true` — ACL pública não entra;
- `block_public_policy = false` e `restrict_public_buckets = false` — a bucket
  policy de leitura do site é permitida.

### Caminho recomendado para produção

Em produção, o desenho preferencial é **bucket 100% privado** (os quatro
bloqueios em `true`) servido por **Amazon CloudFront com Origin Access
Control (OAC)**, ganhando HTTPS, cache e domínio próprio. CloudFront foge
do escopo desta Parte 1 (S3 + IAM) e pode virar uma etapa futura da trilha.

Referências oficiais:

- Hospedagem de site estático no S3: https://docs.aws.amazon.com/AmazonS3/latest/userguide/WebsiteHosting.html
- Bloqueio de acesso público: https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html
- CloudFront com OAC: https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html

## Papel da IAM Role neste projeto

A role **não** participa da entrega pública do site. Ela demonstra o outro
caminho de acesso ao mesmo bucket — acesso autenticado e de menor
privilégio — para a Parte 2 da trilha, quando uma EC2 (Launch Template /
User Data / SSM) vai consumir o conteúdo usando o Instance Profile, sem
access keys gravadas em lugar nenhum.
