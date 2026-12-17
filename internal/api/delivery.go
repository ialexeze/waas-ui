package api

// Delivery is one delivery of one service, as Record takes it: the JSON
// waas deliver POSTs after each delivery that changed something or failed.
type Delivery struct {
	Environment string `json:"environment"`
	Service     string `json:"service"`
	// Status is success or failure.
	Status string `json:"status"`
	// Outcome is what the delivery did: built, promoted, imported, or
	// proposed in a pull request; "" when it didn't get that far.
	Outcome  string `json:"outcome,omitempty"`
	Duration int    `json:"duration_seconds"`
	// Timestamp is when it was recorded, UTC to the microsecond, no zone:
	// 2006-01-02T15:04:05.000000.
	Timestamp string `json:"timestamp"`
	// Commit is the commit's first seven characters.
	Commit  string `json:"commit_hash"`
	Author  string `json:"commit_author"`
	Message string `json:"commit_message"`
	// RunURL is the CI run's page.
	RunURL   string `json:"run_url"`
	ImageTag string `json:"image_tag"`
	// RunID is the CI's id of the run.
	RunID       string `json:"run_id"`
	TriggeredBy string `json:"triggered_by"`
}
