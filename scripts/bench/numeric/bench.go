// Maintained for paslang by Germán Luis Aracil Boned <garacilb@gmail.com>
package main

import (
	"fmt"
	"math"
	"os"
	"strconv"
)

var buf [61000]byte
var used, seed int

func flush() {
	if used > 0 {
		if n, e := os.Stdout.Write(buf[:used]); n != used || e != nil {
			panic("output")
		}
		used = 0
	}
}
func emit(x byte) {
	buf[used] = x
	used++
	if used == len(buf) {
		flush()
	}
}
func header(s string) {
	for i := 0; i < len(s); i++ {
		emit(s[i])
	}
	emit(10)
}

type body struct{ x, y, z, vx, vy, vz, m float64 }

var bodies = [5]body{
	{0.0, 0.0, 0.0, -0.00038766340719874267, -0.0032753590371765707, 0.000023935734080003, 39.47841760435743},
	{4.841431442464721, -1.1603200440274284, -0.10362204447112311, 0.606326392995832, 2.81198684491626, -0.02521836165988763, 0.03769367487038949},
	{8.34336671824458, 4.124798564124305, -0.4035234171143214, -1.0107743461787924, 1.8256623712304119, 0.008415761376584154, 0.011286326131968767},
	{12.894369562139131, -15.111151401698631, -0.22330757889265573, 1.0827910064415354, 0.8687130181696082, -0.010832637401363636, 0.0017237240570597114},
	{15.379697114850917, -25.919314609987964, 0.17925877295037118, 0.979090732243898, 0.5946989986476762, -0.034755955504078104, 0.0020336868699246304},
}

func energy() float64 {
	e := 0.0
	for i, a := range bodies {
		e += 0.5 * a.m * (a.vx*a.vx + a.vy*a.vy + a.vz*a.vz)
		for j := i + 1; j < 5; j++ {
			b := bodies[j]
			dx, dy, dz := a.x-b.x, a.y-b.y, a.z-b.z
			e -= a.m * b.m / math.Sqrt(dx*dx+dy*dy+dz*dz)
		}
	}
	return e
}
func nbody(n int) {
	fmt.Printf("%.9f\n", energy())
	for k := 0; k < n; k++ {
		for i := 0; i < 4; i++ {
			for j := i + 1; j < 5; j++ {
				u, v := &bodies[i], &bodies[j]
				dx, dy, dz := u.x-v.x, u.y-v.y, u.z-v.z
				r2 := dx*dx + dy*dy + dz*dz
				mag := 0.01 / (r2 * math.Sqrt(r2))
				a, b := u.m*mag, v.m*mag
				u.vx -= dx * b
				u.vy -= dy * b
				u.vz -= dz * b
				v.vx += dx * a
				v.vy += dy * a
				v.vz += dz * a
			}
		}
		for i := range bodies {
			u := &bodies[i]
			u.x += 0.01 * u.vx
			u.y += 0.01 * u.vy
			u.z += 0.01 * u.vz
		}
	}
	fmt.Printf("%.9f\n", energy())
}
func multiply(src, dst []float64, transpose bool) {
	for i := range src {
		s := 0.0
		for j, x := range src {
			k := i + j
			offset := i
			if transpose {
				offset = j
			}
			s += x / float64(k*(k+1)/2+offset+1)
		}
		dst[i] = s
	}
}
func spectral(n int) {
	u, v, t := make([]float64, n), make([]float64, n), make([]float64, n)
	for i := range u {
		u[i] = 1
	}
	for r := 0; r < 10; r++ {
		multiply(u, t, false)
		multiply(t, v, true)
		multiply(v, t, false)
		multiply(t, u, true)
	}
	uv, vv := 0.0, 0.0
	for i := range u {
		uv += u[i] * v[i]
		vv += v[i] * v[i]
	}
	fmt.Printf("%.9f\n", math.Sqrt(uv/vv))
}
func mandel(n int) {
	header("P4")
	header(fmt.Sprintf("%d %d", n, n))
	for y := 0; y < n; y++ {
		ci := 2.0*float64(y)/float64(n) - 1.0
		bits := 0
		for x := 0; x < n; x++ {
			cr := 2.0*float64(x)/float64(n) - 1.5
			zr, zi, rr, ii := 0.0, 0.0, 0.0, 0.0
			bits <<= 1
			for i := 0; i < 50; i++ {
				zi = float64(2.0*zr*zi) + ci
				zr = rr - ii + cr
				rr = zr * zr
				ii = zi * zi
				if rr+ii > 4 {
					break
				}
			}
			if rr+ii <= 4 {
				bits++
			}
			if x&7 == 7 {
				emit(byte(bits))
				bits = 0
			}
		}
	}
}
func random(n int, a string, p []float64) {
	for i := 1; i < len(p); i++ {
		p[i] += p[i-1]
	}
	for i := 1; i <= n; i++ {
		seed = (seed*3877 + 29573) % 139968
		r := float64(seed) / 139968.0
		j := 0
		for r >= p[j] {
			j++
		}
		emit(a[j])
		if i%60 == 0 {
			emit(10)
		}
	}
	if n%60 != 0 {
		emit(10)
	}
}
func fasta(n int) {
	seed = 42
	const alu = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"
	header(">ONE Homo sapiens alu")
	for i := 1; i <= 2*n; i++ {
		emit(alu[(i-1)%len(alu)])
		if i%60 == 0 {
			emit(10)
		}
	}
	if (2*n)%60 != 0 {
		emit(10)
	}
	header(">TWO IUB ambiguity codes")
	p := []float64{.27, .12, .12, .27}
	for len(p) < 15 {
		p = append(p, .02)
	}
	random(3*n, "acgtBDHKMNRSVWY", p)
	header(">THREE Homo sapiens frequency")
	random(5*n, "acgt", []float64{.3029549426680, .1979883004921, .1975473066391, .3015094502008})
}
func main() {
	n, e := strconv.Atoi(os.Args[2])
	if e != nil {
		panic(e)
	}
	switch os.Args[1] {
	case "nbody":
		nbody(n)
	case "mandelbrot":
		mandel(n)
	case "spectralnorm":
		spectral(n)
	case "fasta":
		fasta(n)
	default:
		panic("arg")
	}
	flush()
}
