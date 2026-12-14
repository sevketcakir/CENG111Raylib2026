/*******************************************************************************************
 *
 *   raylib_games - Başlangıç Oyunu (main.c)
 *
 *   Bu dosya öğrenciler için hem masaüstü (Windows, macOS, Linux) hem de WebAssembly
 *   (PLATFORM_WEB / Emscripten) üzerinde ek değişiklik gerektirmeden derlenebilen
 *   örnek bir başlangıç noktasıdır.
 *
 *   Kontroller:
 *     - Yön tuşları veya W/A/S/D : Oyuncu kutusunu hareket ettir
 *     - SPACE (Boşluk)           : Oyuncu rengini değiştir
 *     - R                        : Topu ve oyuncuyu başlangıç konumuna sıfırla
 *
 *******************************************************************************************/

#include <raylib.h>

#if defined(PLATFORM_WEB)
    #include <emscripten/emscripten.h>
#endif

/* Ekran ve oyun sabitleri */
#define EKRAN_GENISLIGI 800
#define EKRAN_YUKSEKLIGI 450
#define OYUNCU_HIZI 320.0f
#define TOP_YARICAP 18.0f

/* Tüm oyun durumunu tek bir yapıda toplamak WebAssembly döngüsü için idealdir */
typedef struct OyunDurumu {
    Rectangle oyuncu;
    Color oyuncuRenk;
    Vector2 topKonum;
    Vector2 topHiz;
    int sekmeSayisi;
} OyunDurumu;

static OyunDurumu g_oyun;

/* Oyunu başlangıç değerlerine sıfırlar */
static void OyunuSifirla(void) {
    g_oyun.oyuncu = (Rectangle){ 60.0f, (EKRAN_YUKSEKLIGI / 2.0f) - 45.0f, 24.0f, 90.0f };
    g_oyun.oyuncuRenk = SKYBLUE;
    g_oyun.topKonum = (Vector2){ EKRAN_GENISLIGI / 2.0f, EKRAN_YUKSEKLIGI / 2.0f };
    g_oyun.topHiz = (Vector2){ 260.0f, 210.0f };
    g_oyun.sekmeSayisi = 0;
}

