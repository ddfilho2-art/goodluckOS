/*
 * GA36 video benchmark helper
 * Plays an original 6-second H.264 sample through the selected GStreamer decoder,
 * displays the real decoded frames, and records frame cadence and drops.
 * It never changes system configuration, clocks, governors or kernel modules.
 */
#include <SDL2/SDL.h>
#include "imgui.h"
#include "imgui_impl_sdl2.h"
#include "imgui_impl_sdlrenderer2.h"
#include <gst/gst.h>
#include <glib/gstdio.h>
#include <gst/app/gstappsink.h>
#include <gst/video/video.h>
#include <dirent.h>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <sstream>
#include <string>
#include <sys/resource.h>
#include <unistd.h>

namespace {
using Clock = std::chrono::steady_clock;

std::string jsonEscape(const std::string& s) {
    std::string out;
    for (size_t i = 0; i < s.size(); ++i) {
        const unsigned char c = static_cast<unsigned char>(s[i]);
        if (c == '\\' || c == '"') { out += '\\'; out += static_cast<char>(c); }
        else if (c == '\n') out += "\\n";
        else if (c == '\r') out += "\\r";
        else if (c >= 32) out += static_cast<char>(c);
    }
    return out;
}
double temperatureC() {
    for (int i = 0; i < 16; ++i) {
        char path[128];
        std::snprintf(path, sizeof(path), "/sys/class/thermal/thermal_zone%d/temp", i);
        std::ifstream f(path);
        long long n = 0;
        if (f >> n) return (n > 1000 || n < -1000) ? n / 1000.0 : static_cast<double>(n);
    }
    return -1.0;
}
double processCpuSeconds() {
    struct rusage r;
    if (getrusage(RUSAGE_SELF, &r) != 0) return 0.0;
    return r.ru_utime.tv_sec + r.ru_utime.tv_usec / 1000000.0 +
           r.ru_stime.tv_sec + r.ru_stime.tv_usec / 1000000.0;
}
std::string decoderFor(const std::string& mode) {
    return mode == "hardware" ? "v4l2slh264dec" : "openh264dec";
}
bool writeResult(const std::string& path, const std::string& mode, const std::string& decoder,
                 int width, int height, long long expected, long long frames, long long dropped,
                 double elapsed, double fps, double maxGapMs, double cpuPercent,
                 double cpuCoreEqPercent, int cpuCores, double temp,
                 const std::string& result, const std::string& error) {
    std::ofstream out(path.c_str(), std::ios::app);
    if (!out) return false;
    const double coverage = expected > 0 ? (100.0 * frames / expected) : -1.0;
    out << std::fixed << std::setprecision(3)
        << "{\"mode\":\"" << jsonEscape(mode) << "\","
        << "\"decoder\":\"" << jsonEscape(decoder) << "\","
        << "\"width\":" << width << ",\"height\":" << height << ","
        << "\"expected_frames\":" << expected << ",\"frames\":" << frames << ","
        << "\"coverage_percent\":" << coverage << ","
        << "\"dropped_estimate\":" << dropped << ","
        << "\"elapsed_seconds\":" << elapsed << ",\"fps\":" << fps << ","
        << "\"max_gap_ms\":" << maxGapMs << ","
        << "\"cpu_percent_total\":" << cpuPercent << ","
        << "\"cpu_percent_core_equiv\":" << cpuCoreEqPercent << ","
        << "\"cpu_cores\":" << cpuCores << ","
        << "\"temperature_c\":" << temp << ","
        << "\"result\":\"" << jsonEscape(result) << "\","
        << "\"error\":\"" << jsonEscape(error) << "\"}\n";
    out.flush();
    const bool ok = out.good();
    out.close();
    return ok && !out.fail();
}

struct DemuxLink {
    GstElement* parser;
    bool linked;
};
void onPadAdded(GstElement*, GstPad* pad, gpointer data) {
    DemuxLink* link = static_cast<DemuxLink*>(data);
    if (!link || link->linked) return;
    GstCaps* caps = gst_pad_get_current_caps(pad);
    if (!caps) caps = gst_pad_query_caps(pad, NULL);
    bool isH264 = false;
    if (caps && gst_caps_get_size(caps) > 0) {
        const GstStructure* s = gst_caps_get_structure(caps, 0);
        const char* name = gst_structure_get_name(s);
        isH264 = name && g_str_has_prefix(name, "video/x-h264");
    }
    if (caps) gst_caps_unref(caps);
    if (!isH264) return;
    GstPad* sinkPad = gst_element_get_static_pad(link->parser, "sink");
    if (sinkPad && !gst_pad_is_linked(sinkPad)) {
        link->linked = gst_pad_link(pad, sinkPad) == GST_PAD_LINK_OK;
    }
    if (sinkPad) gst_object_unref(sinkPad);
}
std::string gstErrorText(GstMessage* message) {
    GError* error = NULL;
    gchar* debug = NULL;
    gst_message_parse_error(message, &error, &debug);
    std::string text = error ? error->message : "erro GStreamer sem descricao";
    if (debug && *debug) { text += " | "; text += debug; }
    if (error) g_error_free(error);
    if (debug) g_free(debug);
    return text;
}
void appendDeviceSnapshot(std::string& s) {
    const char* dirs[] = {"/dev", "/sys/class/video4linux", "/sys/class/media"};
    for (size_t d = 0; d < sizeof(dirs)/sizeof(dirs[0]); ++d) {
        DIR* dir = opendir(dirs[d]);
        if (!dir) continue;
        struct dirent* e;
        while ((e = readdir(dir)) != NULL) {
            const std::string n = e->d_name;
            const bool match = (d == 0 && (n.find("video") == 0 || n.find("media") == 0)) ||
                               (d == 1 && n.find("video") == 0) ||
                               (d == 2 && n.find("media") == 0);
            if (!match) continue;
            if (!s.empty()) s += ", ";
            s += std::string(dirs[d]) + "/" + n;
        }
        closedir(dir);
    }
}
}

