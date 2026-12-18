#include <SDL2/SDL.h>
#include "imgui.h"
#include "imgui_impl_sdl2.h"
#include "imgui_impl_sdlrenderer2.h"
#include <fstream>
#include <vector>
#include <fcntl.h>
#include <unistd.h>
#include <alsa/asoundlib.h>
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <cstdlib>
#include <string>

#include <sstream>
#include <dirent.h>
#include <sys/statvfs.h>
#include <sys/utsname.h>
#include <cstdint>

std::string read_first_line(const std::string& path) {
    std::ifstream file(path.c_str(), std::ios::binary);
    std::string value;
    if (!std::getline(file, value)) return "n/a";
    while (!value.empty() && (value.back() == '\0' || value.back() == '\r')) value.pop_back();
    return value.empty() ? "n/a" : value;
}

std::string read_cpu_field(const std::string& field) {
    std::ifstream file("/proc/cpuinfo");
    std::string line;
    while (std::getline(file, line)) {
        std::size_t colon = line.find(':');
        if (colon == std::string::npos) continue;
        if (line.substr(0, colon) == field) {
            std::string value = line.substr(colon + 1);
            std::size_t first = value.find_first_not_of(" \t");
            return first == std::string::npos ? "n/a" : value.substr(first);
        }
    }
    return "n/a";
}

int get_cpu_cores() {
    std::ifstream file("/proc/cpuinfo");
    std::string line;
    int count = 0;
    while (std::getline(file, line)) {
        if (line.compare(0, 9, "processor") == 0) ++count;
    }
    return count;
}

std::string read_meminfo_mib(const std::string& key) {
    std::ifstream file("/proc/meminfo");
    std::string label, unit;
    unsigned long value = 0;
    while (file >> label >> value >> unit) {
        if (label == key + ":") {
            std::ostringstream out;
            out << (value / 1024) << " MiB";
            return out.str();
        }
    }
    return "n/a";
}

std::uint32_t read_be32(const unsigned char* bytes) {
    return (static_cast<std::uint32_t>(bytes[0]) << 24) |
           (static_cast<std::uint32_t>(bytes[1]) << 16) |
           (static_cast<std::uint32_t>(bytes[2]) << 8) |
           static_cast<std::uint32_t>(bytes[3]);
}

std::string read_device_tree_ram_mib() {
    const std::string base = "/proc/device-tree/";
    unsigned char size_cells_raw[4] = {0, 0, 0, 1};
    unsigned char addr_cells_raw[4] = {0, 0, 0, 1};

    std::ifstream size_file((base + "#size-cells").c_str(), std::ios::binary);
    if (size_file) size_file.read(reinterpret_cast<char*>(size_cells_raw), 4);
    std::ifstream addr_file((base + "#address-cells").c_str(), std::ios::binary);
    if (addr_file) addr_file.read(reinterpret_cast<char*>(addr_cells_raw), 4);

    const std::uint32_t size_cells = read_be32(size_cells_raw);
    const std::uint32_t addr_cells = read_be32(addr_cells_raw);
    if (size_cells == 0 || size_cells > 2 || addr_cells > 2) return "unknown";

    std::string reg_path = base + "memory/reg";
    std::ifstream reg_file(reg_path.c_str(), std::ios::binary);
    if (!reg_file) {
        reg_file.clear();
        reg_path = base + "memory@40000000/reg";
        reg_file.open(reg_path.c_str(), std::ios::binary);
    }
    if (!reg_file) return "not available";

    unsigned char cells[16] = {};
    const std::size_t bytes_needed = static_cast<std::size_t>(addr_cells + size_cells) * 4;
    reg_file.read(reinterpret_cast<char*>(cells), bytes_needed);
    if (static_cast<std::size_t>(reg_file.gcount()) < bytes_needed) return "unknown";

    std::uint64_t size = read_be32(cells + (addr_cells * 4) + 0);
    if (size_cells == 2) {
        size = (size << 32) | read_be32(cells + (addr_cells * 4) + 4);
    }
    if (size == 0) return "unknown";

    std::ostringstream out;
    out << (size / (1024ULL * 1024ULL)) << " MiB declared";
    return out.str();
}

std::string read_frequency_mhz(const std::string& path) {
    std::ifstream file(path.c_str());
    unsigned long khz = 0;
    if (!(file >> khz) || khz == 0) return "n/a";
    std::ostringstream out;
    out << (khz / 1000) << " MHz";
    return out.str();
}

