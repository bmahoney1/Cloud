resource "google_artifact_registry_repository" "api" {
  location      = var.region
  repository_id = "lab-api-${var.env}"
  description   = "Multi-cloud lab API images"
  format        = "DOCKER"
  labels        = local.labels
}

resource "google_container_cluster" "gke" {
  name     = "gke-${local.name_prefix}"
  location = var.region

  # Sprint-sized cluster; autoscaling can be enabled later
  remove_default_node_pool = true
  initial_node_count       = 1

  workload_identity_config {
    # GCP: pods use KSA -> GSA binding (contrast with AWS IRSA trust on OIDC issuer)
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  ip_allocation_policy {}

  resource_labels = local.labels
}

resource "google_container_node_pool" "primary" {
  name       = "primary"
  location   = var.region
  cluster    = google_container_cluster.gke.name
  node_count = var.node_count

  node_config {
    machine_type = var.machine_type
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]
    labels = local.labels
    metadata = {
      disable-legacy-endpoints = "true"
    }
  }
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
}

# GitHub Actions Workload Identity Federation — no JSON key in repo
resource "google_iam_workload_identity_pool" "github" {
  count                     = var.github_repository != "" ? 1 : 0
  workload_identity_pool_id = "github-${var.env}"
  display_name              = "GitHub Actions ${var.env}"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  count                              = var.github_repository != "" ? 1 : 0
  workload_identity_pool_id          = google_iam_workload_identity_pool.github[0].workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.actor"      = "assertion.actor"
    "attribute.repository" = "assertion.repository"
    "attribute.environment" = "assertion.environment"
  }

  attribute_condition = "assertion.repository == \"${var.github_repository}\""
}

resource "google_service_account" "github" {
  count        = var.github_repository != "" ? 1 : 0
  account_id   = "github-${var.env}"
  display_name = "GitHub Actions deploy ${var.env}"
}

resource "google_service_account_iam_member" "github_wif" {
  count              = var.github_repository != "" ? 1 : 0
  service_account_id = google_service_account.github[0].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github[0].name}/attribute.repository/${var.github_repository}"
}

resource "google_project_iam_member" "github_artifact_writer" {
  count   = var.github_repository != "" ? 1 : 0
  project = var.project_id
  role    = "roles/artifactregistry.writer"
  member  = "serviceAccount:${google_service_account.github[0].email}"
}

resource "google_project_iam_member" "github_gke_developer" {
  count   = var.github_repository != "" ? 1 : 0
  project = var.project_id
  role    = "roles/container.developer"
  member  = "serviceAccount:${google_service_account.github[0].email}"
}