/*
 * GA36 GPU benchmark helper - GLES 2.0
 * Runs as a separate process so the Control Center renderer is not measured.
 * It never changes kernel modules, clocks, governors, or system configuration.
 */
#include <SDL2/SDL.h>
#include <GLES2/gl2.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <sys/resource.h>
#include <unistd.h>

static std::string readText(const char *p) {
    std::ifstream f(p); std::string s; std::getline(f,s); return s;
}
static double cpuPercent() {
    static unsigned long long pt=0, pi=0;
    std::ifstream f("/proc/stat"); std::string c;
    unsigned long long a=0,b=0,d=0,e=0,g=0,h=0,i=0;
    f>>c>>a>>b>>d>>e>>g>>h>>i;
    unsigned long long total=a+b+d+e+g+h+i, idle=e+g;
    double out=0;
    if(pt && total>pt) out=100.0*(double)((total-pt)-(idle-pi))/(double)(total-pt);
    pt=total; pi=idle; return std::max(0.0,std::min(100.0,out));
}
static long long memAvailableKB() {
    std::ifstream f("/proc/meminfo"); std::string k,u; long long n=0;
    while(f>>k>>n>>u) if(k=="MemAvailable:") return n;
    return -1;
}
static double temperatureC() {
    for(int i=0;i<16;i++) {
        char p[128]; std::snprintf(p,sizeof(p),"/sys/class/thermal/thermal_zone%d/temp",i);
        std::ifstream f(p); long long n=0;
        if(f>>n) return (n>1000||n<-1000)?n/1000.0:(double)n;
    }
    return -1;
}
static GLuint shader(GLenum type,const char *src) {
    GLuint s=glCreateShader(type); glShaderSource(s,1,&src,NULL); glCompileShader(s);
    GLint ok=0; glGetShaderiv(s,GL_COMPILE_STATUS,&ok);
    if(!ok) { char log[1024]={0}; glGetShaderInfoLog(s,sizeof(log),NULL,log); std::cerr<<"shader: "<<log<<"\n"; glDeleteShader(s); return 0; }
    return s;
}
static GLuint program(const char *vs,const char *fs) {
    GLuint a=shader(GL_VERTEX_SHADER,vs), b=shader(GL_FRAGMENT_SHADER,fs);
    if(!a||!b) return 0;
    GLuint p=glCreateProgram(); glAttachShader(p,a); glAttachShader(p,b); glBindAttribLocation(p,0,"aPos"); glBindAttribLocation(p,1,"aUv"); glLinkProgram(p);
    glDeleteShader(a); glDeleteShader(b);
    GLint ok=0; glGetProgramiv(p,GL_LINK_STATUS,&ok);
    if(!ok) { char log[1024]={0}; glGetProgramInfoLog(p,sizeof(log),NULL,log); std::cerr<<"link: "<<log<<"\n"; glDeleteProgram(p); return 0; }
    return p;
}
static void identity(float *m) { std::memset(m,0,16*sizeof(float)); m[0]=m[5]=m[10]=m[15]=1; }
static void perspective(float *m,float aspect,float zrot) {
    const float f=1.0f/std::tan(0.785398163f/2.0f), c=std::cos(zrot), s=std::sin(zrot);
    std::memset(m,0,16*sizeof(float));
    m[0]=f/aspect*c; m[1]=f/aspect*s; m[4]=-f*s; m[5]=f*c;
    m[10]=-1.02f; m[11]=-1.0f; m[14]=-0.202f;
}
static const char *vsrc =
    "attribute vec3 aPos; attribute vec2 aUv; uniform mat4 uMvp; varying vec2 vUv;"
    "void main(){ gl_Position=uMvp*vec4(aPos,1.0); vUv=aUv; }";
static const char *fsrc =
    "precision mediump float; uniform sampler2D uTex; uniform vec4 uColor; uniform int uUseTex; varying vec2 vUv;"
    "void main(){ gl_FragColor=(uUseTex==1)?texture2D(uTex,vUv)*uColor:uColor; }";
