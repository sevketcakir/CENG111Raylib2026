/*******************************************************************************************
 *
 *   BounceBounce - Tam Demo (main.c)
 *
 *   BounceBounce/plan.md icindeki cekirdek mekanikler (durum makinesi, sopa vurusu,
 *   sekme/buzda kayma, kamera takibi, kesintisiz zemin, platform, ses/muzik) ile
 *   opsiyonel modullerin (A: Deniz Aslani & Fok havuzu, B: Slam dalisi, C: Dinamik zoom,
 *   D: Paralaks bulut/marti katmani ve ucus izi) tamamini icerir.
 *
 *   Kontroller:
 *     - SPACE        : Basla -> Dusus sirasinda vur -> Havada dalis (Slam)
 *     - ASAGI OK     : Havada dalis (Slam)
 *     - R            : Yeni tura sifirla (rekor korunur)
 *     - M            : Ses ve muzigi ac / kapat
 *
 *******************************************************************************************/

#include <raylib.h>
#include <raymath.h>
#include <math.h>
#include <stdio.h>

#if defined(PLATFORM_WEB)
    #include <emscripten/emscripten.h>
#endif

/* Sahne ve fizik sabitleri (plan.md Bolum 4) */
#define EKRAN_GENISLIGI      800
#define EKRAN_YUKSEKLIGI     600
#define ZEMIN_Y              (EKRAN_YUKSEKLIGI - 60)
#define BASLANGIC_X          150.0f

#define YERCEKIMI            850.0f
#define VURUS_ARALIGI        45.0f
#define HIZ_CARPANI          1000.0f
#define HAVA_SURTUNMESI      0.05f
#define ZIPLAMA_CARPANI      0.65f
#define CARPMA_SURTUNMESI    0.85f
#define KAYMA_SURTUNMESI     350.0f
#define MIN_ZIPLAMA_HIZI     120.0f

/* Opsiyonel A: Sabit havuz (Object Pool) sabitleri */
#define MAX_NESNE            20
#define SEALION_MIN_BOOST_Y  420.0f
#define SEALION_MAX_BOOST_Y  700.0f
#define SEALION_BOOST_X      50.0f
#define SEAL_BOUNCE_Y        260.0f
#define SEAL_SLOW_X          0.55f

/* Opsiyonel B: Havada dalis (Slam) */
#define SLAM_FORCE           600.0f

/* Opsiyonel D: Gokyuzu paralaks ve ucus izi */
#define MAX_GOKYUZU          12
#define MAX_IZ               15

typedef enum {
    BASLANGIC,
    DUSUS,
    UCUS,
    SON
} OyunDurumu;

typedef enum {
    DOKU_AYI_BEKLE = 0,
    DOKU_AYI_HAZIR,
    DOKU_AYI_VUR,
    DOKU_PENGUEN_DURUS,
    DOKU_PENGUEN_DUSUS,
    DOKU_PENGUEN_UCUS,
    DOKU_PENGUEN_UCUS_2,
    DOKU_ZEMIN,
    DOKU_PLATFORM_1,
    DOKU_PLATFORM_2,
    DOKU_DENIZ_ASLANI_1,
    DOKU_DENIZ_ASLANI_2,
    DOKU_FOK_1,
    DOKU_FOK_2,
    DOKU_BULUT_1,
    DOKU_BULUT_2,
    DOKU_BULUT_3,
    DOKU_MARTI_1,
    DOKU_MARTI_2,
    DOKU_SAYISI
} DokuId;

static const char *dokuYollari[DOKU_SAYISI] = {
    "img/polar1.png",
    "img/polar2.png",
    "img/polar3.png",
    "img/penguinstanding.png",
    "img/penguinjumping.png",
    "img/penguinflying.png",
    "img/penguinflying2.png",
    "img/ground.png",
    "img/platform1.png",
    "img/platform2.png",
    "img/sealion1.png",
    "img/sealion2.png",
    "img/seal1.png",
    "img/seal2.png",
    "img/cloud1.png",
    "img/cloud2.png",
    "img/cloud3.png",
    "img/seagull1.png",
    "img/seagull2.png"
};

typedef enum {
    SES_ZIPLA = 0,
    SES_VURUS,
    SES_SEKME,
    SES_SAYISI
} SesId;

static const char *sesYollari[SES_SAYISI] = {
    "assets/jump.wav",
    "assets/hit.wav",
    "assets/bounce.wav"
};

