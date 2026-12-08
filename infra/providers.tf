terraform {
  required_version = ">= 1.6"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.2.0"
    }
  }

  # Estado remoto en PostgreSQL (creado por bootstrap/): el backend 'pg' bloquea
  # el estado con advisory locks, evitando que dos 'apply' simultáneos lo corrompan.
  # La cadena de conexión (con credenciales) se pasa en 'backend.hcl', excluido de Git.
  backend "pg" {}
}

# La "nube privada propia" es el motor Docker del anfitrión, controlado por su API.
provider "docker" {
  host = var.docker_host
}
