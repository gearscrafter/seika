#ifndef SEIKA_PATCHMATCH_H
#define SEIKA_PATCHMATCH_H

#include "../core/common.h"
#include "../core/nnf.h"
#include "../seika.h"
#include <limits.h>

static inline float dist_to_weight(float dist) {
    return expf(-dist * 0.0002f);
}

static int* compute_distance_field(const uint8_t* mask, int w, int h) {
    int* df = (int*)malloc(w * h * sizeof(int));
    for (int i = 0; i < w*h; i++)
        df[i] = (mask[i] > 128) ? INT_MAX : 0;

    int changed = 1;
    while (changed) {
        changed = 0;
        for (int y=1;y<h-1;y++) for (int x=1;x<w-1;x++) {
            if (!df[y*w+x]) continue;
            int mn = df[y*w+x];
            if (df[(y-1)*w+x]<mn) mn=df[(y-1)*w+x];
            if (df[(y+1)*w+x]<mn) mn=df[(y+1)*w+x];
            if (df[y*w+x-1]  <mn) mn=df[y*w+x-1];
            if (df[y*w+x+1]  <mn) mn=df[y*w+x+1];
            if (mn!=INT_MAX && df[y*w+x]>mn+1){ df[y*w+x]=mn+1; changed=1; }
        }
        for (int y=h-2;y>=1;y--) for (int x=w-2;x>=1;x--) {
            if (!df[y*w+x]) continue;
            int mn = df[y*w+x];
            if (df[(y-1)*w+x]<mn) mn=df[(y-1)*w+x];
            if (df[(y+1)*w+x]<mn) mn=df[(y+1)*w+x];
            if (df[y*w+x-1]  <mn) mn=df[y*w+x-1];
            if (df[y*w+x+1]  <mn) mn=df[y*w+x+1];
            if (mn!=INT_MAX && df[y*w+x]>mn+1){ df[y*w+x]=mn+1; changed=1; }
        }
    }
    return df;
}

static void em_expectation(
    NNF* nnf, const uint8_t* img, const uint8_t* mask,
    int w, int h, int hp,
    float* vote_rgb, float* vote_w
) {
    for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
        NNFEntry* e = nnf_at(nnf,x,y);
        if (e->dist >= 1e8f) continue;
        float wt = dist_to_weight(e->dist);
        int sx=x+e->dx, sy=y+e->dy;
        for (int dy=-hp;dy<=hp;dy++) for (int dx=-hp;dx<=hp;dx++) {
            int sx2=sx+dx,sy2=sy+dy, tx=x+dx,ty=y+dy;
            if (!VALID(sx2,sy2,w,h)||!VALID(tx,ty,w,h)) continue;
            if (*MASK_PIX(mask,w,tx, ty) <=128) continue;
            if (*MASK_PIX(mask,w,sx2,sy2)> 128) continue;
            const uint8_t* sp=RGBA_PIX(img,w,sx2,sy2);
            int idx=ty*w+tx;
            vote_rgb[idx*3+0]+=wt*sp[0];
            vote_rgb[idx*3+1]+=wt*sp[1];
            vote_rgb[idx*3+2]+=wt*sp[2];
            vote_w[idx]+=wt;
        }
    }
}

static void em_expectation_bwd(
    NNF* nnf_bwd, const uint8_t* img, const uint8_t* mask,
    int w, int h, int hp,
    float* vote_rgb, float* vote_w
) {
    for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
        if (*MASK_PIX(mask,w,x,y)>128) continue;
        NNFEntry* e = nnf_at(nnf_bwd,x,y);
        if (e->dist >= 1e8f) continue;
        if (e->dx == 0 && e->dy == 0 && e->dist == 0.0f) continue;
        float wt = dist_to_weight(e->dist);
        int hx=x+e->dx, hy=y+e->dy;
        if (!VALID(hx,hy,w,h)) continue;
        for (int dy=-hp;dy<=hp;dy++) for (int dx=-hp;dx<=hp;dx++) {
            int sx2=x+dx,sy2=y+dy, tx=hx+dx,ty=hy+dy;
            if (!VALID(sx2,sy2,w,h)||!VALID(tx,ty,w,h)) continue;
            if (*MASK_PIX(mask,w,tx, ty) <=128) continue;
            if (*MASK_PIX(mask,w,sx2,sy2)> 128) continue;
            const uint8_t* sp=RGBA_PIX(img,w,sx2,sy2);
            int idx=ty*w+tx;
            vote_rgb[idx*3+0]+=wt*sp[0];
            vote_rgb[idx*3+1]+=wt*sp[1];
            vote_rgb[idx*3+2]+=wt*sp[2];
            vote_w[idx]+=wt;
        }
    }
}

