terraform {
  required_providers {
    docker = { source = "kreuzwerker/docker" }
  }
}

# Subred pública: tiene puerta de enlace hacia el exterior (equivale a una subred
# con ruta por defecto a un Internet Gateway). Solo la usan los servicios expuestos.
resource "docker_network" "public" {
  name     = "${var.project}-public"
  driver   = "bridge"
  internal = false

  # Atributos que Docker rellena por defecto, declarados explícitamente para que
  # 'terraform plan' no muestre diferencias falsas (solo la deriva real).
  attachable = false
  ingress    = false
  ipv6       = false

  ipam_config {
    subnet      = var.public_subnet_cidr
    gateway     = cidrhost(var.public_subnet_cidr, 1)
    aux_address = {}
  }
}

# Subred privada: 'internal = true' elimina la ruta por defecto hacia fuera, así
# que la persistencia no tiene salida ni entrada desde el exterior (como una
# subred privada sin NAT). Solo es alcanzable desde los contenedores conectados.
resource "docker_network" "private" {
  name     = "${var.project}-private"
  driver   = "bridge"
  internal = true

  # Atributos que Docker rellena por defecto, declarados explícitamente para que
  # 'terraform plan' no muestre diferencias falsas (solo la deriva real).
  attachable = false
  ingress    = false
  ipv6       = false

  ipam_config {
    subnet      = var.private_subnet_cidr
    gateway     = cidrhost(var.private_subnet_cidr, 1)
    aux_address = {}
  }
}