std::string read_zram_size() {
    std::ifstream file("/sys/block/zram0/disksize");
    unsigned long long bytes = 0;
    if (!(file >> bytes) || bytes == 0) return "not active";
    std::ostringstream out;
    out << (bytes / (1024ULL * 1024ULL)) << " MiB";
    return out.str();
}

std::string read_gpu_driver() {
    char target[512];
    ssize_t length = readlink("/sys/class/drm/card0/device/driver", target, sizeof(target) - 1);
    if (length <= 0) {
        length = readlink("/sys/bus/platform/devices/1c40000.gpu/driver", target, sizeof(target) - 1);
    }
    if (length <= 0) return "not detected";
    target[length] = '\0';
    std::string value(target);
    std::size_t slash = value.find_last_of('/');
    return slash == std::string::npos ? value : value.substr(slash + 1);
}

std::string read_udc_state() {
    DIR* dir = opendir("/sys/class/udc");
    if (!dir) return "no UDC registered";
    struct dirent* entry;
    std::string result = "no UDC registered";
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.') continue;
        std::string path = std::string("/sys/class/udc/") + entry->d_name + "/state";
        std::string state = read_first_line(path);
        result = std::string(entry->d_name) + ": " + state;
        break;
    }
    closedir(dir);
    return result;
}

std::string read_thermal_celsius() {
    for (int i = 0; i < 8; ++i) {
        std::ostringstream path;
        path << "/sys/class/thermal/thermal_zone" << i << "/temp";
        std::ifstream file(path.str().c_str());
        long milli = 0;
        if (file >> milli) {
            std::ostringstream out;
            out.setf(std::ios::fixed);
            out.precision(1);
            out << (static_cast<double>(milli) / 1000.0) << " C";
            return out.str();
        }
    }
    return "not available";
}

std::string read_home_free() {
    struct statvfs info;
    if (statvfs("/home/player", &info) != 0) return "n/a";
    unsigned long long bytes = static_cast<unsigned long long>(info.f_bavail) *
                               static_cast<unsigned long long>(info.f_frsize);
    std::ostringstream out;
    out << (bytes / (1024ULL * 1024ULL)) << " MiB free";
    return out.str();
}

std::string read_alsa_cards() {
    std::ifstream file("/proc/asound/cards");
    std::string line, result;
    int lines = 0;
    while (std::getline(file, line) && lines < 4) {
        if (!result.empty()) result += " | ";
        result += line;
        ++lines;
    }
    return result.empty() ? "not detected" : result;
}

std::string read_battery_value(const std::string& attribute) {
    return read_first_line("/sys/class/power_supply/axp20x-battery/" + attribute);
}

std::string read_kernel_release() {
    struct utsname info;
    if (uname(&info) != 0) return "n/a";
    return info.release;
}

void info_row(const char* label, const std::string& value) {
    ImGui::TableNextRow();
    ImGui::TableSetColumnIndex(0);
    ImGui::TextUnformatted(label);
    ImGui::TableSetColumnIndex(1);
    ImGui::TextWrapped("%s", value.c_str());
}

void draw_info_table(const char* id, const char* const labels[],
                     const std::string values[], int count) {
    if (ImGui::BeginTable(id, 2, ImGuiTableFlags_BordersInnerV | ImGuiTableFlags_RowBg |
                               ImGuiTableFlags_SizingStretchProp)) {
        ImGui::TableSetupColumn("Item", ImGuiTableColumnFlags_WidthFixed, 150.0f);
        ImGui::TableSetupColumn("Value", ImGuiTableColumnFlags_WidthStretch);
        for (int i = 0; i < count; ++i) info_row(labels[i], values[i]);
        ImGui::EndTable();
    }
}

const char* ALSA_MIXER_NAME = "Headphone";
const char* ALSA_CARD = "GA36mbAudio";

int get_brightness() {
    return 5;
}
void set_brightness(int brightness) {
    std::ofstream file("/sys/class/backlight/backlight/brightness");
    if (file.is_open()) {
        file << brightness;
    }
}

