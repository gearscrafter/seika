#ifndef SEIKA_ANALYZER_H
#define SEIKA_ANALYZER_H

#include "common.h"

// ============================================================
// Mask complexity analyzer
// Decides routing: PatchMatch (0), Neural (1), or Hybrid (2)
// based on three signals measured around the mask boundary.
// ============================================================
static float analyzer_tex_variance(
    const uint8_t* img, int w, int h, const uint8_t* mask
) {
    float sum = 0.0f, ssq = 0.0f; int cnt = 0;
    for (int y = 10; y < h-10; y += 4) {
        for (int x = 10; x < w-10; x += 4) {
            if (*MASK_PIX(mask,w,x,y) > 128) continue;
            int near = 0;
            for (int dy = -15; dy <= 15 && !near; dy += 3)
                for (int dx = -15; dx <= 15 && !near; dx += 3)
                    if (VALID(x+dx,y+dy,w,h) && *MASK_PIX(mask,w,x+dx,y+dy) > 128)
                        near = 1;
            if (!near) continue;
            const uint8_t* p = RGBA_PIX(img,w,x,y);
            float l = 0.299f*p[0] + 0.587f*p[1] + 0.114f*p[2];
            sum += l; ssq += l*l; cnt++;
        }
    }
    if (cnt < 2) return 0.0f;
    float mean = sum / cnt, var = ssq / cnt - mean * mean;
    return sqrtf(var > 0.0f ? var : 0.0f);
}


static float analyzer_edge_coherence(
    const uint8_t* img, int w, int h, const uint8_t* mask
) {
    float sc = 0.0f, ss = 0.0f; int cnt = 0;
    for (int y = 1; y < h-1; y += 3) {
        for (int x = 1; x < w-1; x += 3) {
            if (*MASK_PIX(mask,w,x,y) > 128) continue;
            int near = 0;
            for (int dy = -5; dy <= 5 && !near; dy++)
                for (int dx = -5; dx <= 5 && !near; dx++)
                    if (VALID(x+dx,y+dy,w,h) && *MASK_PIX(mask,w,x+dx,y+dy) > 128)
                        near = 1;
            if (!near) continue;
            const uint8_t*pp=RGBA_PIX(img,w,x+1,y), *pm=RGBA_PIX(img,w,x-1,y);
            const uint8_t*qp=RGBA_PIX(img,w,x,y+1), *qm=RGBA_PIX(img,w,x,y-1);
            float gx = (0.299f*pp[0]+0.587f*pp[1]+0.114f*pp[2])
                     - (0.299f*pm[0]+0.587f*pm[1]+0.114f*pm[2]);
            float gy = (0.299f*qp[0]+0.587f*qp[1]+0.114f*qp[2])
                     - (0.299f*qm[0]+0.587f*qm[1]+0.114f*qm[2]);
            if (sqrtf(gx*gx + gy*gy) > 10.0f) {
                float a = atan2f(gy, gx) * 2.0f;
                sc += cosf(a); ss += sinf(a); cnt++;
            }
        }
    }
    if (cnt < 10) return 1.0f;
    return sqrtf(sc*sc + ss*ss) / cnt;
}

static void analyzer_analyze(
    const uint8_t* img, int w, int h, const uint8_t* mask,
    float* mask_ratio, float* tex_var, float* edge_coh, int* strategy
) {
    int masked = 0, total = w * h;
    for (int i = 0; i < total; i++) if (mask[i] > 128) masked++;
    *mask_ratio = (float)masked / total;
    *tex_var    = analyzer_tex_variance(img, w, h, mask);
    *edge_coh   = analyzer_edge_coherence(img, w, h, mask);

    int pm = 0, nn = 0;
    if      (*mask_ratio < 0.08f) pm++; else if (*mask_ratio > 0.20f) nn++;
    if      (*tex_var    < 35.0f) pm++; else if (*tex_var    > 60.0f) nn++;
    if      (*edge_coh   > 0.50f) pm++; else if (*edge_coh   < 0.20f) nn++;
    *strategy = (pm >= 2) ? 0 : (nn >= 2) ? 1 : 2;
}

#endif 