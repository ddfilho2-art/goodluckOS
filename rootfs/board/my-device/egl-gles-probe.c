#define _GNU_SOURCE 1
#define EGL_EGLEXT_PROTOTYPES 1
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <gbm.h>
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

static void show_error(const char *where) {
    fprintf(stderr, "ERROR=%s EGL_ERROR=0x%04x\n", where, eglGetError());
}
int main(int argc, char **argv) {
    int gbm_mode=0, es=2, fd=-1, initialized=0, ok=0, i;
    const char *node="/dev/dri/card0", *expect=NULL;
    struct gbm_device *gbm=NULL;
    EGLDisplay dpy=EGL_NO_DISPLAY;
    EGLConfig cfg;
    EGLint count=0, major=0, minor=0, actual_es=0, render_bit;
    EGLSurface surface=EGL_NO_SURFACE;
    EGLContext ctx=EGL_NO_CONTEXT;
    EGLint cfg_attrs[]={EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RENDERABLE_TYPE,0,
        EGL_RED_SIZE,8,EGL_GREEN_SIZE,8,EGL_BLUE_SIZE,8,EGL_ALPHA_SIZE,8,EGL_NONE};
    const EGLint pb_attrs[]={EGL_WIDTH,64,EGL_HEIGHT,64,EGL_NONE};
    EGLint ctx_attrs[]={EGL_CONTEXT_CLIENT_VERSION,2,EGL_NONE};
    GLubyte pixel[4]={0,0,0,0};
    const GLubyte *vendor,*renderer,*version,*glsl;
    const char *egl_vendor,*egl_ext;
    GLenum glerr;

    for(i=1;i<argc;i++) {
        if(!strcmp(argv[i],"--gbm")) {
            gbm_mode=1; if(i+1<argc && argv[i+1][0]!='-') node=argv[++i];
        } else if(!strcmp(argv[i],"--surfaceless")) gbm_mode=0;
        else if(!strcmp(argv[i],"--es2")) es=2;
        else if(!strcmp(argv[i],"--es3")) es=3;
        else if(!strcmp(argv[i],"--expect-renderer") && i+1<argc) expect=argv[++i];
        else { fprintf(stderr,"Usage: %s [--gbm DRM_NODE|--surfaceless] [--es2|--es3] [--expect-renderer TEXT]\n",argv[0]); return 2; }
    }
    printf("TEST_MODE=%s\nREQUESTED_GLES=ES%d\n",gbm_mode?"GBM_DRM":"SURFACELESS",es);
    if(gbm_mode) {
        printf("DRM_NODE=%s\n",node);
        fd=open(node,O_RDWR|O_CLOEXEC);
        if(fd<0) { fprintf(stderr,"ERROR=open(%s): %s\n",node,strerror(errno)); return 10; }
        gbm=gbm_create_device(fd);
        if(!gbm) { fprintf(stderr,"ERROR=gbm_create_device\n"); close(fd); return 11; }
        dpy=eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR,(void *)gbm,NULL);
    } else {
        dpy=eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA,EGL_DEFAULT_DISPLAY,NULL);
    }
    if(dpy==EGL_NO_DISPLAY) { show_error("eglGetPlatformDisplay"); goto done; }
    if(!eglInitialize(dpy,&major,&minor)) { show_error("eglInitialize"); goto done; }
    initialized=1;
    printf("EGL_VERSION=%d.%d\n",major,minor);
    egl_vendor=eglQueryString(dpy,EGL_VENDOR); egl_ext=eglQueryString(dpy,EGL_EXTENSIONS);
    printf("EGL_VENDOR=%s\nEGL_EXTENSIONS=%s\n",egl_vendor?egl_vendor:"(null)",egl_ext?egl_ext:"(null)");
    if(!eglBindAPI(EGL_OPENGL_ES_API)) { show_error("eglBindAPI"); goto done; }
    render_bit=es==3?EGL_OPENGL_ES3_BIT_KHR:EGL_OPENGL_ES2_BIT; cfg_attrs[3]=render_bit;
    if(!eglChooseConfig(dpy,cfg_attrs,&cfg,1,&count)||count<1) { show_error("eglChooseConfig"); goto done; }
    surface=eglCreatePbufferSurface(dpy,cfg,pb_attrs);
    if(surface==EGL_NO_SURFACE) { show_error("eglCreatePbufferSurface"); goto done; }
    ctx_attrs[1]=es; ctx=eglCreateContext(dpy,cfg,EGL_NO_CONTEXT,ctx_attrs);
    if(ctx==EGL_NO_CONTEXT) { show_error("eglCreateContext"); goto done; }
    if(!eglMakeCurrent(dpy,surface,surface,ctx)) { show_error("eglMakeCurrent"); goto done; }
    if(!eglQueryContext(dpy,ctx,EGL_CONTEXT_CLIENT_VERSION,&actual_es)) { show_error("eglQueryContext"); goto done; }
    vendor=glGetString(GL_VENDOR); renderer=glGetString(GL_RENDERER);
    version=glGetString(GL_VERSION); glsl=glGetString(GL_SHADING_LANGUAGE_VERSION);
    printf("EGL_CONTEXT_CLIENT_VERSION=%d\nGL_VENDOR=%s\nGL_RENDERER=%s\nGL_VERSION=%s\nGLSL_VERSION=%s\n",
        actual_es,vendor?(const char *)vendor:"(null)",renderer?(const char *)renderer:"(null)",
        version?(const char *)version:"(null)",glsl?(const char *)glsl:"(null)");
    if(!vendor||!renderer||!version||!glsl) { fprintf(stderr,"ERROR=missing GL identity string\n"); goto done; }
    if(es==3 && (actual_es<3 || !strstr((const char *)version,"OpenGL ES 3"))) {
        fprintf(stderr,"ERROR=GLES3 was requested but not returned\n"); goto done;
    }
    if(expect && !strstr((const char *)renderer,expect)) {
        fprintf(stderr,"ERROR=renderer mismatch; expected substring '%s'\n",expect); goto done;
    }
    glerr=glGetError(); if(glerr!=GL_NO_ERROR) { fprintf(stderr,"ERROR=initial GL error 0x%04x\n",glerr); goto done; }
    glViewport(0,0,64,64); glClearColor(0.25f,0.50f,0.75f,1.0f);
    glClear(GL_COLOR_BUFFER_BIT); glFinish();
    glReadPixels(32,32,1,1,GL_RGBA,GL_UNSIGNED_BYTE,pixel); glerr=glGetError();
    printf("PIXEL_RGBA=%u,%u,%u,%u\nGL_ERROR=0x%04x\n",pixel[0],pixel[1],pixel[2],pixel[3],glerr);
    if(glerr!=GL_NO_ERROR || abs((int)pixel[0]-64)>2 || abs((int)pixel[1]-128)>2 ||
       abs((int)pixel[2]-191)>2 || abs((int)pixel[3]-255)>2) {
        fprintf(stderr,"ERROR=framebuffer readback mismatch\n"); goto done;
    }
    puts("TEST_RESULT=PASS"); ok=1;
done:
    if(dpy!=EGL_NO_DISPLAY && initialized) {
        eglMakeCurrent(dpy,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);
        if(ctx!=EGL_NO_CONTEXT) eglDestroyContext(dpy,ctx);
        if(surface!=EGL_NO_SURFACE) eglDestroySurface(dpy,surface);
        eglTerminate(dpy);
    }
    if(gbm) gbm_device_destroy(gbm);
    if(fd>=0) close(fd);
    return ok?0:1;
}