/* Her karede çalışan güncelleme ve çizim fonksiyonu */
static void OyunuGuncelleVeCiz(void) {
    float dt = GetFrameTime();
    if (dt > 0.05f) {
        dt = 0.05f;
    }

    /* Oyuncu hareketi (Yön tuşları veya WASD) */
    if (IsKeyDown(KEY_UP) || IsKeyDown(KEY_W)) {
        g_oyun.oyuncu.y -= OYUNCU_HIZI * dt;
    }
    if (IsKeyDown(KEY_DOWN) || IsKeyDown(KEY_S)) {
        g_oyun.oyuncu.y += OYUNCU_HIZI * dt;
    }
    if (IsKeyDown(KEY_LEFT) || IsKeyDown(KEY_A)) {
        g_oyun.oyuncu.x -= OYUNCU_HIZI * dt;
    }
    if (IsKeyDown(KEY_RIGHT) || IsKeyDown(KEY_D)) {
        g_oyun.oyuncu.x += OYUNCU_HIZI * dt;
    }

    /* Oyuncuyu ekran sınırları içinde tut */
    if (g_oyun.oyuncu.x < 0.0f) g_oyun.oyuncu.x = 0.0f;
    if (g_oyun.oyuncu.y < 0.0f) g_oyun.oyuncu.y = 0.0f;
    if (g_oyun.oyuncu.x + g_oyun.oyuncu.width > EKRAN_GENISLIGI) {
        g_oyun.oyuncu.x = EKRAN_GENISLIGI - g_oyun.oyuncu.width;
    }
    if (g_oyun.oyuncu.y + g_oyun.oyuncu.height > EKRAN_YUKSEKLIGI) {
        g_oyun.oyuncu.y = EKRAN_YUKSEKLIGI - g_oyun.oyuncu.height;
    }

    /* SPACE ile renk değiştir, R ile sıfırla */
    if (IsKeyPressed(KEY_SPACE)) {
        g_oyun.oyuncuRenk = (g_oyun.oyuncuRenk.r == SKYBLUE.r) ? GOLD : SKYBLUE;
    }
    if (IsKeyPressed(KEY_R)) {
        OyunuSifirla();
    }

    /* Top hareketi ve duvarlardan sekme */
    g_oyun.topKonum.x += g_oyun.topHiz.x * dt;
    g_oyun.topKonum.y += g_oyun.topHiz.y * dt;

    if ((g_oyun.topKonum.x - TOP_YARICAP <= 0.0f) ||
        (g_oyun.topKonum.x + TOP_YARICAP >= EKRAN_GENISLIGI)) {
        g_oyun.topHiz.x *= -1.0f;
        if (g_oyun.topKonum.x < TOP_YARICAP) g_oyun.topKonum.x = TOP_YARICAP;
        if (g_oyun.topKonum.x > EKRAN_GENISLIGI - TOP_YARICAP) g_oyun.topKonum.x = EKRAN_GENISLIGI - TOP_YARICAP;
        g_oyun.sekmeSayisi++;
    }
    if ((g_oyun.topKonum.y - TOP_YARICAP <= 0.0f) ||
        (g_oyun.topKonum.y + TOP_YARICAP >= EKRAN_YUKSEKLIGI)) {
        g_oyun.topHiz.y *= -1.0f;
        if (g_oyun.topKonum.y < TOP_YARICAP) g_oyun.topKonum.y = TOP_YARICAP;
        if (g_oyun.topKonum.y > EKRAN_YUKSEKLIGI - TOP_YARICAP) g_oyun.topKonum.y = EKRAN_YUKSEKLIGI - TOP_YARICAP;
        g_oyun.sekmeSayisi++;
    }

    /* Oyuncu dikdörtgeni ile top çarpışma kontrolü */
    if (CheckCollisionCircleRec(g_oyun.topKonum, TOP_YARICAP, g_oyun.oyuncu)) {
        g_oyun.topHiz.x *= -1.0f;
        /* Topun kutu içinde sıkışmasını önlemek için dışarı it */
        if (g_oyun.topHiz.x > 0.0f) {
            g_oyun.topKonum.x = g_oyun.oyuncu.x + g_oyun.oyuncu.width + TOP_YARICAP + 1.0f;
        } else {
            g_oyun.topKonum.x = g_oyun.oyuncu.x - TOP_YARICAP - 1.0f;
        }
        g_oyun.sekmeSayisi++;
    }

    /* Çizim aşaması */
    BeginDrawing();
        ClearBackground((Color){ 24, 30, 42, 255 });

        DrawRectangleRec(g_oyun.oyuncu, g_oyun.oyuncuRenk);
        DrawCircleV(g_oyun.topKonum, TOP_YARICAP, ORANGE);

        /*
         * NOT: raylib'in varsayilan bitmap fontu yalnizca ASCII karakterleri (32-126)
         * destekler. Ekranda "c, g, i, o, s, u" disindaki Turkce harfleri (ç, ğ, ı, İ, ö, ş, ü)
         * gostermek isterseniz LoadFontEx() ile ozel bir .ttf fontu yukleyip DrawTextEx()
         * kullanabilirsiniz.
         */
        DrawText("raylib Baslangic Oyunu", 20, 18, 22, RAYWHITE);
        DrawText("Hareket: Oklar / WASD | Renk: SPACE | Sifirla: R", 20, 48, 18, LIGHTGRAY);
        DrawText(TextFormat("Sekme Sayisi: %d", g_oyun.sekmeSayisi), 20, EKRAN_YUKSEKLIGI - 36, 20, GREEN);
        DrawFPS(EKRAN_GENISLIGI - 95, 18);
    EndDrawing();
}

int main(void) {
    InitWindow(EKRAN_GENISLIGI, EKRAN_YUKSEKLIGI, "raylib_games - Baslangic");
    OyunuSifirla();

#if defined(PLATFORM_WEB)
    /* Tarayıcı ortamında sonsuz while döngüsü sekmeyi dondurur; kontrolü Emscripten'e bırak */
    emscripten_set_main_loop(OyunuGuncelleVeCiz, 0, 1);
#else
    SetTargetFPS(60);
    while (!WindowShouldClose()) {
        OyunuGuncelleVeCiz();
    }
#endif

    CloseWindow();
    return 0;
}
