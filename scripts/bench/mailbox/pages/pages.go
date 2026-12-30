// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"encoding/json"
	"fmt"
	"os"
)

func page(first int) []byte {
	rows := make([]map[string]any, 64)
	for i := range rows {
		id := first + i
		body := "received"
		if id&7 == 0 {
			body = "new \"message\""
		}
		rows[i] = map[string]any{
			"body":   body,
			"id":     id,
			"sender": "test@example.org",
			"size":   64 + (id & 255),
			"time":   1700000000 + id,
		}
	}
	text, err := json.Marshal(rows)
	if err != nil {
		panic(err)
	}
	return text
}

func main() {
	count := 4096
	if len(os.Args) > 1 {
		count = 32
	}
	total := 0
	for i := 0; i < count; i++ {
		text := page((i & 31) * 64)
		if count == 32 {
			fmt.Println(string(text))
		}
		total += len(text) + int(text[i])
	}
	fmt.Println(total)
}
