resource "google_storage_bucket_object" "treamtents_to_gcs_zip" {
  name   = "treatments_to_gcs.zip"
  bucket = "funktion_code"
  source = "../treatments_to_gcs.zip"  # must be zipped manually or via a `null_resource`
}

resource "google_cloudfunctions2_function" "treatments_to_gcs" {
  name        = "treatments-to-gcs"
  location    = "us-central1"
  
  build_config {
    runtime     = "go121"
    entry_point = "GetTreatmentData"
    source {
      storage_source {
        bucket = google_storage_bucket.funktion_bucket.name
        object = google_storage_bucket_object.treamtents_to_gcs_zip.name
      }
    }
  }

  service_config {
    available_memory   = "256M"
    timeout_seconds    = 60
    ingress_settings   = "ALLOW_ALL"
  }
}

resource "google_cloudfunctions2_function_iam_member" "unauthenticated_invoker" {
  project        = google_cloudfunctions2_function.treatments_to_gcs.project
  location       = google_cloudfunctions2_function.treatments_to_gcs.location
  cloud_function = google_cloudfunctions2_function.treatments_to_gcs.name

  role   = "roles/cloudfunctions.invoker"
  member = "allUsers"
}

resource "google_cloud_scheduler_job" "treatment_data_cron" {
  name     = "trigger-get-treatment-data"
  region = "us-central1"

  schedule  = "0 7 */3 * *" # every 3 days at 7am UTC
  time_zone = "UTC"

  http_target {
    http_method = "GET"
    uri         = google_cloudfunctions2_function.treatments_to_gcs.service_config[0].uri
  }

  description = "Triggers the GetTreatmentData function every 3 days"
}