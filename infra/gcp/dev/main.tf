provider "google" {
  project = var.project_id
  region  = var.region
}


resource "google_secret_manager_secret" "serper_api_key" {
  secret_id = "serper-api-key"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "serper_api_key" {
  secret      = google_secret_manager_secret.serper_api_key.id
  secret_data = var.serper_api_key
}

resource "google_secret_manager_secret_iam_member" "cloud_run_serper_api_key" {
  secret_id = google_secret_manager_secret.serper_api_key.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${data.google_service_account.cloud_run_runtime.email}"
}

resource "google_secret_manager_secret" "google_client_secret" {
  secret_id = "google-client-secret"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "google_client_secret" {
  secret      = google_secret_manager_secret.google_client_secret.id
  secret_data = var.google_client_secret
}

resource "google_secret_manager_secret_iam_member" "cloud_run_google_client_secret" {
  secret_id = google_secret_manager_secret.google_client_secret.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${data.google_service_account.cloud_run_runtime.email}"
}

resource "google_secret_manager_secret" "session_secret_key" {
  secret_id = "session-secret-key"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "session_secret_key" {
  secret      = google_secret_manager_secret.session_secret_key.id
  secret_data = var.session_secret_key
}

resource "google_secret_manager_secret_iam_member" "cloud_run_session_secret_key" {
  secret_id = google_secret_manager_secret.session_secret_key.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${data.google_service_account.cloud_run_runtime.email}"
}

resource "google_cloud_run_v2_service" "this" {
  name                = var.service_name
  location            = var.region
  deletion_protection = false

  lifecycle {
    ignore_changes = [template[0].scaling]
  }

  template {

    service_account = data.google_service_account.cloud_run_runtime.email

    timeout = "1800s"

    containers {
      image = var.image

      resources {
        cpu_idle = true
        limits = {
          memory = "1024Mi"
          cpu    = "1000m"
        }
      }

      env {
        name  = "INGESTION_MODE"
        value = "dev"
      }

      env {
        name  = "DB_MODE"
        value = "standard"
      }

      env {
        name = "DATABASE_URL"
        value_source {
          secret_key_ref {
            secret  = "openjobseu-db-url"
            version = "latest"
          }
        }
      }

      env {
        name  = "GOOGLE_CLIENT_ID"
        value = var.google_client_id
      }

      env {
        name = "GOOGLE_CLIENT_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.google_client_secret.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "SESSION_SECRET_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.session_secret_key.secret_id
            version = "latest"
          }
        }
      }

      env {
        name  = "ALLOWED_AUTH_EMAIL"
        value = var.allowed_auth_email
      }

      env {
        name  = "SCHEDULER_SA_EMAIL"
        value = google_service_account.scheduler_sa.email
      }
      env {
        name  = "TICK_TASK_QUEUE_PROJECT"
        value = var.project_id
      }
      env {
        name  = "TICK_TASK_QUEUE_LOCATION"
        value = var.queue_region
      }
      env {
        name  = "TICK_TASK_QUEUE_NAME"
        value = google_cloud_tasks_queue.tick_pipeline.name
      }
      env {
        name  = "BASE_URL"
        value = local.run_uri
      }
      env {
        name  = "TICK_TASK_DISPATCH_DEADLINE"
        value = "1800s"
      }
      env {
        name = "SERPER_API_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.serper_api_key.secret_id
            version = "latest"
          }
        }
      }

      ports {
        container_port = 8000
      }
    }

    scaling {
      min_instance_count = 0
      max_instance_count = 1
    }
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }

  depends_on = [
    google_secret_manager_secret_version.google_client_secret,
    google_secret_manager_secret_version.session_secret_key,
    google_secret_manager_secret_iam_member.cloud_run_google_client_secret,
    google_secret_manager_secret_iam_member.cloud_run_session_secret_key,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "scheduler_invoker" {
  project  = var.project_id
  location = google_cloud_run_v2_service.this.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler_sa.email}"
}

resource "google_project_iam_member" "cloud_run_tasks_enqueuer" {
  project = var.project_id
  role    = "roles/cloudtasks.enqueuer"
  member  = "serviceAccount:${data.google_service_account.cloud_run_runtime.email}"
}

resource "google_service_account_iam_member" "cloud_run_can_act_as_scheduler" {
  service_account_id = google_service_account.scheduler_sa.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${data.google_service_account.cloud_run_runtime.email}"
}
