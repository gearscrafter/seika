#include "seika.h"

#include "core/common.h"
#include "core/analyzer.h"
#include "algorithms/pyramid.h"
#include "algorithms/patchmatch.h"


SEIKA_EXPORT int seika_analyze(
    const uint8_t* rgba_image, const uint8_t* mask,
    int width, int height, SeikaComplexity* out
) {
    if (!rgba_image || !mask || !out) return SEIKA_ERR_NULL_INPUT;
    if (width <= 0 || height <= 0)    return SEIKA_ERR_INVALID_SIZE;

    analyzer_analyze(
        rgba_image, width, height, mask,
        &out->mask_ratio,
        &out->texture_variance,
        &out->edge_coherence,
        &out->recommended_strategy
    );
    return SEIKA_OK;
}


SEIKA_EXPORT int seika_inpaint(
    const uint8_t* rgba_image, const uint8_t* mask,
    int width, int height,
    const SeikaConfig* config, uint8_t* out_rgba
) {
    if (!rgba_image || !mask || !config || !out_rgba) return SEIKA_ERR_NULL_INPUT;
    if (width <= 0 || height <= 0)                    return SEIKA_ERR_INVALID_SIZE;
    if (config->patch_size < 3 || config->patch_size % 2 == 0)
        return SEIKA_ERR_INVALID_CFG;

    Rng rng; rng_init(&rng, 42);

    if (config->use_multi_scale && config->pyramid_levels > 1) {
        int lv = config->pyramid_levels;
        PyramidLevel* pyr = (PyramidLevel*)malloc(lv * sizeof(PyramidLevel));

        pyr[0].w = width; pyr[0].h = height;
        pyr[0].rgba = (uint8_t*)malloc(width * height * 4);
        pyr[0].mask = (uint8_t*)malloc(width * height);
        memcpy(pyr[0].rgba, rgba_image, width * height * 4);
        memcpy(pyr[0].mask, mask,       width * height);
        for (int i = 1; i < lv; i++) pyr[i] = pyramid_down(&pyr[i-1]);

        for (int i = 0; i < lv/2; i++) {
            PyramidLevel t = pyr[i]; pyr[i] = pyr[lv-1-i]; pyr[lv-1-i] = t;
        }

        uint8_t *cur = NULL, *cmask = NULL; int cw = 0, ch = 0;
        for (int i = 0; i < lv; i++) {
            int lw = pyr[i].w, lh = pyr[i].h;
            if (i == 0) {
                cur   = (uint8_t*)malloc(lw * lh * 4);
                cmask = (uint8_t*)malloc(lw * lh);
                memcpy(cur,   pyr[i].rgba, lw * lh * 4);
                memcpy(cmask, pyr[i].mask, lw * lh);
            } else {
                uint8_t* up = pyramid_up_rgba(cur, cw, ch, lw, lh);
                free(cur); cur = up;
                free(cmask); cmask = (uint8_t*)malloc(lw * lh);
                memcpy(cmask, pyr[i].mask, lw * lh);
                for (int j = 0; j < lw * lh; j++)
                    if (cmask[j] <= 128) memcpy(&cur[j*4], &pyr[i].rgba[j*4], 4);
            }
            cw = lw; ch = lh;

            SeikaConfig c2 = *config;
            c2.iterations = c2.iterations - i > 2 ? c2.iterations - i : 2;

            int outer_hint = 3 + 2 * (lv - 1 - i);

            uint8_t* o = (uint8_t*)malloc(lw * lh * 4);
            patchmatch_inpaint_scale(cur, o, cmask, lw, lh, &c2, &rng, outer_hint);
            free(cur); cur = o;
        }

        memcpy(out_rgba, cur, width * height * 4);
        for (int i = 0; i < width * height; i++)
            if (mask[i] <= 128) memcpy(&out_rgba[i*4], &rgba_image[i*4], 4);

        free(cur); free(cmask);
        for (int i = 0; i < lv; i++) pyramid_free(&pyr[i]);
        free(pyr);

    } else {
        patchmatch_inpaint_scale(rgba_image, out_rgba, mask,
            width, height, &config[0], &rng, 0);

        for (int i = 0; i < width * height; i++)
            if (mask[i] <= 128) memcpy(&out_rgba[i*4], &rgba_image[i*4], 4);
    }

    return SEIKA_OK;
}


SEIKA_EXPORT SeikaConfig seika_config_fast(void) {
    SeikaConfig c;
    c.patch_size = 5;  c.iterations = 2;   c.random_search_radius = 100;
    c.use_multi_scale = 0; c.pyramid_levels = 1;
    c.use_affine_invariant = 0; c.use_image_melding = 0;
    c.use_criminisi_order = 0;  c.use_fourier_constraint = 0;
    c.texture_variance_threshold = 50.0f;
    return c;
}

SEIKA_EXPORT SeikaConfig seika_config_balanced(void) {
    SeikaConfig c;
    c.patch_size = 7;  c.iterations = 5;   c.random_search_radius = 200;
    c.use_multi_scale = 1; c.pyramid_levels = 3;
    c.use_affine_invariant = 0; c.use_image_melding = 1;
    c.use_criminisi_order = 1;  c.use_fourier_constraint = 0;
    c.texture_variance_threshold = 30.0f;
    return c;
}

SEIKA_EXPORT SeikaConfig seika_config_quality(void) {
    SeikaConfig c;
    c.patch_size = 9;  c.iterations = 8;   c.random_search_radius = 300;
    c.use_multi_scale = 1; c.pyramid_levels = 4;
    c.use_affine_invariant = 0; c.use_image_melding = 1;
    c.use_criminisi_order = 1;  c.use_fourier_constraint = 0;
    c.texture_variance_threshold = 20.0f;
    return c;
}

SEIKA_EXPORT const char* seika_version(void) {
    return "seika/0.1.0";
}