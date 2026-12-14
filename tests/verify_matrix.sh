#!/usr/bin/env bash
# ==============================================================================
# verify_matrix.sh - Çoklu İşletim Sistemi ve Çoklu Kurulum Esneklik Test Matrisi
# ==============================================================================
# Bu betik, scripts/build.sh, scripts/build.ps1, scripts/discover-games.sh,
# .vscode/*.json ve .github/workflows/*.yml dosyalarının farklı işletim sistemleri
# (Linux, Intel macOS, Apple Silicon macOS, Windows Dev-C++/w64devkit/MSYS2) için
# doğru çalıştığını yerel olarak doğrular.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_SH="$REPO_ROOT/scripts/build.sh"
DISCOVER_SH="$REPO_ROOT/scripts/discover-games.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

PASS_COUNT=0
FAIL_COUNT=0

test_basarili() {
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "[GEÇTİ] $1"
}

test_basarisiz() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "[KALDI] $1" >&2
}

iceriyor_mu() {
    local haystack="$1"
    local needle="$2"
    local test_name="$3"
    if printf '%s' "$haystack" | grep -Fq -- "$needle"; then
        return 0
    else
        echo "  Beklenen ifade bulunamadı: $needle" >&2
        echo "  Çıktı:" >&2
        printf '%s\n' "$haystack" | sed 's/^/    /' >&2
        test_basarisiz "$test_name"
        return 1
    fi
}

sahte_derleyici_olustur() {
    local bin_dir="$1"
    local name="$2"
    mkdir -p "$bin_dir"
    cat > "$bin_dir/$name" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$bin_dir/$name"
}

echo "=== raylib_games Çoklu Kurulum Esneklik Test Matrisi ==="

# ------------------------------------------------------------------------------
# Test 1: İzole Linux pkg-config tespiti (çıplak CI runner üzerinde de çalışır)
# ------------------------------------------------------------------------------
sys1="$TMP_ROOT/sys1"
mkdir -p "$sys1/usr/include" "$sys1/usr/lib" "$sys1/pkgconfig"
: > "$sys1/usr/include/raylib.h"
: > "$sys1/usr/lib/libraylib.a"
cat > "$sys1/pkgconfig/raylib.pc" <<EOF
prefix=$sys1/usr
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include

Name: raylib
Description: Test raylib
Version: 5.5.0
Libs: -L\${libdir} -lraylib
Cflags: -I\${includedir}
EOF
sahte_derleyici_olustur "$sys1/bin" "gcc"

set +e
t1_out="$(PATH="$sys1/bin:/bin:/usr/bin" \
    PKG_CONFIG_PATH="$sys1/pkgconfig" \
    RAYLIB_OVERRIDE_OS=Linux \
    RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t1_rc=$?
set -e
if [[ "$t1_rc" -eq 0 ]] &&
   iceriyor_mu "$t1_out" "İşletim Sistemi : LINUX" "Test 1 (Linux pkg-config)" &&
   iceriyor_mu "$t1_out" "pkg-config (5.5.0)" "Test 1 (Linux pkg-config)"; then
    test_basarili "Test 1: İzole Linux pkg-config ortam tespiti"
elif [[ "$t1_rc" -ne 0 ]]; then
    echo "  Test 1 başarısız çıktı (kod=$t1_rc):" >&2
    printf '%s\n' "$t1_out" | sed 's/^/    /' >&2
    test_basarisiz "Test 1: İzole Linux pkg-config ortam tespiti"
fi

# ------------------------------------------------------------------------------
# Test 2: Linux /usr/local manuel kurulum geri dönüşü (pkg-config kapalı)
# ------------------------------------------------------------------------------
sys2="$TMP_ROOT/sys2"
mkdir -p "$sys2/usr/local/include" "$sys2/usr/local/lib"
: > "$sys2/usr/local/include/raylib.h"
: > "$sys2/usr/local/lib/libraylib.a"
sahte_derleyici_olustur "$sys2/bin" "gcc"

set +e
t2_out="$(PATH="$sys2/bin:/bin:/usr/bin" \
    RAYLIB_OVERRIDE_OS=Linux \
    RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_SYSROOT_PREFIX="$sys2" \
    RAYLIB_DISABLE_PKG_CONFIG=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t2_rc=$?
