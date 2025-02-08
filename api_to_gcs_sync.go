package main

import (
    "fmt"
    "log"
    "net/http"
    "io/ioutil"
    "cloud.google.com/go/storage"
    "context"
	"time"
)

func fetchBloodGlucoseReadings(url string) ([]byte, error) {
	client := &http.Client{}

	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/json")

	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	blood_glucose_readings, err := ioutil.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}
	
	// fmt.Println("Fetched Data:", string(blood_glucose_readings))
	return blood_glucose_readings, nil
}

func uploadToGCS(bucket_name string, file_path string, blood_glucose_readings []byte) {
	ctx := context.Background()
	gcs_client, err := storage.NewClient(ctx)
	if err != nil {
		log.Fatal(err)
	}
	defer gcs_client.Close()

	wc := gcs_client.Bucket(bucket_name).Object(file_path).NewWriter(ctx)

	_, err = wc.Write(blood_glucose_readings)
	if err != nil {
		log.Fatal(err)
	}

	err = wc.Close()
	if err != nil {
		log.Fatal(err)
	}

	fmt.Println("Data uploaded to GCS!")
}

func main() {
	now := time.Now()
	oneWeekAgo := now.AddDate(-1, 0, 0).Format("2006-01-02")

	url := fmt.Sprintf("https://hv35b780-noah-wilgus-guest.t1pal.com/api/v1/entries?count=500000&find[dateString][$gte]=%s", oneWeekAgo)

	blood_glucose_readings, err := fetchBloodGlucoseReadings(url)
	if err != nil {
		log.Fatalf("Error: %v", err)
	}

	bucketName := "bg_readings"
	year := now.Year()
	month := int(now.Month())
	day := now.Day()
	formattedTime := now.Format("2006-01-02_15-04-05")
	filePath := fmt.Sprintf("%d/%02d/%02d/%s.json", year, month, day, formattedTime)

	uploadToGCS(bucketName, filePath, blood_glucose_readings)
}