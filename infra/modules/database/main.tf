terraform {
  required_providers {
    docker = { source = "kreuzwerker/docker" }
  }
}

resource "docker_image" "postgres" {
  name         = "postgres:16-alpine"
  keep_locally = true
}

resource "docker_image" "redis" {
  name         = "redis:7-alpine"
  keep_locally = true
}

# Misma versión fijada por digest que en compose.yaml.
resource "docker_image" "seaweedfs" {
  name         = "chrislusf/seaweedfs:4.55@sha256:7ca46aeae2f223b37e5d91593c17ab37738eec6df6ab69b48a0487f7643342b9"
  keep_locally = true
}

# Almacenamiento en bloque persistente: sobrevive a la recreación de los contenedores.
resource "docker_volume" "postgres" {
  name = "${var.project}-postgres-data"
}

resource "docker_volume" "redis" {
  name = "${var.project}-redis-data"
}

resource "docker_volume" "seaweedfs" {
  name = "${var.project}-seaweedfs-data"
}

# PostgreSQL solo en la subred privada y sin puertos publicados: equivale a un
# grupo de seguridad que solo admite tráfico desde la subred de cómputo.
resource "docker_container" "postgres" {
  name    = "${var.project}-postgres"
  image   = docker_image.postgres.image_id
  restart = "unless-stopped"

  env = [
    "POSTGRES_USER=${var.postgres_user}",
    "POSTGRES_PASSWORD=${var.postgres_password}",
    "POSTGRES_DB=${var.postgres_db}",
  ]

  networks_advanced {
    name    = var.private_network
    aliases = ["postgres"]
  }

  volumes {
    volume_name    = docker_volume.postgres.name
    container_path = "/var/lib/postgresql/data"
  }

  healthcheck {
    test     = ["CMD-SHELL", "pg_isready -U ${var.postgres_user} -d ${var.postgres_db}"]
    interval = "5s"
    timeout  = "5s"
    retries  = 5
  }
}

resource "docker_container" "redis" {
  name    = "${var.project}-redis"
  image   = docker_image.redis.image_id
  restart = "unless-stopped"
  command = ["redis-server", "--appendonly", "yes"]

  networks_advanced {
    name    = var.private_network
    aliases = ["redis"]
  }

  volumes {
    volume_name    = docker_volume.redis.name
    container_path = "/data"
  }
}

# El almacenamiento de objetos necesita la subred pública porque los clientes
# descargan los documentos con URLs prefirmadas; solo se publica el endpoint S3.
resource "docker_container" "seaweedfs" {
  name       = "${var.project}-seaweedfs"
  image      = docker_image.seaweedfs.image_id
  restart    = "unless-stopped"
  entrypoint = ["/bin/sh", "/etc/seaweedfs/entrypoint.sh"]

  env = [
    "MINIO_ROOT_USER=${var.s3_access_key}",
    "MINIO_ROOT_PASSWORD=${var.s3_secret_key}",
  ]

  upload {
    file    = "/etc/seaweedfs/entrypoint.sh"
    content = file(var.seaweedfs_entrypoint)
  }

  networks_advanced {
    name    = var.private_network
    aliases = ["seaweedfs"]
  }

  networks_advanced {
    name = var.public_network
  }

  ports {
    internal = 9000
    external = 9000
    ip       = var.admin_ip
  }

  volumes {
    volume_name    = docker_volume.seaweedfs.name
    container_path = "/data"
  }
}
