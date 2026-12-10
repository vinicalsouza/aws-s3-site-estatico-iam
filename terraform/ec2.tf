# ---------------------------------------------------------------------------
# Parte 2 — EC2 + Launch Template + User Data + AWS SSM
#
# A instância CONSOME a IAM Role e o Instance Profile criados na Parte 1
# (iam.tf) — nada é recriado aqui. O acesso administrativo é feito pelo
# SSM Session Manager: sem chave SSH, sem porta 22 e sem nenhuma porta de
# entrada aberta no Security Group.
# ---------------------------------------------------------------------------

# Rede do laboratório: VPC default da conta e suas subnets default.
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# AMI mais recente do Amazon Linux 2023 (x86_64), resolvida pelo
# parâmetro público do SSM — sem ID de AMI fixo ou inventado.
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# ---------------------------------------------------------------------------
# SSM: anexa a política gerenciada AmazonSSMManagedInstanceCore à role
# existente da Parte 1. É ela que permite ao agente SSM da instância se
# registrar e abrir sessões — acesso via console/CLI, com auditoria, sem
# SSH (porta 22 fechada), sem par de chaves e sem IP de bastion.
# ---------------------------------------------------------------------------
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.site_reader.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# ---------------------------------------------------------------------------
# Security Group mínimo
#
# ENTRADA: nenhuma regra. O servidor web responde apenas localmente
# (curl via SSM) e a administração é via Session Manager, que NÃO usa
# portas de entrada (a conexão é iniciada pela instância, de dentro para
# fora). HTTP público (80) foi deliberadamente omitido: expor o site é
# papel do endpoint S3 da Parte 1 / de um ALB na Parte 3, não desta EC2.
#
# SAÍDA: apenas o necessário —
#   - HTTPS (443) para endpoints do SSM/S3 e repositórios de pacotes;
#   - DNS (53) somente para o resolvedor interno da VPC.
# ---------------------------------------------------------------------------
resource "aws_security_group" "web" {
  name        = "${var.project_name}-ec2-ssm"
  description = "EC2 da Parte 2: sem portas de entrada; saida minima para SSM, S3, pacotes e DNS da VPC."
  vpc_id      = data.aws_vpc.default.id

  tags = {
    Name = "${var.project_name}-ec2-ssm"
  }
}

resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.web.id
  description       = "HTTPS para endpoints SSM e S3 e repositorios de pacotes (dnf)."
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "dns_udp" {
  security_group_id = aws_security_group.web.id
  description       = "DNS (UDP) apenas para o resolvedor interno da VPC."
  ip_protocol       = "udp"
  from_port         = 53
  to_port           = 53
  cidr_ipv4         = data.aws_vpc.default.cidr_block
}

resource "aws_vpc_security_group_egress_rule" "dns_tcp" {
  security_group_id = aws_security_group.web.id
  description       = "DNS (TCP) apenas para o resolvedor interno da VPC."
  ip_protocol       = "tcp"
  from_port         = 53
  to_port           = 53
  cidr_ipv4         = data.aws_vpc.default.cidr_block
}

# ---------------------------------------------------------------------------
# Launch Template
# ---------------------------------------------------------------------------
resource "aws_launch_template" "web" {
  name_prefix   = "${var.project_name}-web-"
  description   = "Parte 2: AL2023 + instance profile da Parte 1 + User Data (httpd + leitura do S3)."
  image_id      = data.aws_ssm_parameter.al2023_ami.value
  instance_type = var.instance_type

  # Consome o Instance Profile criado na Parte 1 (iam.tf).
  iam_instance_profile {
    name = aws_iam_instance_profile.site_reader.name
  }

  # IMDSv2 obrigatório (token), hop limit 1: metadados só da própria
  # instância — é assim que o User Data e a AWS CLI obtêm as credenciais
  # temporárias da role, sem nenhuma access key.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  monitoring {
    enabled = true
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 8
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  network_interfaces {
    subnet_id       = data.aws_subnets.default.ids[0]
    security_groups = [aws_security_group.web.id]

    # Sem associate_public_ip_address explícito: a subnet default atribui
    # IP público, necessário para o agente SSM alcançar os endpoints da
    # AWS (este lab não tem NAT nem VPC endpoints). Como NÃO há nenhuma
    # porta de entrada aberta, o IP público não expõe serviço algum.
  }

  user_data = base64encode(templatefile("${path.module}/user_data.sh.tftpl", {
    bucket_name = aws_s3_bucket.site.id
  }))

  tag_specifications {
    resource_type = "instance"

    tags = {
      Name = "${var.project_name}-web"
    }
  }

  tag_specifications {
    resource_type = "volume"

    tags = {
      Name = "${var.project_name}-web-root"
    }
  }

  tags = {
    Name = "${var.project_name}-web-lt"
  }
}

# ---------------------------------------------------------------------------
# Instância EC2 a partir do Launch Template
# ---------------------------------------------------------------------------
resource "aws_instance" "web" {
  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }

  tags = {
    Name = "${var.project_name}-web"
  }

  # O User Data lê objetos do bucket: garante a ordem de criação.
  depends_on = [
    aws_s3_object.index,
    aws_s3_object.error,
    aws_iam_role_policy_attachment.ssm_core,
  ]
}
