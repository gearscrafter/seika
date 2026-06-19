#ifndef SEIKA_PYRAMID_H
#define SEIKA_PYRAMID_H

#include "../core/common.h"

// ============================================================
// Multi-scale pyramid
//
// Runs PatchMatch at coarse resolution first to establish global
// coherence, then refines at each finer scale.
// ============================================================

typedef struct {
    uint8_t* rgba;
    uint8_t* mask;
    int w, h;
} PyramidLevel;

static PyramidLevel pyramid_down(const PyramidLevel* s) {
    PyramidLevel d;
    d.w = s->w > 1 ? s->w / 2 : 1;
    d.h = s->h > 1 ? s->h / 2 : 1;
    d.rgba = (uint8_t*)malloc(d.w * d.h * 4);
    d.mask = (uint8_t*)malloc(d.w * d.h);

    for (int y = 0; y < d.h; y++) {
        for (int x = 0; x < d.w; x++) {
            int sx = x*2, sy = y*2;
            for (int c = 0; c < 4; c++) {
                float sum = 0.0f; int cnt = 0;
                for (int dy = 0; dy < 2; dy++)
                    for (int ddx = 0; ddx < 2; ddx++) {
                        int px=sx+ddx, py=sy+dy;
                        if (px < s->w && py < s->h) {
                            sum += RGBA_PIX(s->rgba, s->w, px, py)[c]; cnt++;
                        }
                    }
                RGBA_PIX(d.rgba, d.w, x, y)[c] = (uint8_t)(sum / cnt);
            }
            uint8_t m = 0;
            for (int dy = 0; dy < 2; dy++)
                for (int ddx = 0; ddx < 2; ddx++) {
                    int px=sx+ddx, py=sy+dy;
                    if (px < s->w && py < s->h) {
                        uint8_t mv = *MASK_PIX(s->mask, s->w, px, py);
                        if (mv > m) m = mv;
                    }
                }
            *MASK_PIX(d.mask, d.w, x, y) = m;
        }
    }
    return d;
}

static uint8_t* pyramid_up_rgba(
    const uint8_t* src, int sw, int sh, int tw, int th
) {
    uint8_t* dst = (uint8_t*)malloc(tw * th * 4);
    for (int y = 0; y < th; y++) {
        for (int x = 0; x < tw; x++) {
            float fx = (x + 0.5f) * sw / tw - 0.5f;
            float fy = (y + 0.5f) * sh / th - 0.5f;
            int x0 = ci((int)fx, 0, sw-1), y0 = ci((int)fy, 0, sh-1);
            int x1 = x0+1 < sw ? x0+1 : x0;
            int y1 = y0+1 < sh ? y0+1 : y0;
            float wx = fx - x0, wy = fy - y0;
            for (int c = 0; c < 4; c++) {
                float v = RGBA_PIX(src,sw,x0,y0)[c] * (1-wx) * (1-wy)
                        + RGBA_PIX(src,sw,x1,y0)[c] * wx     * (1-wy)
                        + RGBA_PIX(src,sw,x0,y1)[c] * (1-wx) * wy
                        + RGBA_PIX(src,sw,x1,y1)[c] * wx     * wy;
                RGBA_PIX(dst,tw,x,y)[c] = (uint8_t)v;
            }
        }
    }
    return dst;
}

static inline void pyramid_free(PyramidLevel* lv) {
    free(lv->rgba); lv->rgba = NULL;
    free(lv->mask); lv->mask = NULL;
}

#endif