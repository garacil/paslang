// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "simd/archsimd"

type vector = archsimd.Float32x8

func load(x *[8]float32) vector { return archsimd.LoadFloat32x8Array(x) }
func step(x vector, w float32, a vector) vector {
	return x.MulAdd(archsimd.BroadcastFloat32x8(w), a)
}
func sum(a vector) float32 {
	var v [4]float32
	a.GetLo().Add(a.GetHi()).StoreArray(&v)
	return (v[0] + v[1]) + (v[2] + v[3])
}