static void em_maximization(
    uint8_t* out, const uint8_t* mask, int w, int h,
    const float* vote_rgb, const float* vote_w
) {
    for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
        if (*MASK_PIX(mask,w,x,y)<=128) continue;
        int idx=y*w+x;
        if (vote_w[idx]>0.0f) {
            uint8_t* op=RGBA_PIX(out,w,x,y);
            op[0]=(uint8_t)ci((int)(vote_rgb[idx*3+0]/vote_w[idx]+0.5f),0,255);
            op[1]=(uint8_t)ci((int)(vote_rgb[idx*3+1]/vote_w[idx]+0.5f),0,255);
            op[2]=(uint8_t)ci((int)(vote_rgb[idx*3+2]/vote_w[idx]+0.5f),0,255);
        }
    }
}


static void best_patch_reconstruct(
    NNF* nnf, uint8_t* out, const uint8_t* mask, int w, int h, int hp
) {
    uint8_t* tmp = (uint8_t*)malloc(w*h*4);
    memcpy(tmp, out, w*h*4);
    for (int y=hp;y<h-hp;y++) for (int x=hp;x<w-hp;x++) {
        if (*MASK_PIX(mask,w,x,y)<=128) continue;
        NNFEntry* e = nnf_at(nnf,x,y);
        int sx=ci(x+e->dx,hp,w-hp-1), sy=ci(y+e->dy,hp,h-hp-1);
        memcpy(RGBA_PIX(tmp,w,x,y), RGBA_PIX(out,w,sx,sy), 4);
    }
    memcpy(out, tmp, w*h*4);
    free(tmp);
}

static void seam_blend(
    uint8_t* out, const uint8_t* src,
    const uint8_t* mask, const int* dist_field,
    int w, int h, int blend_radius
) {
    for (int y=1;y<h-1;y++) for (int x=1;x<w-1;x++) {
        int layer = dist_field[y*w+x];
        if (layer <= 0 || layer > blend_radius) continue;
        float alpha = (float)(layer-1) / (float)(blend_radius);
        float sum[3]={0}; int cnt=0;
        for (int dy=-1;dy<=1;dy++) for (int dx=-1;dx<=1;dx++) {
            if (!dx&&!dy) continue;
            int nx=x+dx,ny=y+dy;
            if (!VALID(nx,ny,w,h)) continue;
            if (*MASK_PIX(mask,w,nx,ny)<=128) {
                const uint8_t* np=RGBA_PIX(src,w,nx,ny);
                sum[0]+=np[0]; sum[1]+=np[1]; sum[2]+=np[2]; cnt++;
            }
        }
        if (cnt>0) {
            uint8_t* op=RGBA_PIX(out,w,x,y);
            op[0]=(uint8_t)ci((int)((1-alpha)*sum[0]/cnt + alpha*op[0]+0.5f),0,255);
            op[1]=(uint8_t)ci((int)((1-alpha)*sum[1]/cnt + alpha*op[1]+0.5f),0,255);
            op[2]=(uint8_t)ci((int)((1-alpha)*sum[2]/cnt + alpha*op[2]+0.5f),0,255);
        }
    }
}


