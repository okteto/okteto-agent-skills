package main

import (
	"io"
	"net/http"
	"os"
)

// web is the entry point: it sends the orders to the orders service.
func main() {
	http.HandleFunc("POST /orders", func(w http.ResponseWriter, r *http.Request) {
		req, err := http.NewRequestWithContext(r.Context(), http.MethodPost, os.Getenv("ORDERS_URL")+"/orders", r.Body)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadGateway)
			return
		}
		defer res.Body.Close()
		w.WriteHeader(res.StatusCode)
		io.Copy(w, res.Body)
	})
	http.ListenAndServe(":8080", nil)
}
