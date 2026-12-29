#include "runtime/ps_pad.h"
#include "runtime/settings.h"
#include "runtime/vpad.h"

#ifndef __SWITCH__
#include <SDL2/SDL.h>
#include <stdio.h>
#include <string.h>

static SDL_GameController* g_pad;
static uint32_t g_next_scan;
static float g_low, g_high;

static void ps_pad_scan(void) {
    if (g_pad && SDL_GameControllerGetAttached(g_pad)) return;
    if (g_pad) { SDL_GameControllerClose(g_pad); g_pad = NULL; fprintf(stderr, "[pad] disconnected\n"); }
    uint32_t now = SDL_GetTicks();
    if (g_next_scan && !SDL_TICKS_PASSED(now, g_next_scan)) return;
    g_next_scan = now + 1000u;
    if (!SDL_WasInit(SDL_INIT_GAMECONTROLLER)) {
        /* rumble and triggers over Bluetooth need the enhanced reports */
        SDL_SetHint("SDL_JOYSTICK_HIDAPI_PS5_RUMBLE", "1");
        SDL_SetHint("SDL_JOYSTICK_HIDAPI_PS4_RUMBLE", "1");
        if (SDL_InitSubSystem(SDL_INIT_GAMECONTROLLER) != 0) return;
    }
    for (int i = 0; i < SDL_NumJoysticks(); i++) {
        if (!SDL_IsGameController(i) || !(g_pad = SDL_GameControllerOpen(i))) continue;
        fprintf(stderr, "[pad] %s, type %d\n", SDL_GameControllerName(g_pad), (int)SDL_GameControllerGetType(g_pad));
        return;
    }
}

bool ps_pad_active(void) { ps_pad_scan(); return g_pad != NULL; }

static void deadzone(int x, int y, int16_t* ox, int16_t* oy) {
    const float dz = 5000.0f;
    float len = SDL_sqrtf((float)x * x + (float)y * y);
    if (len <= dz) { *ox = *oy = 0; return; }
    float k = SDL_min((len - dz) / (32767.0f - dz), 1.0f) * 32767.0f / len;
    *ox = (int16_t)SDL_clamp(x * k, -32767.0f, 32767.0f);
    *oy = (int16_t)SDL_clamp(y * k, -32767.0f, 32767.0f);
}

