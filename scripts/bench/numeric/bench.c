// Maintained for paslang by Germán Luis Aracil Boned <garacilb@gmail.com>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef int64_t I;
typedef struct {
  double x, y, z, vx, vy, vz, m;
} Body;
static Body bodies[] = {
    {0.0, 0.0, 0.0, -0.00038766340719874267, -0.0032753590371765707,
     0.000023935734080003, 39.47841760435743},
    {4.841431442464721, -1.1603200440274284, -0.10362204447112311,
     0.606326392995832, 2.81198684491626, -0.02521836165988763,
     0.03769367487038949},
    {8.34336671824458, 4.124798564124305, -0.4035234171143214,
     -1.0107743461787924, 1.8256623712304119, 0.008415761376584154,
     0.011286326131968767},
    {12.894369562139131, -15.111151401698631, -0.22330757889265573,
     1.0827910064415354, 0.8687130181696082, -0.010832637401363636,
     0.0017237240570597114},
    {15.379697114850917, -25.919314609987964, 0.17925877295037118,
     0.979090732243898, 0.5946989986476762, -0.034755955504078104,
     0.0020336868699246304}};
static unsigned char buf[61000];
static I used, seed;
static void flush_bytes(void) {
  I w = 0;
  while (w < used) {
    ssize_t n = write(1, buf + w, used - w);
    if (n <= 0)
      exit(2);
    w += n;
  }
  used = 0;
}
static inline void emit(unsigned char b) {
  buf[used++] = b;
  if (used == 61000)
    flush_bytes();
}
static void header(const char *s) {
  while (*s)
    emit(*s++);
  emit(10);
}
static double energy(void) {
  double e = 0;
  for (I i = 0; i < 5; i++) {
    Body a = bodies[i];
    e += 0.5 * a.m * (a.vx * a.vx + a.vy * a.vy + a.vz * a.vz);
    for (I j = i + 1; j < 5; j++) {
      Body b = bodies[j];
      double dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
      e -= a.m * b.m / sqrt(dx * dx + dy * dy + dz * dz);
    }
  }
  return e;
}
static void nbody(I n) {
  printf("%.9f\n", energy());
  for (I k = 0; k < n; k++) {
    for (I i = 0; i < 4; i++)
      for (I j = i + 1; j < 5; j++) {
        Body *u = &bodies[i], *v = &bodies[j];
        double dx = u->x - v->x, dy = u->y - v->y, dz = u->z - v->z;
        double r2 = dx * dx + dy * dy + dz * dz, mag = 0.01 / (r2 * sqrt(r2)),
               a = u->m * mag, b = v->m * mag;
        u->vx -= dx * b;
        u->vy -= dy * b;
        u->vz -= dz * b;
        v->vx += dx * a;
        v->vy += dy * a;
        v->vz += dz * a;
      }
    for (I i = 0; i < 5; i++) {
      Body *u = &bodies[i];
      u->x += 0.01 * u->vx;
      u->y += 0.01 * u->vy;
      u->z += 0.01 * u->vz;
    }
  }
  printf("%.9f\n", energy());
}
static void multiply(I n, const double *src, double *dst, int transpose) {
  for (I i = 0; i < n; i++) {
    double s = 0;
    for (I j = 0; j < n; j++) {
      I k = i + j;
      s += src[j] / (double)(k * (k + 1) / 2 + (transpose ? j : i) + 1);
    }
    dst[i] = s;
  }
}
static void spectralnorm(I n) {
  double *u = calloc(n, sizeof(double)), *v = calloc(n, sizeof(double)),
         *tmp = calloc(n, sizeof(double));
  if (!u || !v || !tmp)
    exit(2);
  for (I i = 0; i < n; i++)
    u[i] = 1;
  for (I r = 0; r < 10; r++) {
    multiply(n, u, tmp, 0);
    multiply(n, tmp, v, 1);
    multiply(n, v, tmp, 0);
    multiply(n, tmp, u, 1);
  }
  double uv = 0, vv = 0;
  for (I i = 0; i < n; i++) {
    uv += u[i] * v[i];
    vv += v[i] * v[i];
  }
  printf("%.9f\n", sqrt(uv / vv));
  free(u);
  free(v);
  free(tmp);
}
static void mandelbrot(I n) {
  if (n % 8)
    exit(2);
  char dims[64];
  snprintf(dims, sizeof(dims), "%lld %lld", (long long)n, (long long)n);
  header("P4");
  header(dims);
  for (I y = 0; y < n; y++) {
    double ci = 2.0 * y / n - 1.0;
    I bits = 0;
    for (I x = 0; x < n; x++) {
      double cr = 2.0 * x / n - 1.5, zr = 0, zi = 0, rr = 0, ii = 0;
      bits <<= 1;
      for (I i = 0; i < 50; i++) {
        zi = 2.0 * zr * zi + ci;
        zr = rr - ii + cr;
        rr = zr * zr;
        ii = zi * zi;
        if (rr + ii > 4.0)
          break;
      }
      if (rr + ii <= 4.0)
        bits++;
      if ((x & 7) == 7) {
        emit(bits);
        bits = 0;
      }
    }
  }
}
static void random_lines(I count, const char *alphabet, double *probs, I len) {
  for (I i = 1; i < len; i++)
    probs[i] += probs[i - 1];
  for (I i = 1; i <= count; i++) {
    seed = (seed * 3877 + 29573) % 139968;
    double r = seed / 139968.0;
    I j = 0;
    while (r >= probs[j])
      j++;
    emit(alphabet[j]);
    if (i % 60 == 0)
      emit(10);
  }
  if (count % 60)
    emit(10);
}
static void fasta(I n) {
  static const char alu[] =
      "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTC"
      "AGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCG"
      "TGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGG"
      "AGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";
  seed = 42;
  header(">ONE Homo sapiens alu");
  for (I i = 1; i <= 2 * n; i++) {
    emit(alu[(i - 1) % (sizeof(alu) - 1)]);
    if (i % 60 == 0)
      emit(10);
  }
  if ((2 * n) % 60)
    emit(10);
  header(">TWO IUB ambiguity codes");
  double p[15] = {0.27, 0.12, 0.12, 0.27};
  for (I i = 4; i < 15; i++)
    p[i] = 0.02;
  random_lines(3 * n, "acgtBDHKMNRSVWY", p, 15);
  header(">THREE Homo sapiens frequency");
  double q[] = {0.3029549426680, 0.1979883004921, 0.1975473066391,
                0.3015094502008};
  random_lines(5 * n, "acgt", q, 4);
}
int main(int argc, char **argv) {
  if (argc != 3)
    return 2;
  I n = atoll(argv[2]);
  if (!strcmp(argv[1], "nbody"))
    nbody(n);
  else if (!strcmp(argv[1], "spectralnorm"))
    spectralnorm(n);
  else if (!strcmp(argv[1], "mandelbrot"))
    mandelbrot(n);
  else if (!strcmp(argv[1], "fasta"))
    fasta(n);
  else
    return 2;
  flush_bytes();
  return 0;
}