typedef struct {
    Rectangle konum;
    DokuId kareIndeks;
} Oyuncu;

typedef struct {
    Vector2 konum;
    Vector2 hiz;
    float yaricap;
    float aci;
    Vector2 iz[MAX_IZ];
    int izSayisi;
    float izZamanlayici;
} Penguen;

typedef struct {
    float d;
    float aci;
    float siddet;
} Vurus;

typedef enum {
    TIP_DENIZ_ASLANI = 0,
    TIP_FOK
} NesneTipi;

typedef struct {
    Vector2 konum;
    float yaricap;
    NesneTipi tip;
    bool aktif;
    bool carpti;
} Nesne;

typedef enum {
    TIP_BULUT = 0,
    TIP_KUS
} GokyuzuTipi;

typedef struct {
    Vector2 konum;
    float derinlik;
    float kendiHizi;
    float faz;
    GokyuzuTipi tip;
    DokuId dokuId;
} GokyuzuOge;

typedef struct {
    Oyuncu oyuncu;
    Penguen penguen;
    OyunDurumu durum;
    bool vurusHakkiVar;
    Vector2 sopaKonumu;
    float yerCekimi;
    Vurus vurus;
    float sopaGucu;
    float mesafe;
    float enUzunMesafe;
    Camera2D kamera;

    Nesne nesneler[MAX_NESNE];
    float sonUretimX;

    GokyuzuOge gokyuzu[MAX_GOKYUZU];
    float oncekiKameraX;

    Texture2D dokular[DOKU_SAYISI];
    Sound sesler[SES_SAYISI];
    Music muzik;
    bool muzikYuklendi;
    bool sessiz;
} Oyun;

static void SesCal(const Oyun *oyun, SesId id) {
    if (!IsAudioDeviceReady() || oyun->sessiz) return;
    if (oyun->sesler[id].stream.buffer != NULL) {
        PlaySound(oyun->sesler[id]);
    }
}

static void GokyuzuSirala(Oyun *oyun) {
    /* Ressam Algoritmasi (Painter's Algorithm): kucuk derinlik (uzak) once cizilir */
    for (int i = 1; i < MAX_GOKYUZU; i++) {
        GokyuzuOge anahtar = oyun->gokyuzu[i];
        int j = i - 1;
        while (j >= 0 && oyun->gokyuzu[j].derinlik > anahtar.derinlik) {
            oyun->gokyuzu[j + 1] = oyun->gokyuzu[j];
            j--;
        }
        oyun->gokyuzu[j + 1] = anahtar;
    }
}

static void GokyuzuOgeYenile(GokyuzuOge *oge, float x) {
    oge->konum.x = x;
    oge->konum.y = (float)GetRandomValue(25, (int)(ZEMIN_Y * 0.55f));
    oge->derinlik = GetRandomValue(20, 70) / 100.0f;
    oge->faz = GetRandomValue(0, 628) / 100.0f;

    if (GetRandomValue(1, 100) <= 65) {
        oge->tip = TIP_BULUT;
        oge->dokuId = (DokuId)(DOKU_BULUT_1 + GetRandomValue(0, 2));
        oge->kendiHizi = -(float)GetRandomValue(10, 25);
    } else {
        oge->tip = TIP_KUS;
        oge->dokuId = (oge->derinlik >= 0.45f) ? DOKU_MARTI_1 : DOKU_MARTI_2;
        oge->kendiHizi = -(float)GetRandomValue(40, 90);
    }
}

static void GokyuzuBaslat(Oyun *oyun) {
    oyun->oncekiKameraX = oyun->kamera.target.x;
    for (int i = 0; i < MAX_GOKYUZU; i++) {
        GokyuzuOgeYenile(&oyun->gokyuzu[i], (float)GetRandomValue(0, EKRAN_GENISLIGI));
    }
    GokyuzuSirala(oyun);
}

static void GokyuzuGuncelle(Oyun *oyun, float dt) {
    float dxKamera = oyun->kamera.target.x - oyun->oncekiKameraX;
    oyun->oncekiKameraX = oyun->kamera.target.x;

    bool siralamaGerekli = false;
    for (int i = 0; i < MAX_GOKYUZU; i++) {
        GokyuzuOge *oge = &oyun->gokyuzu[i];
        oge->konum.x += (-dxKamera * oge->derinlik) + (oge->kendiHizi * dt);

        if (oge->konum.x < -200.0f) {
            GokyuzuOgeYenile(oge, (float)(EKRAN_GENISLIGI + GetRandomValue(80, 300)));
            siralamaGerekli = true;
        }
    }

    if (siralamaGerekli) {
        GokyuzuSirala(oyun);
    }
}

