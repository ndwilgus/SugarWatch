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

resource "google_bigquery_table" "raw_treatments_table" {
  dataset_id = google_bigquery_dataset.SugarWatch.dataset_id
  table_id   = "raw_treatments"

  schema = <<EOF
  [
    {
      "name": "_id",
      "type": "STRING",
      "mode": "REQUIRED"
    },
    {
      "name": "insulinType",
      "type": "STRING",
      "mode": "NULLABLE"
    },
    {
      "name": "amount",
      "type": "FLOAT",
      "mode": "NULLABLE"
    },
    {
      "name": "syncIdentifier",
      "type": "STRING",
      "mode": "NULLABLE"
    },
    {
      "name": "automatic",
      "type": "BOOL",
      "mode": "NULLABLE"
    },
    {
      "name": "created_at",
      "type": "TIMESTAMP",
      "mode": "NULLABLE"
    },
    {
      "name": "enteredBy",
      "type": "STRING",
      "mode": "NULLABLE"
    },
    {
      "name": "timestamp",
      "type": "TIMESTAMP",
      "mode": "NULLABLE"
    },
    {
      "name": "duration",
      "type": "FLOAT",
      "mode": "NULLABLE"
    },
    {
      "name": "eventType",
      "type": "STRING",
      "mode": "NULLABLE"
    },
    {
      "name": "absolute",
      "type": "FLOAT",
      "mode": "NULLABLE"
    },
    {
      "name": "temp",
      "type": "STRING",
      "mode": "NULLABLE"
    },
    {
      "name": "rate",
      "type": "FLOAT",
      "mode": "NULLABLE"
    },
    {
      "name": "utcOffset",
      "type": "INT64",
      "mode": "NULLABLE"
    },
    {
      "name": "mills",
      "type": "INT64",
      "mode": "NULLABLE"
    },
    {
      "name": "carbs",
      "type": "FLOAT",
      "mode": "NULLABLE"
    },
    {
      "name": "insulin",
      "type": "FLOAT",
      "mode": "NULLABLE"
    }
  ]
  EOF
  }
