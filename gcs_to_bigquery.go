package main

import (
	"context"
	"fmt"
	"log"

	"cloud.google.com/go/bigquery"
)

func loadDataFromGCSToBigQuery(gcsObjectURI, projectID, datasetID, tableID string) error {
	ctx := context.Background()
	client, err := bigquery.NewClient(ctx, projectID)
	if err != nil {
		return fmt.Errorf("bigquery.NewClient: %v", err)
	}
	defer client.Close()

	gcsRef := bigquery.NewGCSReference(gcsObjectURI)
	gcsRef.SourceFormat = bigquery.JSON
	gcsRef.AutoDetect = true
	loader := client.Dataset(datasetID).Table(tableID).LoaderFrom(gcsRef)
	loader.WriteDisposition = bigquery.WriteTruncate

	job, err := loader.Run(ctx)
	if err != nil {
		return err
	}
	status, err := job.Wait(ctx)
	if err != nil {
		return err
	}

	if status.Err() != nil {
		return fmt.Errorf("job completed with error: %v", status.Err())
	}

	return nil
}

func main() {
	// gcsObjectURI := "gs://bg_readings/2025/03/07/2025-03-07_16-55-24.jsonl"
	gcsObjectURI := "gs://treatments_lake/2025/03/31/2025-03-31_20-11-12.jsonl"
	//               gs://treatments_lake/2025/03/31/2025-03-31_20-11-12.jsonl
	projectID := "modular-button-445617-v4"
	datasetID := "SugarWatch"
	tableID := "raw_treatments"

	// Load data from GCS to BigQuery
	if err := loadDataFromGCSToBigQuery(gcsObjectURI, projectID, datasetID, tableID); err != nil {
		log.Fatalf("Failed to load data: %v", err)
	}
}