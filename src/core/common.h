#ifndef SEIKA_COMMON_H
#define SEIKA_COMMON_H

#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <float.h>

#define RGBA_PIX(data, w, x, y)  ((data) + ((y)*(w)+(x))*4)
#define MASK_PIX(data, w, x, y)  ((data) + ((y)*(w)+(x)))
#define VALID(x, y, w, h)        ((x)>=0 && (x)<(w) && (y)>=0 && (y)<(h))

static inline int   ci(int v, int lo, int hi)   { return v<lo?lo:(v>hi?hi:v); }
static inline float cf(float v, float lo, float hi) { return v<lo?lo:(v>hi?hi:v); }


typedef struct { uint32_t s; } Rng;

static inline void     rng_init (Rng* r, uint32_t seed) { r->s = seed; }
static inline uint32_t rng_u    (Rng* r) { r->s = r->s*1664525u+1013904223u; return r->s; }
static inline int      rng_range(Rng* r, int lo, int hi) {
    return lo + (int)(rng_u(r) % (uint32_t)(hi - lo + 1));
}
static inline float    rng_f    (Rng* r) {
    return (float)(rng_u(r) & 0x7FFFFFFF) / (float)0x7FFFFFFF - 0.5f;
}

#endif