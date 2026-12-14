#**************************************************************************************************
#
#   raylib_games - Çoklu İşletim Sistemi ve Çoklu Kurulum Destekli Makefile
#
#   Desteklenen ortamlar:
#     - Linux (pkg-config, /usr/local, /usr veya özel RAYLIB_PATH)
#     - macOS Intel x86_64 (/usr/local, /usr/local/opt/raylib)
#     - macOS Apple Silicon M1/M2/M3/M4 arm64 (/opt/homebrew, /opt/homebrew/opt/raylib)
#     - Windows (raylib/w64devkit, bağımsız w64devkit, Dev-C++ MinGW64/TDM-GCC, MSYS2)
#     - WebAssembly / Emscripten (PLATFORM=PLATFORM_WEB)
#
#   Örnek kullanımlar:
#     make                          # main.c dosyasını Release modunda build/ içine derler
#     make debug                    # Debug modunda derler
#     make run                      # Derler ve çalıştırır
#     make check                    # Algılanan derleyici ve raylib yollarını gösterir
#     make SRC=oyun.c PROJECT_NAME=oyun
#     make clean                    # Yalnızca build/ ve .o dosyalarını güvenle temizler
#
#**************************************************************************************************

.PHONY: all debug release web run check clean

# İsteğe bağlı yerel ortam dosyasını (raylib.local.env) varsa yükle
-include raylib.local.env

PROJECT_NAME ?= main
BUILD_MODE   ?= RELEASE
PLATFORM     ?= PLATFORM_DESKTOP
BUILD_DIR    ?= build
SRC          ?= main.c
EXT          ?=
USE_WAYLAND_DISPLAY ?= FALSE

# İşletim sistemi ve mimari tespiti
ifeq ($(OS),Windows_NT)
    PLATFORM_OS := WINDOWS
    SHELL       := cmd.exe
    EXT         := .exe
else
    UNAME_OS   := $(shell uname -s)
    UNAME_ARCH := $(shell uname -m)
    ifeq ($(UNAME_OS),Linux)
        PLATFORM_OS := LINUX
    else ifeq ($(UNAME_OS),Darwin)
        PLATFORM_OS := OSX
    else
        PLATFORM_OS := BSD
    endif
endif

# Çıktı yolu
OUTPUT_BIN := $(BUILD_DIR)/$(PROJECT_NAME)$(EXT)

# ------------------------------------------------------------------------------
# Derleyici ve Raylib Yollarının Otomatik Tespiti
# ------------------------------------------------------------------------------
ifeq ($(PLATFORM),PLATFORM_WEB)
    CC           ?= emcc
    EXT          := .html
    OUTPUT_BIN   := $(BUILD_DIR)/$(PROJECT_NAME)$(EXT)
    EMSDK_PATH   ?= C:/raylib/emsdk
    RAYLIB_PATH  ?= $(CURDIR)/.raylib-web
    INCLUDE_PATHS := -I. -I$(RAYLIB_PATH)/include -I$(RAYLIB_PATH)/src
    LDFLAGS       :=
    LDLIBS        := $(firstword $(wildcard $(RAYLIB_WEB_LIB) $(RAYLIB_PATH)/lib/libraylib.a $(RAYLIB_PATH)/src/libraylib.a))
    CFLAGS        += -Os -Wall -std=c99 -Wno-missing-braces -sUSE_GLFW=3 -sTOTAL_MEMORY=67108864 -sALLOW_MEMORY_GROWTH=1
