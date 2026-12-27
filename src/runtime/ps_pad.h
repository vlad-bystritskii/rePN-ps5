#ifndef RECOMP_PS_PAD_H
#define RECOMP_PS_PAD_H
#include <stdbool.h>
#include <stdint.h>

/* A gamepad through SDL2 (DualSense, DualShock 4, or any other), read as the port's 12-button virtual pad:
 * same places on the pad as on the Switch, so the engine's button numbers and the prompts stay one table. */
bool ps_pad_active(void);
void ps_pad_read(uint32_t* mask, int16_t* lx, int16_t* ly, int16_t* rx, int16_t* ry);
void ps_pad_rumble(float low, float high);
/* Once a frame: the DualSense's adaptive triggers (L2 and R2 hold PSI powers 2 and 3). */
void ps_pad_frame(bool in_focus);
void ps_pad_stop(void);
#endif
