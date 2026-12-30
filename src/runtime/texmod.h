#ifndef RECOMP_TEXMOD_H
#define RECOMP_TEXMOD_H

#include <stdbool.h>
#include <stdint.h>
#include "cpu.h"

enum { RECOMP_TEX_BC1, RECOMP_TEX_BC2, RECOMP_TEX_BC3, RECOMP_TEX_BC7, RECOMP_TEX_BGRA8, RECOMP_TEX_RGBA8 };
#define RECOMP_TEX_MAX_LEVELS 14
typedef struct { uint32_t w, h, size; const void* data; } RecompTexLevel;
typedef struct { int format; bool opaque; uint32_t levels; RecompTexLevel level[RECOMP_TEX_MAX_LEVELS]; } RecompTexImage;

/* hle_gl.c: between begin and end the first level of a 2D texture the game uploads is remembered; replace_captured puts
 * `img` into that texture. False: nothing was uploaded, or more than one texture. */
void recomp_gl_capture_begin(void);
void recomp_gl_capture_end(void);
bool recomp_gl_replace_captured(CPUContext* ctx, const RecompTexImage* img);

#endif
