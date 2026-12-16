#include<raylib.h>
#include<stdio.h>
#include<math.h>

#if defined(PLATFORM_WEB)
    #include <emscripten/emscripten.h>
#endif

#define EKRAN_GENISLIGI 800
#define EKRAN_YUKSEKLIGI 600
#define ZEMIN_Y (EKRAN_YUKSEKLIGI - 60)
#define YERCEKIMI 850.0f
#define VURUS_ARALIGI 45.0f
#define HIZ_CARPANI 1000.0f
#define HAVA_SURTUNMESI 0.05f
#define ZIPLAMA_CARPANI 0.65f
#define CARPMA_SURTUNMESI 0.85f
#define KAYMA_SURTUNMESI 350.0f
#define MIN_ZIPLAMA_HIZI 120.0f

typedef enum {
    OD_BASLANGIC,
    OD_DUSUS,
    OD_UCUS,
    OD_SON
} OyunDurumu;

typedef enum {
    DOKU_AYI_BEKLE = 0, DOKU_AYI_HAZIR, DOKU_AYI_VUR,
    DOKU_PENGUEN_DURUS, DOKU_PENGUEN_DUSUS, DOKU_PENGUEN_UCUS,
    //DOKU_ZEMIN, DOKU_PLATFORM_1, DOKU_PLATFORM_2,
    // Opsiyonel A eklendiğinde açılır:
    //DOKU_DENIZ_ASLANI_1, DOKU_DENIZ_ASLANI_2, DOKU_FOK_1, DOKU_FOK_2,
    // Opsiyonel D eklendiğinde açılır:
    //DOKU_BULUT_1, DOKU_BULUT_2, DOKU_BULUT_3, DOKU_MARTI_1, DOKU_MARTI_2,
    DOKU_SAYISI
} DokuId;

const char *dokuYollari[DOKU_SAYISI] = {
    "img/polar1.png",
    "img/polar2.png",
    "img/polar3.png",
    "img/penguinstanding.png",
    "img/penguinjumping.png",
    "img/penguinflying2.png"
};

typedef struct
{
    Rectangle konum;
    int kareIndeks;
} Oyuncu;

typedef struct
{
    Vector2 konum;
    Vector2 hiz;
    float yaricap;
    float aci;
} Penguen;

typedef struct 
{
    float d;
    float aci;
    float siddet;
} Vurus;

typedef struct {
    Oyuncu oyuncu;
    Penguen penguen;
    OyunDurumu durum;
    bool vurusHakkiVar;
    Vector2 sopaKonumu;
    float yerCekimi;
    Vurus vurus;
    float sopaGucu;
    Camera2D kamera;
    float enUzunMesafe;
    Texture2D dokular[DOKU_SAYISI];
} Oyun;

void OyunuBaslat(Oyun *oyun) {
    oyun->durum = OD_BASLANGIC;
    oyun->oyuncu.konum = (Rectangle) { 50, ZEMIN_Y - 100, 100, 100 };
    oyun->sopaKonumu = (Vector2) { 150, ZEMIN_Y - 85 };
    oyun->penguen.konum = (Vector2) { 150, 250 };
    oyun->penguen.yaricap = 40.0f;
    oyun->penguen.hiz = (Vector2) {0,0};
    oyun->yerCekimi = YERCEKIMI;
    oyun->sopaGucu = 2.0f;
    oyun->vurusHakkiVar = true;
}

void PenguenGuncelle(Oyun *oyun) {
    float dt = GetFrameTime();
    oyun->penguen.hiz.y += oyun->yerCekimi * dt;
    oyun->penguen.konum.x += oyun->penguen.hiz.x * dt;
    oyun->penguen.konum.y += oyun->penguen.hiz.y * dt;
    if(oyun->durum == OD_DUSUS) {
        if(oyun->penguen.konum.y >= ZEMIN_Y - oyun->penguen.yaricap) {
            oyun->durum = OD_SON;
            oyun->penguen.hiz = (Vector2) {0,0};
            oyun->penguen.konum.y = ZEMIN_Y - oyun->penguen.yaricap;
        }
    }
}

