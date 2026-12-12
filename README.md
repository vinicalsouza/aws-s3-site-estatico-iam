# Projeto A — Site estático no S3 + IAM Role + EC2/SSM

**Trilha AWS User Groups — Partes 1 e 2 de 3**
Parte 1: S3 (site estático) + IAM Role de menor privilégio + Instance Profile.
Parte 2: EC2 + Launch Template + User Data / AWS SSM consumindo a role da Parte 1.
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
  neste bucket), assumível somente pelo EC2, com **Instance Profile** —
  nenhum acesso de escrita e nenhuma access key fixa. Na Parte 2, a mesma
  role recebe também a política gerenciada `AmazonSSMManagedInstanceCore`.

Detalhes e diagrama textual: [docs/arquitetura.md](docs/arquitetura.md).

## Parte 2 — EC2 + Launch Template + User Data + SSM

A Parte 2 sobe uma instância EC2 que **consome a role da Parte 1** e prova,
na prática, o acesso autenticado ao bucket — sem access keys:

- **Launch Template** com a AMI mais recente do Amazon Linux 2023
  (resolvida pelo parâmetro público do SSM, sem ID fixo), tipo de instância
  econômico de laboratório (`t3.micro`), volume raiz gp3 criptografado de
  8 GiB, monitoramento detalhado e **IMDSv2 obrigatório**.
- **User Data** (`terraform/user_data.sh.tftpl`): instala o `httpd`, baixa
  `index.html` e `error.html` do bucket usando as credenciais temporárias
  da role e gera a página `/confirmacao.html` com a listagem dos objetos
  que a instância enxergou (`aws s3 ls`).
- **Security Group mínimo: nenhuma porta de entrada.** Saída apenas em
  HTTPS (443) e DNS (53) para o resolvedor da VPC. O servidor web responde
  só localmente — expor site é papel do endpoint S3 (Parte 1) e do ALB
  (Parte 3), não desta instância.
- **Acesso administrativo via SSM Session Manager**: a política
  `AmazonSSMManagedInstanceCore` é anexada à role existente, o agente SSM
  (pré-instalado no AL2023) se registra e a sessão é aberta pelo console ou
  pela AWS CLI, com auditoria — **sem chave SSH, sem porta 22 aberta e sem
  bastion**.

> ⚠️ **ALERTA DE CUSTO (Parte 2):** instância EC2 ligada cobra **por hora**
> (mais o volume EBS). Terminou o laboratório, rode `terraform destroy`
> **no mesmo dia** — ou, no mínimo, desligue a instância. Recurso esquecido
> ligado é a causa nº 1 de cobrança inesperada em conta de estudo.