else ifeq ($(PLATFORM_OS),WINDOWS)
    # Windows üzerinde olası derleyici klasörlerini tara
    COMPILER_CANDIDATES := \
        $(COMPILER_PATH) \
        C:/raylib/w64devkit/bin \
        C:/raylib/mingw/bin \
        C:/w64devkit/bin \
        D:/w64devkit/bin \
        "C:/Program Files (x86)/Dev-Cpp/MinGW64/bin" \
        "C:/Program Files (x86)/Dev-Cpp/TDM-GCC-64/bin" \
        "C:/Program Files/Dev-Cpp/MinGW64/bin" \
        C:/Dev-Cpp/MinGW64/bin \
        C:/Dev-Cpp/TDM-GCC-64/bin \
        C:/msys64/ucrt64/bin \
        C:/msys64/mingw64/bin

    DETECTED_GCC_BIN := $(firstword $(foreach d,$(COMPILER_CANDIDATES),$(if $(wildcard $(d)/gcc.exe),$(d))))
    ifneq ($(DETECTED_GCC_BIN),)
        export PATH := $(DETECTED_GCC_BIN);$(PATH)
        CC ?= $(DETECTED_GCC_BIN)/gcc.exe
    else
        CC ?= gcc
    endif

    # Windows üzerinde olası raylib konumlarını tara
    RAYLIB_CANDIDATES := \
        $(RAYLIB_PATH) \
        $(dir $(patsubst %/,%,$(DETECTED_GCC_BIN))).. \
        C:/raylib/raylib \
        C:/raylib \
        D:/raylib/raylib \
        $(CURDIR)/raylib

    DETECTED_RAYLIB_INC := $(firstword \
        $(RAYLIB_INCLUDE) \
        $(foreach r,$(RAYLIB_CANDIDATES),$(if $(wildcard $(r)/include/raylib.h),$(r)/include)) \
        $(foreach r,$(RAYLIB_CANDIDATES),$(if $(wildcard $(r)/src/raylib.h),$(r)/src)))

    DETECTED_RAYLIB_LIB := $(firstword \
        $(RAYLIB_LIB) \
        $(foreach r,$(RAYLIB_CANDIDATES),$(if $(wildcard $(r)/lib/libraylib.a),$(r)/lib)) \
        $(foreach r,$(RAYLIB_CANDIDATES),$(if $(wildcard $(r)/lib/libraylib.dll.a),$(r)/lib)) \
        $(foreach r,$(RAYLIB_CANDIDATES),$(if $(wildcard $(r)/src/libraylib.a),$(r)/src)))

    RAYLIB_RC_DATA := $(firstword $(foreach r,$(RAYLIB_CANDIDATES),$(wildcard $(r)/src/raylib.rc.data)))

    INCLUDE_PATHS := -I. $(if $(DETECTED_RAYLIB_INC),-I$(DETECTED_RAYLIB_INC))
    LDFLAGS       := -L. $(if $(DETECTED_RAYLIB_LIB),-L$(DETECTED_RAYLIB_LIB))
    LDLIBS        := -lraylib -lopengl32 -lgdi32 -lwinmm
    CFLAGS        += -Wall -std=c99 -Wno-missing-braces
    ifeq ($(BUILD_MODE),DEBUG)
        CFLAGS += -g -O0
    else
        CFLAGS += -s -O1 -Wl,--subsystem,windows
    endif
    ifneq ($(RAYLIB_RC_DATA),)
        CFLAGS += $(RAYLIB_RC_DATA)
    endif
