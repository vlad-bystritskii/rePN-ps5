/*
 * SDL2 для PS5: видеодрайвер поверх EGL (Mesa Zink + RADV, ps5_zink_egl.c). Заменяет программный вывод из ps5-payload-dev/SDL.
 * Одно окно на весь экран: картинку рисует и показывает EGL, буферов VideoOut здесь нет. Лицензия - zlib, как у SDL.
 */
#include "../../SDL_internal.h"

#ifdef SDL_VIDEO_DRIVER_PS5

#include "../SDL_sysvideo.h"
#include "../../events/SDL_keyboard_c.h"
#include "../../events/SDL_mouse_c.h"

#include <EGL/egl.h>
#include <stdlib.h>

EGLBoolean eglSetDisplayModePS5(EGLDisplay display, EGLint width, EGLint height);

static EGLDisplay egl_display = EGL_NO_DISPLAY;
static EGLConfig egl_config;
static EGLSurface egl_surface = EGL_NO_SURFACE;
static int swap_interval = 1;

static int PS5_EGLError(const char *what)
{
    return SDL_SetError("%s: EGL 0x%04x", what, (unsigned)eglGetError());
}

static void PS5_ScreenSize(int *w, int *h)
{
    const char *res = SDL_getenv("SDL_PS5_RESOLUTION");
    const int lines = res ? SDL_atoi(res) : 1080;
    *h = (lines == 2160 || lines == 1440) ? lines : 1080;
    *w = *h * 16 / 9;
}

static int PS5_VideoInit(_THIS)
{
    SDL_DisplayMode mode;
    SDL_zero(mode);
    mode.format = SDL_PIXELFORMAT_ARGB8888;
    mode.refresh_rate = 60;
    PS5_ScreenSize(&mode.w, &mode.h);
    return SDL_AddBasicVideoDisplay(&mode) < 0 ? -1 : 0;
}

static void PS5_VideoQuit(_THIS)
{
}

static void PS5_GetDisplayModes(_THIS, SDL_VideoDisplay *display)
{
    SDL_AddDisplayMode(display, &display->desktop_mode);
}

static int PS5_SetDisplayMode(_THIS, SDL_VideoDisplay *display, SDL_DisplayMode *mode)
{
    return 0;
}

static int PS5_CreateWindow(_THIS, SDL_Window *window)
{
    /* The surface is the whole screen whatever size was asked for */
    PS5_ScreenSize(&window->w, &window->h);
    window->x = window->y = 0;
    window->flags &= ~(SDL_WINDOW_HIDDEN | SDL_WINDOW_RESIZABLE);
    window->flags |= SDL_WINDOW_SHOWN | SDL_WINDOW_FULLSCREEN;
    SDL_SetKeyboardFocus(window);
    SDL_SetMouseFocus(window);
    return 0;
}

static void PS5_SetWindowSize(_THIS, SDL_Window *window)
{
    PS5_ScreenSize(&window->w, &window->h);
}

