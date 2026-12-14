#!/usr/bin/env bash
# ==============================================================================
# build.sh - Linux, Intel macOS ve Apple Silicon macOS için Çoklu Kurulum Derleyici
# ==============================================================================
# Bu betik öğrencilerin veya geliştiricilerin farklı işletim sistemleri ve farklı
# kurulum klasörleri (Homebrew Intel/M1+, sistem paketleri, özel RAYLIB_PATH)
# üzerinde tek komutla raylib C projelerini derleyebilmesi için tasarlanmıştır.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Varsayılan seçenekler
SOURCES=()
ALL_DIR=""
OUTPUT=""
MODE="debug"
WEB_MODE=0
RUN_AFTER=0
CHECK_ONLY=0
GEN_CC=1

# Bulunan ortam değişkenleri
DETECTED_OS=""
DETECTED_ARCH=""
DETECTED_CC=""
DETECTED_RAYLIB_SOURCE=""
RAYLIB_CFLAGS=()
RAYLIB_LDFLAGS=()
RAYLIB_LDLIBS=()
SEARCHED_PATHS=()

kullanim_yazdir() {
    cat <<'EOF'
Kullanım: ./scripts/build.sh [seçenekler]

Seçenekler:
  --source <dosya.c>           Derlenecek C dosyası (birden fazla kez verilebilir)
  --all-dir <klasör>           Belirtilen klasördeki tüm .c dosyalarını birlikte derle
  --output <yol>               Çıktı çalıştırılabilir dosya yolu (varsayılan: <kaynak_klasörü>/build/<ad>)
  --mode <debug|release>       Derleme modu (varsayılan: debug)
  --web                        Emscripten (emcc) ile WebAssembly (.html/.js/.wasm) üret
  --run                        Derleme sonrası çalıştırılabilir dosyayı başlat
  --check                      Derlemeden ortam/yol tespiti raporu yazdır
  --generate-compile-commands  Sadece compile_commands.json dosyasını güncelle
  --no-compile-commands        compile_commands.json dosyasını güncelleme
  -h, --help                   Bu yardım mesajını göster
EOF
}

# Argümanları ayrıştır
while [[ $# -gt 0 ]]; do
    case "$1" in
        --source)
            [[ $# -lt 2 ]] && { echo "[HATA] --source parametresi bir dosya yolu bekler." >&2; exit 2; }
            SOURCES+=("$2")
            shift 2
            ;;
        --all-dir)
            [[ $# -lt 2 ]] && { echo "[HATA] --all-dir parametresi bir klasör yolu bekler." >&2; exit 2; }
            ALL_DIR="$2"
            shift 2
            ;;
        --output)
            [[ $# -lt 2 ]] && { echo "[HATA] --output parametresi bir dosya yolu bekler." >&2; exit 2; }
            OUTPUT="$2"
            shift 2
            ;;
        --mode)
            [[ $# -lt 2 ]] && { echo "[HATA] --mode parametresi 'debug' veya 'release' bekler." >&2; exit 2; }
            MODE="$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]')"
            if [[ "$MODE" != "debug" && "$MODE" != "release" ]]; then
                echo "[HATA] Geçersiz mod: $MODE ('debug' veya 'release' olmalı)." >&2
                exit 2
            fi
            shift 2
            ;;
        --web)
            WEB_MODE=1
            shift
            ;;
        --run)
            RUN_AFTER=1
            shift
            ;;
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --generate-compile-commands)
            CHECK_ONLY=1
            GEN_CC=1
            shift
            ;;
        --no-compile-commands)
            GEN_CC=0
            shift
            ;;
        -h|--help)
            kullanim_yazdir
            exit 0
            ;;
        *)
            echo "[HATA] Bilinmeyen parametre: $1" >&2
            kullanim_yazdir >&2
            exit 2
            ;;
    esac
done