int main(int argc, char** argv) {
    std::string mode = "hardware";
    std::string input = "/home/player/.local/share/ga36-control-center/media/ga36-test-480p30.mp4";
    std::string output = "/home/player/.local/share/ga36-control-center/video-results.jsonl";
    bool headless = false;
    for (int i = 1; i < argc; ++i) {
        const std::string key = argv[i];
        if (key == "--headless") headless = true;
        else if (key == "--mode" && i + 1 < argc) mode = argv[++i];
        else if (key == "--input" && i + 1 < argc) input = argv[++i];
        else if (key == "--output" && i + 1 < argc) output = argv[++i];
    }
    if (mode != "hardware" && mode != "software") mode = "hardware";
    const std::string decoder = decoderFor(mode);
    const long onlineCores = sysconf(_SC_NPROCESSORS_ONLN);
    const int cpuCores = onlineCores > 0 ? static_cast<int>(onlineCores) : 1;
    gst_init(NULL, NULL);

    SDL_Window* window = NULL;
    SDL_Renderer* renderer = NULL;
    bool imguiReady = false;
    if (!headless) {
        if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER) != 0) {
            writeResult(output, mode, decoder, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, cpuCores, -1, "FAIL", SDL_GetError());
            return 2;
        }
        window = SDL_CreateWindow(
            mode == "hardware" ? "GA36 - Video H.264 / Cedrus (hardware)" : "GA36 - Video H.264 / CPU (software)",
            SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 640, 480, SDL_WINDOW_SHOWN);
        if (!window) {
            writeResult(output, mode, decoder, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, cpuCores, -1, "FAIL", SDL_GetError());
            SDL_Quit();
            return 2;
        }
        renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
        if (!renderer) renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);
        if (!renderer) {
            writeResult(output, mode, decoder, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, cpuCores, -1, "FAIL", SDL_GetError());
            SDL_DestroyWindow(window); SDL_Quit(); return 2;
        }
        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGuiIO& io = ImGui::GetIO();
        io.ConfigFlags |= ImGuiConfigFlags_NavEnableGamepad;
        io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;
        ImGui::StyleColorsDark();
        ImGui::GetStyle().WindowRounding = 4.0f;
        ImGui::GetStyle().FrameRounding = 4.0f;
        imguiReady = ImGui_ImplSDL2_InitForSDLRenderer(window, renderer) &&
                     ImGui_ImplSDLRenderer2_Init(renderer);
        if (!imguiReady) {
            writeResult(output, mode, decoder, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, cpuCores, -1, "FAIL", "Falha ao iniciar interface grafica");
            ImGui::DestroyContext(); SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window); SDL_Quit(); return 2;
        }
    }

    GstElementFactory* decoderFactory = gst_element_factory_find(decoder.c_str());
    std::string error;
    if (!decoderFactory) {
        error = "Decodificador " + decoder + " nao foi registrado pelo GStreamer. Verifique plugin, driver e dispositivos V4L2.";
    } else {
        gst_object_unref(decoderFactory);
    }
    if (error.empty() && !g_file_test(input.c_str(), G_FILE_TEST_EXISTS)) error = "Arquivo de teste nao encontrado: " + input;
    GstElement* pipeline = NULL;
    GstAppSink* sink = NULL;
    GstBus* bus = NULL;
    SDL_Texture* texture = NULL;
    GstVideoInfo videoInfo;
    gst_video_info_init(&videoInfo);
    bool haveInfo = false;
    int width = 0, height = 0;
    long long frames = 0, droppedByPts = 0, expected = 0;
    double maxGapMs = 0.0;
    GstClockTime lastPts = GST_CLOCK_TIME_NONE;
    bool eos = false;
    bool failed = !error.empty();
    double elapsed = 0.0;
    double fps = 0.0;
    double cpuPct = 0.0;
    double cpuCoreEqPct = 0.0;
    double temp = -1.0;
    const auto testStart = Clock::now();
    const double cpuStart = processCpuSeconds();

    if (!failed) {
        pipeline = gst_pipeline_new("ga36-video-benchmark");
        GstElement* source = gst_element_factory_make("filesrc", "source");
        GstElement* demux = gst_element_factory_make("qtdemux", "demux");
        GstElement* parser = gst_element_factory_make("h264parse", "parser");
        GstElement* decode = gst_element_factory_make(decoder.c_str(), "decode");
        GstElement* convert = gst_element_factory_make("videoconvert", "convert");
        GstElement* filter = gst_element_factory_make("capsfilter", "filter");
        GstElement* appSink = gst_element_factory_make("appsink", "video_sink");
        if (!pipeline || !source || !demux || !parser || !decode || !convert || !filter || !appSink) {
            failed = true;
            error = "Faltam elementos GStreamer: filesrc, qtdemux, h264parse, decoder, videoconvert ou appsink.";
            if (pipeline) gst_object_unref(pipeline);
            pipeline = NULL;
        } else {
            sink = GST_APP_SINK(appSink);
            g_object_set(source, "location", input.c_str(), NULL);
            GstCaps* caps = gst_caps_new_simple("video/x-raw", "format", G_TYPE_STRING, "I420", NULL);
            g_object_set(filter, "caps", caps, NULL);
            gst_caps_unref(caps);
            g_object_set(sink, "sync", TRUE, "max-buffers", 2u, "drop", FALSE, "emit-signals", FALSE, NULL);
            gst_app_sink_set_wait_on_eos(sink, FALSE);
            gst_bin_add_many(GST_BIN(pipeline), source, demux, parser, decode, convert, filter, appSink, NULL);
            if (!gst_element_link(source, demux) ||
                !gst_element_link_many(parser, decode, convert, filter, appSink, NULL)) {
                failed = true;
                error = "Falha ao conectar elementos GStreamer.";
            } else {
                DemuxLink* link = new DemuxLink();
                link->parser = parser; link->linked = false;
                g_signal_connect(demux, "pad-added", G_CALLBACK(onPadAdded), link);
                g_object_set_data_full(G_OBJECT(demux), "ga36-demux-link", link,
                    [](gpointer p) { delete static_cast<DemuxLink*>(p); });
                bus = gst_element_get_bus(pipeline);
                if (gst_element_set_state(pipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) {
                    failed = true; error = "GStreamer nao conseguiu iniciar a reproducao.";
                } else {
                    gint64 duration = GST_CLOCK_TIME_NONE;
                    if (gst_element_query_duration(pipeline, GST_FORMAT_TIME, &duration) && duration > 0)
                        expected = static_cast<long long>(duration / (GST_SECOND / 30));
                }
            }
        }
    }

    const auto maxRun = std::chrono::seconds(16);
    bool running = !failed;
    std::string status = failed ? "DECODIFICADOR INDISPONIVEL" : "REPRODUZINDO VIDEO REAL";
    while (running || (failed && std::chrono::duration_cast<std::chrono::seconds>(Clock::now() - testStart).count() < 2)) {
        if (!headless) {
            SDL_Event event;
            while (SDL_PollEvent(&event)) {
                ImGui_ImplSDL2_ProcessEvent(&event);
                if (event.type == SDL_QUIT) running = false;
                if (event.type == SDL_KEYDOWN && event.key.keysym.sym == SDLK_ESCAPE) running = false;
            }
        }
        if (running && sink) {
            GstSample* sample = gst_app_sink_try_pull_sample(sink, 5 * GST_MSECOND);
            if (sample) {
                GstCaps* caps = gst_sample_get_caps(sample);
                GstBuffer* buffer = gst_sample_get_buffer(sample);
                if (caps && buffer && gst_video_info_from_caps(&videoInfo, caps)) {
                    haveInfo = true;
                    width = GST_VIDEO_INFO_WIDTH(&videoInfo);
                    height = GST_VIDEO_INFO_HEIGHT(&videoInfo);
                    if (!headless) {
                        GstVideoFrame frame;
                        if (gst_video_frame_map(&frame, &videoInfo, buffer, GST_MAP_READ)) {
                            if (!texture || width != static_cast<int>(GST_VIDEO_INFO_WIDTH(&videoInfo)) ||
                                height != static_cast<int>(GST_VIDEO_INFO_HEIGHT(&videoInfo))) {
                                if (texture) SDL_DestroyTexture(texture);
                                texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_IYUV,
                                    SDL_TEXTUREACCESS_STREAMING, width, height);
                            }
                            if (texture) {
                                SDL_UpdateYUVTexture(texture, NULL,
                                    static_cast<const Uint8*>(GST_VIDEO_FRAME_PLANE_DATA(&frame, 0)),
                                    GST_VIDEO_FRAME_PLANE_STRIDE(&frame, 0),
                                    static_cast<const Uint8*>(GST_VIDEO_FRAME_PLANE_DATA(&frame, 1)),
                                    GST_VIDEO_FRAME_PLANE_STRIDE(&frame, 1),
                                    static_cast<const Uint8*>(GST_VIDEO_FRAME_PLANE_DATA(&frame, 2)),
                                    GST_VIDEO_FRAME_PLANE_STRIDE(&frame, 2));
                            }
                            gst_video_frame_unmap(&frame);
                        }
                        }
                    const GstClockTime pts = GST_BUFFER_PTS(buffer);
                    if (GST_CLOCK_TIME_IS_VALID(pts)) {
                        if (GST_CLOCK_TIME_IS_VALID(lastPts) && pts > lastPts) {
                            const double gap = static_cast<double>(pts - lastPts) / 1000000.0;
                            maxGapMs = std::max(maxGapMs, gap);
                            if (gap > 50.0) droppedByPts += std::max(1LL, static_cast<long long>(std::llround(gap / (1000.0/30.0))) - 1LL);
                        }
                        lastPts = pts;
                    }
                    ++frames;
                }
                gst_sample_unref(sample);
            }
            if (bus) {
                GstMessage* message = gst_bus_pop_filtered(bus,
                    static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_EOS));
                if (message) {
                    if (GST_MESSAGE_TYPE(message) == GST_MESSAGE_EOS) {
                        eos = true; running = false; status = "REPRODUCAO CONCLUIDA";
                    } else {
                        error = gstErrorText(message); failed = true; running = false; status = "ERRO NA DECODIFICACAO";
                    }
                    gst_message_unref(message);
                }
            }
            const double now = std::chrono::duration<double>(Clock::now() - testStart).count();
            if (now > std::chrono::duration<double>(maxRun).count()) {
                error = "Tempo limite de 16 segundos excedido.";
                failed = true; running = false; status = "TEMPO LIMITE";
            }
        }

        if (!headless) {
            SDL_SetRenderDrawColor(renderer, 8, 15, 25, 255);
            SDL_RenderClear(renderer);
            if (texture) {
                SDL_Rect dest = {0, 0, 640, 480};
                SDL_RenderCopy(renderer, texture, NULL, &dest);
            }
            ImGui_ImplSDLRenderer2_NewFrame();
            ImGui_ImplSDL2_NewFrame();
            ImGui::NewFrame();
            ImGui::SetNextWindowPos(ImVec2(8, 8), ImGuiCond_Always);
            ImGui::SetNextWindowSize(ImVec2(300, 124), ImGuiCond_Always);
            ImGuiWindowFlags flags = ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoMove |
                                     ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoCollapse |
                                     ImGuiWindowFlags_NoFocusOnAppearing;
            ImGui::Begin("GA36 VIDEO BENCHMARK", NULL, flags);
            ImGui::Text("%s", mode == "hardware" ? "H.264 / HARDWARE (Cedrus)" : "H.264 / SOFTWARE (CPU)");
            ImGui::Text("Decoder: %s", decoder.c_str());
            ImGui::Text("Status: %s", status.c_str());
            const double liveElapsed = std::chrono::duration<double>(Clock::now() - testStart).count();
            ImGui::Text("Frames: %lld  |  FPS: %.1f", frames, liveElapsed > 0 ? frames/liveElapsed : 0.0);
            ImGui::Text("Resolucao: %d x %d  |  Esperado: %lld", width, height, expected);
            if (!error.empty()) ImGui::TextWrapped("%s", error.c_str());
            ImGui::End();
            ImGui::Render();
            ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(), renderer);
            SDL_RenderPresent(renderer);
            }
        if (!running) {
            if (failed || eos) {
                if (std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - testStart).count() > 2500) break;
            }
        }
        if (!headless) SDL_Delay(5);
        else usleep(5000);
    }

    elapsed = std::chrono::duration<double>(Clock::now() - testStart).count();
    if (frames > 0 && elapsed > 0) fps = frames / elapsed;
    cpuCoreEqPct = elapsed > 0 ? std::min(100.0 * cpuCores, std::max(0.0, (processCpuSeconds() - cpuStart) * 100.0 / elapsed)) : 0.0;
    cpuPct = std::min(100.0, cpuCoreEqPct / cpuCores);
    temp = temperatureC();
    long long estimatedDropped = std::max(droppedByPts, expected > frames ? expected - frames : 0LL);
    if (estimatedDropped < 0) estimatedDropped = 0;
    if (failed) {
        std::string devices;
        appendDeviceSnapshot(devices);
        if (!devices.empty()) error += " | Video/media nodes: " + devices;
    }
    const bool coverageOk = expected > 0 ? (frames * 100 >= expected * 95) : (frames >= 90);
    if (!failed && eos && !coverageOk)
        error = "Cobertura de quadros abaixo do minimo de 95% do esperado.";
    const std::string result = (!failed && eos && frames > 0 && coverageOk) ? "PASS" : "FAIL";
    const bool resultSaved = writeResult(output, mode, decoder, width, height, expected, frames, estimatedDropped,
                                         elapsed, fps, maxGapMs, cpuPct, cpuCoreEqPct, cpuCores,
                                         temp, result, error);
    std::printf("VIDEO_MODE=%s\n", mode.c_str());
    std::printf("VIDEO_DECODER=%s\n", decoder.c_str());
    std::printf("VIDEO_RESULT=%s\n", result.c_str());
    std::printf("VIDEO_FRAMES=%lld\n", frames);
    std::printf("VIDEO_EXPECTED_FRAMES=%lld\n", expected);
    std::printf("VIDEO_COVERAGE_PERCENT=%.2f\n", expected > 0 ? 100.0 * frames / expected : -1.0);
    std::printf("VIDEO_FPS=%.2f\n", fps);
    std::printf("VIDEO_DROPPED_ESTIMATE=%lld\n", estimatedDropped);
    std::printf("VIDEO_CPU_PERCENT_TOTAL=%.2f\n", cpuPct);
    std::printf("VIDEO_CPU_CORE_EQUIV_PERCENT=%.2f\n", cpuCoreEqPct);
    std::printf("VIDEO_CPU_CORES=%d\n", cpuCores);
    std::printf("VIDEO_TEMPERATURE_C=%.1f\n", temp);
    if (!error.empty()) std::printf("VIDEO_ERROR=%s\n", error.c_str());
    std::printf("VIDEO_RESULT_FILE=%s\n", resultSaved ? "SAVED" : "WRITE_FAILED");

    if (pipeline) {
        gst_element_set_state(pipeline, GST_STATE_NULL);
        gst_object_unref(pipeline);
    }
    if (bus) gst_object_unref(bus);
    if (texture) SDL_DestroyTexture(texture);
    if (!headless) {
        if (imguiReady) { ImGui_ImplSDLRenderer2_Shutdown(); ImGui_ImplSDL2_Shutdown(); }
        ImGui::DestroyContext();
        SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window); SDL_Quit();
    }
    if (!resultSaved) return 5;
    if (failed || frames == 0 || !eos || result != "PASS") return mode == "hardware" ? 4 : 3;
    return 0;
}