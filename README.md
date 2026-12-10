# Projeto A — Site estático no S3 + IAM Role

**Trilha AWS User Groups — Parte 1 de 3**
Parte 2 (futura): EC2 + Launch Template + User Data / SSM usando a role criada aqui.
Parte 3 (futura): Auto Scaling + Target Group + Health Checks.

## O problema

Publicar um site estático simples na AWS de forma **repetível, auditável e
segura** — sem cliques manuais no console, sem ACLs legadas, sem permissões
excessivas e sem esquecer recursos ligados gerando custo.

## A arquitetura (resumo)

- **Amazon S3** hospeda o site (`site/index.html` e `site/error.html`) pelo
  website endpoint, com versionamento ativo, criptografia padrão SSE-S3
  (AES256), ACLs desativadas e regra de ciclo de vida que expira versões
  antigas em 30 dias.
- **Acesso público** é liberado **somente para leitura dos objetos**, via
  bucket policy — decisão documentada em [docs/arquitetura.md](docs/arquitetura.md),
  incluindo a recomendação de produção (CloudFront + OAC com bucket privado).
- **IAM Role de menor privilégio** (`s3:ListBucket` + `s3:GetObject` apenas
  neste bucket), assumível somente pelo EC2, com **Instance Profile** pronto
  para a Parte 2 — nenhum acesso de escrita e nenhuma access key fixa.

Detalhes e diagrama textual: [docs/arquitetura.md](docs/arquitetura.md).

## Estrutura do repositório

```
projeto-a-s3-iam/
├── README.md
├── docs/
│   └── arquitetura.md      # diagrama textual + decisão de acesso público
├── site/
│   ├── index.html          # página inicial de teste
│   └── error.html          # página 404 do site
└── terraform/
    ├── versions.tf         # versões do Terraform e do provider AWS
    ├── variables.tf        # variáveis de entrada (com validação)
    ├── main.tf             # locals e identidade da conta
    ├── s3.tf               # bucket, versionamento, policy, objetos
    ├── iam.tf              # role, policy de menor privilégio, instance profile
    ├── outputs.tf          # saídas (endpoint do site, ARNs, nomes)
    └── terraform.tfvars.example
```

## Pré-requisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.5
  (o módulo foi validado com Terraform 1.9.8 e provider AWS ~> 5.0);
- Conta AWS com credenciais configuradas localmente (AWS CLI, variáveis de
  ambiente ou perfil SSO) — **nunca** grave access keys em arquivos do projeto;
- Permissões para criar bucket S3, bucket policy e recursos IAM (role/policy)
  na conta de laboratório.

## Como testar

```bash
cd terraform

# (opcional) personalize região/nomes
cp terraform.tfvars.example terraform.tfvars

terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

Ao final do `apply`, pegue a URL do site:

```bash
terraform output website_endpoint
```

Abra a URL no navegador: deve aparecer a página "Site estático no
Amazon S3 — Projeto A". Teste também um caminho inexistente
(ex.: `<endpoint>/nao-existe`) para ver a página de erro.

Conferência rápida pela AWS CLI (opcional):

```bash
aws s3 ls "s3://$(terraform output -raw bucket_name)"
aws iam get-role --role-name "$(terraform output -raw iam_role_name)"
```

## Como destruir / limpar (anti-cobrança)

Laboratório terminou = recurso destruído. Não deixe o bucket esquecido:

```bash
cd terraform
terraform destroy
```

Depois do `destroy`, **confira se nada sobrou**:

```bash
# Não deve retornar o bucket do projeto:
aws s3 ls | grep aws-ug-projeto-a

# Não deve encontrar a role do projeto:
aws iam get-role --role-name aws-ug-projeto-a-s3-site-reader
```

Se o `destroy` falhar porque o bucket tem versões de objetos acumuladas,
esvazie **todas as versões** antes de repetir o destroy:

```bash
aws s3api delete-objects --bucket "<nome-do-bucket>" \
  --delete "$(aws s3api list-object-versions --bucket "<nome-do-bucket>" \
  --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json)"
```

> Custo deste laboratório: S3 em região padrão cobra frações de centavo por
> armazenamento e requisições neste volume, e IAM é gratuito — mesmo assim,
> a regra da trilha é **sempre destruir ao final do estudo**.

## Boas práticas aplicadas

- Infraestrutura como código com `fmt`/`validate` limpos e provider fixado
  por faixa de versão (`~> 5.0`);
- Menor privilégio no IAM: ações e recursos restritos ao bucket do projeto,
  somente leitura, confiança limitada ao serviço EC2;
- Sem ACLs: `BucketOwnerEnforced` + bloqueio de ACLs públicas; acesso
  governado por políticas;
- Versionamento com expiração automática de versões antigas e aborto de
  uploads multipart incompletos (higiene de custo);
- Criptografia em repouso por padrão (SSE-S3);
- Nome de bucket único por conta (prefixo + ID da conta), sem valores
  inventados nem placeholders;
- Tags padrão em todos os recursos (`Project`, `Environment`, `ManagedBy`);
- Estado do Terraform fora do versionamento (`.gitignore`).

## Referências oficiais

- Terraform — provider AWS: https://registry.terraform.io/providers/hashicorp/aws/latest/docs
- S3 — hospedagem de site estático: https://docs.aws.amazon.com/AmazonS3/latest/userguide/WebsiteHosting.html
- S3 — bloqueio de acesso público: https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html
- IAM — boas práticas de segurança: https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html