set -e
if [[ "$t2_rc" -eq 0 ]] &&
   iceriyor_mu "$t2_out" "$sys2/usr/local/include" "Test 2 (Linux /usr/local)" &&
   iceriyor_mu "$t2_out" "$sys2/usr/local/lib" "Test 2 (Linux /usr/local)"; then
    test_basarili "Test 2: Linux /usr/local yedek kurulum tespiti"
elif [[ "$t2_rc" -ne 0 ]]; then
    echo "  Test 2 başarısız çıktı (kod=$t2_rc):" >&2
    printf '%s\n' "$t2_out" | sed 's/^/    /' >&2
    test_basarisiz "Test 2: Linux /usr/local yedek kurulum tespiti"
fi

# ------------------------------------------------------------------------------
# Test 3: raylib.local.env üzerinden özel RAYLIB_PATH önceliği
# ------------------------------------------------------------------------------
sys3="$TMP_ROOT/sys3"
custom3="$TMP_ROOT/ozel_raylib"
mkdir -p "$custom3/src"
: > "$custom3/src/raylib.h"
: > "$custom3/src/libraylib.a"
cat > "$TMP_ROOT/test3.env" <<EOF
RAYLIB_PATH=$custom3
EOF
sahte_derleyici_olustur "$sys3/bin" "gcc"

set +e
t3_out="$(PATH="$sys3/bin:/bin:/usr/bin" \
    RAYLIB_OVERRIDE_OS=Linux \
    RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_SYSROOT_PREFIX="$sys3" \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/test3.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t3_rc=$?
set -e
if [[ "$t3_rc" -eq 0 ]] &&
   iceriyor_mu "$t3_out" "RAYLIB_PATH ($custom3/src)" "Test 3 (raylib.local.env)"; then
    test_basarili "Test 3: raylib.local.env özel RAYLIB_PATH önceliği"
elif [[ "$t3_rc" -ne 0 ]]; then
    echo "  Test 3 başarısız çıktı (kod=$t3_rc):" >&2
    printf '%s\n' "$t3_out" | sed 's/^/    /' >&2
    test_basarisiz "Test 3: raylib.local.env özel RAYLIB_PATH önceliği"
fi

# ------------------------------------------------------------------------------
# Test 4: macOS Intel (x86_64) -> /usr/local/opt/raylib
# ------------------------------------------------------------------------------
sys4="$TMP_ROOT/sys4"
mkdir -p "$sys4/usr/local/opt/raylib/include" "$sys4/usr/local/opt/raylib/lib"
: > "$sys4/usr/local/opt/raylib/include/raylib.h"
: > "$sys4/usr/local/opt/raylib/lib/libraylib.dylib"
sahte_derleyici_olustur "$sys4/bin" "clang"

set +e
t4_out="$(PATH="$sys4/bin:/bin:/usr/bin" \
    RAYLIB_OVERRIDE_OS=Darwin \
    RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_SYSROOT_PREFIX="$sys4" \
    RAYLIB_DISABLE_PKG_CONFIG=1 \
    RAYLIB_DISABLE_BREW=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t4_rc=$?
set -e
if [[ "$t4_rc" -eq 0 ]] &&
   iceriyor_mu "$t4_out" "İşletim Sistemi : OSX (x86_64)" "Test 4 (Intel Mac)" &&
   iceriyor_mu "$t4_out" "$sys4/usr/local/opt/raylib" "Test 4 (Intel Mac)" &&
   iceriyor_mu "$t4_out" "-framework Cocoa" "Test 4 (Intel Mac)"; then
    test_basarili "Test 4: macOS Intel (x86_64) /usr/local/opt/raylib tespiti"
elif [[ "$t4_rc" -ne 0 ]]; then
    echo "  Test 4 başarısız çıktı (kod=$t4_rc):" >&2
    printf '%s\n' "$t4_out" | sed 's/^/    /' >&2
    test_basarisiz "Test 4: macOS Intel (x86_64) /usr/local/opt/raylib tespiti"
fi

