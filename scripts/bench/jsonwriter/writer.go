// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import (
	"bytes"
	"encoding/json/jsontext"
	"fmt"
	"os"
	"strconv"
	"time"
)

// WriteToken checks UTF-8 and duplicate names. I-JSON also excludes noncharacters.
func token(s string) jsontext.Token {
	for _, r := range s {
		if r >= 0xfdd0 && (r <= 0xfdef || r&0xffff >= 0xfffe) {
			panic("noncharacter")
		}
	}
	return jsontext.String(s)
}
func write(w *jsontext.Encoder, t jsontext.Token) {
	if err := w.WriteToken(t); err != nil {
		panic(err)
	}
}
func group(w *jsontext.Encoder, keys, values []string) {
	write(w, jsontext.BeginObject)
	for i, k := range keys {
		write(w, token(k))
		write(w, token(values[i]))
	}
	write(w, jsontext.EndObject)
}

func encode(w *jsontext.Encoder, keys, values []string, nested bool) {
	if !nested {
		group(w, keys, values)
		return
	}
	write(w, jsontext.BeginObject)
	write(w, jsontext.String("source"))
	group(w, keys[:6], values[:6])
	write(w, jsontext.String("target"))
	group(w, keys[6:], values[6:])
	write(w, jsontext.EndObject)
}

func main() {
	rounds, err := strconv.Atoi(os.Args[1])
	if err != nil {
		panic(err)
	}
	nested := os.Args[2] == "nested"
	var keys [12]string
	var values [24]string
	for i := range keys {
		keys[i] = os.Args[3+2*i]
		values[i] = os.Args[4+2*i]
		values[i+12] = values[i]
	}
	var buf bytes.Buffer
	var s []byte
	w := jsontext.NewEncoder(&buf)
	hash := 0
	start := time.Now()
	for r := 0; r < rounds; r++ {
		buf.Reset()
		shift := r % 12
		encode(w, keys[:], values[shift:shift+12], nested)
		s = append(s[:0], buf.Bytes()...)
		hash += len(s) + int(s[r&255])
		if rounds <= 12 {
			fmt.Print(string(s))
		}
	}
	fmt.Println(hash, time.Since(start).Nanoseconds())
}
