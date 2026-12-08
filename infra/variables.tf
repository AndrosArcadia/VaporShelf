variable "docker_host" {
  description = "Endpoint de la API de Docker que actúa como proveedor de la nube privada."
  type        = string
  default     = "unix:///var/run/docker.sock"
}

variable "project" {
  description = "Prefijo de los nombres de todos los recursos."
  type        = string
  default     = "vaporshelf"
}

variable "public_subnet_cidr" {
  description = "Rango de la subred pública (servicios expuestos)."
  type        = string
  default     = "10.10.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Rango de la subred privada (persistencia, sin salida al exterior)."
  type        = string
  default     = "10.10.2.0/24"
}

variable "admin_ip" {
  description = "IP del anfitrión en la que se publican los puertos (mínimo privilegio: solo localhost)."
  type        = string
  default     = "127.0.0.1"
}

variable "postgres_user" {
  description = "Usuario de la base de datos del catálogo."
  type        = string
  default     = "vaporshelf"
}

variable "postgres_db" {
  description = "Nombre de la base de datos del catálogo."
  type        = string
  default     = "vaporshelf_db"
}

variable "postgres_password" {
  description = "Contraseña de PostgreSQL. Se define en terraform.tfvars (excluido de Git)."
  type        = string
  sensitive   = true
}

variable "s3_access_key" {
  description = "Usuario del almacenamiento S3 (SeaweedFS)."
  type        = string
  default     = "vaporshelf"
}

variable "s3_secret_key" {
  description = "Secreto del almacenamiento S3. Se define en terraform.tfvars (excluido de Git)."
  type        = string
  sensitive   = true
}

variable "s3_bucket" {
  description = "Bucket donde el catálogo guarda los documentos."
  type        = string
  default     = "vaporshelf-docs"
}
