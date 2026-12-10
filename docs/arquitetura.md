# Arquitetura — Projeto A (S3 + IAM Role + EC2/SSM)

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
privilégio — consumido pela EC2 da Parte 2 via Instance Profile, sem
access keys gravadas em lugar nenhum. Na Parte 2, a mesma role recebe
também a política gerenciada `AmazonSSMManagedInstanceCore` (ver abaixo).

## Parte 2 — EC2 + Launch Template + User Data + SSM

```
                 ┌────────────────────────────────────────────┐
                 │        EC2 (Launch Template)               │
                 │  Amazon Linux 2023 · t3.micro (lab)        │
                 │  Instance Profile → role da Parte 1        │
                 │  IMDSv2 obrigatório · volume gp3 cifrado   │
                 │                                            │
  Admin ──SSM──► │  Agente SSM (Session Manager)              │
  (console/CLI)  │    └─ shell auditado, sem SSH/porta 22     │
  sem porta de   │                                            │
  entrada        │  User Data (1º boot):                      │
                 │    ├─ instala httpd (responde só local)    │
                 │    ├─ aws s3 cp → site da Parte 1          │
                 │    └─ gera /confirmacao.html (aws s3 ls)   │
                 │                                            │
                 │  Security Group:                           │
                 │    entrada: NENHUMA                        │
                 │    saída: 443 (SSM/S3/pacotes)             │
                 │           53 → DNS interno da VPC          │
                 └──────────────────┬─────────────────────────┘
                                    │ leitura autenticada (role)
                                    ▼
                        Bucket S3 da Parte 1 (mesmo bucket)
```

Decisões da Parte 2:

| Decisão | Motivo |
|---|---|
| Acesso via **SSM Session Manager**, sem SSH | Sem porta 22, sem par de chaves, sem bastion; sessão auditável. Exige só a política gerenciada `AmazonSSMManagedInstanceCore` na role e saída HTTPS da instância. |
| Security Group **sem regras de entrada** | O SSM não usa portas de entrada (a conexão parte da instância). O httpd responde só em `localhost` para validação via sessão. |
| HTTP (80) público **omitido** de propósito | Exposição de site é papel do website endpoint do S3 (Parte 1) e, adiante, de um ALB com Target Group e Health Checks (Parte 3) — não de uma EC2 isolada de laboratório. |
| AMI via **parâmetro público do SSM** | Sempre a imagem AL2023 mais recente, sem ID de AMI fixo/desatualizado no código. |
| **IMDSv2 obrigatório** (hop limit 1) | Credenciais temporárias da role só acessíveis pela própria instância; mitiga SSRF e vazamento de metadados. |
| IP público apenas por atribuição da subnet default | Necessário para o agente SSM alcançar os endpoints AWS num lab sem NAT/VPC endpoints. Sem portas de entrada, o IP não expõe serviço. |

Referências oficiais:

- Session Manager — pré-requisitos: https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-prerequisites.html
- Políticas gerenciadas do Systems Manager: https://docs.aws.amazon.com/systems-manager/latest/userguide/security-iam-managed-policies.html
- Launch Templates: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-launch-templates.html
