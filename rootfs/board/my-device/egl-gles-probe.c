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
#include <time.h>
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


static GLuint compile_test_shader(GLenum type, const char *source) {
    GLuint shader = glCreateShader(type);
    if (!shader) return 0;
    glShaderSource(shader, 1, &source, NULL);
    glCompileShader(shader);
    GLint compiled = GL_FALSE;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (!compiled) {
        char log[1024] = {0};
        glGetShaderInfoLog(shader, sizeof(log), NULL, log);
        fprintf(stderr, "SHADER_COMPILE_ERROR=%s\n", log);
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

static int test_alpha_blend_variant(const char *label, const char *fragment_source) {
    static const char *vertex_source =
        "attribute vec2 aPos; attribute vec2 aUv; varying vec2 vUv;"
        "void main(){ gl_Position=vec4(aPos,0.0,1.0); vUv=aUv; }";
    static const GLfloat vertices[] = {
        -1.0f,-1.0f, 0.0f,0.0f,
         1.0f,-1.0f, 1.0f,0.0f,
         1.0f, 1.0f, 1.0f,1.0f,
        -1.0f,-1.0f, 0.0f,0.0f,
         1.0f, 1.0f, 1.0f,1.0f,
        -1.0f, 1.0f, 0.0f,1.0f
    };
    const GLubyte source_pixel[4] = {255, 0, 0, 128};
    GLuint vs = compile_test_shader(GL_VERTEX_SHADER, vertex_source);
    GLuint fs = compile_test_shader(GL_FRAGMENT_SHADER, fragment_source);
    GLuint program = 0, input_texture = 0, output_texture = 0, fbo = 0;
    int passed = 0;
    GLubyte pixel[4] = {0,0,0,0};
    if (!vs || !fs) goto out;
    program = glCreateProgram();
    glAttachShader(program, vs);
    glAttachShader(program, fs);
    glBindAttribLocation(program, 0, "aPos");
    glBindAttribLocation(program, 1, "aUv");
    glLinkProgram(program);
    GLint linked = GL_FALSE;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (!linked) {
        char log[1024] = {0};
        glGetProgramInfoLog(program, sizeof(log), NULL, log);
        fprintf(stderr, "SHADER_LINK_ERROR=%s\n", log);
        goto out;
    }
    glGenTextures(1, &input_texture);
    glBindTexture(GL_TEXTURE_2D, input_texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 1, 1, 0, GL_RGBA,
                 GL_UNSIGNED_BYTE, source_pixel);
    glGenTextures(1, &output_texture);
    glBindTexture(GL_TEXTURE_2D, output_texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, 64, 64, 0, GL_RGBA,
                 GL_UNSIGNED_BYTE, NULL);
    glGenFramebuffers(1, &fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0,
                           GL_TEXTURE_2D, output_texture, 0);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        fprintf(stderr, "%s=FAIL_FBO\n", label);
        goto out;
    }
    glViewport(0, 0, 64, 64);
    glClearColor(0.0f, 0.0f, 1.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glUseProgram(program);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, input_texture);
    GLint sampler = glGetUniformLocation(program, "uTex");
    if (sampler >= 0) glUniform1i(sampler, 0);
    GLint fixed = glGetUniformLocation(program, "uColor");
    if (fixed >= 0) glUniform4f(fixed, 1.0f, 0.0f, 0.0f, 0.5f);
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    glEnableVertexAttribArray(0);
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 4*sizeof(GLfloat), vertices);
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 4*sizeof(GLfloat), vertices+2);
    glDrawArrays(GL_TRIANGLES, 0, 6);
    glFinish();
    glReadPixels(32, 32, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
    {
        GLenum error = glGetError();
        passed = error == GL_NO_ERROR &&
                 pixel[0] >= 116 && pixel[0] <= 140 &&
                 pixel[1] <= 8 &&
                 pixel[2] >= 112 && pixel[2] <= 142 &&
                 pixel[3] >= 180 && pixel[3] <= 205;
    }
    printf("%s_RGBA=%u,%u,%u,%u\n", label,
           pixel[0], pixel[1], pixel[2], pixel[3]);
    printf("%s_RESULT=%s\n", label, passed ? "PASS" : "FAIL");
out:
    glDisable(GL_BLEND);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    if (fbo) glDeleteFramebuffers(1, &fbo);
    if (input_texture) glDeleteTextures(1, &input_texture);
    if (output_texture) glDeleteTextures(1, &output_texture);
    if (program) glDeleteProgram(program);
    if (vs) glDeleteShader(vs);
    if (fs) glDeleteShader(fs);
    return passed;
}

static int test_shader_regressions(void) {
    static const char *direct =
        "precision mediump float; uniform sampler2D uTex; varying vec2 vUv;"
        "void main(){ vec4 c=texture2D(uTex,vUv); gl_FragColor=vec4(c.rgb,c.a); }";
    static const char *split =
        "precision mediump float; uniform sampler2D uTex; varying vec2 vUv;"
        "void main(){ vec4 c=texture2D(uTex,vUv);"
        "vec4 rgb=vec4(c.rgb,0.0); vec4 alpha=vec4(0.0,0.0,0.0,c.a);"
        "gl_FragColor=rgb+alpha; }";
    GLint range[2] = {0,0}, precision = 0;
    glGetShaderPrecisionFormat(GL_FRAGMENT_SHADER, GL_HIGH_FLOAT, range, &precision);
    printf("FRAGMENT_HIGHP_RANGE=%d,%d\n", range[0], range[1]);
    printf("FRAGMENT_HIGHP_PRECISION_BITS=%d\n", precision);
    printf("FRAGMENT_HIGHP_STATUS=%s\n", precision > 0 ? "REPORTED" : "LIMITED_OR_UNSUPPORTED");
    int direct_ok = test_alpha_blend_variant("SHADER_ALPHA_DIRECT", direct);
    int split_ok = test_alpha_blend_variant("SHADER_ALPHA_SPLIT", split);
    return direct_ok && split_ok;
}