static const GLfloat tri[] = {
    -0.85f,-0.75f,0, 0,0,  0.85f,-0.75f,0, 1,0,  0,0.85f,0, .5f,1
};
static const GLfloat cube[] = {
 // six faces, two triangles per face; positions and UVs
 -1,-1,1,0,0, 1,-1,1,1,0, 1,1,1,1,1, -1,-1,1,0,0, 1,1,1,1,1, -1,1,1,0,1,
 1,-1,-1,0,0, -1,-1,-1,1,0, -1,1,-1,1,1, 1,-1,-1,0,0, -1,1,-1,1,1, 1,1,-1,0,1,
 -1,-1,-1,0,0, -1,-1,1,1,0, -1,1,1,1,1, -1,-1,-1,0,0, -1,1,1,1,1, -1,1,-1,0,1,
 1,-1,1,0,0, 1,-1,-1,1,0, 1,1,-1,1,1, 1,-1,1,0,0, 1,1,-1,1,1, 1,1,1,0,1,
 -1,1,1,0,0, 1,1,1,1,0, 1,1,-1,1,1, -1,1,1,0,0, 1,1,-1,1,1, -1,1,-1,0,1,
 -1,-1,-1,0,0, 1,-1,-1,1,0, 1,-1,1,1,1, -1,-1,-1,0,0, 1,-1,1,1,1, -1,-1,1,0,1
};
static void multiply(const float *a,const float *b,float *o) {
    float t[16]; for(int c=0;c<4;c++) for(int r=0;r<4;r++) t[c*4+r]=a[r]*b[c*4]+a[4+r]*b[c*4+1]+a[8+r]*b[c*4+2]+a[12+r]*b[c*4+3];
    std::memcpy(o,t,sizeof(t));
}
int main(int argc,char **argv) {
    std::string level="basic", output="";
    int seconds=15;
    for(int i=1;i<argc;i++) {
        if(!std::strcmp(argv[i],"--level")&&i+1<argc) level=argv[++i];
        else if(!std::strcmp(argv[i],"--seconds")&&i+1<argc) seconds=std::max(5,std::min(180,std::atoi(argv[++i])));
        else if(!std::strcmp(argv[i],"--output")&&i+1<argc) output=argv[++i];
    }
    if(level!="basic"&&level!="intermediate"&&level!="advanced") { std::cerr<<"invalid level\n"; return 2; }
    if(SDL_Init(SDL_INIT_VIDEO)!=0) { std::cerr<<SDL_GetError()<<"\n"; return 3; }
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK,SDL_GL_CONTEXT_PROFILE_ES);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION,2); SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION,0);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE,level=="advanced"?16:0);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER,1);
    SDL_Window *w=SDL_CreateWindow("GA36 GPU Benchmark",SDL_WINDOWPOS_CENTERED,SDL_WINDOWPOS_CENTERED,640,480,SDL_WINDOW_OPENGL|SDL_WINDOW_SHOWN);
    if(!w) { std::cerr<<"window: "<<SDL_GetError()<<"\n"; SDL_Quit(); return 4; }
    SDL_GLContext ctx=SDL_GL_CreateContext(w);
    if(!ctx) { std::cerr<<"GLES2 context: "<<SDL_GetError()<<"\n"; SDL_DestroyWindow(w); SDL_Quit(); return 5; }
    SDL_GL_SetSwapInterval(0);
    const char *vendor=(const char*)glGetString(GL_VENDOR), *renderer=(const char*)glGetString(GL_RENDERER), *version=(const char*)glGetString(GL_VERSION);
    GLuint p=program(vsrc,fsrc); if(!p) { SDL_GL_DeleteContext(ctx); SDL_DestroyWindow(w); SDL_Quit(); return 6; }
    GLuint tex=0; glGenTextures(1,&tex); glBindTexture(GL_TEXTURE_2D,tex);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_LINEAR); glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_LINEAR);
    const int tw=128, th=128; std::vector<unsigned char> pixels(tw*th*4);
    for(int y=0;y<th;y++) for(int x=0;x<tw;x++) { int q=((x/8+y/8)&1)?220:60, k=(y*tw+x)*4; pixels[k]=q;pixels[k+1]=255-q/2;pixels[k+2]=180;pixels[k+3]=220; }
    glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA,tw,th,0,GL_RGBA,GL_UNSIGNED_BYTE,&pixels[0]);
    GLint mvp=glGetUniformLocation(p,"uMvp"), color=glGetUniformLocation(p,"uColor"), useTex=glGetUniformLocation(p,"uUseTex");
    glUseProgram(p); glUniform1i(glGetUniformLocation(p,"uTex"),0);
    glEnableVertexAttribArray(0); glEnableVertexAttribArray(1);
    glVertexAttribPointer(0,3,GL_FLOAT,GL_FALSE,5*sizeof(GLfloat),tri);
    glVertexAttribPointer(1,2,GL_FLOAT,GL_FALSE,5*sizeof(GLfloat),tri+3);
    glViewport(0,0,640,480);
    if(level=="advanced") { glEnable(GL_DEPTH_TEST); glDepthFunc(GL_LEQUAL); }
    if(level=="intermediate") { glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA); }
    std::vector<double> frames; frames.reserve(seconds*60+2000);
    Uint32 start=SDL_GetTicks(), warm=start+2000, end=start+(Uint32)(seconds+2)*1000, last=start;
    cpuPercent();
    unsigned long long draws=0; bool quit=false; float angle=0;
    while(!quit && SDL_GetTicks()<end) {
        SDL_Event ev; while(SDL_PollEvent(&ev)) if(ev.type==SDL_QUIT) quit=true;
        Uint32 now=SDL_GetTicks(); Uint32 frameMs=now-last; float dt=frameMs/1000.0f; last=now; angle+=dt;
        glViewport(0,0,640,480); glClearColor(.035f,.055f,.08f,1); glClear(GL_COLOR_BUFFER_BIT|(level=="advanced"?GL_DEPTH_BUFFER_BIT:0));
        glUseProgram(p); glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D,tex);
        float model[16], proj[16], m[16]; identity(model);
        if(level=="advanced") {
            float c=std::cos(angle),s=std::sin(angle); model[0]=c;model[2]=-s;model[8]=s;model[10]=c;model[12]=0;model[13]=0;model[14]=-3.2f;
            perspective(proj,640.0f/480.0f,angle*.37f); multiply(proj,model,m);
            glVertexAttribPointer(0,3,GL_FLOAT,GL_FALSE,5*sizeof(GLfloat),cube);
            glVertexAttribPointer(1,2,GL_FLOAT,GL_FALSE,5*sizeof(GLfloat),cube+3);
            glUniform1i(useTex,1); glUniform4f(color,1,1,1,1); glUniformMatrix4fv(mvp,1,GL_FALSE,m);
            glDrawArrays(GL_TRIANGLES,0,36); draws+=36;
        } else {
            identity(m); glUniformMatrix4fv(mvp,1,GL_FALSE,m);
            glUniform1i(useTex,level=="intermediate"?1:0);
            glUniform4f(color,.25f,.85f,.72f,level=="intermediate"?.82f:1.0f);
            for(int n=0;n<(level=="intermediate"?8:1);n++) {
                glDrawArrays(GL_TRIANGLES,0,3); draws+=3;
            }
        }
        SDL_GL_SwapWindow(w);
        if(now>=warm) frames.push_back((double)std::max(1u,frameMs));
    }
    Uint32 finish=SDL_GetTicks(); glFinish();
    std::sort(frames.begin(),frames.end());
    double avg=frames.empty()?0:(double)frames.size()*1000.0/std::max(1u,finish-warm);
    double p50=frames.empty()?0:frames[frames.size()/2], p95=frames.empty()?0:frames[(frames.size()-1)*95/100], p99=frames.empty()?0:frames[(frames.size()-1)*99/100];
    double low1=0; if(!frames.empty()) { size_t n=std::max((size_t)1,frames.size()/100); double sum=0; for(size_t i=0;i<n;i++)sum+=frames[frames.size()-1-i]; low1=1000.0/(sum/n); }
    double cpuSample=cpuPercent();
    const char *v=vendor?vendor:"unknown", *r=renderer?renderer:"unknown", *ver=version?version:"unknown";
    std::ostream *out=&std::cout; std::ofstream file;
    if(!output.empty()) { file.open(output.c_str(),std::ios::app); if(file)out=&file; }
    *out<<"{\"level\":\""<<level<<"\",\"api\":\"OpenGL ES\",\"vendor\":\""<<v<<"\",\"renderer\":\""<<r<<"\",\"version\":\""<<ver<<"\",\"fps_avg\":"<<avg<<",\"fps_1pct_low\":"<<low1<<",\"frame_ms_p50\":"<<p50<<",\"frame_ms_p95\":"<<p95<<",\"frame_ms_p99\":"<<p99<<",\"draw_vertices\":"<<draws<<",\"cpu_percent_sample\":"<<cpuSample<<",\"mem_available_kb\":"<<memAvailableKB()<<",\"temperature_c\":"<<temperatureC()<<"}\n";
    out->flush();
    glDeleteTextures(1,&tex); glDeleteProgram(p); SDL_GL_DeleteContext(ctx); SDL_DestroyWindow(w); SDL_Quit();
    return frames.empty()?7:0;
}
