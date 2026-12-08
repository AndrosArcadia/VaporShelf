output "catalog_container" {
  value = docker_container.catalog.name
}

output "tracker_container" {
  value = docker_container.tracker.name
}
