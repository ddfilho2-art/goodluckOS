#!/bin/sh
# GA36 Control Center: one-click diagnostic suite.
# Safe/read-only: never changes clocks, voltages, drivers, kernel or partitions.
set -u

APPDIR="/home/player/.local/share/ga36-control-center"
LOGDIR="$APPDIR/logs"
REPORT="/home/player/GA36-diagnostics.txt"
PROGRESS="$APPDIR/diagnostics-progress.txt"
VIDEO="$APPDIR/media/ga36-test-480p30.mp4"
RUN_ID="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown-time)"
VIDEO_RESULTS="$APPDIR/video-results-$RUN_ID.jsonl"
PASS=0
FAIL=0
SKIP=0
STAGE=0
TOTAL_STAGES=5

mkdir -p "$LOGDIR" || exit 2
umask 077
if [ -f "$REPORT" ]; then
    cp -f "$REPORT" "$REPORT.previous" 2>/dev/null || true
fi
printf 'Preparando diagnostico %s\n' "$RUN_ID" > "$PROGRESS"

if [ -d /opt/goodluckos-gpu/current/usr/lib ]; then
    MESA_PREFIX="/opt/goodluckos-gpu/current/usr"
else
    MESA_PREFIX="/usr"
fi

progress() {
    message="$1"
    case "$message" in
        CONCLUIDO*) percent=100 ;;
        *) percent=$((STAGE * 100 / TOTAL_STAGES)) ;;
    esac
    printf '%s|%s\n' "$percent" "$message" > "$PROGRESS.tmp" && mv -f "$PROGRESS.tmp" "$PROGRESS"
}
if ! : > "$REPORT"; then
    progress "ERRO: nao foi possivel criar o relatorio TXT em HOME"
    exit 3
fi
if ! ( : > "$LOGDIR/.write-test" ) 2>/dev/null; then
    progress "ERRO: nao foi possivel gravar os logs em HOME"
    exit 3
fi
rm -f "$LOGDIR/.write-test"
: > "$VIDEO_RESULTS" 2>/dev/null || true
section() {
    printf '\n============================================================\n%s\n============================================================\n' "$1" >> "$REPORT"
}
run_stage() {
    name="$1"
    shift
    STAGE=$((STAGE + 1))
    logfile="$LOGDIR/diagnostic-$RUN_ID-$STAGE.log"
    progress "ETAPA $STAGE: $name"
    section "ETAPA $STAGE — $name"
    printf 'COMANDO=' >> "$REPORT"
    printf '%s ' "$@" >> "$REPORT"
    printf '\nLOG=%s\n' "$logfile" >> "$REPORT"
    "$@" > "$logfile" 2>&1
    rc=$?
    if [ -s "$logfile" ]; then
        cat "$logfile" >> "$REPORT"
    else
        echo "(sem saida)" >> "$REPORT"
    fi
    if [ "$rc" -eq 0 ]; then
        PASS=$((PASS + 1))
        printf 'STATUS=PASS (codigo %s)\n' "$rc" >> "$REPORT"
    else
        FAIL=$((FAIL + 1))
        printf 'STATUS=FAIL (codigo %s)\n' "$rc" >> "$REPORT"
    fi
    return 0
}
skip_stage() {
    name="$1"
    reason="$2"
    STAGE=$((STAGE + 1))
    SKIP=$((SKIP + 1))
    progress "ETAPA $STAGE: $name (SKIP)"
    section "$name"
    printf 'STATUS=SKIP — %s\n' "$reason" >> "$REPORT"
}
read_gpu_counters() {
    for p in \
        /sys/bus/platform/devices/1c40000.gpu/gpu_utilization \
        /sys/devices/platform/1c40000.gpu/gpu_utilization \
        /sys/devices/platform/soc/1c40000.gpu/gpu_utilization; do
        if [ -r "$p" ]; then cat "$p"; return 0; fi
    done
    return 1
}
counter_value() {
    echo "$1" | sed -n "s/.*$2=\\([0-9][0-9]*\\).*/\\1/p"
}