static void NesneleriUretVeTemizle(Oyun *oyun) {
    float gorunurGenislik = EKRAN_GENISLIGI / oyun->kamera.zoom;
    float kameraSol = oyun->kamera.target.x - oyun->kamera.offset.x / oyun->kamera.zoom - 150.0f;
    float kameraSag = oyun->kamera.target.x + gorunurGenislik + 150.0f;

    /* Kameranin solunda kalan nesneleri pasiflestir */
    for (int i = 0; i < MAX_NESNE; i++) {
        if (oyun->nesneler[i].aktif && oyun->nesneler[i].konum.x < kameraSol) {
            oyun->nesneler[i].aktif = false;
        }
    }

    /* Kameranin saginda bos yuva kaldikca yeni deniz aslani veya fok uret */
    while (oyun->sonUretimX < kameraSag) {
        int bosIndeks = -1;
        for (int i = 0; i < MAX_NESNE; i++) {
            if (!oyun->nesneler[i].aktif) {
                bosIndeks = i;
                break;
            }
        }
        if (bosIndeks == -1) break;

        oyun->sonUretimX += (float)GetRandomValue(550, 1050);
        Nesne *yeni = &oyun->nesneler[bosIndeks];
        yeni->tip = (GetRandomValue(1, 100) <= 45) ? TIP_DENIZ_ASLANI : TIP_FOK;
        yeni->yaricap = (yeni->tip == TIP_DENIZ_ASLANI) ? 38.0f : 34.0f;
        yeni->konum = (Vector2){ oyun->sonUretimX, ZEMIN_Y - yeni->yaricap };
        yeni->aktif = true;
        yeni->carpti = false;
    }
}

static void OyunuBaslat(Oyun *oyun) {
    oyun->durum = BASLANGIC;
    oyun->oyuncu.kareIndeks = DOKU_AYI_BEKLE;
    oyun->oyuncu.konum = (Rectangle){ 50.0f, ZEMIN_Y - 100.0f, 100.0f, 100.0f };

    oyun->penguen.konum = (Vector2){ BASLANGIC_X, 250.0f };
    oyun->penguen.hiz = (Vector2){ 0.0f, 0.0f };
    oyun->penguen.yaricap = 40.0f;
    oyun->penguen.aci = 0.0f;
    oyun->penguen.izSayisi = 0;
    oyun->penguen.izZamanlayici = 0.0f;

    oyun->vurusHakkiVar = true;
    oyun->yerCekimi = YERCEKIMI;
    oyun->sopaGucu = 2.0f;
    oyun->sopaKonumu = (Vector2){ BASLANGIC_X, ZEMIN_Y - 85.0f };
    oyun->vurus = (Vurus){ 0 };
    oyun->mesafe = 0.0f;

    oyun->kamera.offset = (Vector2){ EKRAN_GENISLIGI * 0.25f, EKRAN_YUKSEKLIGI * 0.5f };
    oyun->kamera.target = oyun->kamera.offset;
    oyun->kamera.rotation = 0.0f;
    oyun->kamera.zoom = 1.0f;

    for (int i = 0; i < MAX_NESNE; i++) {
        oyun->nesneler[i].aktif = false;
        oyun->nesneler[i].carpti = false;
    }
    oyun->sonUretimX = 700.0f;
    NesneleriUretVeTemizle(oyun);
    GokyuzuBaslat(oyun);
}

static void VurmaKontrolu(Oyun *oyun) {
    if (oyun->durum != DUSUS) return;

    if (IsKeyPressed(KEY_SPACE) && oyun->vurusHakkiVar) {
        oyun->vurusHakkiVar = false;
        oyun->oyuncu.kareIndeks = DOKU_AYI_VUR;

        float d = (oyun->sopaKonumu.y - oyun->penguen.konum.y) / VURUS_ARALIGI;
        if (fabsf(d) <= 1.0f) {
            oyun->vurus.d = d;
            oyun->vurus.aci = (45.0f + d * 30.0f) * DEG2RAD;
            oyun->vurus.siddet = HIZ_CARPANI * oyun->sopaGucu * (1.0f - 0.5f * fabsf(d));
            oyun->durum = UCUS;
            oyun->penguen.hiz.x = oyun->vurus.siddet * cosf(oyun->vurus.aci);
            oyun->penguen.hiz.y = -oyun->vurus.siddet * sinf(oyun->vurus.aci);
            SesCal(oyun, SES_VURUS);
        }
    }
}

