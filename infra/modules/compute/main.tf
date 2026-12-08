terraform {
  required_providers {
    docker = { source = "kreuzwerker/docker" }
  }
}

# Huella del código de cada servicio (Dockerfile, dependencias y app/): si cambia
# cualquier archivo, la imagen se reconstruye en el siguiente apply.
locals {
  catalog_dir = "${var.source_root}/catalog_service"
  tracker_dir = "${var.source_root}/tracker_service"

  catalog_files = sort(setunion([for f in fileset(local.catalog_dir, "app/**") : f if !strcontains(f, "__pycache__")], ["Dockerfile", "requirements.txt"]))
  tracker_files = sort(setunion([for f in fileset(local.tracker_dir, "app/**") : f if !strcontains(f, "__pycache__")], ["Dockerfile", "requirements.txt"]))

  catalog_hash = sha1(join("", [for f in local.catalog_files : filesha1("${local.catalog_dir}/${f}")]))
  tracker_hash = sha1(join("", [for f in local.tracker_files : filesha1("${local.tracker_dir}/${f}")]))
}

# Las imágenes se construyen desde los Dockerfiles de producción del Hito 2.
resource "docker_image" "catalog" {
  name = "${var.project}-catalog:local"

  build {
    context = "${var.source_root}/catalog_service"
  }

  # Reconstruye la imagen si cambia el código del servicio.
  triggers = {
    src = local.catalog_hash
  }
}

resource "docker_image" "tracker" {
  name = "${var.project}-tracker:local"

  build {
    context = "${var.source_root}/tracker_service"
  }

  triggers = {
    src = local.tracker_hash
  }
}

# Los servicios están en ambas subredes: la pública para recibir peticiones y la
# privada para llegar a la persistencia. Solo se publica su puerto de API en la
# IP de administración (regla de entrada mínima, como un grupo de seguridad).
resource "docker_container" "catalog" {
  name    = "${var.project}-catalog"
  image   = docker_image.catalog.image_id
  restart = "unless-stopped"
  memory  = 512
  # Docker fija por defecto swap = 2 × memoria; se declara para evitar diferencias falsas.
  memory_swap = 1024

  env = [
    "DATABASE_URL=${var.database_url}",
    "MINIO_ENDPOINT=${var.s3_endpoint}",
    "MINIO_PUBLIC_URL=${var.s3_public_url}",
    "MINIO_ACCESS_KEY=${var.s3_access_key}",
    "MINIO_SECRET_KEY=${var.s3_secret_key}",
    "MINIO_BUCKET=${var.s3_bucket}",
  ]

  networks_advanced {
    name    = var.public_network
    aliases = ["catalog_service"]
  }

  networks_advanced {
    name = var.private_network
  }

  ports {
    internal = 8000
    external = 8000
    ip       = var.admin_ip
  }
}

resource "docker_container" "tracker" {
  name        = "${var.project}-tracker"
  image       = docker_image.tracker.image_id
  restart     = "unless-stopped"
  memory      = 256
  memory_swap = 512

  env = [
    "REDIS_HOST=${var.redis_host}",
    "REDIS_PORT=6379",
    "CATALOG_SERVICE_URL=http://catalog_service:8000",
  ]

  networks_advanced {
    name = var.public_network
  }

  networks_advanced {
    name = var.private_network
  }

  ports {
    internal = 8001
    external = 8001
    ip       = var.admin_ip
  }

  depends_on = [docker_container.catalog]
}
