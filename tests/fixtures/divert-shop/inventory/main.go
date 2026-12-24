package main

import "net/http"

// inventory calls no other service and has no database.
func main() {
	http.HandleFunc("POST /reserve", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
	http.ListenAndServe(":8080", nil)
}
