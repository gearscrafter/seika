#ifndef SEIKA_MELDING_H
#define SEIKA_MELDING_H

#include "../core/common.h"

// ============================================================
// Image Melding — Darabi et al., SIGGRAPH 2012
//
// Estimates per-patch gain (α) and bias (β) per channel so that:
//   output ≈ α * source_patch + β
//
// ============================================================

typedef struct { float gain[3]; float bias[3]; } GainBias;

// Estimate gain+bias by least-squares fit over known pixels in the patch.
static GainBias melding_estimate(
    const uint8_t* src, int sw, int sh,
    const uint8_t* dst, int dw, int dh,
    const uint8_t* mask, int mw, int mh,
    int sx, int sy, int dx, int dy, int hp
) {
    GainBias gb;
    for (int c = 0; c < 3; c++) {
        float ss=0, sd=0, s=0, d=0; int n=0;
        for (int dy2=-hp; dy2<=hp; dy2++) {
            for (int dx2=-hp; dx2<=hp; dx2++) {
                int spx=sx+dx2, spy=sy+dy2, dpx=dx+dx2, dpy=dy+dy2;
                if (!VALID(spx,spy,sw,sh) || !VALID(dpx,dpy,dw,dh)) continue;
                if (VALID(dpx,dpy,mw,mh) && *MASK_PIX(mask,mw,dpx,dpy) > 128) continue;
                float sv = RGBA_PIX(src,sw,spx,spy)[c] / 255.0f;
                float dv = RGBA_PIX(dst,dw,dpx,dpy)[c] / 255.0f;
                ss+=sv*sv; sd+=sv*dv; s+=sv; d+=dv; n++;
            }
        }
        if (n > 2) {
            float den = n*ss - s*s;
            if (fabsf(den) > 1e-8f) {
                gb.gain[c] = (n*sd - s*d) / den;
                gb.bias[c] = (d - gb.gain[c]*s) / n;
            } else {
                gb.gain[c] = 1.0f;
                gb.bias[c] = (d - s) / n;
            }
            gb.gain[c] = cf(gb.gain[c], 0.5f, 2.0f);
            gb.bias[c] = cf(gb.bias[c], -0.5f, 0.5f);
        } else {
            gb.gain[c] = 1.0f; gb.bias[c] = 0.0f;
        }
    }
    return gb;
}

// Apply gain+bias: writes only to masked output pixels within the patch.
static void melding_apply(
    const uint8_t* src, int sw, int sh,
    uint8_t* out, int ow, int oh,
    const uint8_t* mask, int mw, int mh,
    int sx, int sy, int dx, int dy, int hp,
    const GainBias* gb
) {
    for (int dy2=-hp; dy2<=hp; dy2++) {
        for (int dx2=-hp; dx2<=hp; dx2++) {
            int spx=sx+dx2, spy=sy+dy2, opx=dx+dx2, opy=dy+dy2;
            if (!VALID(spx,spy,sw,sh) || !VALID(opx,opy,ow,oh)) continue;
            if (VALID(opx,opy,mw,mh) && *MASK_PIX(mask,mw,opx,opy) <= 128) continue;
            const uint8_t* sp = RGBA_PIX(src,sw,spx,spy);
            uint8_t*       op = RGBA_PIX(out,ow,opx,opy);
            for (int c = 0; c < 3; c++) {
                int v = (int)((gb->gain[c]*(sp[c]/255.0f) + gb->bias[c]) * 255.0f);
                op[c] = (uint8_t)(v < 0 ? 0 : (v > 255 ? 255 : v));
            }
            op[3] = sp[3];
        }
    }
}

#endif