// The USB data port: HOME over MTP, or a network adapter for SSH and the PC's shared internet (usb-mode.sh)
bool get_usb_network() {
    std::ifstream file("/etc/player-flags/usb-mode");
    std::string mode;
    if (!std::getline(file, mode)) return false;
    // usb-mode.sh normalizes the legacy "network" alias to the stored "ncm".
    // Treat every gadget Ethernet protocol as network mode when reopening Settings.
    return mode == "network" || mode == "ncm" || mode == "ecm" || mode == "rndis";
}
bool set_usb_network(bool network) {
    const char* mode = network ? "network" : "mtp";
    std::string command = std::string("doas /usr/local/bin/usb-mode.sh ") + mode +
                          " >/tmp/usb-mode-change.log 2>&1 &";
    return system(command.c_str()) == 0;
}
// The address a PC or phone sharing its internet handed out, next to the console's own 192.168.36.1
std::string get_usb_address() {
    std::string address;
    struct ifaddrs* list;
    if (getifaddrs(&list) != 0) return address;
    for (struct ifaddrs* a = list; a; a = a->ifa_next) {
        if (a->ifa_addr && a->ifa_addr->sa_family == AF_INET && std::string(a->ifa_name) == "usb0") {
            char buf[INET_ADDRSTRLEN];
            inet_ntop(AF_INET, &((struct sockaddr_in*)a->ifa_addr)->sin_addr, buf, sizeof(buf));
            if (std::string(buf) != "192.168.36.1") address = buf;
        }
    }
    freeifaddrs(list);
    return address;
}

long get_alsa_volume() {
    long min, max, vol = 0;
    snd_mixer_t *handle;
    snd_mixer_selem_id_t *sid;

    snd_mixer_open(&handle, 0);
    snd_mixer_attach(handle, ALSA_CARD);
    snd_mixer_selem_register(handle, NULL, NULL);
    snd_mixer_load(handle);

    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, ALSA_MIXER_NAME);

    snd_mixer_elem_t* elem = snd_mixer_find_selem(handle, sid);
    if (elem) {
        snd_mixer_selem_get_playback_volume_range(elem, &min, &max);
        snd_mixer_selem_get_playback_volume(elem, SND_MIXER_SCHN_FRONT_LEFT, &vol);
        vol = (vol * 100) / max;
    }
    snd_mixer_close(handle);
    return vol;
}
void set_alsa_volume(long volume) {
    long min, max;
    snd_mixer_t *handle;
    snd_mixer_selem_id_t *sid;

    snd_mixer_open(&handle, 0);
    snd_mixer_attach(handle, ALSA_CARD);
    snd_mixer_selem_register(handle, NULL, NULL);
    snd_mixer_load(handle);

    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, ALSA_MIXER_NAME);

    snd_mixer_elem_t* elem = snd_mixer_find_selem(handle, sid);
    if (elem) {
        snd_mixer_selem_get_playback_volume_range(elem, &min, &max);
        long scaled_vol = (volume * max) / 100;
        snd_mixer_selem_set_playback_volume_all(elem, scaled_vol);
    }
    snd_mixer_close(handle);
}
bool get_alsa_mute() {
    int switch_state = 1;
    snd_mixer_t *handle;
    snd_mixer_selem_id_t *sid;

    snd_mixer_open(&handle, 0);
    snd_mixer_attach(handle, ALSA_CARD);
    snd_mixer_selem_register(handle, NULL, NULL);
    snd_mixer_load(handle);

    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, ALSA_MIXER_NAME);

    snd_mixer_elem_t* elem = snd_mixer_find_selem(handle, sid);
    if (elem && snd_mixer_selem_has_playback_switch(elem)) {
        snd_mixer_selem_get_playback_switch(elem, SND_MIXER_SCHN_FRONT_LEFT, &switch_state);
    }
    snd_mixer_close(handle);

    return (switch_state == 0); // 0 = muted, 1 = unmuted
}

void set_alsa_mute(bool mute) {
    snd_mixer_t *handle;
    snd_mixer_selem_id_t *sid;

    snd_mixer_open(&handle, 0);
    snd_mixer_attach(handle, ALSA_CARD);
    snd_mixer_selem_register(handle, NULL, NULL);
    snd_mixer_load(handle);

    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, ALSA_MIXER_NAME);

    snd_mixer_elem_t* elem = snd_mixer_find_selem(handle, sid);
    if (elem && snd_mixer_selem_has_playback_switch(elem)) {
        snd_mixer_selem_set_playback_switch_all(elem, mute ? 0 : 1);
    }
    snd_mixer_close(handle);
}



void section_headear(const char* text) {
    float windowWidth = ImGui::GetWindowSize().x;
    float textWidth = ImGui::CalcTextSize(text).x;

    ImGui::SetCursorPosX((windowWidth - textWidth) * 0.5f);
    ImGui::Text("%s", text);
    ImGui::Separator();
    ImGui::Spacing();
}