static void PenguenGuncelle(Oyun *oyun, float dt) {
    if (oyun->durum == DUSUS) {
        oyun->penguen.hiz.y += oyun->yerCekimi * dt;
        oyun->penguen.konum.x += oyun->penguen.hiz.x * dt;
        oyun->penguen.konum.y += oyun->penguen.hiz.y * dt;

        if (oyun->penguen.konum.y + oyun->penguen.yaricap >= ZEMIN_Y) {
            oyun->penguen.konum.y = ZEMIN_Y - oyun->penguen.yaricap;
            oyun->penguen.hiz = (Vector2){ 0.0f, 0.0f };
            oyun->durum = SON;
        }
    } else if (oyun->durum == UCUS) {
        /* Opsiyonel B: Havada dalis (Slam) */
        if ((IsKeyPressed(KEY_SPACE) || IsKeyPressed(KEY_DOWN)) &&
            oyun->penguen.konum.y < ZEMIN_Y - oyun->penguen.yaricap - 10.0f) {
            oyun->penguen.hiz.y += SLAM_FORCE;
        }

        oyun->penguen.hiz.y += oyun->yerCekimi * dt;

        /* Havada yatay surtunme */
        if (oyun->penguen.konum.y + oyun->penguen.yaricap < ZEMIN_Y) {
            oyun->penguen.hiz.x *= (1.0f - HAVA_SURTUNMESI * dt);
        }

        oyun->penguen.konum.x += oyun->penguen.hiz.x * dt;
        oyun->penguen.konum.y += oyun->penguen.hiz.y * dt;

        /* Zemin temasi: sekme veya buzda kayma */
        if (oyun->penguen.konum.y + oyun->penguen.yaricap >= ZEMIN_Y && oyun->penguen.hiz.y >= 0.0f) {
            oyun->penguen.konum.y = ZEMIN_Y - oyun->penguen.yaricap;

            if (oyun->penguen.hiz.y > MIN_ZIPLAMA_HIZI) {
                oyun->penguen.hiz.y = -oyun->penguen.hiz.y * ZIPLAMA_CARPANI;
                oyun->penguen.hiz.x *= CARPMA_SURTUNMESI;
                SesCal(oyun, SES_SEKME);
            } else {
                oyun->penguen.hiz.y = 0.0f;
                oyun->penguen.hiz.x -= KAYMA_SURTUNMESI * dt;
                if (oyun->penguen.hiz.x <= 0.0f) {
                    oyun->penguen.hiz.x = 0.0f;
                    oyun->durum = SON;
                }
            }
        }

        oyun->mesafe = fmaxf(0.0f, (oyun->penguen.konum.x - BASLANGIC_X) / 100.0f);
        oyun->enUzunMesafe = fmaxf(oyun->enUzunMesafe, oyun->mesafe);

        /* Sprite donus acisi: havada hiz yonune dogru, yerde yataya yumusat */
        if (oyun->penguen.konum.y + oyun->penguen.yaricap < ZEMIN_Y - 2.0f) {
            float hedefAci = Clamp(atan2f(oyun->penguen.hiz.y, oyun->penguen.hiz.x) * RAD2DEG, -65.0f, 65.0f);
            oyun->penguen.aci = Lerp(oyun->penguen.aci, hedefAci, 10.0f * dt);
        } else {
            oyun->penguen.aci = Lerp(oyun->penguen.aci, 0.0f, 12.0f * dt);
        }

        /* Opsiyonel D (Bonus): Ucus izi kaydi */
        oyun->penguen.izZamanlayici += dt;
        if (oyun->penguen.izZamanlayici >= 0.025f) {
            oyun->penguen.izZamanlayici = 0.0f;
            for (int i = MAX_IZ - 1; i > 0; i--) {
                oyun->penguen.iz[i] = oyun->penguen.iz[i - 1];
            }
            oyun->penguen.iz[0] = oyun->penguen.konum;
            if (oyun->penguen.izSayisi < MAX_IZ) {
                oyun->penguen.izSayisi++;
            }
        }
    }
}

