terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.2.0"
    }
  }
  # Estado local: este módulo crea el propio backend remoto (problema del huevo y
  # la gallina), así que no puede guardarse en él.
}

provider "docker" {
  host = var.docker_host
}

variable "docker_host" {
  type    = string
  default = "unix:///var/run/docker.sock"
}

variable "state_password" {
  description = "Contraseña del PostgreSQL que guarda el estado remoto (en terraform.tfvars)."
  type        = string
  sensitive   = true
}

resource "docker_image" "postgres" {
  name         = "postgres:16-alpine"
  keep_locally = true
}

resource "docker_volume" "tfstate" {
  name = "vaporshelf-tfstate-data"
}

# Servidor de estado remoto con bloqueo; solo escucha en localhost.
resource "docker_container" "tfstate" {
  name    = "vaporshelf-tfstate"
  image   = docker_image.postgres.image_id
  restart = "unless-stopped"

  env = [
    "POSTGRES_USER=tfstate",
    "POSTGRES_PASSWORD=${var.state_password}",
    "POSTGRES_DB=tfstate",
  ]

  ports {
    internal = 5432
    external = 5433
    ip       = "127.0.0.1"
  }

  volumes {
    volume_name    = docker_volume.tfstate.name
    container_path = "/var/lib/postgresql/data"
  }
}

output "backend_conn_str_template" {
  value = "postgres://tfstate:<contraseña>@127.0.0.1:5433/tfstate?sslmode=disable"
}
