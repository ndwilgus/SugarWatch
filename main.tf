provider "google" {
    credentials = file("/Users/nwilgus/Desktop/SugarWatch/modular-button-445617-v4-e33a931f6c6f.json")
    project     = "modular-button-445617-v4"
    region      = "US"
}

resource "google_storage_bucket" "bg_reading_lake" {
    name    = "bg_readings"
    location    = "US"
    force_destroy = true
}