static void NesneleriGuncelle(Oyun *oyun) {
    NesneleriUretVeTemizle(oyun);
    if (oyun->durum != UCUS) return;

    for (int i = 0; i < MAX_NESNE; i++) {
        Nesne *n = &oyun->nesneler[i];
        if (!n->aktif || n->carpti) continue;

        if (oyun->penguen.hiz.y > 0.0f &&
            CheckCollisionCircles(oyun->penguen.konum, oyun->penguen.yaricap, n->konum, n->yaricap)) {
            if (n->tip == TIP_DENIZ_ASLANI) {
                /* Trambolin: kontrollu sicrama (Slam ile tavan hiza kadar artar) */
                float sekmeY = Clamp(oyun->penguen.hiz.y * 0.95f, SEALION_MIN_BOOST_Y, SEALION_MAX_BOOST_Y);
                oyun->penguen.hiz.y = -sekmeY;
                oyun->penguen.hiz.x = oyun->penguen.hiz.x * 0.92f + SEALION_BOOST_X;
            } else {
                /* Fok: yavaslatici engel (plan.md Secenek 2) */
                oyun->penguen.hiz.x *= SEAL_SLOW_X;
                oyun->penguen.hiz.y = -SEAL_BOUNCE_Y;
            }
            n->carpti = true;
            SesCal(oyun, SES_SEKME);
        }
    }
}

static void KameraGuncelle(Oyun *oyun, float dt) {
    if (oyun->penguen.konum.x > EKRAN_GENISLIGI * 0.25f) {
        oyun->kamera.target.x = oyun->penguen.konum.x;
    }
    oyun->kamera.target.y = fminf(oyun->penguen.konum.y, EKRAN_YUKSEKLIGI * 0.5f);

    /* Opsiyonel C: Yukseklik hissi icin dinamik kamera zoom */
    float yukseklik = fmaxf(0.0f, ZEMIN_Y - oyun->penguen.konum.y);
    float hedefZoom = Clamp(1.0f - yukseklik / 2500.0f, 0.55f, 1.0f);
    oyun->kamera.zoom = Lerp(oyun->kamera.zoom, hedefZoom, 5.0f * dt);
}

static void OyunGuncelle(Oyun *oyun) {
    float dt = GetFrameTime();
    if (dt > 0.05f) dt = 0.05f;

    if (IsKeyPressed(KEY_M) && IsAudioDeviceReady() && oyun->muzikYuklendi) {
        oyun->sessiz = !oyun->sessiz;
        if (oyun->sessiz) PauseMusicStream(oyun->muzik);
        else ResumeMusicStream(oyun->muzik);
    }

    if (IsAudioDeviceReady() && oyun->muzikYuklendi && !oyun->sessiz) {
        UpdateMusicStream(oyun->muzik);
    }

    if (IsKeyPressed(KEY_R)) {
        OyunuBaslat(oyun);
        return;
    }

    switch (oyun->durum) {
        case BASLANGIC:
            if (IsKeyPressed(KEY_SPACE)) {
                oyun->durum = DUSUS;
                oyun->oyuncu.kareIndeks = DOKU_AYI_HAZIR;
                SesCal(oyun, SES_ZIPLA);
            }
            break;
        case DUSUS:
            VurmaKontrolu(oyun);
            PenguenGuncelle(oyun, dt);
            break;
        case UCUS:
            PenguenGuncelle(oyun, dt);
            NesneleriGuncelle(oyun);
            KameraGuncelle(oyun, dt);
            break;
        case SON:
            break;
        default:
            break;
    }

    GokyuzuGuncelle(oyun, dt);
}

static void GokyuzuCiz(const Oyun *oyun) {
    for (int i = 0; i < MAX_GOKYUZU; i++) {
        const GokyuzuOge *oge = &oyun->gokyuzu[i];
        Texture2D doku = oyun->dokular[oge->dokuId];
        if (doku.id == 0) continue;

        float cizimY = oge->konum.y - (oyun->kamera.target.y - EKRAN_YUKSEKLIGI * 0.5f) * oge->derinlik;
        if (oge->tip == TIP_KUS) {
            cizimY += sinf((float)GetTime() * 3.0f + oge->faz) * 8.0f * oge->derinlik;
        }

        float bazGenislik = 180.0f;
        if (oge->dokuId == DOKU_MARTI_1) bazGenislik = 75.0f;
        else if (oge->dokuId == DOKU_MARTI_2) bazGenislik = 120.0f;

        float olcek = 0.35f + 0.65f * oge->derinlik;
        float w = bazGenislik * olcek;
        float h = w * ((float)doku.height / (float)doku.width);

        Rectangle kaynak = {
            0.0f,
            0.0f,
            (oge->tip == TIP_KUS && oge->kendiHizi < 0.0f) ? -(float)doku.width : (float)doku.width,
            (float)doku.height
        };
        Rectangle hedef = { oge->konum.x, cizimY, w, h };
        float saydamlik = 0.45f + 0.55f * oge->derinlik;

        DrawTexturePro(doku, kaynak, hedef, (Vector2){ w * 0.5f, h * 0.5f }, 0.0f, Fade(WHITE, saydamlik));
    }
}

