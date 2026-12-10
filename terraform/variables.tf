variable "aws_region" {
  description = "Região da AWS onde os recursos serão criados."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Nome curto do projeto, usado como prefixo nos recursos e nas tags."
  type        = string
  default     = "aws-ug-projeto-a"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,30}[a-z0-9]$", var.project_name))
    error_message = "project_name deve conter apenas letras minúsculas, números e hífens (3 a 32 caracteres)."
  }
}

variable "environment" {
  description = "Ambiente do laboratório (usado em tags e na composição de nomes)."
  type        = string
  default     = "lab"

  validation {
    condition     = contains(["lab", "dev", "estudo"], var.environment)
    error_message = "environment deve ser um de: lab, dev, estudo."
  }
}

variable "index_document" {
  description = "Documento inicial do site estático."
  type        = string
  default     = "index.html"
}

variable "error_document" {
  description = "Documento de erro do site estático."
  type        = string
  default     = "error.html"
}

variable "noncurrent_version_expiration_days" {
  description = "Dias para expirar versões antigas dos objetos (higiene de custo do versionamento)."
  type        = number
  default     = 30
}

variable "instance_type" {
  description = "Tipo da instância EC2 da Parte 2 (econômico, pensado para laboratório de curta duração)."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t2.micro", "t3.micro", "t3.small"], var.instance_type)
    error_message = "instance_type deve ser um de: t2.micro, t3.micro, t3.small (tipos econômicos de laboratório)."
  }
}
