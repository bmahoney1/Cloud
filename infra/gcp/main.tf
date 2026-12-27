resource "google_artifact_registry_repository" "api" {
  location      = var.region
  repository_id = "lab-api-${var.env}"
  description   = "Multi-cloud lab API images"
  format        = "DOCKER"
  labels        = local.labels
}

resource "google_container_cluster" "gke" {
  name = "gke-${local.name_prefix}"
  # A zone (not a region) keeps this to one node instead of one per zone
  location = var.zone

  initial_node_count = var.node_count

  # Allow the destroy workflow to delete the cluster
  deletion_protection = false

  node_config {
    machine_type    = var.machine_type
    disk_size_gb    = 30
    disk_type       = "pd-standard"
    service_account = var.node_service_account
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]
    labels = local.labels
    metadata = {
      disable-legacy-endpoints = "true"
    }
  }

  workload_identity_config {
    # GCP: pods use KSA -> GSA binding (contrast with AWS IRSA trust on OIDC issuer)
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  ip_allocation_policy {}

  resource_labels = local.labels
}

# Workload Identity: Kubernetes SA lab-workloads/lab-api can impersonate this GSA when annotated
resource "google_service_account" "lab_api" {
  account_id   = "lab-api-${var.env}"
  display_name = "Lab API workload (${var.env})"
}

resource "google_service_account_iam_member" "lab_api_wi" {
  service_account_id = google_service_account.lab_api.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[lab-workloads/lab-api]"

  # The workload pool only exists once a cluster with Workload Identity exists
  depends_on = [google_container_cluster.gke]
}
