// Maintained for paslang by Germán Luis Aracil Boned <garacilb@gmail.com>
use std::io::{self, Write};

struct Output {
    buf: [u8; 61000],
    used: usize,
    out: io::StdoutLock<'static>,
}
impl Output {
    fn flush_bytes(&mut self) {
        self.out.write_all(&self.buf[..self.used]).unwrap();
        self.used = 0;
    }
    #[inline]
    fn emit(&mut self, b: u8) {
        self.buf[self.used] = b;
        self.used += 1;
        if self.used == 61000 {
            self.flush_bytes();
        }
    }
    fn header(&mut self, s: &str) {
        for b in s.bytes() {
            self.emit(b);
        }
        self.emit(10);
    }
}
#[derive(Clone, Copy)]
struct Body {
    x: f64,
    y: f64,
    z: f64,
    vx: f64,
    vy: f64,
    vz: f64,
    m: f64,
}
fn energy(bodies: &[Body; 5]) -> f64 {
    let mut e = 0.0;
    for i in 0..5 {
        let a = bodies[i];
        e += 0.5 * a.m * (a.vx * a.vx + a.vy * a.vy + a.vz * a.vz);
        for j in i + 1..5 {
            let b = bodies[j];
            let (dx, dy, dz) = (a.x - b.x, a.y - b.y, a.z - b.z);
            e -= a.m * b.m / (dx * dx + dy * dy + dz * dz).sqrt();
        }
    }
    e
}
fn nbody(n: usize) {
    let mut bodies = [
        Body {
            x: 0.0,
            y: 0.0,
            z: 0.0,
            vx: -0.00038766340719874267,
            vy: -0.0032753590371765707,
            vz: 0.000023935734080003,
            m: 39.47841760435743,
        },
        Body {
            x: 4.841431442464721,
            y: -1.1603200440274284,
            z: -0.10362204447112311,
            vx: 0.606326392995832,
            vy: 2.81198684491626,
            vz: -0.02521836165988763,
            m: 0.03769367487038949,
        },
        Body {
            x: 8.34336671824458,
            y: 4.124798564124305,
            z: -0.4035234171143214,
            vx: -1.0107743461787924,
            vy: 1.8256623712304119,
            vz: 0.008415761376584154,
            m: 0.011286326131968767,
        },
        Body {
            x: 12.894369562139131,
            y: -15.111151401698631,
            z: -0.22330757889265573,
            vx: 1.0827910064415354,
            vy: 0.8687130181696082,
            vz: -0.010832637401363636,
            m: 0.0017237240570597114,
        },
        Body {
            x: 15.379697114850917,
            y: -25.919314609987964,
            z: 0.17925877295037118,
            vx: 0.979090732243898,
            vy: 0.5946989986476762,
            vz: -0.034755955504078104,
            m: 0.0020336868699246304,
        },
    ];
    println!("{:.9}", energy(&bodies));
    for _ in 0..n {
        for i in 0..4 {
            for j in i + 1..5 {
                let (left, right) = bodies.split_at_mut(j);
                let (u, v) = (&mut left[i], &mut right[0]);
                let (dx, dy, dz) = (u.x - v.x, u.y - v.y, u.z - v.z);
                let r2 = dx * dx + dy * dy + dz * dz;
                let mag = 0.01 / (r2 * r2.sqrt());
                let (a, b) = (u.m * mag, v.m * mag);
                u.vx -= dx * b;
                u.vy -= dy * b;
                u.vz -= dz * b;
                v.vx += dx * a;
                v.vy += dy * a;
                v.vz += dz * a;
            }
        }
        for u in &mut bodies {
            u.x += 0.01 * u.vx;
            u.y += 0.01 * u.vy;
            u.z += 0.01 * u.vz;
        }
    }
    println!("{:.9}", energy(&bodies));
}
fn multiply(src: &[f64], dst: &mut [f64], transpose: bool) {
    for i in 0..src.len() {
        let mut s = 0.0;
        for j in 0..src.len() {
            let k = i + j;
            let offset = if transpose { j } else { i };
            s += src[j] / ((k * (k + 1) / 2 + offset + 1) as f64);
        }
        dst[i] = s;
    }
}
fn spectralnorm(n: usize) {
    let mut u = vec![1.0; n];
    let mut v = vec![0.0; n];
    let mut tmp = vec![0.0; n];
    for _ in 0..10 {
        multiply(&u, &mut tmp, false);
        multiply(&tmp, &mut v, true);
        multiply(&v, &mut tmp, false);
        multiply(&tmp, &mut u, true);
    }
    let (mut uv, mut vv) = (0.0, 0.0);
    for i in 0..n {
        uv += u[i] * v[i];
        vv += v[i] * v[i];
    }
    println!("{:.9}", (uv / vv).sqrt());
}
fn mandelbrot(n: usize, out: &mut Output) {
    assert_eq!(n % 8, 0);
    out.header("P4");
    out.header(&format!("{n} {n}"));
    for y in 0..n {
        let ci = 2.0 * y as f64 / n as f64 - 1.0;
        let mut bits = 0usize;
        for x in 0..n {
            let cr = 2.0 * x as f64 / n as f64 - 1.5;
            let (mut zr, mut zi, mut rr, mut ii) = (0.0, 0.0, 0.0, 0.0);
            bits <<= 1;
            for _ in 0..50 {
                zi = 2.0 * zr * zi + ci;
                zr = rr - ii + cr;
                rr = zr * zr;
                ii = zi * zi;
                if rr + ii > 4.0 {
                    break;
                }
            }
            if rr + ii <= 4.0 {
                bits += 1;
            }
            if (x & 7) == 7 {
                out.emit(bits as u8);
                bits = 0;
            }
        }
    }
}
fn random_lines(
    count: usize,
    alphabet: &[u8],
    probs: &mut [f64],
    seed: &mut i64,
    out: &mut Output,
) {
    for i in 1..probs.len() {
        probs[i] += probs[i - 1];
    }
    for i in 1..=count {
        *seed = (*seed * 3877 + 29573) % 139968;
        let r = *seed as f64 / 139968.0;
        let mut j = 0;
        while r >= probs[j] {
            j += 1;
        }
        out.emit(alphabet[j]);
        if i % 60 == 0 {
            out.emit(10);
        }
    }
    if count % 60 != 0 {
        out.emit(10);
    }
}
fn fasta(n: usize, out: &mut Output) {
    let alu=b"GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";
    let mut seed = 42;
    out.header(">ONE Homo sapiens alu");
    for i in 1..=2 * n {
        out.emit(alu[(i - 1) % alu.len()]);
        if i % 60 == 0 {
            out.emit(10);
        }
    }
    if (2 * n) % 60 != 0 {
        out.emit(10);
    }
    out.header(">TWO IUB ambiguity codes");
    let mut p = [0.02; 15];
    p[..4].copy_from_slice(&[0.27, 0.12, 0.12, 0.27]);
    random_lines(3 * n, b"acgtBDHKMNRSVWY", &mut p, &mut seed, out);
    out.header(">THREE Homo sapiens frequency");
    let mut q = [
        0.3029549426680,
        0.1979883004921,
        0.1975473066391,
        0.3015094502008,
    ];
    random_lines(5 * n, b"acgt", &mut q, &mut seed, out);
}
fn main() {
    let args: Vec<_> = std::env::args().collect();
    let n = args[2].parse().unwrap();
    let mut out = Output {
        buf: [0; 61000],
        used: 0,
        out: io::stdout().lock(),
    };
    match args[1].as_str() {
        "nbody" => nbody(n),
        "spectralnorm" => spectralnorm(n),
        "mandelbrot" => mandelbrot(n, &mut out),
        "fasta" => fasta(n, &mut out),
        _ => std::process::exit(2),
    }
    out.flush_bytes();
}
