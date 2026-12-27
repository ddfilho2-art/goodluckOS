#include <SDL2/SDL.h>
#include "imgui.h"
#include "imgui_impl_sdl2.h"
#include "imgui_impl_sdlrenderer2.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <dirent.h>
#include <fstream>
#include <sstream>
#include <string>
#include <sys/statvfs.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <sys/utsname.h>
#include <unistd.h>
#include <vector>

namespace {
std::string trim(const std::string& s) {
    const std::string::size_type a=s.find_first_not_of(" \t\r\n");
    if(a==std::string::npos) return "";
    return s.substr(a,s.find_last_not_of(" \t\r\n")-a+1);
}
std::string readFile(const std::string& p) {
    std::ifstream f(p.c_str()); if(!f) return "";
    std::ostringstream o; o<<f.rdbuf(); return trim(o.str());
}
// Keep the UI responsive when the diagnostic report grows across repeated runs.
std::string readTailFile(const std::string& p, std::size_t maxBytes) {
    std::ifstream f(p.c_str(), std::ios::binary);
    if (!f) return "";
    f.seekg(0, std::ios::end);
    const std::streamoff length = f.tellg();
    const std::streamoff start = length > static_cast<std::streamoff>(maxBytes)
        ? length - static_cast<std::streamoff>(maxBytes) : 0;
    f.seekg(start, std::ios::beg);
    std::ostringstream out;
    out << f.rdbuf();
    const std::string content = out.str();
    return start > 0 ? std::string("[inicio do relatorio omitido]\n") + content : content;
}
bool readNumber(const std::string& p,long long& n) {
    const std::string s=readFile(p); if(s.empty()) return false;
    char* end=NULL; long long v=std::strtoll(s.c_str(),&end,10);
    if(end==s.c_str()) return false; n=v; return true;
}
std::string cpuField(const std::string& key) {
    std::ifstream f("/proc/cpuinfo"); std::string line;
    while(std::getline(f,line)) {
        const std::string::size_type c=line.find(':');
        if(c!=std::string::npos && trim(line.substr(0,c))==key) return trim(line.substr(c+1));
    }
    return "";
}
std::string cpuName() {
    std::string s=cpuField("model name");
    if(s.empty()) s=cpuField("Processor");
    if(s.empty()) s=cpuField("Hardware");
    return s.empty()?"CPU ARM (modelo nao informado pelo kernel)":s;
}
int cpuCores() {
    std::ifstream f("/proc/cpuinfo"); std::string line; int n=0;
    while(std::getline(f,line)) if(line.find("processor")==0 && line.find(':')!=std::string::npos) ++n;
    return n;
}
std::string fmtBytes(unsigned long long b) {
    char out[64];
    if(b>=1073741824ULL) std::snprintf(out,sizeof(out),"%.2f GiB",b/1073741824.0);
    else if(b>=1048576ULL) std::snprintf(out,sizeof(out),"%.1f MiB",b/1048576.0);
    else std::snprintf(out,sizeof(out),"%llu KiB",b/1024ULL);
    return out;
}
std::string fmtKB(unsigned long long k) { return fmtBytes(k*1024ULL); }

struct CpuTicks { unsigned long long total,idle; CpuTicks():total(0),idle(0){} };
CpuTicks readTicks() {
    CpuTicks r; std::ifstream f("/proc/stat"); std::string cpu;
    unsigned long long a=0,b=0,c=0,d=0,e=0,g=0,h=0,i=0;
    if(f>>cpu>>a>>b>>c>>d>>e>>g>>h>>i) { r.idle=d+e; r.total=a+b+c+d+e+g+h+i; }
    return r;
}
class CpuMeter {
    CpuTicks prev; float percent;
public:
    CpuMeter():prev(readTicks()),percent(0){}
    void update() {
        CpuTicks now=readTicks();
        if(now.total>prev.total) {
            unsigned long long total=now.total-prev.total, idle=now.idle-prev.idle;
            if(total) percent=std::max(0.0f,std::min(100.0f,100.0f*(float)(total-idle)/(float)total));
        }
        prev=now;
    }
    float value() const { return percent; }
};

struct Memory {
    unsigned long long total,free,available,buffers,cached,swapTotal,swapFree;
    Memory():total(0),free(0),available(0),buffers(0),cached(0),swapTotal(0),swapFree(0){}
};
Memory readMemory() {
    Memory m; std::ifstream f("/proc/meminfo"); std::string key,unit; unsigned long long n;
    while(f>>key>>n>>unit) {
        if(key=="MemTotal:")m.total=n; else if(key=="MemFree:")m.free=n;
        else if(key=="MemAvailable:")m.available=n; else if(key=="Buffers:")m.buffers=n;
        else if(key=="Cached:")m.cached=n; else if(key=="SwapTotal:")m.swapTotal=n;
        else if(key=="SwapFree:")m.swapFree=n;
    }
    return m;
}
std::string freq(const std::string& p) {
    long long n=0; if(!readNumber(p,n)||n<=0)return "Nao informado";
    char b[32]; std::snprintf(b,sizeof(b),"%.0f MHz",n/1000.0); return b;
}
std::string governor() {
    std::string s=readFile("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor");
    return s.empty()?"Interface cpufreq nao exposta":s;
}
std::string frequencyRange() {
    std::string lo=freq("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_min_freq");
    std::string hi=freq("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq");
    if(lo=="Nao informado"&&hi=="Nao informado")return "Limites nao expostos pelo kernel";
    return lo+" - "+hi;
}
struct Temp { std::string name; double c; };
std::vector<Temp> temperatures() {
    std::vector<Temp> v; DIR* d=opendir("/sys/class/thermal"); if(!d)return v;
    struct dirent* e;
    while((e=readdir(d))!=NULL) {
        if(std::strncmp(e->d_name,"thermal_zone",12)!=0)continue;
        std::string base=std::string("/sys/class/thermal/")+e->d_name;
        long long raw=0; if(!readNumber(base+"/temp",raw))continue;
        Temp t; t.name=readFile(base+"/type"); if(t.name.empty())t.name=e->d_name;
        t.c=(raw>1000||raw<-1000)?raw/1000.0:(double)raw; v.push_back(t);
    }
    closedir(d); return v;
}
std::string linkName(const std::string& p) {
    char b[512]; ssize_t n=readlink(p.c_str(),b,sizeof(b)-1);
    if(n<0)return ""; b[n]='\0'; std::string s(b);
    std::string::size_type slash=s.find_last_of('/'); return slash==std::string::npos?s:s.substr(slash+1);
}
std::string gpuDriver() {
    DIR* d=opendir("/sys/class/drm");
    if(!d)return "DRM nao exposto";
    struct dirent* e;
    std::string result;
    while((e=readdir(d))!=NULL) {
        const bool card = std::strncmp(e->d_name,"card",4)==0;
        const bool render = std::strncmp(e->d_name,"renderD",7)==0;
        if(!card && !render)continue;
        const std::string driver=linkName(std::string("/sys/class/drm/")+e->d_name+"/device/driver");
        if(driver.empty())continue;
        if(!result.empty())result += "\n";
        result += std::string(e->d_name)+" = "+driver;
    }
    closedir(d);
    return result.empty()?"Driver DRM nao identificado":result;
}
std::string gpuTelemetry() {
    const char* direct[] = {
        "/sys/bus/platform/devices/1c40000.gpu/gpu_utilization",
        "/sys/devices/platform/1c40000.gpu/gpu_utilization",
        "/sys/devices/platform/soc/1c40000.gpu/gpu_utilization"
    };
    for (size_t i = 0; i < sizeof(direct)/sizeof(direct[0]); ++i) {
        std::string v = readFile(direct[i]);
        if (!v.empty()) return v;
    }
    DIR* d = opendir("/sys/bus/platform/devices");
    if (d) {
        struct dirent* e;
        while ((e = readdir(d)) != NULL) {
            if (!std::strstr(e->d_name, "gpu")) continue;
            std::string p = std::string("/sys/bus/platform/devices/") + e->d_name + "/gpu_utilization";
            std::string v = readFile(p);
            if (!v.empty()) { closedir(d); return v; }
        }
        closedir(d);
    }
    return "Telemetria cumulativa nao presente neste kernel";
}
std::string gpuDevfreq(const char* leaf) {
    const std::string base = "/sys/class/devfreq/1c40000.gpu/";
    std::string value = readFile(base + leaf);
    if (!value.empty()) return value;
    DIR* d = opendir("/sys/class/devfreq");
    if (!d) return "Nao informado";
    struct dirent* e;
    while ((e = readdir(d)) != NULL) {
        if (!std::strstr(e->d_name, "gpu")) continue;
        value = readFile(std::string("/sys/class/devfreq/") + e->d_name + "/" + leaf);
        if (!value.empty()) break;
    }
    closedir(d);
    return value.empty() ? "Nao informado" : value;
}
std::string gpuFrequencyMHz() {
    long long n = 0;
    if (!readNumber("/sys/class/devfreq/1c40000.gpu/cur_freq", n)) {
        std::string s = gpuDevfreq("cur_freq");
        char* end = NULL;
        n = std::strtoll(s.c_str(), &end, 10);
        if (!end || end == s.c_str()) return "Nao informado";
    }
    char out[48]; std::snprintf(out, sizeof(out), "%.0f MHz", n / 1000000.0);
    return out;
}
std::vector<std::string> graphicsMaps() {
    std::vector<std::string> v; std::ifstream f("/proc/self/maps"); std::string line;
    while(std::getline(f,line)) {
        if(line.find("libEGL")==std::string::npos&&line.find("libGLES")==std::string::npos&&line.find("/dri/")==std::string::npos)continue;
        std::string::size_type p=line.find_last_of('/');
        std::string name=p==std::string::npos?line:line.substr(p+1);
        if(std::find(v.begin(),v.end(),name)==v.end())v.push_back(name);
    }
    return v;
}
struct Battery {
    bool found; std::string name,status; long long capacity,voltage,current,temp;
    Battery():found(false),capacity(-1),voltage(-1),current(-1),temp(-1){}
};
Battery readBattery() {
    Battery b; DIR* d=opendir("/sys/class/power_supply"); if(!d)return b;
    struct dirent* e;
    while((e=readdir(d))!=NULL) {
        std::string base=std::string("/sys/class/power_supply/")+e->d_name;
        if(readFile(base+"/type")!="Battery")continue;
        b.found=true; b.name=e->d_name; b.status=readFile(base+"/status");
        readNumber(base+"/capacity",b.capacity); readNumber(base+"/voltage_now",b.voltage);
        readNumber(base+"/current_now",b.current); readNumber(base+"/temp",b.temp); break;
    }
    closedir(d); return b;
}
std::string voltage(long long n) {
    if(n<0)return "Nao informado"; char b[32]; std::snprintf(b,sizeof(b),"%.2f V",n/1000000.0); return b;
}
std::string current(long long n) {
    if(n<0)return "Nao informado"; char b[32]; std::snprintf(b,sizeof(b),"%.0f mA",n/1000.0); return b;
}
std::string batteryTemp(long long n) {
    if(n<0)return "Nao informado"; char b[32]; std::snprintf(b,sizeof(b),"%.1f C",n/10.0); return b;
}
std::string osName() {
    std::ifstream f("/etc/os-release"); std::string s;
    while(std::getline(f,s))if(s.find("PRETTY_NAME=")==0)return trim(s.substr(12));
    return "Linux embarcado";
}
std::string storage(const char* path) {
    struct statvfs s; if(statvfs(path,&s)!=0)return std::string(path)+": nao montado";
    unsigned long long total=(unsigned long long)s.f_blocks*s.f_frsize;
    unsigned long long free=(unsigned long long)s.f_bavail*s.f_frsize;
    return std::string(path)+": "+fmtBytes(free)+" livres / "+fmtBytes(total);
}
std::string readWhole(const char* path) { return readFile(path); }
void value(const char* label,const std::string& val) {
    ImGui::TextDisabled("%s",label); ImGui::TextWrapped("%s",val.empty()?"Nao informado":val.c_str()); ImGui::Spacing();
}
void metric(const char* label,const std::string& val,float portion) {
    ImGui::BeginChild(label,ImVec2(0,72),true);
    ImGui::TextDisabled("%s",label); ImGui::Text("%s",val.c_str());
    if(portion>=0)ImGui::ProgressBar(std::max(0.0f,std::min(1.0f,portion)),ImVec2(-1,6),"");
    ImGui::EndChild();
}
void summary(const CpuMeter& cpu,const Memory& m,const std::vector<Temp>& t,const Battery& b,const SDL_RendererInfo& ri) {
    char c[24],r[24],temp[24]; std::snprintf(c,sizeof(c),"%.0f%%",cpu.value());
    float used=m.total&&m.available<=m.total?(float)(m.total-m.available)/(float)m.total:0;
    std::snprintf(r,sizeof(r),"%.0f%%",used*100.0f);
    std::string tv="N/D"; if(!t.empty()){std::snprintf(temp,sizeof(temp),"%.1f C",t[0].c);tv=temp;}
    std::string bv=b.found&&b.capacity>=0?std::to_string((int)b.capacity)+"%":"N/D";
    ImGui::Columns(2,"metrics",false);
    metric("CPU - USO",c,cpu.value()/100.0f); ImGui::NextColumn();
    metric("MEMORIA - EM USO",r,used); ImGui::NextColumn();
    metric("TEMPERATURA",tv,-1); ImGui::NextColumn();
    metric("BATERIA",bv,b.found&&b.capacity>=0?(float)b.capacity/100.0f:-1);
    ImGui::Columns(1); ImGui::Separator();
    value("PROCESSADOR",cpuName()); value("GPU / DRIVER DRM",gpuDriver());
    value("RENDERIZADOR SDL",ri.name?ri.name:"Nao identificado");
}
void cpuPage(const CpuMeter& cpu) {
    char p[24];std::snprintf(p,sizeof(p),"%.1f%%",cpu.value());
    value("MODELO REPORTADO PELO KERNEL",cpuName());
    value("HARDWARE",cpuField("Hardware")); value("NUCLEOS LOGICOS",std::to_string(cpuCores()));
    value("UTILIZACAO TOTAL",p); value("FREQUENCIA ATUAL CPU0",freq("/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq"));
    value("FREQUENCIA MAXIMA",freq("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq"));
    value("FAIXA DE FREQUENCIA",frequencyRange()); value("GOVERNADOR",governor());
    value("ARM IMPLEMENTER / PART",cpuField("CPU implementer")+" / "+cpuField("CPU part"));
}
void memoryPage(const Memory& m) {
    unsigned long long used=m.total>m.available?m.total-m.available:0;
    value("RAM TOTAL",fmtKB(m.total)); value("RAM EM USO",fmtKB(used));
    value("RAM DISPONIVEL",fmtKB(m.available)); value("RAM LIVRE",fmtKB(m.free));
    value("BUFFERS / CACHE",fmtKB(m.buffers)+" / "+fmtKB(m.cached));
    value("SWAP TOTAL / LIVRE",fmtKB(m.swapTotal)+" / "+fmtKB(m.swapFree));
    long long z=0; value("ZRAM CONFIGURADA",readNumber("/sys/block/zram0/disksize",z)&&z>0?fmtBytes((unsigned long long)z):"Dispositivo zram0 nao encontrado");
}
void gpuPage(const SDL_RendererInfo& ri) {
    value("GPU / DRIVER DRM",gpuDriver());
    value("BACKEND DE VIDEO SDL",SDL_GetCurrentVideoDriver()?SDL_GetCurrentVideoDriver():"Nao identificado");
    value("RENDERIZADOR SDL",ri.name?ri.name:"Nao identificado");
    value("ACELERACAO SDL",(ri.flags&SDL_RENDERER_ACCELERATED)?"SDL informa aceleracao por hardware":"SDL nao informa aceleracao por hardware");
    value("TEXTURAS MAXIMAS SDL",std::to_string(ri.max_texture_width)+" x "+std::to_string(ri.max_texture_height));
    value("FREQUENCIA GPU",gpuFrequencyMHz());
    value("GOVERNADOR GPU",gpuDevfreq("governor"));
    value("TELEMETRIA GPU LIMA (ns)",gpuTelemetry());
    value("CMA",readFile("/proc/meminfo").find("CmaTotal:") != std::string::npos ? "Consulte o relatorio completo para CmaTotal/CmaFree" : "Nao exposta em /proc/meminfo");
    std::vector<std::string> maps=graphicsMaps();std::string libs;
    for(size_t i=0;i<maps.size();++i){if(i)libs+="\n";libs+=maps[i];}
    value("BIBLIOTECAS EGL / GLES / DRI MAPEADAS",libs.empty()?"Nenhuma identificada no processo":libs);
    value("OPENGL / EGL", "Renderer, API e precisao de shader sao confirmados pelo teste EGL independente; o backend SDL, isoladamente, nao prova Lima.");
}

std::string copyExecutableToTmp(const std::string& source, const std::string& prefix) {
    static unsigned int sequence = 0;
    std::ifstream in(source.c_str(), std::ios::binary);
    if (!in) return "";
    std::ostringstream name;
    name << "/tmp/" << prefix << "-" << getpid() << "-" << (++sequence);
    const std::string target = name.str();
    std::ofstream out(target.c_str(), std::ios::binary | std::ios::trunc);
    if (!out) return "";
    out << in.rdbuf();
    out.close();
    if (!out.good() || chmod(target.c_str(), 0755) != 0) {
        unlink(target.c_str());
        return "";
    }
    return target;
}

bool launchGpuBenchmark(const char *level,const char *seconds) {
    const pid_t pid=fork();
    if(pid<0)return false;
    if(pid==0) {
        const std::string executable = copyExecutableToTmp(
            "/home/player/.local/share/ga36-control-center/ga36-gpu-benchmark",
            "ga36-gpu-benchmark");
        if (executable.empty()) _exit(126);
        execl(executable.c_str(),"ga36-gpu-benchmark","--level",level,
              "--seconds",seconds,"--output",
              "/home/player/.local/share/ga36-control-center/gpu-results.jsonl",
              (char*)NULL);
        _exit(127);
    }
    return true;
}
std::string lastBenchmarkResults() {
    std::ifstream f("/home/player/.local/share/ga36-control-center/gpu-results.jsonl");
    std::string line, last, previous;
    while(std::getline(f,line)){previous=last;last=line;}
    return previous.empty()?last:previous+"\n"+last;
}
bool gpuLabPage() {
    bool started=false;
    value("BENCHMARK GLES", "Executa um processo separado com contexto OpenGL ES 2.0 real. O monitor fecha antes do teste para liberar a tela e evitar contaminar a medicao.");
    value("RENDERIZADOR ATUAL DO SISTEMA",gpuDriver());
    value("DRIVER ARM MALI r6p2", "O teste automatico nao troca modulos. Para testar o driver ARM, a execucao deve ser iniciada pelo wrapper glos-gpu do pacote goodluckOS-mali-driver, que faz a troca e a restauracao de forma isolada.");
    ImGui::Separator();
    ImGui::TextWrapped("Escolha um nivel. O Control Center sera fechado e o benchmark abrira sua propria janela. Ao terminar, o resultado sera gravado em gpu-results.jsonl. Reabra o Control Center para consultar o historico.");
    if(ImGui::Button("Executar basico - 15 s",ImVec2(-1,36))) {
        started=launchGpuBenchmark("basic","15");
    }
    if(ImGui::Button("Executar intermediario - 30 s",ImVec2(-1,36))) {
        started=launchGpuBenchmark("intermediate","30");
    }
    if(ImGui::Button("Executar avancado 3D - 60 s",ImVec2(-1,36))) {
        started=launchGpuBenchmark("advanced","60");
    }
    ImGui::Separator();
    ImGui::TextDisabled("ULTIMOS RESULTADOS (JSONL)");
    const std::string results=lastBenchmarkResults();
    ImGui::BeginChild("gpu_results",ImVec2(0,120),true);
    ImGui::TextWrapped("%s",results.empty()?"Nenhum benchmark executado ainda.":results.c_str());
    ImGui::EndChild();
    return started;
}
bool diagnosticsPage(pid_t& diagnosticsPid, int lastExit) {
    static bool launchFailed = false;
    value("DIAGNOSTICO COMPLETO", "Uma unica execucao coleta o estado do sistema, DRM/CMA, telemetria Lima, EGL/GLES, shaders, benchmark de desenho e decodificacao H.264 por hardware e CPU.");
    value("ARQUIVO TXT", "/home/player/GA36-diagnostics.txt");
    value("ESCOPO DE SEGURANCA", "Somente leitura no sistema: nao troca drivers, nao altera clocks, governor, tensao, kernel ou particoes.");
    ImGui::Separator();
    bool started = false;
    if (diagnosticsPid <= 0) {
        if (ImGui::Button("EXECUTAR DIAGNOSTICO COMPLETO", ImVec2(-1, 42))) {
            diagnosticsPid = fork();
            if (diagnosticsPid == 0) {
                execl("/bin/sh", "sh", "/home/player/.local/share/ga36-control-center/ga36-diagnostics-suite.sh", (char*)NULL);
                _exit(127);
            }
            launchFailed = diagnosticsPid < 0;
            if (diagnosticsPid > 0) started = true;
        }
    } else {
        ImGui::TextDisabled("DIAGNOSTICO EM EXECUCAO");
    }
    if (launchFailed) value("ERRO AO INICIAR", "Nao foi possivel criar o processo de diagnostico. Feche outros aplicativos e tente novamente.");
    const std::string progressFile = readFile("/home/player/.local/share/ga36-control-center/diagnostics-progress.txt");
    std::string progressText = progressFile;
    float progressFraction = 0.0f;
    if (!progressFile.empty()) {
        const std::string::size_type separator = progressFile.find('|');
        if (separator != std::string::npos) {
            const std::string percentText = progressFile.substr(0, separator);
            char* end = NULL;
            const float percent = std::strtof(percentText.c_str(), &end);
            if (end != percentText.c_str()) {
                progressFraction = std::max(0.0f, std::min(1.0f, percent / 100.0f));
            }
            progressText = progressFile.substr(separator + 1);
        }
    }
    if (diagnosticsPid > 0 || !progressFile.empty()) {
        char progressLabel[16];
        std::snprintf(progressLabel, sizeof(progressLabel), "%.0f%%", progressFraction * 100.0f);
        ImGui::ProgressBar(progressFraction, ImVec2(-1, 12), progressLabel);
    }
    value("ETAPA ATUAL", progressText.empty() ? (diagnosticsPid > 0 ? "Preparando..." : "Aguardando execucao") : progressText);
    if (diagnosticsPid <= 0 && lastExit >= 0) {
        value("ULTIMA EXECUCAO", lastExit == 0 ? "Concluida; verifique o resumo no arquivo TXT." : "Finalizou com erro de execucao. O relatorio registra a etapa.");
    }
    static std::string report;
    static Uint32 reportReadAt = 0;
    const Uint32 now = SDL_GetTicks();
    if (now - reportReadAt >= 500 || reportReadAt == 0) {
        report = readTailFile("/home/player/GA36-diagnostics.txt", 4096);
        reportReadAt = now;
    }
    ImGui::TextDisabled("RESUMO DO RELATORIO MAIS RECENTE");
    ImGui::BeginChild("diagnostic_report_preview", ImVec2(0, 112), true);
    ImGui::TextWrapped("%s", report.empty() ? "Nenhum relatorio gerado ainda." : report.c_str());
    ImGui::EndChild();
    return started;
}
void powerPage(const Battery& b,const std::vector<Temp>& t) {
    if(!b.found)value("BATERIA","Nenhuma fonte Battery exposta em /sys/class/power_supply");
    else {
        value("DISPOSITIVO",b.name);value("ESTADO",b.status);
        value("CAPACIDADE",b.capacity>=0?std::to_string((int)b.capacity)+"%":"Nao informado");
        value("TENSAO",voltage(b.voltage));value("CORRENTE",current(b.current));value("TEMPERATURA",batteryTemp(b.temp));
    }
    ImGui::Separator();value("GOVERNADOR DA CPU",governor());value("LIMITES MIN / MAX",frequencyRange());
    ImGui::TextDisabled("SENSORES TERMICOS");
    if(t.empty())ImGui::TextWrapped("Nenhum sensor termico foi exposto pelo kernel.");
    for(size_t i=0;i<t.size();++i){char x[96];std::snprintf(x,sizeof(x),"%s: %.1f C",t[i].name.c_str(),t[i].c);ImGui::BulletText("%s",x);}
    ImGui::TextWrapped("Tela somente de leitura: nenhum perfil de energia ou frequencia e modificado.");
}
void audioPage() {
    value("PLACAS ALSA",readWhole("/proc/asound/cards"));
    value("DISPOSITIVOS PCM",readWhole("/proc/asound/pcm"));
    value("BACKEND DE AUDIO SDL",SDL_GetCurrentAudioDriver()?SDL_GetCurrentAudioDriver():"Audio SDL nao inicializado pelo monitor");
}
void systemPage() {
    struct utsname u;if(uname(&u)==0){value("KERNEL",std::string(u.sysname)+" "+u.release);value("ARQUITETURA",u.machine);}
    value("DISTRIBUICAO",osName());value("ARMAZENAMENTO ROOTFS",storage("/"));
    value("ARMAZENAMENTO HOME",storage("/home/player"));value("ARMAZENAMENTO EXTERNO",storage("/media/external"));
    value("MODULOS",readWhole("/proc/modules").empty()?"Lista de modulos indisponivel":"Lista disponivel em /proc/modules (nao alterada).");
}
void style() {
    ImGui::StyleColorsDark();ImGuiStyle& s=ImGui::GetStyle();
    s.WindowRounding=0;s.FrameRounding=5;s.ChildRounding=5;s.WindowPadding=ImVec2(11,9);
    s.ItemSpacing=ImVec2(7,5);s.FramePadding=ImVec2(7,4);
    s.Colors[ImGuiCol_WindowBg]=ImVec4(.075f,.085f,.10f,1);
    s.Colors[ImGuiCol_ChildBg]=ImVec4(.11f,.13f,.16f,1);
    s.Colors[ImGuiCol_Header]=ImVec4(.10f,.39f,.36f,.8f);
    s.Colors[ImGuiCol_Button]=ImVec4(.13f,.31f,.31f,1);
    s.Colors[ImGuiCol_ButtonHovered]=ImVec4(.16f,.43f,.40f,1);
    s.Colors[ImGuiCol_PlotHistogram]=ImVec4(.22f,.72f,.61f,1);
}
} // namespace

