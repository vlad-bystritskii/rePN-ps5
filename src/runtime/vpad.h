#ifndef RECOMP_VPAD_H
#define RECOMP_VPAD_H
/* Unified virtual button mask bits (used on both Switch & host RECOMP_SIM_GAMEPAD=1) */
enum {
    VPAD_A      = 1u << 0,
    VPAD_B      = 1u << 1,
    VPAD_X      = 1u << 2,
    VPAD_Y      = 1u << 3,
    VPAD_L      = 1u << 4,
    VPAD_R      = 1u << 5,
    VPAD_ZL     = 1u << 6,
    VPAD_ZR     = 1u << 7,
    VPAD_PLUS   = 1u << 8,
    VPAD_MINUS  = 1u << 9,
    VPAD_L3     = 1u << 10,
    VPAD_R3     = 1u << 11,
    VPAD_UP     = 1u << 12,
    VPAD_RIGHT  = 1u << 13,
    VPAD_DOWN   = 1u << 14,
    VPAD_LEFT   = 1u << 15,
};
#endif
