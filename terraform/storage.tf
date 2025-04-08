resource "google_storage_bucket" "bg_reading_lake" {
    name    = "bg_readings"
    location    = "US"
    force_destroy = true
}

resource "google_storage_bucket" "treatments_lake" {
    name    = "treatments_lake"
    location    = "US"
    force_destroy = true
}

resource "google_storage_bucket" "funktion_bucket" {
  name          = "funktion_code"
  location      = "US"
  force_destroy = true
}