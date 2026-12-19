// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
package main

import "simd/archsimd"

type vector = [2]archsimd.Float32x4

func load(x *[8]float32) vector {
	return vector{archsimd.LoadFloat32x4(x[:4]), archsimd.LoadFloat32x4(x[4:])}
}
func step(x vector, w float32, a vector) vector {
	y := archsimd.BroadcastFloat32x4(w)
	return vector{x[0].MulAdd(y, a[0]), x[1].MulAdd(y, a[1])}
}
func sum(a vector) float32 {
	var v [4]float32
	a[0].Add(a[1]).StoreArray(&v)
	return (v[0] + v[1]) + (v[2] + v[3])
}
