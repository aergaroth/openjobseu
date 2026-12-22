data "google_project" "current" {}

locals {
  # Wymuszenie deterministycznego URL dla Cloud Run
  run_uri = "https://${var.service_name}-${data.google_project.current.number}.${var.region}.run.app"
}

resource "google_service_account" "scheduler_sa" {
  account_id   = "scheduler-internal"
  display_name = "Cloud Scheduler Internal Caller"
}

resource "google_cloud_tasks_queue" "tick_pipeline" {
  name     = "openjobseu-tick-pipeline"
  location = var.queue_region

  rate_limits {
    max_concurrent_dispatches = 1
    max_dispatches_per_second = 1
  }

  retry_config {
    max_attempts       = 5
    min_backoff        = "30s"
    max_backoff        = "600s"
    max_doublings      = 5
    max_retry_duration = "0s"
  }
}

resource "google_cloud_scheduler_job" "tick_ingestion" {
  name             = "openjobseu-tick-ingestion"
  region           = var.scheduler_region
  schedule         = "0 * * * *" # co godzinę (np. 12:00, 13:00)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tick?group=ingestion"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "ping_ingestion" {
  name             = "openjobseu-ping-ingestion"
  region           = var.scheduler_region
  schedule         = "55 * * * *" # co godzinę (np. 12:55, 13:55)
  time_zone        = "UTC"
  attempt_deadline = "30s"

  http_target {
    http_method = "GET"
    uri         = "${local.run_uri}/health"

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "dorking_discovery" {
  name             = "openjobseu-dorking"
  region           = var.scheduler_region
  schedule         = "15 2 * * *" # o 02:15 w nocy każdego dnia
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/dorking"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "tick_maintenance" {
  name             = "openjobseu-tick-maintenance"
  region           = var.scheduler_region
  schedule         = "5 5 * * *" # o 05:05 rano każdego dnia (przesunięte +1h vs prod 04:05)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tick?group=maintenance"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_company_sources" {
  name             = "openjobseu-discovery-company-sources"
  region           = var.scheduler_region
  schedule         = "10 7 * * *" # o 07:10 rano każdego dnia (przesunięte +1h vs prod 06:10)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/company-sources"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_careers" {
  name             = "openjobseu-discovery-careers"
  region           = var.scheduler_region
  schedule         = "30 7 * * *" # o 07:30 rano każdego dnia (przesunięte +1h vs prod 06:30)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/careers"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_ats_reverse" {
  name             = "openjobseu-discovery-ats-reverse"
  region           = var.scheduler_region
  schedule         = "50 7 * * *" # o 07:50 rano każdego dnia (przesunięte +1h vs prod 06:50)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/ats-reverse"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_guess" {
  name             = "openjobseu-discovery-guess"
  region           = var.scheduler_region
  schedule         = "10 8 * * *" # o 08:10 rano każdego dnia (przesunięte +1h vs prod 07:10)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/guess"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_slug_harvest" {
  name             = "openjobseu-discovery-slug-harvest"
  region           = var.scheduler_region
  schedule         = "20 8 * * *" # o 08:20 rano każdego dnia (przesunięte +1h vs prod 07:20)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/slug-harvest"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "discovery_promote_discovered" {
  name             = "openjobseu-discovery-promote-discovered"
  region           = var.scheduler_region
  schedule         = "30 8 * * *" # o 08:30 rano każdego dnia (przesunięte +1h vs prod 07:30)
  time_zone        = "UTC"
  attempt_deadline = "90s" # covers a cold start (DB bootstrap)

  retry_config {
    retry_count          = 3
    min_backoff_duration = "15s"
  }

  http_target {
    http_method = "POST"
    uri         = "${local.run_uri}/internal/tasks/promote-discovered"

    headers = {
      Content-Type = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}

resource "google_cloud_scheduler_job" "ping_discovery" {
  name             = "openjobseu-ping-discovery"
  region           = var.scheduler_region
  schedule         = "5 7 * * *" # o 07:05 rano każdego dnia (przesunięte +1h vs prod 06:05)
  time_zone        = "UTC"
  attempt_deadline = "30s"

  http_target {
    http_method = "GET"
    uri         = "${local.run_uri}/health"

    oidc_token {
      service_account_email = google_service_account.scheduler_sa.email
      audience              = local.run_uri
    }
  }
}