# ------------------------------------------------------------------------------
# Test 5: macOS Apple Silicon (arm64 - M1/M2/M3/M4) -> /opt/homebrew/opt/raylib
# ------------------------------------------------------------------------------
sys5="$TMP_ROOT/sys5"
mkdir -p "$sys5/opt/homebrew/opt/raylib/include" "$sys5/opt/homebrew/opt/raylib/lib"
: > "$sys5/opt/homebrew/opt/raylib/include/raylib.h"
: > "$sys5/opt/homebrew/opt/raylib/lib/libraylib.dylib"
sahte_derleyici_olustur "$sys5/bin" "clang"

set +e
t5_out="$(PATH="$sys5/bin:/bin:/usr/bin" \
    RAYLIB_OVERRIDE_OS=Darwin \
    RAYLIB_OVERRIDE_ARCH=arm64 \
    RAYLIB_SYSROOT_PREFIX="$sys5" \
    RAYLIB_DISABLE_PKG_CONFIG=1 \
    RAYLIB_DISABLE_BREW=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t5_rc=$?
set -e
if [[ "$t5_rc" -eq 0 ]] &&
   iceriyor_mu "$t5_out" "İşletim Sistemi : OSX (arm64)" "Test 5 (Apple Silicon Mac)" &&
   iceriyor_mu "$t5_out" "$sys5/opt/homebrew/opt/raylib" "Test 5 (Apple Silicon Mac)" &&
   iceriyor_mu "$t5_out" "-framework OpenGL" "Test 5 (Apple Silicon Mac)"; then
    test_basarili "Test 5: macOS Apple Silicon (arm64) /opt/homebrew/opt/raylib tespiti"
elif [[ "$t5_rc" -ne 0 ]]; then
    echo "  Test 5 başarısız çıktı (kod=$t5_rc):" >&2
    printf '%s\n' "$t5_out" | sed 's/^/    /' >&2
    test_basarisiz "Test 5: macOS Apple Silicon (arm64) /opt/homebrew/opt/raylib tespiti"
fi

# ------------------------------------------------------------------------------
# Test 6: Çift Homebrew kurulumunda mimari önceliği
# ------------------------------------------------------------------------------
sys6="$TMP_ROOT/sys6"
mkdir -p "$sys6/opt/homebrew/opt/raylib/include" "$sys6/opt/homebrew/opt/raylib/lib"
mkdir -p "$sys6/usr/local/opt/raylib/include" "$sys6/usr/local/opt/raylib/lib"
: > "$sys6/opt/homebrew/opt/raylib/include/raylib.h"
: > "$sys6/opt/homebrew/opt/raylib/lib/libraylib.a"
: > "$sys6/usr/local/opt/raylib/include/raylib.h"
: > "$sys6/usr/local/opt/raylib/lib/libraylib.a"
sahte_derleyici_olustur "$sys6/bin" "clang"

set +e
t6_arm="$(PATH="$sys6/bin:/bin:/usr/bin" RAYLIB_OVERRIDE_OS=Darwin RAYLIB_OVERRIDE_ARCH=arm64 \
    RAYLIB_SYSROOT_PREFIX="$sys6" RAYLIB_DISABLE_PKG_CONFIG=1 RAYLIB_DISABLE_BREW=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t6_arm_rc=$?
t6_x86="$(PATH="$sys6/bin:/bin:/usr/bin" RAYLIB_OVERRIDE_OS=Darwin RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_SYSROOT_PREFIX="$sys6" RAYLIB_DISABLE_PKG_CONFIG=1 RAYLIB_DISABLE_BREW=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t6_x86_rc=$?
set -e

if [[ "$t6_arm_rc" -eq 0 && "$t6_x86_rc" -eq 0 ]] &&
   iceriyor_mu "$t6_arm" "Apple Silicon Homebrew opt" "Test 6 (arm64 önceliği)" &&
   iceriyor_mu "$t6_x86" "Intel Homebrew opt" "Test 6 (x86_64 önceliği)"; then
    test_basarili "Test 6: Çift macOS kurulumunda arm64/x86_64 mimari önceliği"
elif [[ "$t6_arm_rc" -ne 0 || "$t6_x86_rc" -ne 0 ]]; then
    echo "  Test 6 başarısız çıktı (arm_rc=$t6_arm_rc, x86_rc=$t6_x86_rc):" >&2
    printf '%s\n%s\n' "$t6_arm" "$t6_x86" | sed 's/^/    /' >&2
    test_basarisiz "Test 6: Çift macOS kurulumunda arm64/x86_64 mimari önceliği"
