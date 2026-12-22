#define _GNU_SOURCE 1
#define EGL_EGLEXT_PROTOTYPES 1
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <gbm.h>
#include <stdint.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifndef EGL_PLATFORM_GBM_KHR
#define EGL_PLATFORM_GBM_KHR 0x31D7
#endif
#ifndef EGL_PLATFORM_SURFACELESS_MESA
#define EGL_PLATFORM_SURFACELESS_MESA 0x31DD
#endif
#ifndef EGL_OPENGL_ES3_BIT_KHR
#define EGL_OPENGL_ES3_BIT_KHR 0x0040
#endif
#ifndef GBM_FORMAT_XRGB8888
#define GBM_FORMAT_XRGB8888 ((uint32_t)0x34325258u)
#endif

enum surface_mode { MODE_SURFACELESS, MODE_PBUFFER, MODE_GBM_WINDOW };

static void fail_egl(const char *where) {
    fprintf(stderr, "ERROR=%s EGL_ERROR=0x%04x\n", where, eglGetError());
}
static int has_extension(const char *list, const char *name) {
    size_t n = strlen(name);
    const char *p = list;
    if (!p) return 0;
    while ((p = strstr(p, name)) != NULL) {
        if ((p == list || p[-1] == ' ') && (p[n] == '\0' || p[n] == ' ')) return 1;
        p += n;
    }
    return 0;
}
static int test_pixels(int surfaceless, GLubyte pixel[4]) {
    GLuint tex = 0, fbo = 0;
    if (surfaceless) {
        glGenTextures(1, &tex);
        glBindTexture(GL_TEXTURE_2D, tex);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 64, 64, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
        glGenFramebuffers(1, &fbo);
        glBindFramebuffer(GL_FRAMEBUFFER, fbo);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
            fprintf(stderr, "ERROR=FBO incomplete\n");
            if (fbo) glDeleteFramebuffers(1, &fbo);
            if (tex) glDeleteTextures(1, &tex);
            return 0;
        }
    } else {
        glBindFramebuffer(GL_FRAMEBUFFER, 0);
    }
    glViewport(0, 0, 64, 64);
    glClearColor(0.25f, 0.50f, 0.75f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glFinish();
    glReadPixels(32, 32, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    GLenum err = glGetError();
    if (fbo) glDeleteFramebuffers(1, &fbo);
    if (tex) glDeleteTextures(1, &tex);
    if (err != GL_NO_ERROR) {
        fprintf(stderr, "ERROR=glReadPixels GL_ERROR=0x%04x\n", err);
        return 0;
    }
    if (abs((int)pixel[0] - 64) > 3 || abs((int)pixel[1] - 128) > 3 ||
        abs((int)pixel[2] - 191) > 3 || abs((int)pixel[3] - 255) > 3) {
        fprintf(stderr, "ERROR=framebuffer pixel mismatch\n");
        return 0;
    }
    return 1;
}

int main(int argc, char **argv) {
    int gbm_mode = 0, es = 2, fd = -1, initialized = 0, ok = 0;
    int render_bit, actual_es = 0;
    const char *node = "/dev/dri/card1", *expect = NULL;
    const char *egl_ext, *egl_vendor;
    enum surface_mode mode = MODE_SURFACELESS;
    struct gbm_device *gbm = NULL;
    struct gbm_surface *gbm_surface = NULL;
    EGLDisplay dpy = EGL_NO_DISPLAY;
    EGLSurface surface = EGL_NO_SURFACE;
    EGLContext context = EGL_NO_CONTEXT;
    EGLConfig config;
    EGLint count = 0, major = 0, minor = 0, visual = 0;
    EGLint context_attrs[] = { EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE };
    EGLint window_attrs[] = {
        EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
        EGL_RENDERABLE_TYPE, 0,
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 0,
        EGL_NATIVE_VISUAL_ID, (EGLint)GBM_FORMAT_XRGB8888, EGL_NONE
    };
    EGLint pbuffer_attrs_config[] = {
        EGL_SURFACE_TYPE, EGL_PBUFFER_BIT,
        EGL_RENDERABLE_TYPE, 0,
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8, EGL_NONE
    };
    EGLint surfaceless_attrs[] = {
        EGL_RENDERABLE_TYPE, 0,
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE
    };
    const EGLint pbuffer_size[] = { EGL_WIDTH, 64, EGL_HEIGHT, 64, EGL_NONE };
    GLubyte pixel[4] = {0, 0, 0, 0};
    const GLubyte *vendor, *renderer, *version, *glsl;

    for (int i = 1; i < argc; ++i) {
        if (!strcmp(argv[i], "--gbm")) {
            gbm_mode = 1;
            if (i + 1 < argc && argv[i + 1][0] != '-') node = argv[++i];
        } else if (!strcmp(argv[i], "--window")) mode = MODE_GBM_WINDOW;
        else if (!strcmp(argv[i], "--pbuffer")) mode = MODE_PBUFFER;
        else if (!strcmp(argv[i], "--surfaceless")) mode = MODE_SURFACELESS;
        else if (!strcmp(argv[i], "--es2")) es = 2;
        else if (!strcmp(argv[i], "--es3")) es = 3;
        else if (!strcmp(argv[i], "--expect-renderer") && i + 1 < argc) expect = argv[++i];
        else {
            fprintf(stderr, "Usage: %s [--gbm DRM_NODE] [--window|--pbuffer|--surfaceless] [--es2|--es3] [--expect-renderer TEXT]\n", argv[0]);
            return 2;
        }
    }
    if (mode == MODE_GBM_WINDOW && !gbm_mode) {
        fprintf(stderr, "ERROR=--window requires --gbm DRM_NODE\n");
        return 2;
    }
    if (gbm_mode) {
        printf("DRM_NODE=%s\n", node);
        fd = open(node, O_RDWR | O_CLOEXEC);
        if (fd < 0) { fprintf(stderr, "ERROR=open(%s): %s\n", node, strerror(errno)); return 10; }
        gbm = gbm_create_device(fd);
        if (!gbm) { fprintf(stderr, "ERROR=gbm_create_device errno=%d (%s)\n", errno, strerror(errno)); close(fd); return 11; }
        dpy = eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, (void *)gbm, NULL);
        printf("TEST_MODE=GBM_DRM\n");
    } else {
        dpy = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL);
        printf("TEST_MODE=EGL_SURFACELESS_PLATFORM\n");
    }
    printf("REQUESTED_GLES=ES%d\nSURFACE_MODE=%s\n", es,
        mode == MODE_GBM_WINDOW ? "GBM_WINDOW" : (mode == MODE_PBUFFER ? "PBUFFER" : "SURFACELESS_CONTEXT"));
    if (dpy == EGL_NO_DISPLAY) { fail_egl("eglGetPlatformDisplay"); goto done; }
    if (!eglInitialize(dpy, &major, &minor)) { fail_egl("eglInitialize"); goto done; }
    initialized = 1;
    egl_vendor = eglQueryString(dpy, EGL_VENDOR);
    egl_ext = eglQueryString(dpy, EGL_EXTENSIONS);
    printf("EGL_VERSION=%d.%d\nEGL_VENDOR=%s\nEGL_EXTENSIONS=%s\n",
        major, minor, egl_vendor ? egl_vendor : "(null)", egl_ext ? egl_ext : "(null)");
    if (mode == MODE_SURFACELESS && !has_extension(egl_ext, "EGL_KHR_surfaceless_context")) {
        fprintf(stderr, "ERROR=EGL_KHR_surfaceless_context not advertised\n"); goto done;
    }
    if (!eglBindAPI(EGL_OPENGL_ES_API)) { fail_egl("eglBindAPI"); goto done; }
    render_bit = es == 3 ? EGL_OPENGL_ES3_BIT_KHR : EGL_OPENGL_ES2_BIT;
    window_attrs[3] = render_bit;
    pbuffer_attrs_config[3] = render_bit;
    surfaceless_attrs[1] = render_bit;

    if (mode == MODE_GBM_WINDOW) {
        if (!eglChooseConfig(dpy, window_attrs, &config, 1, &count) || count < 1) {
            fail_egl("eglChooseConfig(EGL_WINDOW_BIT/XRGB8888)"); goto done;
        }
        if (!eglGetConfigAttrib(dpy, config, EGL_NATIVE_VISUAL_ID, &visual)) {
            fail_egl("eglGetConfigAttrib(EGL_NATIVE_VISUAL_ID)"); goto done;
        }
        printf("EGL_NATIVE_VISUAL_ID=0x%x\n", visual);
        gbm_surface = gbm_surface_create(gbm, 640, 480, (uint32_t)visual,
            GBM_BO_USE_RENDERING | GBM_BO_USE_SCANOUT);
        if (!gbm_surface) {
            fprintf(stderr, "ERROR=gbm_surface_create errno=%d (%s)\n", errno, strerror(errno)); goto done;
        }
        surface = eglCreateWindowSurface(dpy, config, (EGLNativeWindowType)gbm_surface, NULL);
        if (surface == EGL_NO_SURFACE) { fail_egl("eglCreateWindowSurface(GBM)"); goto done; }
    } else if (mode == MODE_PBUFFER) {
        if (!eglChooseConfig(dpy, pbuffer_attrs_config, &config, 1, &count) || count < 1) {
            fail_egl("eglChooseConfig(EGL_PBUFFER_BIT)"); goto done;
        }
        surface = eglCreatePbufferSurface(dpy, config, pbuffer_size);
        if (surface == EGL_NO_SURFACE) { fail_egl("eglCreatePbufferSurface"); goto done; }
    } else {
        if (!eglChooseConfig(dpy, surfaceless_attrs, &config, 1, &count) || count < 1) {
            fail_egl("eglChooseConfig(surfaceless)"); goto done;
        }
    }

    context_attrs[1] = es;
    context = eglCreateContext(dpy, config, EGL_NO_CONTEXT, context_attrs);
    if (context == EGL_NO_CONTEXT) { fail_egl("eglCreateContext"); goto done; }
    if (mode == MODE_SURFACELESS) {
        if (!eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, context)) {
            fail_egl("eglMakeCurrent(surfaceless)"); goto done;
        }
    } else if (!eglMakeCurrent(dpy, surface, surface, context)) {
        fail_egl("eglMakeCurrent(surface)"); goto done;
    }
    if (!eglQueryContext(dpy, context, EGL_CONTEXT_CLIENT_VERSION, &actual_es)) {
        fail_egl("eglQueryContext"); goto done;
    }
    vendor = glGetString(GL_VENDOR);
    renderer = glGetString(GL_RENDERER);
    version = glGetString(GL_VERSION);
    glsl = glGetString(GL_SHADING_LANGUAGE_VERSION);
    printf("EGL_CONTEXT_CLIENT_VERSION=%d\nGL_VENDOR=%s\nGL_RENDERER=%s\nGL_VERSION=%s\nGLSL_VERSION=%s\n",
        actual_es, vendor ? (const char *)vendor : "(null)",
        renderer ? (const char *)renderer : "(null)",
        version ? (const char *)version : "(null)",
        glsl ? (const char *)glsl : "(null)");
    if (!vendor || !renderer || !version || !glsl) { fprintf(stderr, "ERROR=missing GL identity string\n"); goto done; }
    if (es == 3 && (actual_es < 3 || !strstr((const char *)version, "OpenGL ES 3"))) {
        fprintf(stderr, "ERROR=GLES3 was requested but not returned\n"); goto done;
    }
    if (expect && !strstr((const char *)renderer, expect)) {
        fprintf(stderr, "ERROR=renderer mismatch; expected '%s'\n", expect); goto done;
    }
    if (!test_pixels(mode == MODE_SURFACELESS, pixel)) goto done;
    printf("PIXEL_RGBA=%u,%u,%u,%u\n", pixel[0], pixel[1], pixel[2], pixel[3]);
    if (mode == MODE_GBM_WINDOW) {
        if (!eglSwapBuffers(dpy, surface)) { fail_egl("eglSwapBuffers(GBM)"); goto done; }
        printf("GBM_SWAP_BUFFERS=PASS\n");
    }
    puts("TEST_RESULT=PASS");
    ok = 1;
done:
    if (dpy != EGL_NO_DISPLAY && initialized) {
        eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (context != EGL_NO_CONTEXT) eglDestroyContext(dpy, context);
        if (surface != EGL_NO_SURFACE) eglDestroySurface(dpy, surface);
        eglTerminate(dpy);
    }
    if (gbm_surface) gbm_surface_destroy(gbm_surface);
    if (gbm) gbm_device_destroy(gbm);
    if (fd >= 0) close(fd);
    return ok ? 0 : 1;
}