static void ZeminCiz(const Oyun *oyun) {
    Texture2D doku = oyun->dokular[DOKU_ZEMIN];
    float olcek = 0.30f;
    float w = doku.width * olcek;
    float h = doku.height * olcek;

    float gorunurGenislik = EKRAN_GENISLIGI / oyun->kamera.zoom;
    float solSinir = oyun->kamera.target.x - gorunurGenislik;
    float sagSinir = oyun->kamera.target.x + gorunurGenislik;

    float basX = (float)(((int)(solSinir / w) - 1) * w);
    for (float x = basX; x < sagSinir; x += w) {
        DrawTextureEx(doku, (Vector2){ x, ZEMIN_Y - 12.0f }, 0.0f, olcek, WHITE);
    }

    DrawRectangle((int)solSinir - 10, (int)(ZEMIN_Y + h - 12.0f),
                  (int)(sagSinir - solSinir) + 20, 800, (Color){ 195, 228, 245, 255 });

    /* Her 200 px (2 m) mesafe direkleri ve etiketleri */
    int ilkDirek = (int)fmaxf(1.0f, floorf((solSinir - BASLANGIC_X) / 200.0f));
    for (int idx = ilkDirek;; idx++) {
        float direkX = BASLANGIC_X + idx * 200.0f;
        if (direkX > sagSinir + 100.0f) break;

        DrawLine((int)direkX, ZEMIN_Y - 30, (int)direkX, ZEMIN_Y, DARKBLUE);
        DrawRectangle((int)direkX - 2, ZEMIN_Y - 34, 34, 16, Fade(WHITE, 0.85f));
        DrawText(TextFormat("%dm", idx * 2), (int)direkX + 2, ZEMIN_Y - 32, 12, DARKBLUE);
    }
}

static void PlatformCizdir(const Oyun *oyun) {
    Texture2D doku = oyun->dokular[DOKU_PLATFORM_1];
    DrawTextureEx(doku, (Vector2){ 25.0f, 244.0f }, 0.0f, 0.2f, WHITE);
}

static void NesneleriCizdir(const Oyun *oyun) {
    for (int i = 0; i < MAX_NESNE; i++) {
        const Nesne *n = &oyun->nesneler[i];
        if (!n->aktif) continue;

        DokuId dokuId;
        float boyut;
        float ustY;

        if (n->tip == TIP_DENIZ_ASLANI) {
            dokuId = n->carpti ? DOKU_DENIZ_ASLANI_2 : DOKU_DENIZ_ASLANI_1;
            boyut = 110.0f;
            ustY = n->carpti ? (ZEMIN_Y - 80.0f) : (ZEMIN_Y - 64.0f);
        } else {
            dokuId = n->carpti ? DOKU_FOK_2 : DOKU_FOK_1;
            boyut = 100.0f;
            ustY = n->carpti ? (ZEMIN_Y - 76.0f) : (ZEMIN_Y - 62.0f);
        }

        Texture2D doku = oyun->dokular[dokuId];
        Rectangle kaynak = { 0.0f, 0.0f, (float)doku.width, (float)doku.height };
        Rectangle hedef = { n->konum.x - boyut * 0.5f, ustY, boyut, boyut };
        DrawTexturePro(doku, kaynak, hedef, (Vector2){ 0.0f, 0.0f }, 0.0f, WHITE);
    }
}

static void OyuncuCizdir(const Oyun *oyun) {
    Texture2D doku = oyun->dokular[oyun->oyuncu.kareIndeks];
    Rectangle kaynak = { 0.0f, 0.0f, (float)doku.width, (float)doku.height };
    Rectangle hedef = oyun->oyuncu.konum;
    DrawTexturePro(doku, kaynak, hedef, (Vector2){ 0.0f, 0.0f }, 0.0f, WHITE);

    if (oyun->durum == DUSUS) {
        DrawCircleV(oyun->sopaKonumu, VURUS_ARALIGI, Fade(YELLOW, 0.25f));
        DrawCircleLines((int)oyun->sopaKonumu.x, (int)oyun->sopaKonumu.y, VURUS_ARALIGI, ORANGE);
    }
}

