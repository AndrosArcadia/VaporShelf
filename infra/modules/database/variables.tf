variable "project" {
  type = string
}

variable "private_network" {
  type = string
}

variable "public_network" {
  type = string
}

variable "admin_ip" {
  type = string
}

variable "postgres_user" {
  type = string
}

variable "postgres_db" {
  type = string
}

variable "postgres_password" {
  type      = string
  sensitive = true
}

variable "s3_access_key" {
  type = string
}

variable "s3_secret_key" {
  type      = string
  sensitive = true
}

variable "seaweedfs_entrypoint" {
  description = "Ruta al script de arranque de SeaweedFS del repositorio."
  type        = string
}
