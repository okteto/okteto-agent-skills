package main

import (
	"database/sql"
	"net/http"
	"os"

	_ "github.com/jackc/pgx/v5/stdlib"
)

// orders reserves the stock in the inventory service and stores the order.
func main() {
	db, err := sql.Open("pgx", os.Getenv("DATABASE_URL"))
	if err != nil {
		panic(err)
	}
	http.HandleFunc("POST /orders", func(w http.ResponseWriter, r *http.Request) {
		res, err := http.Post(os.Getenv("INVENTORY_URL")+"/reserve", "application/json", r.Body)
		if err != nil || res.StatusCode != http.StatusOK {
			http.Error(w, "no stock", http.StatusConflict)
			return
		}
		defer res.Body.Close()
		if _, err := db.ExecContext(r.Context(), "INSERT INTO orders DEFAULT VALUES"); err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusCreated)
	})
	http.ListenAndServe(":8080", nil)
}