void VurmaKontrolu(Oyun *oyun) {
    if(oyun->vurusHakkiVar && IsKeyPressed(KEY_SPACE)) {
        oyun->vurusHakkiVar = false;
        float d = (oyun->sopaKonumu.y - oyun->penguen.konum.y) / VURUS_ARALIGI;
        if(fabsf(d) <= 1.0f) { // Vuruş başarılı
            float theta = (45.0f + d * 30.0f) * DEG2RAD;
            float V = HIZ_CARPANI * oyun->sopaGucu * (1.0f - 0.5f * fabsf(d));
            oyun->penguen.hiz.x = V * cosf(theta);
            oyun->penguen.hiz.y = -V * sinf(theta);
            oyun->durum = OD_UCUS;
            oyun->vurus.aci = theta * RAD2DEG;
            oyun->vurus.d = d;
            oyun->vurus.siddet = V;
        }
    }
}

void OyunGuncelle(Oyun * oyun) {
    if(IsKeyPressed(KEY_R)) {
        OyunuBaslat(oyun);
    }
    switch (oyun->durum)
    {
    case OD_BASLANGIC:
        if(IsKeyPressed(KEY_SPACE)) {
            oyun->durum = OD_DUSUS;
        }
        break;
    case OD_DUSUS:
        PenguenGuncelle(oyun);
        VurmaKontrolu(oyun);
        break;
    case OD_UCUS:
        PenguenGuncelle(oyun);
        break;
    case OD_SON:
        break;
    
    default:
        break;
    }
}

void OyuncuCiz(Oyun *oyun) {
    Texture2D doku = oyun->dokular[DOKU_AYI_BEKLE];
    if(oyun->durum == OD_DUSUS) doku = oyun->dokular[DOKU_AYI_HAZIR];
    else if(oyun->durum == OD_UCUS) doku = oyun->dokular[DOKU_AYI_VUR];
    DrawTextureEx(
        doku,
        (Vector2) {oyun->oyuncu.konum.x, oyun->oyuncu.konum.y},
        0, 100.0f / doku.width,
        WHITE
    );
}

void PenguenCiz(Oyun *oyun) {
    Texture2D doku = oyun->dokular[DOKU_PENGUEN_DURUS];
    if(oyun->durum == OD_DUSUS) doku = oyun->dokular[DOKU_PENGUEN_DUSUS];
    else if(oyun->durum == OD_UCUS) doku = oyun->dokular[DOKU_PENGUEN_UCUS];
    DrawTextureEx(doku,
        oyun->penguen.konum,
        0, oyun->penguen.yaricap * 2.0f / doku.width,
        WHITE );
}

void BilgiCiz(Oyun *oyun) {
    DrawText(TextFormat("Oyun Durumu: %d", oyun->durum),10,10,20,DARKGREEN);
    DrawText(TextFormat(
        "d: %.2f aci: %.2f V: %.2f", 
        oyun->vurus.d, oyun->vurus.aci, oyun->vurus.siddet),
        10, 35, 20, DARKBROWN);
}


void OyunCiz(Oyun *oyun) {
    BeginDrawing();
    ClearBackground(RAYWHITE);
    OyuncuCiz(oyun);
    PenguenCiz(oyun);
    BilgiCiz(oyun);
    EndDrawing();
}

void OyunuGuncelleVeCiz(Oyun * oyun) {
    OyunGuncelle(oyun);
    OyunCiz(oyun);
}

void DokuYukle(Oyun *oyun) {
    for(int i=0; i<DOKU_SAYISI; i++) {
        oyun->dokular[i] = LoadTexture(dokuYollari[i]);
        if(oyun->dokular[i].id == 0){
            printf("Doku yükleme başarısız: %s\n", dokuYollari[i]);
        }
    }
}

void DokuBosalt(Oyun *oyun) {
    for(int i=0; i<DOKU_SAYISI; i++) {
        UnloadTexture(oyun->dokular[i]);
    }    
}

#if defined(PLATFORM_WEB)
static void WebDongu(void *arg) {
    OyunuGuncelleVeCiz((Oyun *)arg);
}
#endif

int main(void) {
    Oyun oyun = { 0 };
    InitWindow(EKRAN_GENISLIGI, EKRAN_YUKSEKLIGI, "Bounce Bounce - Sube 1");
    DokuYukle(&oyun);
    OyunuBaslat(&oyun);

#if defined(PLATFORM_WEB)
    /* Tarayıcı ortamında sonsuz while döngüsü sekmeyi dondurur; kontrolü Emscripten'e bırak */
    emscripten_set_main_loop_arg(WebDongu, &oyun, 0, 1);
#else
    SetTargetFPS(60);
    while (!WindowShouldClose()) {
        OyunuGuncelleVeCiz(&oyun);
    }
#endif
    DokuBosalt(&oyun);
    CloseWindow();
    return 0;
}