# Yerel ortam ayar dosyasını (raylib.local.env) güvenli şekilde yükle
yerel_env_yukle() {
    local env_file="${RAYLIB_LOCAL_ENV_FILE:-$REPO_ROOT/raylib.local.env}"
    [[ -f "$env_file" ]] || return 0

    local line key val
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        # Boşlukları ve yorum satırlarını atla
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        if [[ "$line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=[[:space:]]*(.*)$ ]]; then
            key="${BASH_REMATCH[1]}"
            val="${BASH_REMATCH[2]}"
            # Baş/son boşlukları ve tırnakları temizle
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            if [[ "$val" =~ ^\"(.*)\"$ ]] || [[ "$val" =~ ^\'(.*)\'$ ]]; then
                val="${BASH_REMATCH[1]}"
            fi
            # Dışarıdan doğrudan verilen ortam değişkenleri yoksa uygula
            if [[ -z "${!key:-}" ]]; then
                export "$key=$val"
            fi
        fi
    done < "$env_file"
}

# Yolların başına test amaçlı sysroot öneki ekler (normal kullanımda boştur)
sysroot_yolu() {
    local p="$1"
    local prefix="${RAYLIB_SYSROOT_PREFIX:-}"
    if [[ -n "$prefix" && "$p" == /* ]]; then
        printf '%s%s' "${prefix%/}" "$p"
    else
        printf '%s' "$p"
    fi
}

# İşletim sistemi ve mimariyi belirle
isletim_sistemi_tespit_et() {
    local raw_os raw_arch
    raw_os="${RAYLIB_OVERRIDE_OS:-$(uname -s)}"
    raw_arch="${RAYLIB_OVERRIDE_ARCH:-$(uname -m)}"

    case "$raw_os" in
        Linux)  DETECTED_OS="LINUX" ;;
        Darwin) DETECTED_OS="OSX" ;;
        FreeBSD|OpenBSD|NetBSD|DragonFly) DETECTED_OS="BSD" ;;
        *)
            echo "[HATA] Bu betik Linux ve macOS içindir. Algılanan sistem: $raw_os" >&2
            echo "       Windows üzerinde scripts/build.ps1 kullanın." >&2
            exit 1
            ;;
    esac
    DETECTED_ARCH="$raw_arch"
}

# Derleyiciyi bul
derleyici_bul() {
    if [[ "$WEB_MODE" -eq 1 ]]; then
        if [[ -n "${EMSDK_PATH:-}" && -x "$EMSDK_PATH/upstream/emscripten/emcc" ]]; then
            DETECTED_CC="$EMSDK_PATH/upstream/emscripten/emcc"
            return 0
        fi
        if command -v emcc >/dev/null 2>&1; then
            DETECTED_CC="$(command -v emcc)"
            return 0
        fi
        echo "[HATA] WebAssembly derlemesi için 'emcc' (Emscripten) bulunamadı." >&2
        echo "       EMSDK ortamını etkinleştirin veya raylib.local.env içinde EMSDK_PATH tanımlayın." >&2
        exit 1
    fi

    if [[ -n "${CC:-}" ]]; then
        if command -v "$CC" >/dev/null 2>&1; then
            DETECTED_CC="$(command -v "$CC")"
            return 0
        elif [[ -x "$CC" ]]; then
            DETECTED_CC="$CC"
            return 0
        fi
    fi

    local candidates=()
    if [[ "$DETECTED_OS" == "OSX" ]]; then
        candidates=("clang" "gcc")
    else
        candidates=("gcc" "clang")
    fi

    local c
    for c in "${candidates[@]}"; do
        if command -v "$c" >/dev/null 2>&1; then
            DETECTED_CC="$(command -v "$c")"
            return 0
        fi
    done

    echo "[HATA] C derleyicisi (${candidates[*]}) bulunamadı!" >&2
    if [[ "$DETECTED_OS" == "OSX" ]]; then
        echo "       Çözüm: Terminalde 'xcode-select --install' komutunu çalıştırın." >&2
    else
        echo "       Çözüm: Dağıtımınıza göre gcc kurun (örn. sudo apt install build-essential)." >&2
    fi
    exit 1
}

# Bir kütüphane klasöründe raylib kütüphane dosyasının varlığını doğrula
raylib_lib_var_mi() {
    local lib_dir="$1"
    [[ -d "$lib_dir" ]] || return 1
    if [[ -f "$lib_dir/libraylib.a" || -f "$lib_dir/libraylib.so" || -f "$lib_dir/libraylib.dylib" ]]; then
        return 0
    fi
    # Sürümlü .so dosyalarını da kontrol et (örn. libraylib.so.5.5.0)
    if compgen -G "$lib_dir/libraylib.so.*" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# Sistem dışı klasörler için rpath eklenmesi gerekip gerekmediğini kontrol et
rpath_ekle_gerekirse() {
    local lib_dir="$1"
    if [[ -f "$lib_dir/libraylib.so" || -f "$lib_dir/libraylib.dylib" ]] || compgen -G "$lib_dir/libraylib.so.*" >/dev/null 2>&1; then
        if [[ "$lib_dir" != "/usr/lib" && "$lib_dir" != "/usr/lib64" && "$lib_dir" != "/usr/lib/x86_64-linux-gnu" && "$lib_dir" != "/usr/lib/aarch64-linux-gnu" ]]; then
            RAYLIB_LDFLAGS+=("-Wl,-rpath,$lib_dir")
        fi
    fi
}

# Verilen önek klasörü altında include+lib veya src düzenini dene
onekten_raylib_dene() {
    local prefix="$1"
    local etiket="$2"
    SEARCHED_PATHS+=("$prefix ($etiket)")

    [[ -d "$prefix" ]] || return 1

    # 1) Standart kurulum: <prefix>/include/raylib.h + <prefix>/lib*/libraylib.*
    if [[ -f "$prefix/include/raylib.h" ]]; then
        local ldir
        for ldir in "$prefix/lib" "$prefix/lib64" "$prefix/lib/x86_64-linux-gnu" "$prefix/lib/aarch64-linux-gnu"; do
            if raylib_lib_var_mi "$ldir"; then
                RAYLIB_CFLAGS+=("-I$prefix/include")
                RAYLIB_LDFLAGS+=("-L$ldir")
                rpath_ekle_gerekirse "$ldir"
                DETECTED_RAYLIB_SOURCE="$etiket ($prefix)"
                return 0
            fi
        done
    fi

    # 2) Doğrudan kaynak/derlenmiş klasör: <prefix>/src/raylib.h + <prefix>/src/libraylib.*
    if [[ -f "$prefix/src/raylib.h" ]] && raylib_lib_var_mi "$prefix/src"; then
        RAYLIB_CFLAGS+=("-I$prefix/src" "-I$prefix/src/external")
        RAYLIB_LDFLAGS+=("-L$prefix/src")
        rpath_ekle_gerekirse "$prefix/src"
        DETECTED_RAYLIB_SOURCE="$etiket ($prefix/src)"
        return 0
    fi

    # 3) Doğrudan raylib/src klasörünün kendisi verilmişse
    if [[ -f "$prefix/raylib.h" ]] && raylib_lib_var_mi "$prefix"; then
        RAYLIB_CFLAGS+=("-I$prefix")
        RAYLIB_LDFLAGS+=("-L$prefix")
        rpath_ekle_gerekirse "$prefix"
        DETECTED_RAYLIB_SOURCE="$etiket ($prefix)"
        return 0
    fi

    return 1
}

# İşletim sistemine göre bağlama (link) kütüphanelerini ayarla
baglama_kutuphanelerini_ayarla() {
    if [[ "$WEB_MODE" -eq 1 ]]; then
        return 0
    fi

    if [[ "$DETECTED_OS" == "LINUX" ]]; then
        RAYLIB_LDLIBS=("-lraylib" "-lGL" "-lm" "-lpthread" "-ldl" "-lrt" "-lX11")
        if [[ "${USE_WAYLAND_DISPLAY:-FALSE}" == "TRUE" ]]; then
            RAYLIB_LDLIBS+=("-lwayland-client" "-lwayland-cursor" "-lwayland-egl" "-lxkbcommon")
        fi
    elif [[ "$DETECTED_OS" == "OSX" ]]; then
        RAYLIB_LDLIBS=("-lraylib" "-framework" "CoreVideo" "-framework" "IOKit" "-framework" "Cocoa" "-framework" "GLUT" "-framework" "OpenGL")
    elif [[ "$DETECTED_OS" == "BSD" ]]; then
        RAYLIB_LDLIBS=("-lraylib" "-lGL" "-lpthread" "-lm" "-lX11")
    fi
}

# WebAssembly (Emscripten) için libraylib.a konumunu bul
web_raylib_bul() {
    local candidates=()
    if [[ -n "${RAYLIB_WEB_LIB:-}" ]]; then
        candidates+=("$RAYLIB_WEB_LIB")
    fi
    if [[ -n "${RAYLIB_PATH:-}" ]]; then
        candidates+=("$RAYLIB_PATH/src/libraylib.a" "$RAYLIB_PATH/lib/libraylib.a" "$RAYLIB_PATH/build_web/raylib/libraylib.a")
    fi
    candidates+=(
        "$REPO_ROOT/.raylib-web/lib/libraylib.a"
        "$REPO_ROOT/raylib/src/libraylib.a"
        "$HOME/raylib/src/libraylib.a"
        "/opt/raylib-web/lib/libraylib.a"
    )

    local lib
    for lib in "${candidates[@]}"; do
        SEARCHED_PATHS+=("$lib (web libraylib.a)")
        if [[ -f "$lib" ]]; then
            local lib_dir
            lib_dir="$(cd "$(dirname "$lib")" && pwd)"
            local inc_dir=""
            if [[ -f "$lib_dir/../include/raylib.h" ]]; then
                inc_dir="$(cd "$lib_dir/../include" && pwd)"
            elif [[ -f "$lib_dir/raylib.h" ]]; then
                inc_dir="$lib_dir"
            elif [[ -n "${RAYLIB_INCLUDE:-}" && -f "$RAYLIB_INCLUDE/raylib.h" ]]; then
                inc_dir="$RAYLIB_INCLUDE"
            elif [[ -f "$REPO_ROOT/.raylib-web/include/raylib.h" ]]; then
                inc_dir="$REPO_ROOT/.raylib-web/include"
            fi

            if [[ -n "$inc_dir" ]]; then
                RAYLIB_CFLAGS+=("-I$inc_dir")
            fi
            RAYLIB_LDLIBS=("$lib")
            DETECTED_RAYLIB_SOURCE="WebAssembly libraylib.a ($lib)"
            return 0
        fi
    done

    echo "[HATA] WebAssembly (Emscripten) için derlenmiş raylib (libraylib.a) bulunamadı!" >&2
    echo "       Aranan konumlar:" >&2
    printf '         - %s\n' "${SEARCHED_PATHS[@]}" >&2
    echo "       Çözüm: raylib'i 'PLATFORM=PLATFORM_WEB' ile derleyin veya RAYLIB_WEB_LIB değişkenini ayarlayın." >&2
    exit 1
}

# Masaüstü raylib başlık ve kütüphanelerini çoklu kurulum sırasına göre bul
raylib_bul() {
    if [[ "$WEB_MODE" -eq 1 ]]; then
        web_raylib_bul
        return 0
    fi

    # 1) Kullanıcı doğrudan include ve lib klasörlerini verdiyse
    if [[ -n "${RAYLIB_INCLUDE:-}" && -n "${RAYLIB_LIB:-}" ]]; then
        SEARCHED_PATHS+=("RAYLIB_INCLUDE=$RAYLIB_INCLUDE / RAYLIB_LIB=$RAYLIB_LIB")
        if [[ -f "$RAYLIB_INCLUDE/raylib.h" ]] && raylib_lib_var_mi "$RAYLIB_LIB"; then
            RAYLIB_CFLAGS+=("-I$RAYLIB_INCLUDE")
            RAYLIB_LDFLAGS+=("-L$RAYLIB_LIB")
            rpath_ekle_gerekirse "$RAYLIB_LIB"
            DETECTED_RAYLIB_SOURCE="RAYLIB_INCLUDE + RAYLIB_LIB"
            baglama_kutuphanelerini_ayarla
            return 0
        fi
    fi

    # 2) Kullanıcı veya raylib.local.env RAYLIB_PATH verdiyse
    if [[ -n "${RAYLIB_PATH:-}" ]]; then
        if onekten_raylib_dene "$RAYLIB_PATH" "RAYLIB_PATH"; then
            baglama_kutuphanelerini_ayarla
            return 0
        fi
    fi

    # 3) pkg-config kontrolü (macOS'ta mimari sırasına göre Homebrew pkgconfig yollarını da ekle)
    if [[ "${RAYLIB_DISABLE_PKG_CONFIG:-0}" != "1" ]] && command -v pkg-config >/dev/null 2>&1; then
        local old_pkg="${PKG_CONFIG_PATH:-}"
        if [[ "$DETECTED_OS" == "OSX" ]]; then
            local hb_arm_pc hb_intel_pc
            hb_arm_pc="$(sysroot_yolu /opt/homebrew/lib/pkgconfig)"
            hb_intel_pc="$(sysroot_yolu /usr/local/lib/pkgconfig)"
            if [[ "$DETECTED_ARCH" == "arm64" ]]; then
                export PKG_CONFIG_PATH="$hb_arm_pc:$hb_intel_pc${old_pkg:+:$old_pkg}"
            else
                export PKG_CONFIG_PATH="$hb_intel_pc:$hb_arm_pc${old_pkg:+:$old_pkg}"
            fi
        fi

        SEARCHED_PATHS+=("pkg-config (raylib)")
        if pkg-config --exists raylib >/dev/null 2>&1; then
            local pc_cflags pc_libs
            pc_cflags="$(pkg-config --cflags raylib)"
            pc_libs="$(pkg-config --libs-only-L --libs-only-other raylib)"
            # shellcheck disable=SC2206
            RAYLIB_CFLAGS+=($pc_cflags)
            # shellcheck disable=SC2206
            RAYLIB_LDFLAGS+=($pc_libs)
            DETECTED_RAYLIB_SOURCE="pkg-config ($(pkg-config --modversion raylib 2>/dev/null || echo 'raylib'))"
            export PKG_CONFIG_PATH="$old_pkg"
            baglama_kutuphanelerini_ayarla
            return 0
        fi
        export PKG_CONFIG_PATH="$old_pkg"
    fi

    # 4) macOS için mimariye duyarlı Homebrew (brew --prefix raylib) ve doğrudan klasör taraması
    if [[ "$DETECTED_OS" == "OSX" ]]; then
        if [[ "${RAYLIB_DISABLE_BREW:-0}" != "1" ]]; then
            local brew_candidates=()
            if [[ "$DETECTED_ARCH" == "arm64" ]]; then
                brew_candidates=("$(sysroot_yolu /opt/homebrew/bin/brew)" "$(sysroot_yolu /usr/local/bin/brew)")
            else
                brew_candidates=("$(sysroot_yolu /usr/local/bin/brew)" "$(sysroot_yolu /opt/homebrew/bin/brew)")
            fi
            if command -v brew >/dev/null 2>&1; then
                brew_candidates+=("$(command -v brew)")
            fi

            local brew_bin brew_prefix
            for brew_bin in "${brew_candidates[@]}"; do
                if [[ -x "$brew_bin" ]]; then
                    brew_prefix="$("$brew_bin" --prefix raylib 2>/dev/null || true)"
                    if [[ -n "$brew_prefix" ]] && onekten_raylib_dene "$brew_prefix" "Homebrew ($brew_bin)"; then
                        baglama_kutuphanelerini_ayarla
                        return 0
                    fi
                fi
            done
        fi

        local osx_dirs=()
        if [[ "$DETECTED_ARCH" == "arm64" ]]; then
            osx_dirs=(
                "$(sysroot_yolu /opt/homebrew/opt/raylib)|Apple Silicon Homebrew opt"
                "$(sysroot_yolu /opt/homebrew)|Apple Silicon Homebrew"
                "$(sysroot_yolu /usr/local/opt/raylib)|Intel Homebrew opt"
                "$(sysroot_yolu /usr/local)|Intel Homebrew / usr/local"
            )
        else
            osx_dirs=(
                "$(sysroot_yolu /usr/local/opt/raylib)|Intel Homebrew opt"
                "$(sysroot_yolu /usr/local)|Intel Homebrew / usr/local"
                "$(sysroot_yolu /opt/homebrew/opt/raylib)|Apple Silicon Homebrew opt"
                "$(sysroot_yolu /opt/homebrew)|Apple Silicon Homebrew"
            )
        fi
        osx_dirs+=(
            "$(sysroot_yolu /opt/local)|MacPorts"
            "$HOME/raylib|Kullanıcı ev klasörü"
            "$HOME/raylib/src|Kullanıcı ev klasörü src"
            "$REPO_ROOT/raylib|Repo içi raylib"
        )

        local entry dir label
        for entry in "${osx_dirs[@]}"; do
            dir="${entry%%|*}"
            label="${entry#*|}"
            if onekten_raylib_dene "$dir" "$label"; then
                baglama_kutuphanelerini_ayarla
                return 0
            fi
        done
    else
        # 5) Linux / BSD çoklu kurulum yolları
        local unix_dirs=(
            "$(sysroot_yolu /usr/local)|Sistem /usr/local"
            "$(sysroot_yolu /usr)|Sistem /usr"
            "$HOME/.local|Kullanıcı ~/.local"
            "$HOME/raylib|Kullanıcı ~/raylib"
            "$HOME/raylib/src|Kullanıcı ~/raylib/src"
            "$(sysroot_yolu /opt/raylib)|Sistem /opt/raylib"
            "$REPO_ROOT/raylib|Repo içi raylib"
        )

        local entry dir label
        for entry in "${unix_dirs[@]}"; do
            dir="${entry%%|*}"
            label="${entry#*|}"
            if onekten_raylib_dene "$dir" "$label"; then
                baglama_kutuphanelerini_ayarla
                return 0
            fi
        done
    fi

    echo "[HATA] raylib kütüphanesi (raylib.h + libraylib) bulunamadı!" >&2
    echo "       İşletim sistemi: $DETECTED_OS ($DETECTED_ARCH)" >&2
    echo "       Kontrol edilen konumlar:" >&2
    printf '         - %s\n' "${SEARCHED_PATHS[@]}" >&2
    echo "" >&2
    if [[ "$DETECTED_OS" == "OSX" ]]; then
        echo "       Çözüm (macOS): 'brew install raylib' çalıştırın" >&2
    else
        echo "       Çözüm (Linux): 'sudo apt install libraylib-dev' veya raylib'i /usr/local altına kurun" >&2
    fi
    echo "       Veya 'raylib.local.env.example' dosyasını 'raylib.local.env' olarak kopyalayıp RAYLIB_PATH tanımlayın." >&2
    exit 1
}

# compile_commands.json dosyasını güncelle (VS Code IntelliSense doğruluğu için)
compile_commands_olustur() {
    [[ "$GEN_CC" -eq 1 ]] || return 0

    local cc_out="$REPO_ROOT/compile_commands.json"
    local c_files=()
    local f
    while IFS= read -r -d '' f; do
        c_files+=("$f")
    done < <(find "$REPO_ROOT" \
        \( -path "$REPO_ROOT/exclude" -o -path "$REPO_ROOT/build" -o -path "$REPO_ROOT/.git" -o -path "$REPO_ROOT/.raylib-env" -o -path "*/build" \) -prune \
        -o -type f -name '*.c' -print0 | sort -z)

    if command -v python3 >/dev/null 2>&1; then
        python3 - "$REPO_ROOT" "$cc_out" "$DETECTED_CC" "${RAYLIB_CFLAGS[*]:-}" "${c_files[@]}" <<'PYEOF'
import json
import os
import shlex
import sys

repo_root = sys.argv[1]
cc_out = sys.argv[2]
compiler = sys.argv[3]
cflags = shlex.split(sys.argv[4]) if sys.argv[4] else []
files = sys.argv[5:]

entries = []
for src in files:
    src_dir = os.path.dirname(src)
    args = [compiler, "-Wall", "-std=c99", "-D_DEFAULT_SOURCE", "-DPLATFORM_DESKTOP"] + cflags + ["-I" + src_dir, "-c", src]
    entries.append({
        "directory": repo_root,
        "arguments": args,
        "file": src,
    })

with open(cc_out, "w", encoding="utf-8") as fh:
    json.dump(entries, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
PYEOF
    else
        # Python yoksa basit ama geçerli JSON çıktısı üret
        {
            echo "["
            local i=0 total="${#c_files[@]}"
            for f in "${c_files[@]}"; do
                i=$((i + 1))
                local comma=","
                [[ "$i" -eq "$total" ]] && comma=""
                printf '  {\n    "directory": "%s",\n    "command": "%s -Wall -std=c99 -DPLATFORM_DESKTOP %s -c %s",\n    "file": "%s"\n  }%s\n' \
                    "$REPO_ROOT" "$DETECTED_CC" "${RAYLIB_CFLAGS[*]:-}" "$f" "$f" "$comma"
            done
            echo "]"
        } > "$cc_out"
    fi
}

# Ana akış
yerel_env_yukle
isletim_sistemi_tespit_et
derleyici_bul
raylib_bul

if [[ "$CHECK_ONLY" -eq 1 ]]; then
    compile_commands_olustur
    echo "=== raylib Ortam Kontrol Raporu ==="
    echo "İşletim Sistemi : $DETECTED_OS ($DETECTED_ARCH)"
    echo "Derleyici       : $DETECTED_CC"
    echo "raylib Kaynağı  : $DETECTED_RAYLIB_SOURCE"
    echo "Derleme Bayrak. : ${RAYLIB_CFLAGS[*]:-(yok)}"
    echo "Bağlama Bayrak. : ${RAYLIB_LDFLAGS[*]:-(yok)} ${RAYLIB_LDLIBS[*]:-(yok)}"
    if [[ "$GEN_CC" -eq 1 ]]; then
        echo "IntelliSense    : $REPO_ROOT/compile_commands.json güncellendi"
    fi
    exit 0
fi

# Kaynak dosyaları topla
if [[ -n "$ALL_DIR" ]]; then
    if [[ ! -d "$ALL_DIR" ]]; then
        echo "[HATA] Klasör bulunamadı: $ALL_DIR" >&2
        exit 1
    fi
    while IFS= read -r -d '' f; do
        SOURCES+=("$f")
    done < <(find "$ALL_DIR" -maxdepth 1 -type f -name '*.c' -print0 | sort -z)
fi

if [[ "${#SOURCES[@]}" -eq 0 ]]; then
    if [[ -f "$REPO_ROOT/main.c" ]]; then
        SOURCES=("$REPO_ROOT/main.c")
    else
        echo "[HATA] Derlenecek .c dosyası belirtilmedi ve kök klasörde main.c yok." >&2
        exit 1
    fi
fi

# Mutlak dosya yollarına çevir ve doğrula
ABS_SOURCES=()
for f in "${SOURCES[@]}"; do
    if [[ ! -f "$f" ]]; then
        echo "[HATA] Kaynak dosya bulunamadı: $f" >&2
        exit 1
    fi
    ABS_SOURCES+=("$(cd "$(dirname "$f")" && pwd)/$(basename "$f")")
done

FIRST_SRC_DIR="$(dirname "${ABS_SOURCES[0]}")"
if [[ -n "$ALL_DIR" ]]; then
    BASE_NAME="$(basename "$(cd "$ALL_DIR" && pwd)")"
    FIRST_SRC_DIR="$(cd "$ALL_DIR" && pwd)"
else
    BASE_NAME="$(basename "${ABS_SOURCES[0]}" .c)"
fi

if [[ -z "$OUTPUT" ]]; then
    if [[ "$WEB_MODE" -eq 1 ]]; then
        OUTPUT="$FIRST_SRC_DIR/build/web/$BASE_NAME.html"
    else
        OUTPUT="$FIRST_SRC_DIR/build/$BASE_NAME"
    fi
fi

if [[ "$WEB_MODE" -eq 1 && "$OUTPUT" != *.html ]]; then
    OUTPUT="$OUTPUT.html"
fi

mkdir -p "$(dirname "$OUTPUT")"
compile_commands_olustur

# Derleme bayraklarını hazırla
COMPILE_FLAGS=("-Wall" "-std=c99" "-Wno-missing-braces")
if [[ "$WEB_MODE" -eq 1 ]]; then
    COMPILE_FLAGS+=("-Os" "-DPLATFORM_WEB" "-sUSE_GLFW=3" "-sINITIAL_MEMORY=67108864" "-sALLOW_MEMORY_GROWTH=1")
    # Oyun klasöründe varlık klasörü varsa tarayıcı paketine göm
    for asset_dir in img assets resources; do
        if [[ -d "$FIRST_SRC_DIR/$asset_dir" ]]; then
            COMPILE_FLAGS+=("--preload-file" "$FIRST_SRC_DIR/$asset_dir@$asset_dir")
        fi
    done
else
    COMPILE_FLAGS+=("-D_DEFAULT_SOURCE" "-DPLATFORM_DESKTOP")
    if [[ "$MODE" == "debug" ]]; then
        COMPILE_FLAGS+=("-g" "-O0")
    else
        if [[ "$DETECTED_OS" == "OSX" ]]; then
            COMPILE_FLAGS+=("-O2")
        else
            COMPILE_FLAGS+=("-s" "-O1")
        fi
    fi
fi

echo "[DERLEME] Mod: $MODE | Sistem: $DETECTED_OS ($DETECTED_ARCH) | Hedef: $OUTPUT"
"$DETECTED_CC" \
    "${ABS_SOURCES[@]}" \
    -o "$OUTPUT" \
    "${COMPILE_FLAGS[@]}" \
    ${RAYLIB_CFLAGS[@]+"${RAYLIB_CFLAGS[@]}"} \
    "-I$FIRST_SRC_DIR" \
    ${RAYLIB_LDFLAGS[@]+"${RAYLIB_LDFLAGS[@]}"} \
    ${RAYLIB_LDLIBS[@]+"${RAYLIB_LDLIBS[@]}"}

echo "[BAŞARILI] Oluşturuldu: $OUTPUT"

if [[ "$RUN_AFTER" -eq 1 && "$WEB_MODE" -eq 0 ]]; then
    echo "[ÇALIŞTIRMA] Çalışma klasörü: $FIRST_SRC_DIR"
    (cd "$FIRST_SRC_DIR" && "$OUTPUT")
fi