fi

# ------------------------------------------------------------------------------
# Test 7: Negatif test - raylib bulunamadığında anlaşılır Türkçe hata
# ------------------------------------------------------------------------------
sys7="$TMP_ROOT/sys7"
mkdir -p "$sys7"
sahte_derleyici_olustur "$sys7/bin" "gcc"

set +e
t7_out="$(HOME="$sys7/home" PATH="$sys7/bin:/bin:/usr/bin" \
    RAYLIB_OVERRIDE_OS=Linux \
    RAYLIB_OVERRIDE_ARCH=x86_64 \
    RAYLIB_SYSROOT_PREFIX="$sys7" \
    RAYLIB_DISABLE_PKG_CONFIG=1 \
    RAYLIB_LOCAL_ENV_FILE="$TMP_ROOT/nonexistent.env" \
    "$BUILD_SH" --check --no-compile-commands 2>&1)"
t7_rc=$?
set -e
if [[ "$t7_rc" -ne 0 ]] &&
   iceriyor_mu "$t7_out" "raylib kütüphanesi" "Test 7 (Eksik raylib hatası)" &&
   iceriyor_mu "$t7_out" "raylib.local.env" "Test 7 (Eksik raylib çözümü)"; then
    test_basarili "Test 7: Eksik raylib durumunda açıklayıcı Türkçe hata ve çıkış kodu"
else
    test_basarisiz "Test 7: Eksik raylib testi sıfır olmayan çıkış kodu döndürmeliydi (kod=$t7_rc)"
fi

# ------------------------------------------------------------------------------
# Test 8: Çoklu oyun keşif betiği (discover-games.sh) doğrulaması
# ------------------------------------------------------------------------------
mock_repo="$TMP_ROOT/mock_repo"
mkdir -p "$mock_repo/exclude" "$mock_repo/OyunCoklu/img" "$mock_repo/MiniPaket"
cat > "$mock_repo/main.c" <<'EOF'
int main(void) { return 0; }
EOF
cat > "$mock_repo/exclude/deneme.c" <<'EOF'
int main(void) { return 0; }
EOF
cat > "$mock_repo/OyunCoklu/ana.c" <<'EOF'
int main(void) { return 0; }
EOF
cat > "$mock_repo/OyunCoklu/fizik.c" <<'EOF'
void fizik_adimi(void) {}
EOF
cat > "$mock_repo/MiniPaket/yilan.c" <<'EOF'
int main(void) { return 0; }
EOF
cat > "$mock_repo/MiniPaket/pong.c" <<'EOF'
int main(void) { return 0; }
EOF

t8_out="$("$DISCOVER_SH" "$mock_repo")"
if iceriyor_mu "$t8_out" "main|.|main.c|" "Test 8 (kök main.c)" &&
   iceriyor_mu "$t8_out" "OyunCoklu|OyunCoklu|OyunCoklu/ana.c OyunCoklu/fizik.c|img" "Test 8 (çoklu dosya klasörü)" &&
   iceriyor_mu "$t8_out" "MiniPaket-pong|MiniPaket|MiniPaket/pong.c|" "Test 8 (bağımsız pong.c)" &&
   iceriyor_mu "$t8_out" "MiniPaket-yilan|MiniPaket|MiniPaket/yilan.c|" "Test 8 (bağımsız yilan.c)"; then
    if printf '%s' "$t8_out" | grep -Fq "exclude"; then
        test_basarisiz "Test 8: exclude/ klasörü keşif dışında kalmalıydı"
    else
        test_basarili "Test 8: Çoklu oyun ve varlık keşif kuralları (exclude/ hariç)"
    fi
fi

# ------------------------------------------------------------------------------
# Test 9: Sözdizimi, VS Code JSON, GitHub Actions YAML ve Windows build.ps1 kontrolü
# ------------------------------------------------------------------------------
bash -n "$BUILD_SH"
bash -n "$DISCOVER_SH"
bash -n "$REPO_ROOT/tests/verify_matrix.sh"