> ⚠️ **ALERTA SSH:** **não abra a porta 22** (nem para o seu IP "só para
> testar"). Todo o acesso desta trilha é via **SSM Session Manager**; se
> algo parecer exigir SSH, pare e revise — é o desenho errado.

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
    ├── ec2.tf              # Parte 2: SG, anexo SSM, Launch Template, EC2
    ├── user_data.sh.tftpl  # Parte 2: script de boot da instância
    ├── outputs.tf          # saídas (endpoint do site, ARNs, EC2, comando SSM)
    └── terraform.tfvars.example
```

## Pré-requisitos

- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.5
  (o módulo foi validado com Terraform 1.9.8 e provider AWS ~> 5.0);
- Conta AWS com credenciais configuradas localmente (AWS CLI, variáveis de
  ambiente ou perfil SSO) — **nunca** grave access keys em arquivos do projeto;
- Permissões para criar bucket S3, bucket policy, recursos IAM (role/policy)
  e EC2 (Security Group, Launch Template e instância) na conta de
  laboratório;
- Para a Parte 2: AWS CLI com o plugin do Session Manager instalado, se for
  abrir a sessão pelo terminal
  ([guia oficial](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)).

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

### Testar a Parte 2 (EC2 via SSM)

A instância **não** tem porta de entrada: todo o teste é feito de dentro
dela, via SSM Session Manager.

```bash
# 1. Aguarde 2–3 minutos após o apply (boot + User Data) e abra a sessão:
terraform output -raw ssm_start_session_command
# (o comando impresso é: aws ssm start-session --target <instance-id>)

# 2. Já dentro da instância, confira o log do User Data:
sudo tail -n 50 /var/log/cloud-init-output.log

# 3. E a resposta local do servidor web (a página de confirmação prova
#    que a instância leu o bucket usando a IAM Role):
curl -s http://localhost/confirmacao.html

# 4. Teste extra, ainda na sessão: leitura direta do bucket pela role
#    (use o nome exibido por "terraform output bucket_name" na sua máquina)
aws s3 ls "s3://<nome-do-bucket>"
```

Se a sessão SSM não abrir, confira: a instância terminou o boot, a política
`AmazonSSMManagedInstanceCore` está anexada à role e o agente SSM está
ativo (`systemctl status amazon-ssm-agent`).

## Como destruir / limpar (anti-cobrança)

Laboratório terminou = recurso destruído. Não deixe nada esquecido —
**principalmente a EC2 da Parte 2, que cobra por hora enquanto ligada**:

```bash
cd terraform
terraform destroy
```

O `destroy` remove tudo na ordem certa (dependências primeiro): a
instância EC2 é **terminada**, o Launch Template, o Security Group, os
anexos de políticas (incluindo o do SSM), a role, a policy e o bucket são
removidos em seguida. Nenhum passo manual de "desligar antes" é
necessário — mas, se for pausar o estudo no meio, **desligue a instância**
(stop) para interromper a cobrança por hora até retomar.

Depois do `destroy`, **confira se nada sobrou**:

```bash
# Não deve retornar o bucket do projeto:
aws s3 ls | grep aws-ug-projeto-a

# Não deve encontrar a role do projeto:
aws iam get-role --role-name aws-ug-projeto-a-s3-site-reader

# Não deve listar instância do projeto em running/stopped (terminated some da lista em ~1h):
aws ec2 describe-instances \
  --filters "Name=tag:Project,Values=aws-ug-projeto-a" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId'

# Não deve encontrar o Launch Template do projeto:
aws ec2 describe-launch-templates --launch-template-names aws-ug-projeto-a-web-* 2>/dev/null || echo "nenhum launch template"
```

Se o `destroy` falhar porque o bucket tem versões de objetos acumuladas,
esvazie **todas as versões** antes de repetir o destroy:

```bash
aws s3api delete-objects --bucket "<nome-do-bucket>" \
  --delete "$(aws s3api list-object-versions --bucket "<nome-do-bucket>" \
  --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json)"
```

> Custo deste laboratório: S3 em região padrão cobra frações de centavo por
> armazenamento e requisições neste volume, e IAM/SSM são gratuitos. A EC2
> (`t3.micro`) cobra por hora ligada + volume gp3 — é o item que merece
> atenção: **sempre destrua (ou desligue) ao final do estudo**.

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
- Estado do Terraform fora do versionamento (`.gitignore`);
- Parte 2 — acesso administrativo **sem SSH**: SSM Session Manager com a
  política gerenciada oficial, Security Group **sem nenhuma porta de
  entrada** e saída mínima (HTTPS + DNS da VPC);
- Parte 2 — **IMDSv2 obrigatório** e credenciais sempre temporárias da
  role (nada de access key em User Data, arquivo ou variável);
- Parte 2 — volume raiz criptografado com descarte na terminação e AMI
  sempre atual via parâmetro público do SSM (sem ID de AMI fixo).

## Referências oficiais

- Terraform — provider AWS: https://registry.terraform.io/providers/hashicorp/aws/latest/docs
- S3 — hospedagem de site estático: https://docs.aws.amazon.com/AmazonS3/latest/userguide/WebsiteHosting.html
- S3 — bloqueio de acesso público: https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html
- IAM — boas práticas de segurança: https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html
- SSM — política gerenciada AmazonSSMManagedInstanceCore: https://docs.aws.amazon.com/systems-manager/latest/userguide/security-iam-managed-policies.html
- SSM Session Manager — pré-requisitos e uso: https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-prerequisites.html
- EC2 — Launch Templates: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-launch-templates.html
- EC2 — IMDSv2: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-instance-metadata-service.html


---

© 2026 Vinícius Almendanha de Souza / Forja Tech — Todos os Direitos Reservados. Este repositório é uma demonstração de portfólio. O produto completo — pacote organizado com os projetos, guia prático e licença de uso para projetos próprios e de clientes — é o kit "Terraform AWS na Prática", disponível nas lojas oficiais. É proibida a revenda ou redistribuição do kit.