static void PS5_DestroyWindow(_THIS, SDL_Window *window)
{
    if (egl_surface != EGL_NO_SURFACE) {
        eglMakeCurrent(egl_display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        eglDestroySurface(egl_display, egl_surface);
        egl_surface = EGL_NO_SURFACE;
    }
}

static int PS5_GL_LoadLibrary(_THIS, const char *path)
{
    int w, h;
    EGLint count = 0;
    if (egl_display != EGL_NO_DISPLAY) {
        return 0;
    }
    PS5_ScreenSize(&w, &h);
    egl_display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    eglSetDisplayModePS5(egl_display, w, h);
    if (!eglInitialize(egl_display, NULL, NULL)) {
        egl_display = EGL_NO_DISPLAY;
        return PS5_EGLError("eglInitialize");
    }
    if (!eglBindAPI(EGL_OPENGL_API) || !eglChooseConfig(egl_display, NULL, &egl_config, 1, &count) || count < 1) {
        return PS5_EGLError("eglChooseConfig");
    }
    SDL_strlcpy(_this->gl_config.driver_path, "zink", sizeof(_this->gl_config.driver_path));
    return 0;
}

static void PS5_GL_UnloadLibrary(_THIS)
{
    /* The EGL display stays: a second window takes it again */
}

static void *PS5_GL_GetProcAddress(_THIS, const char *proc)
{
    return (void *)eglGetProcAddress(proc);
}

static int PS5_GL_MakeCurrent(_THIS, SDL_Window *window, SDL_GLContext context)
{
    const EGLSurface surface = context ? egl_surface : EGL_NO_SURFACE;
    if (!eglMakeCurrent(egl_display, surface, surface, (EGLContext)context)) {
        return PS5_EGLError("eglMakeCurrent");
    }
    return 0;
}

static SDL_GLContext PS5_GL_CreateContext(_THIS, SDL_Window *window)
{
    EGLint attribs[8];
    int n = 0;
    EGLContext context;
    const EGLContext share = _this->gl_config.share_with_current_context ? (EGLContext)SDL_GL_GetCurrentContext() : EGL_NO_CONTEXT;

    /* A versioned context only for the core profile; otherwise the highest compatibility one, which GLSL 1.20 needs */
    if (_this->gl_config.profile_mask == SDL_GL_CONTEXT_PROFILE_CORE) {
        attribs[n++] = 0x3098; /* EGL_CONTEXT_MAJOR_VERSION_KHR */
        attribs[n++] = _this->gl_config.major_version;
        attribs[n++] = 0x30FB; /* EGL_CONTEXT_MINOR_VERSION_KHR */
        attribs[n++] = _this->gl_config.minor_version;
        attribs[n++] = 0x30FD; /* EGL_CONTEXT_OPENGL_PROFILE_MASK_KHR */
        attribs[n++] = 1;
    }
    attribs[n] = EGL_NONE;

    if (egl_surface == EGL_NO_SURFACE) {
        egl_surface = eglCreateWindowSurface(egl_display, egl_config, 0, NULL);
        if (egl_surface == EGL_NO_SURFACE) {
            PS5_EGLError("eglCreateWindowSurface");
            return NULL;
        }
    }
    context = eglCreateContext(egl_display, egl_config, share, attribs);
    if (context == EGL_NO_CONTEXT) {
        PS5_EGLError("eglCreateContext");
        return NULL;
    }
    if (PS5_GL_MakeCurrent(_this, window, (SDL_GLContext)context) < 0) {
        eglDestroyContext(egl_display, context);
        return NULL;
    }
    return (SDL_GLContext)context;
}

static void PS5_GL_DeleteContext(_THIS, SDL_GLContext context)
{
    eglDestroyContext(egl_display, (EGLContext)context);
}

static int PS5_GL_SetSwapInterval(_THIS, int interval)
{
    /* No adaptive sync here: SDL's -1 is refused, callers fall back to 1 */
    if (interval < 0) {
        return SDL_SetError("adaptive vsync is not supported");
    }
    if (!eglSwapInterval(egl_display, interval)) {
        return PS5_EGLError("eglSwapInterval");
    }
    swap_interval = interval;
    return 0;
}

static int PS5_GL_GetSwapInterval(_THIS)
{
    return swap_interval;
}

static int PS5_GL_SwapWindow(_THIS, SDL_Window *window)
{
    return eglSwapBuffers(egl_display, egl_surface) ? 0 : PS5_EGLError("eglSwapBuffers");
}

static void PS5_PumpEvents(_THIS)
{
}

static void PS5_DestroyDevice(SDL_VideoDevice *device)
{
    SDL_free(device);
}

static SDL_VideoDevice *PS5_CreateDevice(void)
{
    SDL_VideoDevice *device = (SDL_VideoDevice *)SDL_calloc(1, sizeof(SDL_VideoDevice));
    if (!device) {
        SDL_OutOfMemory();
        return NULL;
    }

    device->VideoInit = PS5_VideoInit;
    device->VideoQuit = PS5_VideoQuit;
    device->GetDisplayModes = PS5_GetDisplayModes;
    device->SetDisplayMode = PS5_SetDisplayMode;
    device->PumpEvents = PS5_PumpEvents;
    device->CreateSDLWindow = PS5_CreateWindow;
    device->SetWindowSize = PS5_SetWindowSize;
    device->DestroyWindow = PS5_DestroyWindow;
    device->GL_LoadLibrary = PS5_GL_LoadLibrary;
    device->GL_GetProcAddress = PS5_GL_GetProcAddress;
    device->GL_UnloadLibrary = PS5_GL_UnloadLibrary;
    device->GL_CreateContext = PS5_GL_CreateContext;
    device->GL_MakeCurrent = PS5_GL_MakeCurrent;
    device->GL_SetSwapInterval = PS5_GL_SetSwapInterval;
    device->GL_GetSwapInterval = PS5_GL_GetSwapInterval;
    device->GL_SwapWindow = PS5_GL_SwapWindow;
    device->GL_DeleteContext = PS5_GL_DeleteContext;
    device->free = PS5_DestroyDevice;
    return device;
}

VideoBootStrap PS5_bootstrap = { "ps5", "PS5 EGL video driver", PS5_CreateDevice };

#endif /* SDL_VIDEO_DRIVER_PS5 */