static void patchmatch_inpaint_scale(
    const uint8_t* src, uint8_t* out,
    const uint8_t* mask, int w, int h,
    const SeikaConfig* cfg, Rng* rng,
    int outer_hint
) {
    int hp = cfg->patch_size / 2;

    memcpy(out, src, w*h*4);
    for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
        if (*MASK_PIX(mask,w,x,y)<=128) continue;
        for (int r=1;r<w+h;r++) {
            int found=0;
            for (int dy=-r;dy<=r&&!found;dy++) for (int dx=-r;dx<=r&&!found;dx++) {
                if (abs(dx)!=r&&abs(dy)!=r) continue;
                int nx=x+dx,ny=y+dy;
                if (!VALID(nx,ny,w,h)) continue;
                if (*MASK_PIX(mask,w,nx,ny)<=128) {
                    memcpy(RGBA_PIX(out,w,x,y),RGBA_PIX(src,w,nx,ny),4);
                    found=1;
                }
            }
            if (found) break;
        }
    }

    int* dist_field = compute_distance_field(mask, w, h);

    int max_layer = 0;
    for (int i=0;i<w*h;i++)
        if (dist_field[i]!=INT_MAX && dist_field[i]>max_layer)
            max_layer=dist_field[i];

    int outer;
    if (outer_hint > 0) {
        outer = outer_hint;
    } else {
        outer = 3;
        if (max_layer > 10) outer = 4;
        if (max_layer > 20) outer = 5;
    }

    uint8_t* needs_search = (uint8_t*)calloc(w*h, 1);
    for (int y=0;y<h;y++) for (int x=0;x<w;x++)
        for (int dy=-hp;dy<=hp&&!needs_search[y*w+x];dy++)
            for (int dx=-hp;dx<=hp&&!needs_search[y*w+x];dx++) {
                int ny=y+dy,nx=x+dx;
                if (VALID(nx,ny,w,h)&&*MASK_PIX(mask,w,nx,ny)>128)
                    needs_search[y*w+x]=1;
            }

    NNF nnf_fwd = nnf_new(w, h);
    nnf_init_random(&nnf_fwd, out, w, h, mask, hp, rng, 0);
    NNF nnf_bwd = nnf_new(w, h);
    nnf_init_random(&nnf_bwd, out, w, h, mask, hp, rng, 1);

    for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
        if (!needs_search[y*w+x]) {
            NNFEntry* e;
            e=nnf_at(&nnf_fwd,x,y); e->dx=0;e->dy=0;e->dist=0.0f;
            e=nnf_at(&nnf_bwd,x,y); e->dx=0;e->dy=0;e->dist=0.0f;
            continue;
        }
        { NNFEntry* e=nnf_at(&nnf_fwd,x,y);
          int sx=x+e->dx,sy=y+e->dy;
          if (VALID(sx,sy,w,h)) e->dist=nnf_ssd(out,w,h,out,w,h,mask,w,h,x,y,sx,sy,hp); }
        if (*MASK_PIX(mask,w,x,y)<=128) {
            NNFEntry* e=nnf_at(&nnf_bwd,x,y);
            int sx=x+e->dx,sy=y+e->dy;
            if (VALID(sx,sy,w,h)) e->dist=nnf_ssd(out,w,h,out,w,h,mask,w,h,x,y,sx,sy,hp);
        }
    }

    float* vote_rgb = (float*)malloc(w*h*3*sizeof(float));
    float* vote_w   = (float*)malloc(w*h  *sizeof(float));

    for (int outer_iter=0; outer_iter<outer; outer_iter++) {

        for (int y=0;y<h;y++) for (int x=0;x<w;x++)
            if (!needs_search[y*w+x]) {
                NNFEntry* e;
                e=nnf_at(&nnf_fwd,x,y); e->dx=0;e->dy=0;e->dist=0.0f;
                e=nnf_at(&nnf_bwd,x,y); e->dx=0;e->dy=0;e->dist=0.0f;
            }

        for (int i=0;i<cfg->iterations;i++) {
            nnf_propagate    (&nnf_fwd,out,w,h,mask,hp,i%2==1,0);
            nnf_random_search(&nnf_fwd,out,w,h,mask,hp,cfg->random_search_radius,rng,0);
        }
        for (int i=0;i<cfg->iterations;i++) {
            nnf_propagate    (&nnf_bwd,out,w,h,mask,hp,i%2==1,1);
            nnf_random_search(&nnf_bwd,out,w,h,mask,hp,cfg->random_search_radius,rng,1);
        }

        memset(vote_rgb,0,w*h*3*sizeof(float));
        memset(vote_w,  0,w*h  *sizeof(float));
        em_expectation    (&nnf_fwd, out, mask, w, h, hp, vote_rgb, vote_w);
        em_expectation_bwd(&nnf_bwd, out, mask, w, h, hp, vote_rgb, vote_w);
        em_maximization(out, mask, w, h, vote_rgb, vote_w);

        for (int y=0;y<h;y++) for (int x=0;x<w;x++) {
            if (!needs_search[y*w+x]) continue;
            { NNFEntry* e=nnf_at(&nnf_fwd,x,y);
              int sx=x+e->dx,sy=y+e->dy;
              if (VALID(sx,sy,w,h)) e->dist=nnf_ssd(out,w,h,out,w,h,mask,w,h,x,y,sx,sy,hp); }
            if (*MASK_PIX(mask,w,x,y)<=128) {
                NNFEntry* e=nnf_at(&nnf_bwd,x,y);
                int sx=x+e->dx,sy=y+e->dy;
                if (VALID(sx,sy,w,h)) e->dist=nnf_ssd(out,w,h,out,w,h,mask,w,h,x,y,sx,sy,hp);
            }
        }
    }

    free(vote_rgb); free(vote_w);
    free(needs_search);
    nnf_free(&nnf_fwd); nnf_free(&nnf_bwd);

    seam_blend(out, src, mask, dist_field, w, h, 3);
    free(dist_field);

    for (int i=0;i<w*h;i++)
        if (mask[i]<=128) memcpy(&out[i*4],&src[i*4],4);
}

#endif