static void PenguenCizdir(const Oyun *oyun) {
    /* Ucus izi */
    if (oyun->durum == UCUS) {
        for (int i = 0; i < oyun->penguen.izSayisi; i++) {
            float oran = 1.0f - (float)i / MAX_IZ;
            DrawCircleV(oyun->penguen.iz[i], 9.0f * oran, Fade(WHITE, 0.55f * oran));
        }
    }

    DokuId dokuId = DOKU_PENGUEN_DURUS;
    if (oyun->durum == DUSUS) {
        dokuId = DOKU_PENGUEN_DUSUS;
    } else if (oyun->durum == UCUS) {
        bool havada = (oyun->penguen.konum.y + oyun->penguen.yaricap < ZEMIN_Y - 4.0f);
        if (havada && ((int)(GetTime() * 10.0) % 2 == 1)) {
            dokuId = DOKU_PENGUEN_UCUS_2;
        } else {
            dokuId = DOKU_PENGUEN_UCUS;
        }
    }

    Texture2D doku = oyun->dokular[dokuId];
    float boyut = oyun->penguen.yaricap * 2.0f;
    Rectangle kaynak = { 0.0f, 0.0f, (float)doku.width, (float)doku.height };
    Rectangle hedef = { oyun->penguen.konum.x, oyun->penguen.konum.y, boyut, boyut };
    Vector2 orijin = { oyun->penguen.yaricap, oyun->penguen.yaricap };

    DrawTexturePro(doku, kaynak, hedef, orijin, oyun->penguen.aci, WHITE);
}

static void BilgiCizdir(const Oyun *oyun) {
    DrawRectangle(10, 10, 345, 92, Fade(WHITE, 0.72f));
    DrawRectangleLines(10, 10, 345, 92, Fade(DARKBLUE, 0.35f));

    DrawText(TextFormat("Mesafe: %.1f m   |   Rekor: %.1f m", oyun->mesafe, oyun->enUzunMesafe),
             20, 18, 18, DARKBLUE);
    DrawText(TextFormat("Vurus -> d: %+.2f | Aci: %.0f deg | Hiz: %.0f",
                        oyun->vurus.d, oyun->vurus.aci * RAD2DEG, oyun->vurus.siddet),
             20, 44, 15, BLUE);
    DrawText(TextFormat("Konum (%.0f, %.0f)  Hiz (%.0f, %.0f)  Zoom: %.2f",
                        oyun->penguen.konum.x, oyun->penguen.konum.y,
                        oyun->penguen.hiz.x, oyun->penguen.hiz.y, oyun->kamera.zoom),
             20, 68, 14, DARKGRAY);

    DrawRectangle(EKRAN_GENISLIGI - 125, 10, 115, 48, Fade(WHITE, 0.72f));
    DrawFPS(EKRAN_GENISLIGI - 115, 16);
    DrawText(oyun->sessiz ? "Ses: KAPALI (M)" : "Ses: ACIK (M)",
             EKRAN_GENISLIGI - 118, 38, 12, oyun->sessiz ? RED : DARKGREEN);

    if (oyun->durum == BASLANGIC) {
        const char *msg = "Atlamak icin SPACE tusuna basin!";
        int tw = MeasureText(msg, 22);
        DrawRectangle(EKRAN_GENISLIGI / 2 - tw / 2 - 16, 150, tw + 32, 42, Fade(WHITE, 0.85f));
        DrawText(msg, EKRAN_GENISLIGI / 2 - tw / 2, 160, 22, DARKBLUE);
    } else if (oyun->durum == DUSUS) {
        const char *msg = "Sari halkada SPACE ile vurun!";
        int tw = MeasureText(msg, 20);
        DrawText(msg, EKRAN_GENISLIGI / 2 - tw / 2, 130, 20, ORANGE);
    } else if (oyun->durum == UCUS) {
        const char *ipucu = "Havada dalis icin SPACE veya ASAGI OK";
        int tw = MeasureText(ipucu, 14);
        DrawText(ipucu, EKRAN_GENISLIGI / 2 - tw / 2, EKRAN_YUKSEKLIGI - 24, 14, DARKBLUE);
    } else if (oyun->durum == SON) {
        DrawRectangle(EKRAN_GENISLIGI / 2 - 200, 175, 400, 115, Fade(WHITE, 0.88f));
        DrawRectangleLines(EKRAN_GENISLIGI / 2 - 200, 175, 400, 115, DARKBLUE);

        const char *baslik = (oyun->mesafe > 0.0f) ? "TUR TAMAMLANDI!" : "ISKA! PENGUEN DUSTU";
        int bw = MeasureText(baslik, 24);
        DrawText(baslik, EKRAN_GENISLIGI / 2 - bw / 2, 192, 24, (oyun->mesafe > 0.0f) ? DARKBLUE : RED);

        const char *skor = TextFormat("Skor: %.1f m   |   En Uzun: %.1f m", oyun->mesafe, oyun->enUzunMesafe);
        int sw = MeasureText(skor, 18);
        DrawText(skor, EKRAN_GENISLIGI / 2 - sw / 2, 228, 18, DARKGRAY);

        const char *yeniden = "Tekrar oynamak icin R tusuna basin";
        int yw = MeasureText(yeniden, 16);
        DrawText(yeniden, EKRAN_GENISLIGI / 2 - yw / 2, 258, 16, BLUE);
    }
}