system_snapshot() {
    echo "DATA=$(date -Is 2>/dev/null || date)"
    echo "--- IDENTIFICACAO ---"
    echo "ALVO=GA36-MB A33 Gecko / Panel 1"
    uname -a
    cat /etc/os-release 2>/dev/null || true

    echo "--- CPU / FREQUENCIA ---"
    grep -E '^(processor|model name|Processor|Hardware|CPU implementer|CPU part|BogoMIPS):' /proc/cpuinfo 2>/dev/null || true
    for p in /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq \
             /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_min_freq \
             /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq \
             /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor; do
        [ -r "$p" ] && printf '%s=' "$p" && cat "$p"
    done

    echo "--- RAM / CMA / SWAP ---"
    grep -E '^(MemTotal|MemFree|MemAvailable|CmaTotal|CmaFree|SwapTotal|SwapFree):' /proc/meminfo 2>/dev/null || true
    echo "--- KERNEL COMMAND LINE ---"
    cat /proc/cmdline 2>/dev/null || true

    echo "--- DRM ---"
    ls -l /dev/dri 2>&1 || true
    for p in /sys/class/drm/card*/device/driver; do
        [ -e "$p" ] && printf '%s -> %s\n' "$p" "$(readlink "$p")"
    done

    echo "--- VIDEO / MEDIA / CEDRUS ---"
    for p in /dev/video* /dev/media*; do
        if [ -e "$p" ]; then ls -l "$p"; fi
    done
    ls -l /sys/class/video4linux 2>&1 || true
    ls -l /sys/class/media 2>&1 || true
    for p in /sys/class/video4linux/video*/name; do
        [ -r "$p" ] && printf '%s=' "$p" && cat "$p"
    done
    if command -v v4l2-ctl >/dev/null 2>&1; then
        v4l2-ctl --list-devices 2>&1 || true
    else
        echo "v4l2-ctl indisponivel"
    fi
    if command -v media-ctl >/dev/null 2>&1; then
        media-ctl -p 2>&1 || true
    else
        echo "media-ctl indisponivel"
    fi
    if command -v gst-inspect-1.0 >/dev/null 2>&1; then
        gst-inspect-1.0 v4l2codecs 2>&1 || true
        gst-inspect-1.0 v4l2slh264dec 2>&1 || true
        gst-inspect-1.0 openh264dec 2>&1 || true
    else
        echo "gst-inspect-1.0 indisponivel"
    fi

    echo "--- GPU DEVFREQ ---"
    for p in /sys/class/devfreq/*gpu*; do
        [ -d "$p" ] || continue
        echo "$p"
        for f in name cur_freq min_freq max_freq governor available_frequencies; do
            [ -r "$p/$f" ] && printf '%s=' "$f" && cat "$p/$f"
        done
    done
    echo "--- LIMA CUMULATIVE TELEMETRY ---"
    read_gpu_counters 2>&1 || echo "gpu_utilization sysfs indisponivel neste kernel"

    echo "--- MODULOS CARREGADOS ---"
    cat /proc/modules 2>/dev/null || true
    echo "--- MENSAGENS LIMA / CEDRUS / DRM / CMA ---"
    dmesg 2>&1 | grep -iE 'lima|cedrus|sun4i.*drm|video.engine|v4l2|drm|cma|dma_alloc' | tail -n 180 || true
    if [ -r /var/log/messages ]; then
        grep -iE 'lima|cedrus|sun4i.*drm|video.engine|v4l2|drm|cma' /var/log/messages | tail -n 100 || true
    fi
}

{
    echo "GA36 CONTROL CENTER — DIAGNOSTICO COMPLETO"
    echo "Data: $(date -Is 2>/dev/null || date)"
    echo "Board alvo: GA36-MB A33 Gecko / Panel 1"
    echo "Kernel/mesa alvo: estado atualmente instalado; versoes reais registradas abaixo."
    echo "Relatorio: $REPORT"
    echo "Politica: somente leitura; nenhum clock, tensao, governor, driver, kernel ou particao sera alterado."
    echo "MESA_PREFIX=$MESA_PREFIX"
} >> "$REPORT"

run_stage "Inventario inicial do sistema" system_snapshot

GPU_BEFORE="$(read_gpu_counters 2>/dev/null || true)"
if [ -r "$APPDIR/run-egl-probes.sh" ] && [ -r "$APPDIR/egl-gles-probe" ]; then
    run_stage "EGL/GLES Lima, Softpipe, shader alpha, precisao FP16/highp e desenho off-screen" \
        env PROBE="$APPDIR/egl-gles-probe" MESA_PREFIX="$MESA_PREFIX" \
        /bin/sh "$APPDIR/run-egl-probes.sh" --headless "$LOGDIR/egl-probe-$RUN_ID.txt"
    if [ -s "$LOGDIR/egl-probe-$RUN_ID.txt" ]; then
        section "SAIDA DETALHADA DO PROBE EGL/GLES"
        cat "$LOGDIR/egl-probe-$RUN_ID.txt" >> "$REPORT"
    fi
else
    skip_stage "EGL/GLES" "egl-gles-probe ou run-egl-probes.sh nao instalado no pacote HOME"
fi
GPU_AFTER="$(read_gpu_counters 2>/dev/null || true)"
if [ -n "$GPU_BEFORE" ] && [ -n "$GPU_AFTER" ]; then
    B0="$(counter_value "$GPU_BEFORE" busy_ns)"
    T0="$(counter_value "$GPU_BEFORE" total_ns)"
    B1="$(counter_value "$GPU_AFTER" busy_ns)"
    T1="$(counter_value "$GPU_AFTER" total_ns)"
    if [ -n "$B0" ] && [ -n "$T0" ] && [ -n "$B1" ] && [ -n "$T1" ] && [ "$T1" -gt "$T0" ] 2>/dev/null; then
        GPU_BUSY_PCT="$(awk -v b="$((B1-B0))" -v t="$((T1-T0))" 'BEGIN { if (t > 0) printf "%.2f", 100*b/t; else print "N/D" }')"
        section "TELEMETRIA DA GPU DURANTE A ETAPA EGL/GLES"
        echo "GPU_BUSY_DELTA_NS=$((B1-B0))" >> "$REPORT"
        echo "GPU_TOTAL_DELTA_NS=$((T1-T0))" >> "$REPORT"
        echo "GPU_BUSY_PERCENT=$GPU_BUSY_PCT" >> "$REPORT"
        echo "Nota: uso global da GPU Lima no intervalo; nao identifica processo individual." >> "$REPORT"
    else
        section "TELEMETRIA DA GPU"
        echo "STATUS=INDETERMINADO — contadores sem uma janela positiva valida." >> "$REPORT"
    fi
else
    section "TELEMETRIA DA GPU"
    echo "STATUS=NAO DISPONIVEL — atributo gpu_utilization ausente; isso e esperado no baseline ou em kernel sem o patch." >> "$REPORT"
fi

if [ -r "$APPDIR/ga36-video-benchmark" ] && [ -s "$VIDEO" ]; then
    VIDEO_BIN_TMP="/tmp/ga36-video-benchmark-$RUN_ID"
    if cp "$APPDIR/ga36-video-benchmark" "$VIDEO_BIN_TMP" && chmod 0755 "$VIDEO_BIN_TMP"; then
        run_stage "Decodificacao H.264 via V4L2 stateless / Cedrus" \
            "$VIDEO_BIN_TMP" --mode hardware --headless --input "$VIDEO" --output "$VIDEO_RESULTS"
        run_stage "Decodificacao H.264 via OpenH264 / CPU" \
            "$VIDEO_BIN_TMP" --mode software --headless --input "$VIDEO" --output "$VIDEO_RESULTS"
        rm -f "$VIDEO_BIN_TMP"
        if [ -s "$VIDEO_RESULTS" ]; then
            section "METRICAS DOS TESTES DE VIDEO H.264"
            cat "$VIDEO_RESULTS" >> "$REPORT"
        else
            section "METRICAS DOS TESTES DE VIDEO H.264"
            echo "STATUS=INDETERMINADO — o benchmark nao gravou resultados JSONL." >> "$REPORT"
        fi
    else
        FAIL=$((FAIL + 1))
        section "VIDEO H.264"
        echo "STATUS=FAIL — nao foi possivel copiar o executavel para /tmp (particao HOME nao executa binarios)." >> "$REPORT"
    fi
else
    skip_stage "VIDEO H.264" "benchmark GStreamer ou video de teste ausente; o baseline nao instala dependencias de video novas"
fi

run_stage "Inventario final, CMA e mensagens dos drivers" system_snapshot

section "RESUMO FINAL"
if [ ! -s "$REPORT" ]; then
    progress "ERRO: relatorio TXT vazio; verificacao final falhou"
    exit 4
fi
echo "ETAPAS_PASS=$PASS" >> "$REPORT"
echo "ETAPAS_FAIL=$FAIL" >> "$REPORT"
echo "ETAPAS_SKIP=$SKIP" >> "$REPORT"
if [ "$FAIL" -gt 0 ]; then
    echo "RESULTADO=CONCLUIDO_COM_FALHAS_IDENTIFICADAS" >> "$REPORT"
elif [ "$SKIP" -gt 0 ]; then
    echo "RESULTADO=CONCLUIDO_COM_ETAPAS_INDISPONIVEIS" >> "$REPORT"
else
    echo "RESULTADO=CONCLUIDO_SEM_FALHAS_DE_TESTE" >> "$REPORT"
fi
echo "LOGS=$LOGDIR" >> "$REPORT"
echo "RELATORIO_TXT=$REPORT" >> "$REPORT"
progress "CONCLUIDO: PASS=$PASS FAIL=$FAIL SKIP=$SKIP — /home/player/GA36-diagnostics.txt"
exit 0
