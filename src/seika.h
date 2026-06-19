#ifndef SEIKA_H
#define SEIKA_H

#include <stdint.h>
#include <stddef.h>

#ifndef SEIKA_EXPORT
  #ifdef __APPLE__
    #define SEIKA_EXPORT \
      __attribute__((visibility("default"))) \
      __attribute__((used))
  #elif defined(_WIN32)
    #define SEIKA_EXPORT __declspec(dllexport)
  #else
    #define SEIKA_EXPORT __attribute__((visibility("default")))
  #endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define SEIKA_OK                0
#define SEIKA_ERR_NULL_INPUT   -1
#define SEIKA_ERR_INVALID_SIZE -2
#define SEIKA_ERR_INVALID_CFG  -3
#define SEIKA_ERR_ALLOC        -4
#define SEIKA_ERR_INTERNAL     -5

typedef struct {
  int   patch_size;
  int   iterations;
  int   random_search_radius;
  int   use_multi_scale;
  int   pyramid_levels;
  int   use_affine_invariant;
  int   use_image_melding;
  int   use_criminisi_order;
  int   use_fourier_constraint;
  float texture_variance_threshold;
} SeikaConfig;

typedef struct {
  float mask_ratio;
  float texture_variance;
  float edge_coherence;
  int   recommended_strategy;
} SeikaComplexity;

SEIKA_EXPORT int seika_analyze(
  const uint8_t* rgba_image, const uint8_t* mask,
  int width, int height, SeikaComplexity* out
);
SEIKA_EXPORT int seika_inpaint(
  const uint8_t* rgba_image, const uint8_t* mask,
  int width, int height, const SeikaConfig* config, uint8_t* out_rgba
);
SEIKA_EXPORT SeikaConfig seika_config_fast(void);
SEIKA_EXPORT SeikaConfig seika_config_balanced(void);
SEIKA_EXPORT SeikaConfig seika_config_quality(void);
SEIKA_EXPORT const char* seika_version(void);

#ifdef __cplusplus
}
#endif

#endif