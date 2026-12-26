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

output "github_service_account_email" {
  value = try(google_service_account.github[0].email, null)
}

output "workload_identity_pool" {
  value = try(google_iam_workload_identity_pool.github[0].name, null)
}

output "lab_name_prefix" {
  value = local.name_prefix
}