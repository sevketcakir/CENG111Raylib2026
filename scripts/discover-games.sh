#!/usr/bin/env bash
# ==============================================================================
# discover-games.sh - Repodaki Tüm Oyunları Otomatik Keşfetme Betiği
# ==============================================================================
# Çoklu oyun ve çoklu dal (branch) GitHub Releases / Pages WebAssembly yayınları
# için repodaki derlenebilir oyunları bulur.
#
# Kurallar:
#   - exclude/, build/, .git/, .vscode/, scripts/, tests/, .github/, .raylib-env/ atlanır.
#   - Kök klasördeki main() içeren her .c dosyası ayrı bir oyun sayılır (örn. main.c -> main).
#   - Bir alt klasörde yalnızca 1 dosya main() tanımlıyorsa, o klasördeki tüm .c dosyaları
#     tek bir çoklu-dosya oyunu olarak kabul edilir (örn. UzayOyunu/main.c + UzayOyunu/fizik.c).
#   - Bir alt klasörde birden fazla dosya main() tanımlıyorsa, her biri ayrı oyun olur.
#
# Çıktı biçimi (satır başına 1 oyun):
#   <oyun_slug>|<goreli_klasor>|<boslukla_ayrilmis_c_dosyalari>|<virgulle_ayrilmis_varlik_klasorleri>
# ==============================================================================

set -euo pipefail

ROOT_DIR="${1:-.}"
ROOT_ABS="$(cd "$ROOT_DIR" && pwd)"

# Tüm .c dosyalarını (dışlanan klasörler hariç) topla ve benzersiz klasörleri çıkar
C_FILES=()
while IFS= read -r -d '' f; do
    C_FILES+=("${f#"$ROOT_ABS/"}")
done < <(find "$ROOT_ABS" \
    \( -path "$ROOT_ABS/exclude" \
    -o -path "$ROOT_ABS/build" \
    -o -path "$ROOT_ABS/.git" \
    -o -path "$ROOT_ABS/.vscode" \
    -o -path "$ROOT_ABS/scripts" \
    -o -path "$ROOT_ABS/tests" \
    -o -path "$ROOT_ABS/.github" \
    -o -path "$ROOT_ABS/.raylib-env" \
    -o -path "$ROOT_ABS/raylib" \
    -o -path "*/build" \) -prune \
    -o -type f -name '*.c' -print0 | sort -z)

[[ "${#C_FILES[@]}" -eq 0 ]] && exit 0

# Klasör listesini sırayla elde et
DIRS=()
while IFS= read -r d; do
    DIRS+=("$d")
done < <(for f in "${C_FILES[@]}"; do dirname "$f"; done | sort -u)

slug_temizle() {
    printf '%s' "$1" | tr '/ ' '--' | tr -cd 'A-Za-z0-9_.-'
}

varlik_klasorlerini_bul() {
    local rel_dir="$1"
    local full_dir="$ROOT_ABS"
    [[ "$rel_dir" != "." ]] && full_dir="$ROOT_ABS/$rel_dir"
    local assets=()
    local a
    for a in img assets resources; do
        if [[ -d "$full_dir/$a" ]]; then
            assets+=("$a")
        fi
    done
    if [[ "${#assets[@]}" -gt 0 ]]; then
        local IFS=","
        printf '%s' "${assets[*]}"
    fi
}

EMITTED=()
for dir in "${DIRS[@]}"; do
    dir_c_files=()
    main_files=()
    for f in "${C_FILES[@]}"; do
        if [[ "$(dirname "$f")" == "$dir" ]]; then
            dir_c_files+=("$f")
            # Yorum satırları dışındaki gerçek main() tanımını ara
            if grep -Eq '^[[:space:]]*(int|void)[[:space:]]+main[[:space:]]*\(' "$ROOT_ABS/$f"; then
                main_files+=("$f")
            fi
        fi
    done

    [[ "${#main_files[@]}" -eq 0 ]] && continue
    assets="$(varlik_klasorlerini_bul "$dir")"

    if [[ "$dir" != "." && "${#main_files[@]}" -eq 1 ]]; then
        # Çoklu-dosya veya tek ana dosyalı alt klasör oyunu
        slug="$(slug_temizle "$dir")"
        EMITTED+=("$slug|$dir|${dir_c_files[*]}|$assets")
    else
        # Kök klasördeki veya aynı klasördeki birden fazla bağımsız oyun dosyası
        for mf in "${main_files[@]}"; do
            base="$(basename "$mf" .c)"
            if [[ "$dir" == "." ]]; then
                slug="$(slug_temizle "$base")"
            else
                slug="$(slug_temizle "$dir-$base")"
            fi
            EMITTED+=("$slug|$dir|$mf|$assets")
        done
    fi
done

if [[ "${#EMITTED[@]}" -gt 0 ]]; then
    printf '%s\n' "${EMITTED[@]}" | sort
fi
