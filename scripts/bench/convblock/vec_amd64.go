// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "simd/archsimd"

type vector = archsimd.Float32x8

func load(x *[8]float32) vector { return archsimd.LoadFloat32x8Array(x) }
func step(x vector, w float32, a vector) vector {
	return x.MulAdd(archsimd.BroadcastFloat32x8(w), a)
}
func store(a vector, dst *[8]float32) { a.StoreArray(dst) }