void ps_pad_read(uint32_t* mask, int16_t* lx, int16_t* ly, int16_t* rx, int16_t* ry) {
    static const struct { SDL_GameControllerButton from; uint32_t to; } map[] = {
        {SDL_CONTROLLER_BUTTON_A, VPAD_B}, {SDL_CONTROLLER_BUTTON_B, VPAD_A}, {SDL_CONTROLLER_BUTTON_X, VPAD_Y},
        {SDL_CONTROLLER_BUTTON_Y, VPAD_X}, {SDL_CONTROLLER_BUTTON_LEFTSHOULDER, VPAD_L},
        {SDL_CONTROLLER_BUTTON_RIGHTSHOULDER, VPAD_R}, {SDL_CONTROLLER_BUTTON_START, VPAD_PLUS},
        {SDL_CONTROLLER_BUTTON_BACK, VPAD_MINUS}, {SDL_CONTROLLER_BUTTON_TOUCHPAD, VPAD_MINUS},
        {SDL_CONTROLLER_BUTTON_LEFTSTICK, VPAD_L3}, {SDL_CONTROLLER_BUTTON_RIGHTSTICK, VPAD_R3},
        {SDL_CONTROLLER_BUTTON_DPAD_UP, VPAD_UP}, {SDL_CONTROLLER_BUTTON_DPAD_DOWN, VPAD_DOWN},
        {SDL_CONTROLLER_BUTTON_DPAD_LEFT, VPAD_LEFT}, {SDL_CONTROLLER_BUTTON_DPAD_RIGHT, VPAD_RIGHT}};
    if (!ps_pad_active()) return;
    SDL_GameControllerUpdate();
    uint32_t m = 0;
    for (size_t i = 0; i < SDL_arraysize(map); i++) {
        if (SDL_GameControllerGetButton(g_pad, map[i].from)) m |= map[i].to;
    }
    if (SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_TRIGGERLEFT) > 9000) m |= VPAD_ZL;
    if (SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_TRIGGERRIGHT) > 9000) m |= VPAD_ZR;
    static uint32_t last;
    if (m & ~last) { /* which buttons led to a problem */
        static const struct { uint32_t bit; const char* name; } names[] = {
            {VPAD_B, "cross"}, {VPAD_A, "circle"}, {VPAD_Y, "square"}, {VPAD_X, "triangle"}, {VPAD_L, "L1"}, {VPAD_R, "R1"},
            {VPAD_ZL, "L2"}, {VPAD_ZR, "R2"}, {VPAD_L3, "L3"}, {VPAD_R3, "R3"}, {VPAD_PLUS, "options"}, {VPAD_MINUS, "touchpad"},
            {VPAD_UP, "up"}, {VPAD_DOWN, "down"}, {VPAD_LEFT, "left"}, {VPAD_RIGHT, "right"}};
        char text[160] = "";
        for (size_t i = 0; i < SDL_arraysize(names); i++) {
            if (m & ~last & names[i].bit) { SDL_strlcat(text, " ", sizeof(text)); SDL_strlcat(text, names[i].name, sizeof(text)); }
        }
        fprintf(stderr, "[input] %.2f s:%s\n", SDL_GetTicks() / 1000.0, text);
    }
    last = m;
    if (mask) *mask |= m;
    int16_t x, y;
    deadzone(SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_LEFTX), SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_LEFTY), &x, &y);
    if (lx && x) *lx = x;
    if (ly && y) *ly = y;
    deadzone(SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_RIGHTX), SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_RIGHTY), &x, &y);
    if (rx && x) *rx = x;
    if (ry && y) *ry = y;
}

void ps_pad_rumble(float low, float high) {
    g_low = low; g_high = high;
    if (g_pad) SDL_GameControllerRumble(g_pad, (uint16_t)(low * 65535.0f), (uint16_t)(high * 65535.0f), (low > 0 || high > 0) ? 1000 : 0);
}

/* The DualSense's output report from its enable bits on, as SDL's testcontroller lays it out: the right trigger's
 * effect is 11 bytes at 10, the left one's at 21. Mode 0x05 off, 0x01 resistance (start, force), 0x06 vibration. */
static void trigger_effect(uint8_t out[11], bool held, bool on) {
    memset(out, 0, 11);
    float shake = SDL_max(g_low, g_high);
    if (!on) { out[0] = 0x05; }
    else if (held && shake > 0.05f) { out[0] = 0x06; out[1] = 15; out[2] = (uint8_t)(20 + shake * 43); out[3] = 60; }
    else { out[0] = 0x01; out[1] = 50; out[2] = 70; }
}

void ps_pad_frame(bool in_focus) {
    static uint8_t last[47];
    static SDL_GameController* last_pad;
    if (!g_pad || SDL_GameControllerGetType(g_pad) != SDL_CONTROLLER_TYPE_PS5) return;
    uint8_t report[47] = {0};
    const bool on = in_focus && recomp_settings_get()->adaptive_triggers;
    report[0] = 0x04 | 0x08;
    trigger_effect(report + 10, SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_TRIGGERRIGHT) > 9000, on);
    trigger_effect(report + 21, SDL_GameControllerGetAxis(g_pad, SDL_CONTROLLER_AXIS_TRIGGERLEFT) > 9000, on);
    if (last_pad == g_pad && memcmp(last, report, sizeof(report)) == 0) return;
    SDL_GameControllerSendEffect(g_pad, report, sizeof(report));
    memcpy(last, report, sizeof(report));
    last_pad = g_pad;
}

void ps_pad_stop(void) { ps_pad_rumble(0, 0); ps_pad_frame(false); }
#endif