else ifeq ($(PLATFORM_OS),OSX)
    CC ?= clang
    # Apple Silicon (arm64) -> /opt/homebrew öncelikli; Intel (x86_64) -> /usr/local öncelikli
    ifeq ($(UNAME_ARCH),arm64)
        OSX_CANDIDATES := $(RAYLIB_PATH) /opt/homebrew/opt/raylib /opt/homebrew /usr/local/opt/raylib /usr/local /opt/local $(HOME)/raylib $(CURDIR)/raylib
    else
        OSX_CANDIDATES := $(RAYLIB_PATH) /usr/local/opt/raylib /usr/local /opt/homebrew/opt/raylib /opt/homebrew /opt/local $(HOME)/raylib $(CURDIR)/raylib
    endif

    PKG_CFG_EXISTS := $(shell PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:/usr/local/lib/pkgconfig:$(PKG_CONFIG_PATH)" pkg-config --exists raylib 2>/dev/null && echo yes)
    ifeq ($(PKG_CFG_EXISTS),yes)
        INCLUDE_PATHS := -I. $(shell PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:/usr/local/lib/pkgconfig:$(PKG_CONFIG_PATH)" pkg-config --cflags raylib)
        LDFLAGS       := -L. $(shell PKG_CONFIG_PATH="/opt/homebrew/lib/pkgconfig:/usr/local/lib/pkgconfig:$(PKG_CONFIG_PATH)" pkg-config --libs-only-L raylib)
    else
        DETECTED_RAYLIB_INC := $(firstword $(RAYLIB_INCLUDE) $(foreach r,$(OSX_CANDIDATES),$(if $(wildcard $(r)/include/raylib.h),$(r)/include)) $(foreach r,$(OSX_CANDIDATES),$(if $(wildcard $(r)/src/raylib.h),$(r)/src)))
        DETECTED_RAYLIB_LIB := $(firstword $(RAYLIB_LIB) $(foreach r,$(OSX_CANDIDATES),$(if $(wildcard $(r)/lib/libraylib.a $(r)/lib/libraylib.dylib),$(r)/lib)) $(foreach r,$(OSX_CANDIDATES),$(if $(wildcard $(r)/src/libraylib.a $(r)/src/libraylib.dylib),$(r)/src)))
        INCLUDE_PATHS := -I. $(if $(DETECTED_RAYLIB_INC),-I$(DETECTED_RAYLIB_INC))
        LDFLAGS       := -L. $(if $(DETECTED_RAYLIB_LIB),-L$(DETECTED_RAYLIB_LIB))
    endif

    LDLIBS := -lraylib -framework CoreVideo -framework IOKit -framework Cocoa -framework GLUT -framework OpenGL
    CFLAGS += -Wall -std=c99 -D_DEFAULT_SOURCE -Wno-missing-braces
    ifeq ($(BUILD_MODE),DEBUG)
        CFLAGS += -g -O0
    else
        CFLAGS += -O2
    endif
else
    # Linux / BSD
    CC ?= gcc
    LINUX_CANDIDATES := $(RAYLIB_PATH) /usr/local /usr $(HOME)/.local $(HOME)/raylib /opt/raylib $(CURDIR)/raylib
    PKG_CFG_EXISTS := $(shell pkg-config --exists raylib 2>/dev/null && echo yes)
    ifeq ($(PKG_CFG_EXISTS),yes)
        INCLUDE_PATHS := -I. $(shell pkg-config --cflags raylib)
        LDFLAGS       := -L. $(shell pkg-config --libs-only-L raylib)
    else
        DETECTED_RAYLIB_INC := $(firstword $(RAYLIB_INCLUDE) $(foreach r,$(LINUX_CANDIDATES),$(if $(wildcard $(r)/include/raylib.h),$(r)/include)) $(foreach r,$(LINUX_CANDIDATES),$(if $(wildcard $(r)/src/raylib.h),$(r)/src)))
        DETECTED_RAYLIB_LIB := $(firstword $(RAYLIB_LIB) $(foreach r,$(LINUX_CANDIDATES),$(if $(wildcard $(r)/lib/libraylib.a $(r)/lib/libraylib.so $(r)/lib64/libraylib.so),$(r)/lib)) $(foreach r,$(LINUX_CANDIDATES),$(if $(wildcard $(r)/src/libraylib.a $(r)/src/libraylib.so),$(r)/src)))
        INCLUDE_PATHS := -I. $(if $(DETECTED_RAYLIB_INC),-I$(DETECTED_RAYLIB_INC))
        LDFLAGS       := -L. $(if $(DETECTED_RAYLIB_LIB),-L$(DETECTED_RAYLIB_LIB))
    endif

    LDLIBS := -lraylib -lGL -lm -lpthread -ldl -lrt -lX11
    ifeq ($(USE_WAYLAND_DISPLAY),TRUE)
        LDLIBS += -lwayland-client -lwayland-cursor -lwayland-egl -lxkbcommon
    endif
    CFLAGS += -Wall -std=c99 -D_DEFAULT_SOURCE -Wno-missing-braces
    ifeq ($(BUILD_MODE),DEBUG)
        CFLAGS += -g -O0
    else
        CFLAGS += -s -O1
    endif
endif

# ------------------------------------------------------------------------------
# Hedefler
# ------------------------------------------------------------------------------
all: $(OUTPUT_BIN)

debug:
	@$(MAKE) all BUILD_MODE=DEBUG

release:
	@$(MAKE) all BUILD_MODE=RELEASE

web:
	@$(MAKE) all PLATFORM=PLATFORM_WEB BUILD_DIR=$(BUILD_DIR)/web

$(OUTPUT_BIN): $(SRC)
ifeq ($(PLATFORM_OS),WINDOWS)
	@if not exist "$(subst /,\,$(dir $(OUTPUT_BIN)))" mkdir "$(subst /,\,$(dir $(OUTPUT_BIN)))"
else
	@mkdir -p "$(dir $(OUTPUT_BIN))"
endif
	$(CC) $(SRC) -o $(OUTPUT_BIN) $(CFLAGS) $(INCLUDE_PATHS) $(LDFLAGS) $(LDLIBS) -D$(PLATFORM)
	@echo [BASARILI] Olusturuldu: $(OUTPUT_BIN)

run: $(OUTPUT_BIN)
	$(OUTPUT_BIN)

check:
	@echo === Makefile Ortam Kontrol Raporu ===
	@echo Isletim Sistemi : $(PLATFORM_OS)
	@echo Derleyici       : $(CC)
	@echo Kaynak Dosya    : $(SRC)
	@echo Hedef Cikti     : $(OUTPUT_BIN)
	@echo Include         : $(INCLUDE_PATHS)
	@echo LDFLAGS         : $(LDFLAGS)
	@echo LDLIBS          : $(LDLIBS)

clean:
ifeq ($(PLATFORM_OS),WINDOWS)
	@if exist "$(BUILD_DIR)" rmdir /s /q "$(BUILD_DIR)"
	@if exist "*.o" del /q *.o
else
	@rm -rf "$(BUILD_DIR)" *.o
endif
	@echo [TEMIZLIK] $(BUILD_DIR) ve .o dosyalari temizlendi.