python3 - "$REPO_ROOT" <<'PYEOF'
import json
import os
import re
import sys

repo = sys.argv[1]

def strip_jsonc_comments(text):
    # Tırnak dışındaki // satır yorumlarını temizle
    out = []
    in_str = False
    escape = False
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_str = False
            i += 1
        else:
            if ch == '"':
                in_str = True
                out.append(ch)
                i += 1
            elif ch == "/" and i + 1 < n and text[i + 1] == "/":
                while i < n and text[i] != "\n":
                    i += 1
            else:
                out.append(ch)
                i += 1
    return "".join(out)

strict_jsons = [
    ".vscode/c_cpp_properties.json",
    ".vscode/settings.json",
    ".vscode/extensions.json",
]
for rel in strict_jsons:
    full = os.path.join(repo, rel)
    with open(full, "r", encoding="utf-8") as fh:
        raw = fh.read()
    assert "<path_to_raylib>" not in raw, f"Eski yer tutucu kalmış: {rel}"
    json.loads(raw)

jsonc_files = [
    ".vscode/tasks.json",
    ".vscode/launch.json",
]
for rel in jsonc_files:
    full = os.path.join(repo, rel)
    with open(full, "r", encoding="utf-8") as fh:
        raw = fh.read()
    assert "<path_to_raylib>" not in raw, f"Eski yer tutucu kalmış: {rel}"
    json.loads(strip_jsonc_comments(raw))

# PowerShell betiğinin tüm Windows kurulum yollarını kapsadığını doğrula
ps1_path = os.path.join(repo, "scripts", "build.ps1")
with open(ps1_path, "r", encoding="utf-8") as fh:
    ps1 = fh.read()

required_win_patterns = [
    r"C:\raylib\w64devkit\bin",
    r"C:\w64devkit\bin",
    r"C:\Program Files (x86)\Dev-Cpp\MinGW64\bin",
    r"C:\Program Files (x86)\Dev-Cpp\TDM-GCC-64\bin",
    r"C:\msys64\ucrt64\bin",
    r"raylib.rc.data",
    r"New-Item -ItemType Junction",
]
for pat in required_win_patterns:
    assert pat in ps1, f"build.ps1 içinde beklenen Windows yolu/özelliği eksik: {pat}"

# Workflow dosyalarını kontrol et (PyYAML varsa tam ayrıştırma yap)
workflows = [
    ".github/workflows/ci-and-release.yml",
    ".github/workflows/deploy-pages.yml",
]
try:
    import yaml  # type: ignore
    has_yaml = True
except ImportError:
    has_yaml = False

for rel in workflows:
    full = os.path.join(repo, rel)
    with open(full, "r", encoding="utf-8") as fh:
        content = fh.read()
    assert "\t" not in content, f"YAML dosyasında sekme (tab) karakteri olmamalı: {rel}"
    # GitHub Actions kuralı: aynı push bloğunda hem branches hem branches-ignore olamaz
    push_block = re.search(r"(?ms)^  push:\n((?:    .*\n)*)", content)
    if push_block:
        blk = push_block.group(1)
        has_branches = bool(re.search(r"(?m)^    branches:", blk))
        has_branches_ignore = bool(re.search(r"(?m)^    branches-ignore:", blk))
        assert not (has_branches and has_branches_ignore), (
            f"Aynı push bloğunda branches ve branches-ignore birlikte kullanılamaz: {rel}"
        )
    if has_yaml:
        parsed = yaml.safe_load(content)
        on_cfg = parsed.get("on", parsed.get(True, {}))
        if isinstance(on_cfg, dict) and isinstance(on_cfg.get("push"), dict):
            push_cfg = on_cfg["push"]
            assert not ("branches" in push_cfg and "branches-ignore" in push_cfg), (
                f"YAML push bloğunda branches ve branches-ignore birlikte olamaz: {rel}"
            )
PYEOF

test_basarili "Test 9: Betik sözdizimi, VS Code JSON, Windows yol tablosu ve YAML doğrulaması"

echo ""
echo "=== Özet: $PASS_COUNT geçti, $FAIL_COUNT kaldı ==="
if [[ "$FAIL_COUNT" -ne 0 ]]; then
    exit 1
fi
