package function

import (
    "fmt"
    "log"
    "net/http"
    "io/ioutil"
    "cloud.google.com/go/storage"
    "context"
	"time"
	"bytes"
	"encoding/json"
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
	
	return blood_glucose_readings, nil
}

func convertJSONToJSONL(jsonData []byte) ([]byte, error) {
	var data []map[string]interface{}
	if err := json.Unmarshal(jsonData, &data); err != nil {
		return nil, fmt.Errorf("error unmarshalling JSON data: %v", err)
	}

	var buffer bytes.Buffer
	for _, item := range data {
		line, err := json.Marshal(item)
		if err != nil {
			return nil, err
		}
		buffer.Write(line)
		buffer.WriteString("\n")
	}

	return buffer.Bytes(), nil
}

func uploadToGCS(bucket_name string, file_path string, bg_data []byte) {
	ctx := context.Background()
	gcs_client, err := storage.NewClient(ctx)
	if err != nil {
		log.Fatal(err)
	}
	defer gcs_client.Close()

	wc := gcs_client.Bucket(bucket_name).Object(file_path).NewWriter(ctx)

	_, err = wc.Write(bg_data)
	if err != nil {
		log.Fatal(err)
	}

	err = wc.Close()
	if err != nil {
		log.Fatal(err)
	}

	fmt.Println("Data uploaded to GCS!")
}

func GetTreatmentData(w http.ResponseWriter, r *http.Request) {
	now := time.Now()
	yearsAgo := 0
	monthsAgo := 0
	daysAgo := -3
	timeRange := now.AddDate(yearsAgo, monthsAgo, daysAgo).Format("2006-01-02")

	url := fmt.Sprintf("https://hv35b780-noah-wilgus-guest.t1pal.com/api/v1/treatments?count=9999999999&find[timestamp][$gte]=%s", timeRange)

	fmt.Println(url)

	blood_glucose_readings, err := fetchBloodGlucoseReadings(url)
	if err != nil {
		log.Fatalf("Error: %v", err)
	}

	formatted_blood_glucose_readings, err := convertJSONToJSONL(blood_glucose_readings)
	if err != nil {
		log.Fatalf("Failed to convert JSON to JSONL: %v", err)
	}

	bucketName := "treatments_lake"
	year := now.Year()
	month := int(now.Month())
	day := now.Day()
	formattedTime := now.Format("2006-01-02_15-04-05")
	filePath := fmt.Sprintf("%d/%02d/%02d/%s.jsonl", year, month, day, formattedTime)
	
	uploadToGCS(bucketName, filePath, formatted_blood_glucose_readings)
}