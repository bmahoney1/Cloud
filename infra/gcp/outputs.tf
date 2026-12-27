output "artifact_registry_location" {
  value = google_artifact_registry_repository.api.location
}

output "artifact_registry_repository" {
  value = google_artifact_registry_repository.api.repository_id
}

output "image_base" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.api.repository_id}/lab-api"
}

output "gke_cluster_name" {
  value = google_container_cluster.gke.name
}

output "gke_location" {
  value = google_container_cluster.gke.location
}

output "lab_name_prefix" {
  value = local.name_prefix
}
