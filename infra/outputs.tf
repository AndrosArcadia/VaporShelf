output "public_network" {
  description = "Subred pública."
  value       = module.network.public_network_name
}

output "private_network" {
  description = "Subred privada (sin salida al exterior)."
  value       = module.network.private_network_name
}

output "catalog_url" {
  description = "Endpoint del Catalog & Identity Service."
  value       = "http://${var.admin_ip}:8000"
}

output "tracker_url" {
  description = "Endpoint del Reading Tracker Service."
  value       = "http://${var.admin_ip}:8001"
}