int main(int argc, char* argv[]) {
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER) != 0) {
        return -1;
    }

    SDL_Window* window = SDL_CreateWindow("System Settings",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        640, 480, SDL_WINDOW_SHOWN | SDL_WINDOW_ALLOW_HIGHDPI);

    SDL_Renderer* renderer = SDL_CreateRenderer(window, -1,
        SDL_RENDERER_PRESENTVSYNC | SDL_RENDERER_ACCELERATED);

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGuiIO& io = ImGui::GetIO(); (void)io;

    io.ConfigFlags |= ImGuiConfigFlags_NavEnableGamepad;

    ImGui_ImplSDL2_InitForSDLRenderer(window, renderer);
    ImGui_ImplSDLRenderer2_Init(renderer);

    ImGui::GetStyle().FontScaleMain = 1.65;

    SDL_GameController* controller = nullptr;
    for (int i = 0; i < SDL_NumJoysticks(); ++i) {
        if (SDL_IsGameController(i)) {
            controller = SDL_GameControllerOpen(i);
            if (controller) break;
        }
    }

    // Settings Values
    bool usb_network = get_usb_network();
    std::string usb_message;
    int display_brightness = get_brightness();
    int current_volume = get_alsa_volume();
    bool current_mute = get_alsa_mute();


    bool show_hardware_info = false;
    bool running = true;
    while (running) {
        SDL_Event event;

        // Wake once per second so diagnostic values and USB addresses stay current.
        if (SDL_WaitEventTimeout(&event, 1000)) {
            do {
                ImGui_ImplSDL2_ProcessEvent(&event);
                if (event.type == SDL_QUIT) {
                    running = false;
                }
            } while (SDL_PollEvent(&event));
        }

        ImGui_ImplSDLRenderer2_NewFrame();
        ImGui_ImplSDL2_NewFrame();
        ImGui::NewFrame();

        ImGui::SetNextWindowPos(ImVec2(0, 0));
        ImGui::SetNextWindowSize(io.DisplaySize);
        ImGuiWindowFlags window_flags = ImGuiWindowFlags_NoDecoration |
                                        ImGuiWindowFlags_NoMove |
                                        ImGuiWindowFlags_NoSavedSettings;

        ImGui::Begin("Settings", nullptr, window_flags);

        if (show_hardware_info) {
            ImGui::Text("Hardware Information");
            ImGui::Separator();
            ImGui::Spacing();

            if (ImGui::BeginTabBar("HardwareInfoTabs")) {
                if (ImGui::BeginTabItem("System")) {
                    const char* labels[] = {"Board", "Kernel", "CPU", "Cores", "CPU governor", "Current frequency", "Maximum frequency"};
                    std::string values[] = {
                        read_first_line("/proc/device-tree/model"),
                        read_kernel_release(),
                        read_cpu_field("model name") == "n/a" ? read_cpu_field("Processor") : read_cpu_field("model name"),
                        std::to_string(get_cpu_cores()),
                        read_first_line("/sys/devices/system/cpu/cpufreq/policy0/scaling_governor"),
                        read_frequency_mhz("/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq"),
                        read_frequency_mhz("/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq")
                    };
                    draw_info_table("SystemTable", labels, values, 7);
                    ImGui::EndTabItem();
                }
                if (ImGui::BeginTabItem("Memory")) {
                    const char* labels[] = {"RAM declared by Device Tree", "RAM usable by Linux", "Available RAM", "Free RAM", "Swap total", "Swap free", "ZRAM size", "ZRAM compressor"};
                    std::string values[] = {
                        read_device_tree_ram_mib(),
                        read_meminfo_mib("MemTotal"),
                        read_meminfo_mib("MemAvailable"),
                        read_meminfo_mib("MemFree"),
                        read_meminfo_mib("SwapTotal"),
                        read_meminfo_mib("SwapFree"),
                        read_zram_size(),
                        read_first_line("/sys/block/zram0/comp_algorithm")
                    };
                    draw_info_table("MemoryTable", labels, values, 8);
                    ImGui::EndTabItem();
                }
                if (ImGui::BeginTabItem("GPU / Audio")) {
                    const char* labels[] = {"DRM/GPU driver", "DRM device", "ALSA cards", "Audio volume", "Audio mute"};
                    std::string drm_name = read_first_line("/sys/kernel/debug/dri/0/name");
                    std::string values[] = {
                        read_gpu_driver(),
                        drm_name,
                        read_alsa_cards(),
                        std::to_string(get_alsa_volume()) + "%",
                        get_alsa_mute() ? "muted" : "unmuted"
                    };
                    draw_info_table("GraphicsAudioTable", labels, values, 5);
                    ImGui::EndTabItem();
                }
                if (ImGui::BeginTabItem("Power / USB")) {
                    const char* labels[] = {"Battery charge", "Battery voltage", "Temperature", "USB mode", "USB gadget state", "HOME free space", "USB network address"};
                    std::string usb_mode = read_first_line("/etc/player-flags/usb-mode");
                    if (usb_mode == "n/a") usb_mode = "mtp (default)";
                    std::string usb_address = get_usb_address();
                    if (usb_address.empty()) usb_address = "not assigned";
                    std::string voltage = read_battery_value("voltage_now");
                    if (voltage != "n/a") {
                        std::istringstream in(voltage);
                        long microvolts = 0;
                        if (in >> microvolts) {
                            std::ostringstream out;
                            out.setf(std::ios::fixed);
                            out.precision(2);
                            out << (static_cast<double>(microvolts) / 1000000.0) << " V";
                            voltage = out.str();
                        }
                    }
                    std::string values[] = {
                        read_battery_value("capacity") + "%",
                        voltage,
                        read_thermal_celsius(),
                        usb_mode,
                        read_udc_state(),
                        read_home_free(),
                        usb_address
                    };
                    draw_info_table("PowerUsbTable", labels, values, 7);
                    ImGui::EndTabItem();
                }
                ImGui::EndTabBar();
            }

            ImGui::Spacing();
            if (ImGui::Button("Back")) show_hardware_info = false;
        } else {
            ImGui::Text("System Settings");
            ImGui::Separator();
            ImGui::Spacing();

            section_headear("Display");
            if (ImGui::SliderInt("Brightness", &display_brightness, 1, 10)) {
                set_brightness(display_brightness);
            }

            section_headear("Audio Settings");
            if (ImGui::SliderInt("Master Volume", &current_volume, 0, 100)) {
                set_alsa_volume(current_volume);
                if (current_mute && current_volume > 0) {
                    current_mute = false;
                    set_alsa_mute(current_mute);
                }
            }

            if (ImGui::Checkbox("Global Mute", &current_mute)) {
                set_alsa_mute(current_mute);
            }

            section_headear("USB");
            if (ImGui::RadioButton("Files (MTP)", !usb_network) && usb_network) {
                if (set_usb_network(false)) {
                    usb_network = false;
                    usb_message = "Switch to MTP requested. Reconnect the USB cable if the host does not re-enumerate.";
                } else {
                    usb_message = "Could not start the USB mode switch. See /tmp/usb-mode-change.log.";
                }
            }
            ImGui::SameLine();
            if (ImGui::RadioButton("Network", usb_network) && !usb_network) {
                if (set_usb_network(true)) {
                    usb_network = true;
                    usb_message = "Switch to USB Network requested. The PC should detect a USB Ethernet adapter.";
                } else {
                    usb_message = "Could not start the USB mode switch. See /tmp/usb-mode-change.log.";
                }
            }
            ImGui::TextWrapped("GA36-MB V1.2: use a USB-A-to-USB-C data cable. USB-C-to-USB-C may fail on this board. MTP and Network are mutually exclusive.");
            if (!usb_message.empty()) ImGui::TextWrapped("%s", usb_message.c_str());
            if (usb_network) {
                ImGui::Text("SSH: root@192.168.36.1");
                std::string address = get_usb_address();
                if (address.empty()) {
                    ImGui::Text("Internet: share the PC's connection");
                } else {
                    ImGui::Text("Internet: %s", address.c_str());
                }
            }

            if (ImGui::Button("Hardware Information")) {
                show_hardware_info = true;
            }
            if (ImGui::Button("Input Settings")) {
                // Input settings will be implemented separately.
            }
            if (ImGui::Button("Date/Time")) {
                // Date and time settings will be implemented separately.
            }

            ImGui::Spacing();
            if (ImGui::Button("Exit Application")) {
                running = false;
            }
        }

        ImGui::End();

        ImGui::Render();
        SDL_SetRenderDrawColor(renderer, 45, 45, 45, 255);
        SDL_RenderClear(renderer);
        ImGui_ImplSDLRenderer2_RenderDrawData(ImGui::GetDrawData(), renderer);
        SDL_RenderPresent(renderer);
    }

    if (controller) SDL_GameControllerClose(controller);

    ImGui_ImplSDLRenderer2_Shutdown();
    ImGui_ImplSDL2_Shutdown();
    ImGui::DestroyContext();

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();

    return 0;
}
