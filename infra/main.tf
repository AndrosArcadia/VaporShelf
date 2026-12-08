# Capa de red: subred pública y subred privada aislada.
module "network" {
  source              = "./modules/network"
  project             = var.project
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
}

# Capa de persistencia: PostgreSQL, Redis y almacenamiento de objetos S3 con volúmenes.
module "database" {
  source               = "./modules/database"
  project              = var.project
  private_network      = module.network.private_network_name
  public_network       = module.network.public_network_name
  admin_ip             = var.admin_ip
  postgres_user        = var.postgres_user
  postgres_db          = var.postgres_db
  postgres_password    = var.postgres_password
  s3_access_key        = var.s3_access_key
  s3_secret_key        = var.s3_secret_key
  seaweedfs_entrypoint = "${path.root}/../seaweedfs/entrypoint.sh"
}

# Capa de cómputo: los microservicios, construidos desde el código del repositorio.
module "compute" {
  source          = "./modules/compute"
  project         = var.project
  public_network  = module.network.public_network_name
  private_network = module.network.private_network_name
  admin_ip        = var.admin_ip
  source_root     = "${path.root}/.."

  database_url  = "postgresql://${var.postgres_user}:${var.postgres_password}@${module.database.postgres_host}:5432/${var.postgres_db}"
  redis_host    = module.database.redis_host
  s3_endpoint   = "${module.database.s3_host}:9000"
  s3_public_url = "http://localhost:9000"
  s3_access_key = var.s3_access_key
  s3_secret_key = var.s3_secret_key
  s3_bucket     = var.s3_bucket
}