int main(int,char**) {
    if(SDL_Init(SDL_INIT_VIDEO|SDL_INIT_GAMECONTROLLER)!=0) {
        std::cerr << "GA36 Control Center: SDL_Init failed: " << SDL_GetError() << "\n";
        return 1;
    }
    SDL_Window* w=SDL_CreateWindow("GA36 Control Center",SDL_WINDOWPOS_CENTERED,SDL_WINDOWPOS_CENTERED,640,480,SDL_WINDOW_SHOWN|SDL_WINDOW_ALLOW_HIGHDPI);
    if(!w) {
        std::cerr << "GA36 Control Center: SDL_CreateWindow failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }
    SDL_Renderer* r=SDL_CreateRenderer(w,-1,SDL_RENDERER_PRESENTVSYNC|SDL_RENDERER_ACCELERATED);
    if(!r) {
        std::cerr << "GA36 Control Center: accelerated renderer unavailable: " << SDL_GetError()
                  << "; trying software renderer.\n";
        r=SDL_CreateRenderer(w,-1,SDL_RENDERER_SOFTWARE);
    }
    if(!r) {
        std::cerr << "GA36 Control Center: software renderer failed: " << SDL_GetError() << "\n";
        SDL_DestroyWindow(w);SDL_Quit();return 3;
    }
    IMGUI_CHECKVERSION();ImGui::CreateContext();ImGuiIO& io=ImGui::GetIO();
    io.ConfigFlags|=ImGuiConfigFlags_NavEnableGamepad;io.ConfigFlags|=ImGuiConfigFlags_NavEnableKeyboard;style();
    if(!ImGui_ImplSDL2_InitForSDLRenderer(w,r)||!ImGui_ImplSDLRenderer2_Init(r)){
        ImGui::DestroyContext();SDL_DestroyRenderer(r);SDL_DestroyWindow(w);SDL_Quit();return 4;
    }
    SDL_GameController* pad=NULL;
    for(int i=0;i<SDL_NumJoysticks();++i)if(SDL_IsGameController(i)){pad=SDL_GameControllerOpen(i);if(pad)break;}
    SDL_RendererInfo ri;std::memset(&ri,0,sizeof(ri));SDL_GetRendererInfo(r,&ri);
    CpuMeter cpu;Memory mem=readMemory();std::vector<Temp> temps=temperatures();Battery batt=readBattery();
    Uint32 last=0;bool running=true;
    pid_t diagnosticsPid=-1;
    int diagnosticsExit=-1;
    while(running){
        if (diagnosticsPid > 0) {
            int childStatus = 0;
            const pid_t finished = waitpid(diagnosticsPid, &childStatus, WNOHANG);
            if (finished == diagnosticsPid) {
                diagnosticsExit = WIFEXITED(childStatus) ? WEXITSTATUS(childStatus) : 128;
                diagnosticsPid = -1;
            }
        }
        SDL_Event e;while(SDL_PollEvent(&e)){ImGui_ImplSDL2_ProcessEvent(&e);if(e.type==SDL_QUIT)running=false;if(e.type==SDL_KEYDOWN&&e.key.keysym.sym==SDLK_ESCAPE)running=false;}
        Uint32 now=SDL_GetTicks();if(now-last>=500){cpu.update();mem=readMemory();temps=temperatures();batt=readBattery();last=now;}
        ImGui_ImplSDLRenderer2_NewFrame();ImGui_ImplSDL2_NewFrame();ImGui::NewFrame();
        ImGui::SetNextWindowPos(ImVec2(0,0),ImGuiCond_Always);ImGui::SetNextWindowSize(io.DisplaySize,ImGuiCond_Always);
        ImGuiWindowFlags flags=ImGuiWindowFlags_NoDecoration|ImGuiWindowFlags_NoMove|ImGuiWindowFlags_NoSavedSettings|ImGuiWindowFlags_NoBringToFrontOnFocus;
        ImGui::Begin("GA36 Control Center",NULL,flags);
        ImGui::Text("GA36 CONTROL CENTER");ImGui::SameLine();ImGui::TextDisabled("| MONITOR DE HARDWARE");ImGui::Separator();
        if(ImGui::BeginTabBar("hardware_tabs",ImGuiTabBarFlags_FittingPolicyScroll)){
            if(ImGui::BeginTabItem("Resumo")){ImGui::BeginChild("summary",ImVec2(0,0),false);summary(cpu,mem,temps,batt,ri);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("CPU")){ImGui::BeginChild("cpu",ImVec2(0,0),false);cpuPage(cpu);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("Memoria")){ImGui::BeginChild("memory",ImVec2(0,0),false);memoryPage(mem);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("GPU")){ImGui::BeginChild("gpu",ImVec2(0,0),false);gpuPage(ri);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("GPU Lab")){ImGui::BeginChild("gpu_lab",ImVec2(0,0),false);if(gpuLabPage())running=false;ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("Diagnostico")){ImGui::BeginChild("diagnostics",ImVec2(0,0),false);diagnosticsPage(diagnosticsPid,diagnosticsExit);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("Energia")){ImGui::BeginChild("power",ImVec2(0,0),false);powerPage(batt,temps);ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("Audio")){ImGui::BeginChild("audio",ImVec2(0,0),false);audioPage();ImGui::EndChild();ImGui::EndTabItem();}
            if(ImGui::BeginTabItem("Sistema")){ImGui::BeginChild("system",ImVec2(0,0),false);systemPage();ImGui::EndChild();ImGui::EndTabItem();}
            ImGui::EndTabBar();
        }
        ImGui::End();ImGui::Render();SDL_SetRenderDrawColor(r,19,22,27,255);SDL_RenderClear(r);
        ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(),r);SDL_RenderPresent(r);SDL_Delay(10);
    }
    if(pad)SDL_GameControllerClose(pad);
    ImGui_ImplSDLRenderer2_Shutdown();ImGui_ImplSDL2_Shutdown();ImGui::DestroyContext();
    SDL_DestroyRenderer(r);SDL_DestroyWindow(w);SDL_Quit();return 0;
}
