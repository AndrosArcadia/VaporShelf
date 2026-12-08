output "postgres_host" {
  value = "postgres"
}

output "redis_host" {
  value = "redis"
}

output "s3_host" {
  value = "seaweedfs"
}

output "postgres_container" {
  value = docker_container.postgres.name
}
