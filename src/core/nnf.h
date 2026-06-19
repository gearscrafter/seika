#ifndef SEIKA_NNF_H
#define SEIKA_NNF_H

#include "common.h"

// ============================================================
// Nearest Neighbor Field
// Each pixel stores the best matching offset (dx,dy) and SSD.
// ============================================================

typedef struct { int16_t dx, dy; float dist; } NNFEntry;
typedef struct { NNFEntry* e; int w, h; } NNF;

static inline NNF nnf_new(int w, int h) {
    NNF n; n.w = w; n.h = h;
    n.e = (NNFEntry*)malloc(w * h * sizeof(NNFEntry));
    for (int i = 0; i < w*h; i++) {
        n.e[i].dx = 0; n.e[i].dy = 0; n.e[i].dist = FLT_MAX;
    }
    return n;
}
static inline void      nnf_free(NNF* n) { free(n->e); n->e = NULL; }
static inline NNFEntry* nnf_at  (NNF* n, int x, int y) { return &n->e[y*n->w+x]; }

static float nnf_ssd(
    const uint8_t* A, int aw, int ah,
    const uint8_t* B, int bw, int bh,
    const uint8_t* mask, int mw, int mh,
    int ax, int ay, int bx, int by, int hp
) {
    float s = 0.0f; int cnt = 0;
    for (int dy = -hp; dy <= hp; dy++) {
        for (int dx = -hp; dx <= hp; dx++) {
            int ax2=ax+dx, ay2=ay+dy, bx2=bx+dx, by2=by+dy;
            if (!VALID(ax2,ay2,aw,ah)||!VALID(bx2,by2,bw,bh)){s+=1e6f;continue;}
            if (VALID(ax2,ay2,mw,mh)&&*MASK_PIX(mask,mw,ax2,ay2)>128) continue;
            const uint8_t* pa = RGBA_PIX(A,aw,ax2,ay2);
            const uint8_t* pb = RGBA_PIX(B,bw,bx2,by2);
            for (int c=0; c<3; c++){float d=(float)pa[c]-(float)pb[c];s+=d*d;}
            cnt++;
        }
    }
    return cnt > 0 ? s/cnt : 1e9f;
}


static void nnf_init_random(NNF* n, const uint8_t* img,
    int w, int h, const uint8_t* mask, int hp, Rng* rng,
    int target_wants_mask
) {
    for (int y = 0; y < n->h; y++) for (int x = 0; x < n->w; x++) {
        int sx, sy, t = 0;
        do {
            sx = rng_range(rng, hp, w-hp-1);
            sy = rng_range(rng, hp, h-hp-1);
            t++;
        } while (t < 30 &&
            (target_wants_mask
                ? *MASK_PIX(mask,w,sx,sy) <= 128
                : *MASK_PIX(mask,w,sx,sy) >  128));
        NNFEntry* e = nnf_at(n,x,y);
        e->dx = (int16_t)(sx-x);
        e->dy = (int16_t)(sy-y);
        e->dist = FLT_MAX;
    }
}

static void nnf_propagate(
    NNF* n, const uint8_t* src, int w, int h,
    const uint8_t* mask, int hp, int rev,
    int target_wants_mask
) {
    int step = rev ? -1 : 1;
    int x0=rev?n->w-1:0, xe=rev?-1:n->w;
    int y0=rev?n->h-1:0, ye=rev?-1:n->h;

    for (int y=y0; y!=ye; y+=step) {
        for (int x=x0; x!=xe; x+=step) {
            NNFEntry* cur = nnf_at(n, x, y);
            float best=cur->dist; int bdx=cur->dx, bdy=cur->dy;
            int nbs[2][2]={{x-step,y},{x,y-step}};
            for (int k=0; k<2; k++) {
                int nx=nbs[k][0], ny=nbs[k][1];
                if (!VALID(nx,ny,n->w,n->h)) continue;
                NNFEntry* nb = nnf_at(n, nx, ny);
                int sx=x+nb->dx, sy=y+nb->dy;
                if (!VALID(sx,sy,w,h)) continue;
                // Accept candidate only if mask matches desired direction
                int cand_masked = (*MASK_PIX(mask,w,sx,sy)>128) ? 1 : 0;
                if (cand_masked != (target_wants_mask!=0)) continue;
                float d = nnf_ssd(src,w,h, src,w,h, mask,w,h, x,y, sx,sy, hp);
                if (d < best){ best=d; bdx=nb->dx; bdy=nb->dy; }
            }
            cur->dx=(int16_t)bdx; cur->dy=(int16_t)bdy; cur->dist=best;
        }
    }
}


static void nnf_random_search(
    NNF* n, const uint8_t* src, int w, int h,
    const uint8_t* mask, int hp, int sr, Rng* rng,
    int target_wants_mask
) {
    for (int y=0; y<n->h; y++) {
        for (int x=0; x<n->w; x++) {
            NNFEntry* cur = nnf_at(n, x, y);
            int radius = sr;
            while (radius >= 1) {
                int sx=ci(x+cur->dx+(int)(rng_f(rng)*2.0f*radius), hp, w-hp-1);
                int sy=ci(y+cur->dy+(int)(rng_f(rng)*2.0f*radius), hp, h-hp-1);
                int cand_masked = (*MASK_PIX(mask,w,sx,sy)>128) ? 1 : 0;
                if (cand_masked == (target_wants_mask!=0)) {
                    float d = nnf_ssd(src,w,h, src,w,h, mask,w,h, x,y, sx,sy, hp);
                    if (d < cur->dist) {
                        cur->dx=(int16_t)(sx-x); cur->dy=(int16_t)(sy-y);
                        cur->dist=d;
                    }
                }
                radius /= 2;
            }
        }
    }
}

#endif