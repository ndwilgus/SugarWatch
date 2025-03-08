provider "google" {
    credentials = file("/Users/noah.wilgus/Desktop/modular-button-445617-v4-c0d815359fac.json")
    project     = "modular-button-445617-v4"
    region      = "US"
}

resource "google_storage_bucket" "bg_reading_lake" {
    name    = "bg_readings"
    location    = "US"
    force_destroy = true
}

resource "google_bigquery_dataset" "SugarWatch" {
  dataset_id = "SugarWatch"
  location   = "US"
}

resource "google_bigquery_table" "bg_readings_table" {
  dataset_id = google_bigquery_dataset.SugarWatch.dataset_id
  table_id   = "bg_readings"

  schema = <<EOF
[
  {
    "name": "_id",
    "type": "STRING",
    "mode": "REQUIRED"
  },
  {
    "name": "sgv",
    "type": "INTEGER",
    "mode": "NULLABLE"
  },
  {
    "name": "date",
    "type": "TIMESTAMP",
    "mode": "NULLABLE"
  },
  {
    "name": "dateString",
    "type": "STRING",
    "mode": "NULLABLE"
  },
  {
    "name": "trend",
    "type": "INTEGER",
    "mode": "NULLABLE"
  },
  {
    "name": "direction",
    "type": "STRING",
    "mode": "NULLABLE"
  },
  {
    "name": "device",
    "type": "STRING",
    "mode": "NULLABLE"
  },
  {
    "name": "type",
    "type": "STRING",
    "mode": "NULLABLE"
  },
  {
    "name": "utcOffset",
    "type": "INTEGER",
    "mode": "NULLABLE"
  },
  {
    "name": "sysTime",
    "type": "STRING",
    "mode": "NULLABLE"
  }
]
EOF
}