static void OyunCizdir(const Oyun *oyun) {
    BeginDrawing();
        ClearBackground((Color){ 170, 220, 250, 255 });
        GokyuzuCiz(oyun);

        BeginMode2D(oyun->kamera);
            ZeminCiz(oyun);
            PlatformCizdir(oyun);
            NesneleriCizdir(oyun);
            OyuncuCizdir(oyun);
            PenguenCizdir(oyun);
        EndMode2D();

        BilgiCizdir(oyun);
    EndDrawing();
}

static void OyunDongusu(Oyun *oyun) {
    OyunGuncelle(oyun);
    OyunCizdir(oyun);
}

#if defined(PLATFORM_WEB)
static void WebDongu(void *arg) {
    OyunDongusu((Oyun *)arg);
}
#endif

static void DokuYukle(Oyun *oyun) {
    for (int i = 0; i < DOKU_SAYISI; i++) {
        oyun->dokular[i] = LoadTexture(dokuYollari[i]);
        if (oyun->dokular[i].id == 0) {
            printf("Doku yuklenemedi: %s\n", dokuYollari[i]);
        }
    }
}

static void DokuBosalt(Oyun *oyun) {
    for (int i = 0; i < DOKU_SAYISI; i++) {
        if (oyun->dokular[i].id != 0) {
            UnloadTexture(oyun->dokular[i]);
        }
    }
}

static void SesYukle(Oyun *oyun) {
    InitAudioDevice();
    if (!IsAudioDeviceReady()) {
        printf("Ses aygiti baslatilamadi.\n");
        return;
    }

    for (int i = 0; i < SES_SAYISI; i++) {
        oyun->sesler[i] = LoadSound(sesYollari[i]);
    }

    oyun->muzik = LoadMusicStream("assets/IcyMarioRun.mp3");
    if (oyun->muzik.stream.buffer != NULL) {
        oyun->muzikYuklendi = true;
        SetMusicVolume(oyun->muzik, 0.35f);
        PlayMusicStream(oyun->muzik);
    }
}

static void SesBosalt(Oyun *oyun) {
    if (!IsAudioDeviceReady()) return;

    for (int i = 0; i < SES_SAYISI; i++) {
        if (oyun->sesler[i].stream.buffer != NULL) {
            UnloadSound(oyun->sesler[i]);
        }
    }
    if (oyun->muzikYuklendi) {
        UnloadMusicStream(oyun->muzik);
    }
    CloseAudioDevice();
}

int main(void) {
    Oyun oyun = { 0 };
    InitWindow(EKRAN_GENISLIGI, EKRAN_YUKSEKLIGI, "BounceBounce");
    DokuYukle(&oyun);
    SesYukle(&oyun);
    OyunuBaslat(&oyun);

#if defined(PLATFORM_WEB)
    emscripten_set_main_loop_arg(WebDongu, &oyun, 0, 1);
#else
    SetTargetFPS(60);
    while (!WindowShouldClose()) {
        OyunDongusu(&oyun);
    }
#endif

    SesBosalt(&oyun);
    DokuBosalt(&oyun);
    CloseWindow();
    return 0;
}
