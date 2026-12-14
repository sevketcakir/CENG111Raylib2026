# raylib_games — Çoklu İşletim Sistemi Öğrenci Başlangıç Deposu

Bu depo, **C ve raylib** kullanarak oyun geliştirmeye başlayan öğrenciler ve eğitmenler için **Windows, macOS (Intel ve Apple Silicon M1/M2/M3/M4) ve Linux** üzerinde ek ayar yapmadan çalışacak şekilde hazırlanmış başlangıç şablonudur.

Önceki tek-ortam odaklı yapılandırmaların aksine, derleyici (`gcc` / `clang`) ve `raylib` kurulumunun hangi klasörde olduğunu otomatik olarak tespit eder; ayrıca hem masaüstü çalıştırılabilir dosyaları hem de **GitHub Pages üzerinde çoklu dal (branch) ve çoklu oyun destekli WebAssembly** yayınlarını otomatik üretir.

---

## İçindekiler

1. [Klasör Yapısı](#klasör-yapısı)
2. [Desteklenen Kurulumlar ve İşletim Sistemleri](#desteklenen-kurulumlar-ve-işletim-sistemleri)
3. [Kurulum Rehberi (Windows / macOS / Linux)](#kurulum-rehberi-windows--macos--linux)
4. [VS Code ile Kullanım](#vs-code-ile-kullanım)
5. [Terminal ve Makefile ile Kullanım](#terminal-ve-makefile-ile-kullanım)
6. [Yeni Oyun Ekleme, Çoklu Oyun ve Çoklu Dal (Branch) Yapısı](#yeni-oyun-ekleme-çoklu-oyun-ve-çoklu-dal-branch-yapısı)
7. [WebAssembly (GitHub Pages) ve GitHub Releases](#webassembly-github-pages-ve-github-releases)
8. [Esnekliği Doğrulama ve Test Etme](#esnekliği-doğrulama-ve-test-etme)
9. [Sık Karşılaşılan Sorunlar ve Çözümleri](#sık-karşılaşılan-sorunlar-ve-çözümleri)

---

## Klasör Yapısı

```text
raylib_games/
├── main.c                              # Masaüstü + WebAssembly uyumlu örnek başlangıç oyunu
├── Makefile                            # Terminalden hızlı derleme için çoklu-OS Makefile
├── raylib.local.env.example            # Özel kurulum yolları için örnek yapılandırma şablonu
├── .gitignore                          # Derleme çıktıları, exclude/ ve yerel ortam dosyalarını gizler
├── .vscode/                            # Öğrencilerle paylaşılan VS Code ayarları
│   ├── c_cpp_properties.json           # IntelliSense başlık ve derleyici yolları
│   ├── tasks.json                      # Derleme, çalıştırma ve ortam kontrol görevleri
│   ├── launch.json                     # F5 hata ayıklama (gdb / lldb) ayarları
│   ├── settings.json                   # Editör dosya gizleme ayarları
│   └── extensions.json                 # Önerilen VS Code eklentisi (C/C++)
├── scripts/
│   ├── build.sh                        # Linux, Intel macOS, Apple Silicon macOS ve Web derleme betiği
│   ├── build.ps1                       # Windows otomatik derleyici/raylib tespit ve derleme betiği
│   └── discover-games.sh               # Repodaki tüm oyunları otomatik bulan keşif betiği
├── tests/
│   └── verify_matrix.sh                # Çoklu OS / kurulum esnekliğini doğrulayan test matrisi
├── .github/workflows/
│   ├── ci-and-release.yml              # Linux/macOS/Windows/Web CI + GitHub Release paketleme
│   └── deploy-pages.yml                # Tüm dallardaki tüm oyunları GitHub Pages'e yayınlama
├── BounceBounce/                       # Örnek görsel varlıkları içeren oyun klasörü
│   └── img/
└── exclude/                            # Git ve otomatik derlemeler tarafından yoksayılan yerel klasör
```

---

## Desteklenen Kurulumlar ve İşletim Sistemleri

| İşletim Sistemi | Otomatik Algılanan Kurulumlar | Derleyici | Hata Ayıklayıcı |
|---|---|---|---|
| **Windows** | Resmi `raylib` kurulumu (`C:\raylib\w64devkit`), bağımsız `w64devkit` (`C:\`, `D:\`, `C:\tools\`, `%USERPROFILE%`), **Dev-C++** (`Program Files (x86)`, `Program Files`, `C:\Dev-Cpp`, `MinGW64` ve `TDM-GCC-64`), **MSYS2** (`ucrt64`, `mingw64`, `mingw32`), `PATH` üzerindeki `gcc.exe` | `gcc.exe` | `gdb.exe` (otomatik `.raylib-env\bin` bağlantısı) |
| **macOS Apple Silicon (M1/M2/M3/M4 - `arm64`)** | `/opt/homebrew/opt/raylib`, `/opt/homebrew`, `brew --prefix raylib`, `pkg-config`, `~/raylib` | `clang` / `gcc` | `lldb` |
| **macOS Intel (`x86_64`)** | `/usr/local/opt/raylib`, `/usr/local`, `brew --prefix raylib`, `pkg-config`, `~/raylib` | `clang` / `gcc` | `lldb` |
| **Linux (Ubuntu/Debian/Fedora/Arch)** | `pkg-config raylib`, `/usr/local`, `/usr`, `~/.local`, `~/raylib`, `/opt/raylib` | `gcc` / `clang` | `gdb` |
| **Web (Emscripten)** | `EMSDK_PATH` veya `PATH` üzerindeki `emcc` + WebAssembly `libraylib.a` | `emcc` | Tarayıcı Geliştirici Araçları |

> **Not:** Tüm ikili çıktı dosyaları otomatik olarak kaynak dosyanın yanındaki **`build/`** klasörüne (örneğin `build/main` veya `build/main.exe`) yazılır. `build/` klasörü `.gitignore` içindedir; bu sayede `git status` çıktınız her zaman temiz kalır.

---

## Kurulum Rehberi (Windows / macOS / Linux)

### 1. Windows Kurulum Seçenekleri

Öğrenciler aşağıdaki üç yöntemden **herhangi birini** kullanabilir; Windows `PATH` ortam değişkenini elle düzenlemeleri **gerekmez**:

- **Seçenek A — Resmi raylib Kurulumu (Önerilen):**
  1. [raylib Releases](https://github.com/raysan5/raylib/releases) sayfasından Windows kurulum dosyasını indirip varsayılan `C:\raylib` klasörüne kurun.
  2. `scripts/build.ps1`, `C:\raylib\w64devkit\bin\gcc.exe` ve `C:\raylib\raylib\src` konumlarını otomatik algılar.
- **Seçenek B — Dev-C++ + raylib:**
  1. Dev-C++ (`C:\Program Files (x86)\Dev-Cpp\...` veya `C:\Dev-Cpp\...`) kuruluysa `MinGW64\bin\gcc.exe` veya `TDM-GCC-64\bin\gcc.exe` otomatik bulunur.
  2. `raylib.h` ve `libraylib.a` dosyalarını ister Dev-C++'ın `MinGW64\include` ve `MinGW64\lib` (veya `x86_64-w64-mingw32`) klasörlerine koyun, ister `C:\raylib` altında tutun; her iki düzen de otomatik algılanır.
- **Seçenek C — Bağımsız `w64devkit` veya MSYS2:**
  1. `C:\w64devkit`, `D:\w64devkit`, `C:\tools\w64devkit` veya `%USERPROFILE%\w64devkit` klasörüne çıkartılan `w64devkit` kurulumları doğrudan tanınır.
  2. MSYS2 kullanıyorsanız `pacman -S mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-raylib` komutunu çalıştırmanız yeterlidir; `C:\msys64\ucrt64\bin` otomatik bulunur.

### 2. macOS Kurulumu (Intel ve M1/M2/M3/M4)

1. Xcode Command Line Tools kurulu değilse terminalde çalıştırın:
   ```bash
   xcode-select --install
   ```
2. Homebrew ile `raylib` kurun:
   ```bash
   brew install raylib
   ```
   - **Apple Silicon (M1/M2/M3/M4)** cihazlarda Homebrew `/opt/homebrew` altına kurulur; betikler `uname -m == arm64` gördüğünde önce `/opt/homebrew` yolunu kontrol eder.
   - **Intel Mac** cihazlarda Homebrew `/usr/local` altına kurulur; betikler `uname -m == x86_64` gördüğünde önce `/usr/local` yolunu kontrol eder.
   - Hem Intel hem Apple Silicon Homebrew aynı makinede yan yana bulunsa bile mimariye uygun olan seçilir.

### 3. Linux Kurulumu

- **Ubuntu / Debian:**
  ```bash
  sudo apt update
  sudo apt install build-essential gdb pkg-config libraylib-dev
  ```
  *(Dağıtım deponuzda `libraylib-dev` yoksa `raylib` kaynağını `/usr/local` altına kurabilirsiniz: `libgl1-mesa-dev libx11-dev libxcursor-dev libxrandr-dev libxinerama-dev libxi-dev` bağımlılıklarıyla `cmake` + `sudo make install`.)*
- **Arch Linux:**
  ```bash
  sudo pacman -S base-devel gdb pkgconf raylib
  ```
- **Fedora:**
  ```bash
  sudo dnf install gcc gdb pkgconf-pkg-config raylib-devel
  ```

### 4. Tamamen Özel Bir Klasöre Kurulum Yaptıysanız (`raylib.local.env`)

Eğer `gcc` veya `raylib` yukarıdaki standart yolların hiçbirinde değilse:
1. [`raylib.local.env.example`](raylib.local.env.example) dosyasını kopyalayıp adını **`raylib.local.env`** yapın.
2. İlgili satırları kendi bilgisayarınızdaki yollara göre açın:
   ```ini
   COMPILER_PATH=D:/ozel_araclar/w64devkit/bin
   RAYLIB_PATH=D:/kutuphaneler/raylib
   ```
3. `raylib.local.env` dosyası `.gitignore` içinde olduğu için arkadaşlarınıza veya GitHub'a gitmez; her öğrenci kendi bilgisayarına özel yolu tutabilir.

---

## VS Code ile Kullanım

Projeyi VS Code ile açtığınızda önerilen **C/C++ (`ms-vscode.cpptools`)** eklentisini yükleyin.

1. **Ortamı Kontrol Etme (İlk Kurulumda Önerilir):**
   - Menüden **`Terminal > Run Task... > check environment`** seçin.
   - Betik sisteminizdeki derleyiciyi, `raylib` konumunu ve hata ayıklayıcıyı ekrana yazar ve IntelliSense için `compile_commands.json` dosyasını günceller.
2. **Açık `.c` Dosyasını Derleme (`Ctrl+Shift+B` / Mac'te `Cmd+Shift+B`):**
   - Varsayılan görev (`build debug`), editörde açık olan `.c` dosyasını `<dosya_klasörü>/build/<dosya_adı>` içine derler.
   - Debug modunda Windows'ta konsol penceresi açık kalır (`printf` ve `TraceLog` mesajları görünsün diye). Release modunda (`build release`) konsol penceresi gizlenir ve optimizasyon açılır.
3. **Hata Ayıklama ile Çalıştırma (`F5`):**
   - `Debug` yapılandırması önce `build debug` görevini çalıştırır, ardından `cwd` değerini açık dosyanın klasörü olarak ayarlayıp oyunu başlatır (böylece alt klasörlerdeki `img/...` yolları her zaman doğru çalışır).
   - `gdb` / `lldb` kurulu olmayan ortamlarda **`Terminal > Run Task... > run`** görevi ile doğrudan derleyip çalıştırabilirsiniz.
4. **Birden Fazla `.c` Dosyası İçeren Klasörü Derleme:**
   - Oyununuz `main.c`, `oyuncu.c`, `fizik.c` gibi birden fazla dosyadan oluşuyorsa **`Terminal > Run Task... > build folder (debug)`** görevini kullanın.

---

## Terminal ve Makefile ile Kullanım

Terminal üzerinden doğrudan betikleri veya `Makefile` hedeflerini kullanabilirsiniz:

### Linux / macOS
```bash
./scripts/build.sh --check                           # Ortamı ve yolları kontrol et
./scripts/build.sh --source main.c --mode debug --run # Derle ve çalıştır
./scripts/build.sh --all-dir Oyunum --mode release   # Klasördeki tüm .c dosyalarını derle
```

### Windows (PowerShell)
```powershell
.\scripts\build.ps1 -Check
.\scripts\build.ps1 -Source main.c -Mode debug -Run
.\scripts\build.ps1 -AllDir Oyunum -Mode release
```

### Makefile (Tüm İşletim Sistemleri)
```bash
make check                                   # Algılanan ayarları gör
make                                         # main.c -> build/main(.exe) (Release)
make debug                                   # Debug derlemesi
make run                                     # Derle ve çalıştır
make SRC=Oyunum/ana.c PROJECT_NAME=oyunum    # Özel dosya/isim derle
make clean                                   # build/ ve .o dosyalarını temizle
```

---

## Yeni Oyun Ekleme, Çoklu Oyun ve Çoklu Dal (Branch) Yapısı

Otomatik keşif betiği (`scripts/discover-games.sh`) hem **tek dosyalı** hem **çok dosyalı** birden fazla oyunu aynı repoda destekler:

1. **Kök klasörde birden fazla oyun dosyası:**
   - `main.c`, `yilan.c`, `pong.c` gibi `main()` fonksiyonu içeren her `.c` dosyası ayrı bir oyun olarak algılanır.
2. **Her oyun için ayrı klasör (Önerilen):**
   - Örnek: `UzayOyunu/main.c`, `UzayOyunu/fizik.c`, `UzayOyunu/img/gemi.png`
   - Klasörde yalnızca tek bir dosya `main()` içeriyorsa, o klasördeki tüm `.c` dosyaları **tek bir oyun** olarak birlikte derlenir.
   - Aynı alt klasörün içinde birden fazla `main()` içeren dosya varsa, her biri ayrı bir oyun olarak derlenir.
3. **Oyun Varlıkları (`img/`, `assets/`, `resources/`):**
   - Oyununuzun klasöründe `img/`, `assets/` veya `resources/` klasörü varsa:
     - Masaüstü paketlerinde çalıştırılabilir dosyanın yanına otomatik kopyalanır.
     - WebAssembly (Emscripten) derlemelerinde `--preload-file` ile otomatik olarak `.data` paketine gömülür.
     - Kodunuzda `"img/karakter.png"` gibi **göreceli yollar** kullanmanız yeterlidir.
4. **`exclude/` Klasörü:**
   - Deneme kodları veya yayınlanmasını istemediğiniz kişisel dosyalar `exclude/` klasörüne konur. Bu klasör hem `.gitignore` hem de otomatik keşif/CI süreçleri tarafından dışlanır.

> **Önemli WebAssembly Kuralı:** Oyunlarınızın tarayıcıda da sorunsuz çalışması için `main.c` içindeki `#if defined(PLATFORM_WEB)` + `emscripten_set_main_loop(...)` yapısını koruyun. Aksi hâlde tarayıcıdaki sonsuz `while (!WindowShouldClose())` döngüsü sekmeyi dondurur.

---

## WebAssembly (GitHub Pages) ve GitHub Releases

### 1. Birden Fazla Daldan (Branch) Eşzamanlı GitHub Pages Yayını

`.github/workflows/deploy-pages.yml` iş akışı sayesinde:
- Örn. `oyun-1` ve `oyun-2` dallarınız (veya `main` + öğrenci dallarınız) varsa, her dala yapılan `push` işleminde yalnızca o daldaki oyunlar WebAssembly'ye derlenir ve `gh-pages` dalındaki `games/<dal-adı>/<oyun-adı>/` klasörüne yüklenir.
- **Diğer dalların oyunları silinmez!** Kök dizindeki `index.html` dosyası tüm dalları ve altındaki tüm oyunları listeleyen bir **WebAssembly Oyun Portalı** olarak otomatik güncellenir.
- **GitHub'da Etkinleştirme:**
  1. GitHub deponuzda **Settings > Pages** bölümüne gidin.
  2. **Source** olarak **Deploy from a branch** seçin, dalı **`gh-pages`** ve klasörü **`/ (root)`** olarak ayarlayın.
  3. İlk push sonrasında `https://<kullanıcı-adınız>.github.io/<repo-adınız>/` adresinden tüm dallardaki oyunları tarayıcıda oynayabilirsiniz.

### 2. GitHub Releases ile Derlenmiş Dosyaları Yayınlama

`.github/workflows/ci-and-release.yml` iş akışı her `push` işleminde Linux, macOS (`arm64`), Windows (`x64`) ve WebAssembly derlemelerini test eder.
- Derlenmiş çalıştırılabilir dosyaları **Releases** sekmesinde yayınlamak için bir sürüm etiketi gönderin:
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
- veya GitHub **Actions > CI ve Sürüm Yayını > Run workflow** menüsünden `release_tag` alanına `v1.0.0` yazarak elle tetikleyin.
- İş akışı tamamlandığında Linux (`.tar.gz`), macOS (`.tar.gz`), Windows (`.exe` içeren `.zip`) ve WebAssembly (`.zip`) paketleri otomatik olarak Release sayfasına eklenir.

---

## Esnekliği Doğrulama ve Test Etme

### Otomatik Simülasyon ve Doğrulama Matrisi (Linux / macOS)
Aşağıdaki komut, gerçek yerel ortamı ve sahte dizin ağaçları üzerinden **Linux (`pkg-config` + `/usr/local`), macOS Intel (`x86_64`), macOS Apple Silicon (`arm64`), `raylib.local.env` önceliği, çoklu oyun keşfi, VS Code JSON, Windows yol tablosu ve YAML dosyalarını** tek seferde test eder:

```bash
./tests/verify_matrix.sh
```

### Gerçek Cihaz Kontrol Listesi (Öğretmen / Öğrenci Testi)
1. **Windows (Dev-C++ / raylib kurulumu / bağımsız w64devkit):**
   - VS Code'u açın (`gcc` Windows `PATH` içinde olmasa bile) → **`Terminal > Run Task... > check environment`** çalıştırın → kurulu `gcc.exe` ve `raylib` yolunun göründüğünü doğrulayın.
   - `main.c` açıkken **`Ctrl+Shift+B`** ile derleyin ve **`F5`** ile hata ayıklamayı başlatın.
2. **macOS Intel ve M1/M2+:**
   - **`Terminal > Run Task... > check environment`** çalıştırın → Intel'de `/usr/local/opt/raylib`, M1/M2+'da `/opt/homebrew/opt/raylib` yolunun seçildiğini doğrulayın → **`Cmd+Shift+B`** ve **`F5`** ile çalıştırın.
3. **GitHub Actions Matrisi:**
   - Repoyu GitHub'a gönderdikten sonra **Actions** sekmesinde `ubuntu-latest`, `macos-latest`, `windows-latest` ve `Emscripten` işlerinin yeşil onay aldığını kontrol edin.

---

## Sık Karşılaşılan Sorunlar ve Çözümleri

- **VS Code'da `#include <raylib.h>` altında kırmızı dalgalı çizgi görünüyor:**
  `Terminal > Run Task... > check environment` görevini bir kez çalıştırın. Bu işlem makinenize özel `compile_commands.json` dosyasını üretir ve C/C++ eklentisinin doğru başlık klasörüne bağlanmasını sağlar.
- **Ekrandaki yazılarda Türkçe harfler (`ç, ğ, ı, İ, ö, ş, ü`) `?` olarak çıkıyor:**
  raylib'in varsayılan gömülü fontu yalnızca ASCII karakterleri (32–126) içerir. Ekranda tam Türkçe karakterler göstermek için projenize bir `.ttf` font dosyası ekleyip `LoadFontEx(...)` ve `DrawTextEx(...)` kullanabilirsiniz.
- **Windows'ta `F5` basınca `gdb.exe` bulunamadı hatası alıyorum:**
  Projeniz FAT32/exFAT biçimli bir USB bellek üzerindeyse `.raylib-env\bin` bağlantısı oluşturulamayabilir. Projeyi NTFS bir diske (örn. `C:\` veya `D:\`) taşıyın veya `gdb` olmadan doğrudan **`Terminal > Run Task... > run`** görevini kullanın.
- **`check environment` yanlış `raylib` sürümünü buluyor:**
  `raylib.local.env.example` dosyasını `raylib.local.env` olarak kopyalayıp istediğiniz `RAYLIB_PATH` ve `COMPILER_PATH` değerlerini açıkça tanımlayın; yerel ayar dosyası her zaman otomatik aramadan önceliklidir.