static int run_offscreen_render_probe(void) {
    static const char *vertex_source =
        "attribute vec2 aPos; uniform float uOffset;"
        "void main(){ gl_Position=vec4(aPos.x+uOffset,aPos.y,0.0,1.0); }";
    static const char *fragment_source =
        "precision mediump float; uniform vec4 uColor;"
        "void main(){ gl_FragColor=uColor; }";
    static const GLfloat vertices[] = {
        -0.6f,-0.6f, 0.6f,-0.6f, 0.0f,0.6f
    };
    GLuint vs=compile_test_shader(GL_VERTEX_SHADER,vertex_source);
    GLuint fs=compile_test_shader(GL_FRAGMENT_SHADER,fragment_source);
    GLuint program=0, texture=0, fbo=0;
    unsigned long long draws=0;
    int passed=0;
    if (!vs || !fs) goto finish;
    program=glCreateProgram();
    glAttachShader(program,vs);
    glAttachShader(program,fs);
    glBindAttribLocation(program,0,"aPos");
    glLinkProgram(program);
    {
        GLint linked=GL_FALSE;
        glGetProgramiv(program,GL_LINK_STATUS,&linked);
        if (!linked) { fprintf(stderr, "OFFSCREEN_SHADER_LINK=FAIL\n"); goto finish; }
    }
    glGenTextures(1,&texture);
    glBindTexture(GL_TEXTURE_2D,texture);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA,128,128,0,GL_RGBA,GL_UNSIGNED_BYTE,NULL);
    glGenFramebuffers(1,&fbo);
    glBindFramebuffer(GL_FRAMEBUFFER,fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,texture,0);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER)!=GL_FRAMEBUFFER_COMPLETE) { fprintf(stderr, "OFFSCREEN_FBO=FAIL\n"); goto finish; }
    glViewport(0,0,128,128);
    glUseProgram(program);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0,2,GL_FLOAT,GL_FALSE,2*sizeof(GLfloat),vertices);
    {
        GLint offset=glGetUniformLocation(program,"uOffset");
        GLint color=glGetUniformLocation(program,"uColor");
        struct timespec begin,end;
        clock_gettime(CLOCK_MONOTONIC,&begin);
        do {
            glClearColor(0.03f,0.04f,0.06f,1.0f);
            glClear(GL_COLOR_BUFFER_BIT);
            if (offset>=0) glUniform1f(offset,(float)((draws%120)/1200.0));
            if (color>=0) glUniform4f(color,0.3f,0.8f,0.6f,1.0f);
            glDrawArrays(GL_TRIANGLES,0,3);
            draws++;
            clock_gettime(CLOCK_MONOTONIC,&end);
        } while ((end.tv_sec-begin.tv_sec)+(end.tv_nsec-begin.tv_nsec)/1000000000.0 < 2.0);
        glFinish();
        clock_gettime(CLOCK_MONOTONIC,&end);
        double elapsed=(end.tv_sec-begin.tv_sec)+(end.tv_nsec-begin.tv_nsec)/1000000000.0;
        printf("OFFSCREEN_DRAW_CALLS=%llu\n",draws);
        printf("OFFSCREEN_DURATION_SECONDS=%.3f\n",elapsed);
        printf("OFFSCREEN_DRAWS_PER_SECOND=%.2f\n",elapsed>0?draws/elapsed:0.0);
        GLubyte pixel[4] = {0,0,0,0};
        glReadPixels(64,64,1,1,GL_RGBA,GL_UNSIGNED_BYTE,pixel);
        GLenum error=glGetError();
        int pixel_ok = pixel[0] >= 68 && pixel[0] <= 86 &&
                       pixel[1] >= 190 && pixel[1] <= 218 &&
                       pixel[2] >= 139 && pixel[2] <= 167 &&
                       pixel[3] >= 245;
        passed=(error==GL_NO_ERROR && pixel_ok);
        printf("OFFSCREEN_PIXEL_RGBA=%u,%u,%u,%u\n",pixel[0],pixel[1],pixel[2],pixel[3]);
        printf("OFFSCREEN_GL_ERROR=0x%04x\n",error);
        printf("OFFSCREEN_BENCHMARK_RESULT=%s\n",passed?"PASS":"FAIL");
    }
finish:
    glBindFramebuffer(GL_FRAMEBUFFER,0);
    if (fbo) glDeleteFramebuffers(1,&fbo);
    if (texture) glDeleteTextures(1,&texture);
    if (program) glDeleteProgram(program);
    if (vs) glDeleteShader(vs);
    if (fs) glDeleteShader(fs);
    if (!passed) printf("OFFSCREEN_BENCHMARK_RESULT=FAIL\n");
    return passed;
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
    if (!test_shader_regressions()) {
        fprintf(stderr, "ERROR=shader regression test failed\n");
        goto done;
    }
    if (!run_offscreen_render_probe()) { fprintf(stderr, "ERROR=offscreen render probe failed\n"); goto done; }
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