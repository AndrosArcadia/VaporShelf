variable "project" {
  type = string
}

variable "public_network" {
  type = string
}

variable "private_network" {
  type = string
}

variable "admin_ip" {
  type = string
}

variable "source_root" {
  description = "Raíz del repositorio, para construir las imágenes de los microservicios."
  type        = string
}

variable "database_url" {
  type      = string
  sensitive = true
}

variable "redis_host" {
  type = string
}

variable "s3_endpoint" {
  type = string
}

variable "s3_public_url" {
  type = string
}

variable "s3_access_key" {
  type = string
}

variable "s3_secret_key" {
  type      = string
  sensitive = true
}

variable "s3_bucket" {
  type = string
}
