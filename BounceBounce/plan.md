# BounceBounce — CENG111 Canlı Kodlama Ders ve Fizik Planı

> **Amaç:** 2 – 2.5 saatlik CENG111 canlı kodlama dersinde **eğitmene rehberlik etmek** ve öğrencilere **C dili temellerini (işaretçiler, `struct`, `enum`, diziler, matematiksel modelleme)** gerçek bir oyun üzerinde pratik ettirmek.
> **Not:** Bu belge bir kod dökümü değil, **yöntem + formül + sözde kod (pseudo-code)** kılavuzudur; Raylib fonksiyon imzaları için ders sırasında Raylib cheatsheet kullanılabilir.

### Bitmiş Ürün Önizlemesi

![BounceBounce — Bitmiş Ürün Önizlemesi](demo.gif)

---

## 1. Zaman Planı ve Pedagojik Kazanımlar

| Aşama | Konu ve CENG111 Kazanımı | Süre | Tür |
|---|---|---|---|
| **Adım 1** | Yerel `Oyun` struct'ı, `OyunDurumu` durum makinesi, sıfır-global Emscripten döngüsü (`Oyun *`) | 15 dk | Çekirdek |
| **Adım 2** | `enum DokuId` dizisi ile `dokular[]` yönetimi, `DrawTexturePro` ölçekleme ve sahne görselleri | 15 dk | Çekirdek |
| **Adım 3** | Yarı-Örtük Euler fiziği, `+Y` aşağı ekseni ve `dt` kırpma | 20 dk | Çekirdek |
| **Adım 4** | Sopayla vurma: normalize sapma `d`, `fabsf`, açı/hız hesabı, `vurusHakkiVar` | 20 dk | Çekirdek |
| **Adım 5** | Uçuşta hava sürtünmesi, zemin zıplaması (`Bounce`) ve buzda kayma (`Slide`) | 20 dk | Çekirdek |
| **Adım 6** | `Camera2D` katmanları, kesintisiz zemin döşeme (tile), atlama platformu, mesafe direkleri ve `BilgiCizdir` | 20–25 dk | Çekirdek |
| **Çekirdek Toplamı** | **Tam oynanabilir ve görsel olarak bütünlüklü oyun döngüsü (`BASLANGIC -> DUSUS -> UCUS -> SON`)** | **~110–115 dk** | **Zorunlu** |
| **Opsiyonel A** | Sabit Havuz (Object Pool) ile Deniz Aslanı & Fok üretimi ve çarpışma fiziği | +20–25 dk | Opsiyonel |
| **Opsiyonel B** | Havada dalış / yere çakılma (`Slam`) mekaniği | +5 dk | Opsiyonel |
| **Opsiyonel C** | Dinamik kamera zoom (yükseklik hissi / penguenin küçülmesi) | +10 dk | Opsiyonel |
| **Opsiyonel D** | Gökyüzü katmanı: Bulut & Kuş üretimi, uzaklık algısı (derinlik/paralaks) ve uçuş izi | +15 dk | Opsiyonel |

---

## 2. Çekirdek Oyun (Adım Adım Yöntem ve Sözde Kod)

### Adım 1 (15 dk) — Yerel `Oyun` Yapısı, Durum Makinesi ve Emscripten Döngüsü

**1. Sabitler ve Sahne Yerleşimi (`800×600`):**
- `#define ZEMIN_Y (EKRAN_YUKSEKLIGI - 60)` *(ifade mutlaka parantez içinde tanımlanır → `540`)*. `ZEMIN_Y`, **karakterlerin ayaklarının bastığı fiziksel zemin çizgisidir**.
- **Koordinat hizalaması (`OyunuBaslat`):**
  - Kutup ayısı (`Rectangle konum`): sol-üst köşe (`origin = {0, 0}`) ile çizildiği için **`{ 50, ZEMIN_Y - 100, 100, 100 }`** olarak konumlandırılır (`y = ZEMIN_Y` yazmak ayıyı zeminin altına iter!).
  - `sopaKonumu`: ayının vuruş hizasında **`{ 150, ZEMIN_Y - 85 }`** (`(150, 455)` — `sopaKonumu.y + VURUS_ARALIGI = ZEMIN_Y - yaricap` olacak şekilde zeminin üstünde kalır, böylece geç vuruşlar (`d < 0`) zemine takılmaz).
  - Penguen: `yaricap = 40` (`80×80` çizim), başlangıç merkezi **`{ 150, 250 }`**.
  - Atlama platformu: üst yüzeyi penguenin ayak hizasında (`250 + 40 = 290`, hafif kar payıyla `y ≈ 286`) konumlanır; yalnızca görseldir, `DUSUS` sırasında çarpışma kontrolüne girmez.
  - Hem `DUSUS` ıska kontrolü hem `UCUS` zemin çarpışması **aynı `ZEMIN_Y`** sabitini kullanmalıdır.

**2. Durum Makinesi (`enum OyunDurumu`):**
```text
BASLANGIC --[SPACE]--> DUSUS --[isabetli SPACE]--> UCUS --[hiz.x == 0]--> SON
                         |                                                 |
                         +-------[iska / yere dusme]---------------------->+
                                                                           |
                         +<-------------------[R tusu: OyunuBaslat]--------+
```

**3. Veri Yapıları (`struct`) — Alanlar, Birimler ve Sıfırlama Kuralları:**

- **`Oyuncu`** *(Kutup ayısı)*:
  - `Rectangle konum`: sol-üst köşe `(x, y)` ve çizim boyutu `(width, height)` (`origin = {0, 0}` ile çizilir; ayakların `ZEMIN_Y`'de durması için `y = ZEMIN_Y - height`, örn. `{ 50, ZEMIN_Y - 100, 100, 100 }`).
  - `int kareIndeks` *(veya `DokuId`)*: ayının aktif poz dokusu (`DOKU_AYI_BEKLE`, `DOKU_AYI_HAZIR`, `DOKU_AYI_VUR`).

- **`Penguen`**:
  - `Vector2 konum`: **penguen dairesinin merkez koordinatı** `(x, y)` (çizimin sol-üst köşesi değildir; alt kenarı `konum.y + yaricap`).
  - `Vector2 hiz`: yatay ve dikey hız bileşenleri (`px/s`; `+y` aşağı, `-y` yukarı).
  - `float yaricap`: hem fiziksel çarpışma yarıçapı hem çizim boyutunun yarısı (`yaricap * 2` × `yaricap * 2`, örn. `40.0f` → `80×80`).
  - `float aci`: **derece** cinsinden sprite dönüş açısı (`0.0f` sabit veya uçuşta `atan2f(hiz.y, hiz.x) * RAD2DEG`).
  - *(Opsiyonel D uçuş izi eklenirse)* `Vector2 iz[15]` ve `int izSayisi` *(ilk karelerde `(0, 0)` noktasına sahte iz çizilmemesi için geçerli nokta sayacı; tur başında `0`)*.

- **`Vurus`** *(Son başarılı vuruşun fizik kaydı — HUD/debug gösterimi için)*:
  - `float d`: normalize dikey sapma (`[-1.0f, 1.0f]`, birimsiz).
  - `float aci`: **radyan** cinsinden fırlatma açısı (HUD'da yazdırılırken `* RAD2DEG` ile dereceye çevrilir).
  - `float siddet`: fırlatma anındaki başlangıç hız büyüklüğü (`px/s`).

- **`Oyun`** *(Tüm oyun durumunu taşıyan ana yapı)*:
  - *Her turda `OyunuBaslat` içinde sıfırlanan alanlar:*
    - `Oyuncu oyuncu`, `Penguen penguen`, `OyunDurumu durum` (`BASLANGIC`), `bool vurusHakkiVar` (`true`), `Vector2 sopaKonumu` (`{ 150, ZEMIN_Y - 85 }`), `float yerCekimi` (`YERCEKIMI`), `Vurus vurus` (`{ 0 }`), `float sopaGucu` (`2.0f`), `Camera2D kamera`.
  - *Oyun boyunca korunan (tur sıfırlamasında dokunulmayan) alanlar:*
    - `float enUzunMesafe`: metre cinsinden en iyi skor (turdan tura korunur).
    - `Texture2D dokular[DOKU_SAYISI]`: başlangıçta `DokuYukle` ile bir kez yüklenen GPU doku tanıtıcıları.
  - *Opsiyonel modüller eklendikçe `Oyun` içine eklenen alanlar:*
    - **Opsiyonel A:** `Nesne nesneler[MAX_NESNE]` (tur başında tüm `aktif = false`), `float sonUretimX` (`700.0f`).
    - **Opsiyonel D:** `GokyuzuOge gokyuzu[MAX_GOKYUZU]`, `float oncekiKameraX` *(tur başında `kamera.target.x` değerine eşitlenir; eşitlenmezse `R` ile reset sonrası `dxKamera` sıçraması bulutları ekrandan fırlatır!)*.

**4. Global Değişken Olmadan `Oyun` ve Emscripten Döngüsü:**
- `Oyun` değişkeni **`main()` içinde yerel** olarak tanımlanır (`Oyun oyun = { 0 };`) ve tüm fonksiyonlara işaretçiyle (`Oyun *oyun`) gönderilir (`DokuYukle(&oyun)`, `OyunuBaslat(&oyun)`, `OyunDongusu(&oyun)`, `DokuBosalt(&oyun)`).
- Masaüstünde `while (!WindowShouldClose()) OyunDongusu(&oyun);` çalışır.
- WebAssembly (`PLATFORM_WEB`) tarafında **`emscripten_set_main_loop_arg`** kullanılır:
  ```c
  static void WebDongu(void *arg) { OyunDongusu((Oyun *)arg); }
  // main() içinde (#if defined(PLATFORM_WEB)):
  emscripten_set_main_loop_arg(WebDongu, &oyun, 0, 1);
  ```
  > **Neden 4. parametre `1` olmak zorunda?** `simulate_infinite_loop = 1` verildiğinde Emscripten `main()` fonksiyonundan hemen çıkmaz; yığın (stack) çerçevesi canlı kalır, böylece `&oyun` asla geçersiz işaretçiye (dangling pointer) dönüşmez.

- **CENG111 Pratiği / Tartışma:** *"Neden `Oyun` yapısını fonksiyonlara değerle (`Oyun oyun`) değil işaretçiyle (`Oyun *oyun`) gönderiyoruz?"* (Kopyalama maliyeti + fonksiyon içinde yapılan değişikliğin kalıcı olması).

---

### Adım 2 (15 dk) — `Dokular` Dizisi ve `DrawTexturePro`

**1. Dokular `Oyun` İçinde Nasıl Durmalı?**
En temiz ve hatasız yöntem **`enum DokuId` + tek bir `Texture2D dokular[DOKU_SAYISI]` dizisi** kullanmaktır:
```c
typedef enum {
    DOKU_AYI_BEKLE = 0, DOKU_AYI_HAZIR, DOKU_AYI_VUR,
    DOKU_PENGUEN_DURUS, DOKU_PENGUEN_DUSUS, DOKU_PENGUEN_UCUS,
    DOKU_ZEMIN, DOKU_PLATFORM_1, DOKU_PLATFORM_2,
    // Opsiyonel A eklendiğinde açılır:
    DOKU_DENIZ_ASLANI_1, DOKU_DENIZ_ASLANI_2, DOKU_FOK_1, DOKU_FOK_2,
    // Opsiyonel D eklendiğinde açılır:
    DOKU_BULUT_1, DOKU_BULUT_2, DOKU_BULUT_3, DOKU_MARTI_1, DOKU_MARTI_2,
    DOKU_SAYISI
} DokuId;
```
- Sabit bir yol dizisiyle (`const char *dokuYollari[DOKU_SAYISI]`) eşleştirildiğinde:
  - `DokuYukle(Oyun *oyun)`: `0 .. DOKU_SAYISI - 1` arası tek bir `for` döngüsüyle tüm dokuları yükler ve `dokular[i].id == 0` kontrolüyle yüklenemeyenleri konsola basar.
  - `DokuBosalt(Oyun *oyun)`: aynı döngüyle tüm dokuları `UnloadTexture` eder → *unload unutma riski sıfıra iner*.
- **Yol notu:** Çalıştırma klasörüne göre yollar `"img/..."` veya `"../BounceBounce/img/..."` şeklinde tutarlı tutulmalıdır.

**2. `DrawTexturePro` ile Ölçekleme ve Hizalama:**
- `kaynak = { 0, 0, doku.width, doku.height }`
- **Dönmeyen çizimler (Ayı, Zemin, Platform, sabit Penguen):**
  - `origin = { 0, 0 }` verilir; `hedef` sol-üst köşe koordinatıyla tanımlanır:
    - Ayı: `{ oyuncu.konum.x, oyuncu.konum.y, 100, 100 }`
    - Penguen: `{ konum.x - yaricap, konum.y - yaricap, yaricap * 2, yaricap * 2 }` (`80×80`)
    - Zemin / Platform (dikdörtgen dokular): en-boy oranını korumak için `hedefGenislik = hedefYukseklik * (doku.width / (float)doku.height)`
- **Penguene uçuş açısı (`penguen.aci`) eklenirse:**
  - Kendi merkezinden dönmesi için `hedef = { konum.x, konum.y, yaricap * 2, yaricap * 2 }` ve **`origin = { yaricap, yaricap }`** (hedef boyutun yarısı) verilmelidir; `aci = atan2f(hiz.y, hiz.x) * RAD2DEG`.
- **Kare seçimi:**
  - Ayı (`oyuncu.kareIndeks`): `BASLANGIC` → `DOKU_AYI_BEKLE` | `DUSUS` → `DOKU_AYI_HAZIR` | vuruş anında → `DOKU_AYI_VUR`.
  - Penguen: `BASLANGIC` → `DOKU_PENGUEN_DURUS` | `DUSUS` → `DOKU_PENGUEN_DUSUS` | `UCUS` → `DOKU_PENGUEN_UCUS` *(zaman kalırsa `penguinflying2.png` ile kanat çırpma eklenebilir)*.

- **CENG111 Pratiği / Tartışma:** *"Neden `LoadTexture` işlemini `while` döngüsünün içine koyarsak oyun saniyeler içinde çöker?"* (Her karede VRAM sızıntısı) ve *"Neden `InitWindow` öncesinde çalışmaz?"*

---

### Adım 3 (20 dk) — Temel Hareket Fiziği (Yarı-Örtük Euler)

Raylib'de **`+Y` aşağı**, **`-Y` yukarı** yönlüdür. Yerçekimi pozitif (`850.0f`), yukarı fırlatma negatiftir.

```text
PenguenGuncelle(oyun) — Temel Adım:
0. dt = GetFrameTime();  if (dt > 0.05f) dt = 0.05f;
1. hiz.y   += oyun->yerCekimi * dt      // Önce hızı güncelle (Yarı-Örtük Euler)
2. konum.x += hiz.x * dt                // Sonra yeni hızla konumu güncelle
3. konum.y += hiz.y * dt
```
- `BASLANGIC` durumunda `PenguenGuncelle` çağrılmaz; `SPACE` basılınca `durum = DUSUS` ve `oyuncu.kareIndeks = DOKU_AYI_HAZIR` olur.
- `DUSUS` durumunda penguen `ZEMIN_Y - yaricap` sınırına ulaşırsa yere çakılmıştır → `konum.y = ZEMIN_Y - yaricap`, `hiz = {0, 0}`, `durum = SON`.

- **CENG111 Pratiği / Tartışma:** *"Konumu `dt` ile çarpmasaydık 60 FPS ve 144 FPS monitörlerde oyun neden farklı hızda çalışırdı?"*

---

### Adım 4 (20 dk) — Sopayla Vurma Mekaniği (`VurmaKontrolu`)

`DUSUS` durumunda çalışır. *(Önemli: Eğer `PenguenGuncelle` penguenin yere çarptığını görüp `durum = SON` yaptıysa aynı karede vurulmasını önlemek için `VurmaKontrolu` ya `PenguenGuncelle` öncesinde çağrılmalı ya da başında `if (oyun->durum != DUSUS) return;` kontrolü yapmalıdır.)* Penguenin sopanın ideal noktasına (`sopaKonumu.y = ZEMIN_Y - 85`) olan dikey sapması ölçülür:

1. **`SPACE` basıldığında ve `vurusHakkiVar == true` ise:**
   - `vurusHakkiVar = false` (düşüş başına tek hak) ve `oyuncu.kareIndeks = DOKU_AYI_VUR`.
   - **Normalize sapma:** $`d = \frac{\text{sopaKonumu.y} - \text{penguen.konum.y}}{\text{VURUS\_ARALIGI}}`$
   - $|d| \le 1.0$ (`fabsf(d) <= 1.0f`) ise isabetli vuruş (`durum = UCUS`):
     - **Açı:** $\theta = (45^\circ + d \cdot 30^\circ) \cdot \text{DEG2RAD}$ *(erken vuruş `d > 0` dik, geç vuruş `d < 0` yatay; aralık `15°–75°`)*.
     - **Hız büyüklüğü:** $`V = \text{HIZ\_CARPANI} \cdot \text{sopaGucu} \cdot (1.0 - 0.5 \cdot |d|)`$ *(mutlaka `fabsf(d)`!)*.
     - **Hız vektörü:** `hiz.x = V * cosf(theta)` ve `hiz.y = -V * sinf(theta)`.
- *(Görsel ipucu: `DUSUS` sırasında `sopaKonumu` etrafına `VURUS_ARALIGI` yarıçaplı yarı saydam sarı halka çizilir — dünya koordinatında, `BeginMode2D` içinde.)*

- **CENG111 Pratiği / Tartışma:** *"Vuruş gücünde `fabsf(d)` yerine doğrudan `d` yazsaydık negatif `d` için ne olurdu?"* (Matematiksel işaret hatası testi).

---

### Adım 5 (20 dk) — Uçuş Fiziği, Zıplama ve Buzda Kayma (`PenguenGuncelle` → `UCUS` Kolu)

`PenguenGuncelle` içinde yalnızca `oyun->durum == UCUS` iken çalışır (`DUSUS` sırasında sekme veya hava sürtünmesi uygulanmaz):

```text
UCUS Kolu (PenguenGuncelle):
1. hiz.y += oyun->yerCekimi * dt

2. Havadaysa (konum.y + yaricap < ZEMIN_Y):
       hiz.x *= (1.0f - HAVA_SURTUNMESI * dt)       // Doğrusal yatay sönümleme

3. Zemine değdiyse VE aşağı iniyorsa (konum.y + yaricap >= ZEMIN_Y && hiz.y >= 0):
       konum.y = ZEMIN_Y - yaricap                  // Önce zemine sabitle (gömülme önlenir)

       EĞER hiz.y > MIN_ZIPLAMA_HIZI İSE:           // Sekme (Bounce)
         hiz.y = -hiz.y * ZIPLAMA_CARPANI
         hiz.x *= CARPMA_SURTUNMESI
       DEĞİLSE:                                     // Buzda Kayma (Slide)
         hiz.y = 0
         hiz.x -= KAYMA_SURTUNMESI * dt
         EĞER hiz.x <= 0 İSE:
           hiz.x = 0; durum = SON
           mesafe = fmaxf(0.0f, (konum.x - 150.0f) / 100.0f) // Başlangıç X çıkarılarak metre cinsinden
           enUzunMesafe = fmaxf(enUzunMesafe, mesafe)

4. konum.x += hiz.x * dt
   konum.y += hiz.y * dt
```
- **Neden `hiz.y >= 0` dış koşulda olmalı?** İçeride yazılırsa yukarı fırlatılan (`hiz.y < 0`) penguen zemin yakınındayken doğrudan `DEĞİLSE` (kayma) koluna düşer ve `hiz.y = 0` olur!
- **Neden `MIN_ZIPLAMA_HIZI` şart?** Eşik olmazsa penguen sonsuza kadar mikroskobik zıplamalar yapar ve `SON` durumuna geçmez.

- **CENG111 Pratiği / Tartışma:** *"Buradaki doğrusal sürtünme (`1 - k*dt`) ile gerçek fizikteki v² sürtünmesi arasındaki oyun hissi farkı nedir?"*

---

### Adım 6 (20–25 dk) — `Camera2D`, Kesintisiz Zemin (Tile), Atlama Platformu ve `BilgiCizdir`

**1. Kamera Ayarı ve Takibi:**
- `OyunuBaslat` içinde: `kamera.offset = { EKRAN_GENISLIGI * 0.25f, EKRAN_YUKSEKLIGI * 0.5f }`, `kamera.target = kamera.offset`, `kamera.zoom = 1.0f`. *(Pengueni sol `%25`'e sabitlemek ilerideki alanı önceden görmeyi sağlar.)*
- `KameraGuncelle` içinde:
  - Yatay: `penguen.konum.x > EKRAN_GENISLIGI * 0.25f` ise `kamera.target.x = penguen.konum.x`.
  - Dikey: `kamera.target.y = fminf(penguen.konum.y, EKRAN_YUKSEKLIGI * 0.5f)` *(yere inerken kamera zeminin altına düşmez)*.

**2. Kesintisiz Zemin Döşeme (`ZeminCiz`):**
`ground.png` (`766×239`) dikey boşlukları kırpılmış ve yatayda kesintisiz (seamless) bir doku olduğu için `DrawTextureEx` ile ölçeklenip basit bir `for` döngüsüyle kameranın gördüğü alan boyunca yan yana basılır:
```text
ZeminCiz(oyun):
  doku = oyun->dokular[DOKU_ZEMIN]
  olcek = 0.30f                // 766*0.30 ≈ 230 px genişlik, 239*0.30 ≈ 72 px yükseklik
  w = doku.width * olcek
  h = doku.height * olcek

  gorunurGenislik = EKRAN_GENISLIGI / kamera.zoom
  solSinir = kamera.target.x - gorunurGenislik
  sagSinir = kamera.target.x + gorunurGenislik

  // Başlangıç X'i parça genişliğinin (w) tam katına hizala (w kesirli olabileceğinden float tut)
  float basX = ((int)(solSinir / w) - 1) * w
  for (float x = basX; x < sagSinir; x += w):
      DrawTextureEx(doku, (Vector2){ x, ZEMIN_Y - 12 }, 0.0f, olcek, WHITE)

  // Alt boşluk doldurma (zoom uzaklaşınca zeminin altı boş kalmasın diye):
  DrawRectangle(solSinir, ZEMIN_Y + h - 12, sagSinir - solSinir, 600, BUZ_ALT_RENGI)

  // Her 200 px'te mesafe direkleri ve etiketleri (%dm)
```
> **İnce dokunuş:** `ZEMIN_Y = 540` ve `olcek = 0.30f` (`h ≈ 72 px`) seçildiğinde zemin dokusu `y = 528 .. 600` aralığını doldurur; hem kar yüzeyi hem mavi buz kayaları tamamen görünür, ayı ve penguen karın içine hafifçe basıyormuş gibi durur. *(Not: `basX` değişkeninin `int` yerine `float` olması, `w` kesirli olduğunda yan yana parçalar arasında `1 px` boşluk kalmasını önler.)*

**3. Atlama Platformu (`PlatformCiz`):**
- Sabit dünya koordinatında (`BeginMode2D` içinde), penguenin başlangıç ayağının hemen altına çizilir:
  - `platform1.png` (`0.2f` ölçeğiyle `(25.0f, 244.0f)` konumunda `DrawTextureEx(doku, (Vector2){ 25.0f, 244.0f }, 0.0f, 0.2f, WHITE)`) kar üst yüzeyi penguenin ayak hizasının (`y ≈ 290`) hemen altına oturacak şekilde hizalanır; `platform2.png` alternatiftir (`1248×832` en-boy oranını korumak için `hedefGenislik = hedefYukseklik * (doku.width / (float)doku.height)` formülü de kullanılabilir).
- Penguen fırlatılıp kamera sağa kaydığında platform doğal olarak ayıyla birlikte sahnenin solunda kalır.

**4. Çizim Katmanları (`OyunCizdir`):**
1. `ClearBackground(GOKYUZU_MAVISI)` *(örn. `(Color){ 170, 220, 250, 255 }` — beyaz kutup ayısının net görünmesi için)*
2. *(Opsiyonel D açıksa)* `GokyuzuCiz(oyun)` — ekran koordinatında bulut ve kuşlar
3. `BeginMode2D(kamera)` → `ZeminCiz` → `PlatformCiz` → *(Opsiyonel A açıksa nesneler)* → `OyuncuCizdir` *(vuruş halkası dahil)* → `PenguenCizdir` → `EndMode2D()`
4. `BilgiCizdir(oyun)` *(durum, `d/aci/hiz`, konum/hız, `En uzun`, FPS ve `BASLANGIC`/`SON` yönlendirme yazıları)*

- `R` tuşu `OyunGuncelle` başında `OyunuBaslat(oyun)` çağırır (**dikkat:** `enUzunMesafe` ve `dokular` sıfırlanmamalıdır; `vurus` sıfırlanmalıdır!).

- **CENG111 Pratiği / Tartışma:** *"Zemin döşemesinde döngüyü doğrudan `solSinir` değerinden değil de neden `w` genişliğinin tam katı olan `basX`'ten başlatıyoruz?"* (Kamera ilerlerken desenin kaymamasını sağlamak) ve *"Vuruş halkasını `BilgiCizdir` (`EndMode2D` dışı) yerine neden `BeginMode2D` içine koymalıyız?"*

---

## 3. Opsiyonel Modüller (Zaman Kalırsa — Fizik ve Hareket Formülleri Dahil)

### Opsiyonel A — Sabit Havuz (Object Pool) ile Deniz Aslanı & Fok + Çarpışma Fiziği

`malloc`/`free` kullanmadan sabit boyutlu diziyle (`#define MAX_NESNE 20`) bellek sızıntısız sonsuz dünya üretimi:

- **Veri Yapısı (`#define MAX_NESNE 20`):**
  - `Nesne`:
    - `Vector2 konum`: nesnenin **merkez** koordinatı (`x = sonUretimX`, `y = ZEMIN_Y - yaricap`).
    - `float yaricap`: `CheckCollisionCircles` çarpışma yarıçapı (Deniz Aslanı: `38.0f`, Fok: `34.0f`).
    - `NesneTipi tip`: `TIP_DENIZ_ASLANI` veya `TIP_FOK`.
    - `bool aktif`: yuvanın aktif olarak sahnede olup olmadığı (`false` olan yuvalar yeni nesne için yeniden kullanılır).
    - `bool carpti`: aynı nesneye art arda karelerde çarpılmasını önler ve tepki karesini (`_2`) gösterir.
  - `Oyun` yapısına eklenenler: `Nesne nesneler[MAX_NESNE]` ve `float sonUretimX` (`OyunuBaslat` içinde tüm `aktif = false`, `sonUretimX = 700.0f`).
  > **Önemli (`dokular` ve `Nesne` ayrımı):** `Nesne` içinde **asla `Texture2D` tutulmaz**. 20 nesnenin tamamı `oyun->dokular[...]` içindeki hazır dokuları paylaşır.
- **Yaşam Döngüsü (sözde kod):**
  ```text
  gorunurGenislik = EKRAN_GENISLIGI / kamera.zoom
  kameraSol = kamera.target.x - kamera.offset.x / kamera.zoom - 150.0f
  kameraSag = kamera.target.x + gorunurGenislik + 150.0f
  ```
  1. *Pasifleştirme (Despawn):* `nesne.aktif && nesne.konum.x < kameraSol` ise `nesne.aktif = false`.
  2. *İleride Üretme (Spawn):* `while (sonUretimX < kameraSag)`: dizide `aktif == false` ilk boş yuvayı bul → `sonUretimX += GetRandomValue(550, 1050)` → `konum = (sonUretimX, ZEMIN_Y - yaricap)` → rastgele tip (`%45` Deniz Aslanı, `%55` Fok) ve `aktif = true, carpti = false`.
- **Çarpışma Fiziği (`CheckCollisionCircles`):**
  - **Deniz Aslanı (Kontrollü Trambolin / Zıplatıcı):** Yalnızca aşağı düşerken (`hiz.y > 0`) ve `!nesne.carpti` iken tetiklenir. Turların sonsuza uzamaması için dikey hız alt/üst sınırla (`Clamp`) tutulur ve yatay hız dengelenir:
    ```text
    sekmeY = Clamp(penguen.hiz.y * 0.95f, SEALION_MIN_BOOST_Y, SEALION_MAX_BOOST_Y)  // 420.0f .. 700.0f
    penguen.hiz.y = -sekmeY
    penguen.hiz.x = penguen.hiz.x * 0.92f + SEALION_BOOST_X                          // +50.0f
    nesne.carpti = true                                                              // Görseli DOKU_DENIZ_ASLANI_2 yap
    ```
  - **Fok (Tasarım Seçenekleri):**
    - *Varsayılan — Yavaşlatıcı Engel:* `penguen.hiz.x *= SEAL_SLOW_X;` (`0.55f`), `penguen.hiz.y = -SEAL_BOUNCE_Y;` (`-260.0f`), `nesne.carpti = true;` (görseli `DOKU_FOK_2` yap).
    - *Alternatif — Yumuşak Zıplatıcı:* İstenirse Fok da düşük tavanlı bir zıplatıcıya çevrilebilir *(ancak her iki nesne de hız artırırsa turlar aşırı uzayabilir)*.

- **CENG111 Pratiği / Tartışma:** *"Neden `malloc`/`free` yerine sabit `MAX_NESNE = 20` dizisi kullandık? `aktif` bayrağının bellek yönetimindeki rolü nedir?"*

---

### Opsiyonel B — Havada Dalış / Yere Çakılma (`Slam` Mekaniği)

`UCUS` sırasında penguen yerden yüksekteyken (`konum.y < ZEMIN_Y - yaricap`) oyuncu `SPACE` (veya aşağı ok) tuşuna basarsa `hiz.y += SLAM_FORCE` (örn. `+600.0f`).
→ Deniz aslanı formülündeki `Clamp(hiz.y * 0.95f, SEALION_MIN_BOOST_Y, SEALION_MAX_BOOST_Y)` (`420.0f .. 700.0f`) aralığıyla otomatik sinerji yaratır: deniz aslanının tam üstünde dalış yapan oyuncu tavan hızına (`700 px/s`) ulaşır.

---

### Opsiyonel C — Dinamik Kamera Zoom (Penguenin Küçülmesi / Yükseklik Hissi)

Penguen yükseldikçe hem pengueni hem zemini ekranda tutmak için:
```text
yukseklik = fmaxf(0.0f, ZEMIN_Y - penguen.konum.y)
hedefZoom = Clamp(1.0f - yukseklik / 2500.0f, 0.55f, 1.0f)
kamera.zoom = Lerp(kamera.zoom, hedefZoom, 5.0f * dt)
```
- **Dikkat:** Zoom `0.55f` olduğunda görünür dünya genişliği `EKRAN_GENISLIGI / kamera.zoom` kadar artar; Adım 6'daki zemin döşemesi bu formülü zaten kullandığı için ekstra düzeltme gerekmez.

---

### Opsiyonel D — Gökyüzü Katmanı: Bulut & Kuş Üretimi, Uzaklık Algısı (Parallax) ve Uçuş İzi

Sabit arka plan yerine **tek bir `derinlik` (`0.20f .. 0.70f`) parametresiyle** üç boyutlu uzaklık hissi oluşturma (`BeginMode2D` öncesinde ekran koordinatında çizilir):

**1. Veri Yapısı (`#define MAX_GOKYUZU 12`):**
- `GokyuzuOge`:
  - `Vector2 konum`: ekran koordinatında `(x, y)` konumu.
  - `float derinlik`: `[0.20f, 0.70f]` arası uzaklık katsayısı (`0.20` en uzak/yavaş, `0.70` en yakın/hızlı).
  - `float kendiHizi`: sola doğru ek kayma hızı (`px/s`, negatif değer; örn. bulut: `-10..-25`, kuş: `-40..-90`).
  - `float faz`: radyan cinsinden sinüs salınım başlangıç fazı (`0 .. 2*PI`, yalnızca kuşların dikey süzülmesi için).
  - `GokyuzuTipi tip`: `TIP_BULUT` veya `TIP_KUS`.
  - `DokuId dokuId`: `DOKU_BULUT_1..3` arasından seçilen bulut varyantı veya kuşlar için `DOKU_MARTI_1` *(yakın/orta tek beyaz martı)* / `DOKU_MARTI_2` *(düşük derinlikli uzak 5'li martı sürüsü)*.
- `Oyun` yapısına eklenenler: `GokyuzuOge gokyuzu[MAX_GOKYUZU]` ve `float oncekiKameraX` (`OyunuBaslat` içinde `oncekiKameraX = kamera.target.x` ile başlatılır).
- **Tek Parametre ile 3 Uzaklık İpucu (Depth Cues):**
  1. **Parallax Hızı:** Kamera her karede `dxKamera = kamera.target.x - oncekiKameraX` kadar ilerlediğinde nesne `-dxKamera * oge.derinlik` kayar *(uzak nesne yavaş, yakın nesne hızlı akar)*.
  2. **Ölçek (Boyut):** `olcek = 0.35f + 0.65f * oge.derinlik` *(uzaktaki bulut/martı küçük, yakındaki büyük çizilir)*.
  3. **Atmosferik Saydamlık:** `saydamlik = 0.45f + 0.55f * oge.derinlik` *(uzaktakiler `Fade(WHITE, saydamlik)` ile hafifçe sisli/soluk görünür)*.

**2. Başlatma, Güncelleme ve Geri Dönüşüm (Spawn/Recycle — sözde kod):**
```text
GokyuzuBaslat(oyun):
  oncekiKameraX = kamera.target.x
  Her i (0..MAX_GOKYUZU-1) için rastgele ekran X (0..EKRAN_GENISLIGI),
  rastgele Y (25 .. ZEMIN_Y * 0.55), rastgele derinlik (0.20..0.70), rastgele faz
  ve tip (%65 bulut -> DOKU_BULUT_1..3, %35 martı -> derinlik >= 0.45 ise DOKU_MARTI_1, değilse DOKU_MARTI_2) ata.
  *(İsteğe bağlı: diziyi derinlik değerine göre küçükten büyüğe sırala → yakınlar uzakların önünde çizilir!)*

GokyuzuGuncelle(oyun, dt):
  dxKamera = kamera.target.x - oncekiKameraX
  oncekiKameraX = kamera.target.x

  Her oge için:
      oge.konum.x += (-dxKamera * oge.derinlik) + (oge.kendiHizi * dt)

      // Ekranın solundan çıktıysa silme, sağ kenarın dışından yeniden doğur (recycle)
      EĞER oge.konum.x < -200 İSE:
          oge.konum.x = EKRAN_GENISLIGI + GetRandomValue(80, 300)
          oge.konum.y = GetRandomValue(25, (int)(ZEMIN_Y * 0.55f))
          oge.derinlik = GetRandomValue(20, 70) / 100.0f

GokyuzuCiz(oyun):   // ClearBackground sonrası, BeginMode2D ÖNCESİ
  Her oge için:
      // Dikey paralaks: penguen yükseldikçe bulutlar hafifçe aşağı kayar
      cizimY = oge.konum.y - (kamera.target.y - EKRAN_YUKSEKLIGI * 0.5f) * oge.derinlik
      EĞER oge.tip == TIP_KUS İSE:
          cizimY += sinf(GetTime() * 3.0f + oge.faz) * 8.0f * oge.derinlik

      olcek = 0.35f + 0.65f * oge.derinlik
      renk  = Fade(WHITE, 0.45f + 0.55f * oge.derinlik)
      // Not: seagull1.png ve seagull2.png görselleri sağa dönüktür; sola uçuşta (kendiHizi < 0)
      // kaynak dikdörtgeninde width = -doku.width vererek yatay aynalayabilirsiniz.
      DrawTexturePro(dokular[oge.dokuId], ..., olcek, renk)
```

**3. Uçuş İzi (`Vector2 iz[15]` + `int izSayisi` — Bonus):**
`Penguen` yapısına `Vector2 iz[15]` ve `int izSayisi` (`OyunuBaslat` içinde `0`) eklenir. Her `UCUS` karesinde dizi sağa kaydırılır ve `iz[0] = penguen.konum;` yazılır; `PenguenCizdir` içinde `i = 0 .. izSayisi - 1` için `oran = 1.0f - (float)i / 15.0f` ile giderek küçülen ve şeffaflaşan beyaz daireler çizilir *(C'de dizi kaydırma / dairesel tampon pratiği)*.

- **CENG111 Pratiği / Tartışma:** *"Neden uzak nesneleri küçük, yavaş ve hafif saydam çizmek 2D bir ekranda 3D derinlik algısı yaratıyor? Ve diziyi `derinlik` alanına göre küçükten büyüğe sıralamak (Ressam Algoritması / Painter's Algorithm) neyi çözer?"*

---

## 4. Fizik ve Sahne Sabitleri (Koddaki Güncel Değerler)

| Sabit / Alan | Değer | Açıklama |
|---|---|---|
| `EKRAN_GENISLIGI` × `EKRAN_YUKSEKLIGI` | `800` × `600` | Pencere çözünürlüğü |
| `ZEMIN_Y` | `(EKRAN_YUKSEKLIGI - 60)` | Fiziksel zemin çizgisi (`540`) |
| `YERCEKIMI` | `850.0f` | Düşüş ivmesi (`px/s²`) |
| `VURUS_ARALIGI` | `45.0f` | `d ∈ [-1, 1]` pencere yarı-yüksekliği (`px`) |
| `HIZ_CARPANI` | `1000.0f` | Temel vuruş hız ölçeği (`px/s`) |
| `sopaGucu` *(Oyun alanı)* | `2.0f` | Sopa çarpanı (`HIZ_CARPANI * sopaGucu` = `2000 px/s`) |
| `penguen.yaricap` | `40.0f` | Penguen çarpışma yarıçapı (`80×80` çizim) |
| `HAVA_SURTUNMESI` | `0.05f` | Havada yatay sönümleme katsayısı |
| `ZIPLAMA_CARPANI` | `0.65f` | Zemin sekmesinde korunan dikey hız (`%65`) |
| `CARPMA_SURTUNMESI` | `0.85f` | Zemin sekmesinde korunan yatay hız (`%85`) |
| `KAYMA_SURTUNMESI` | `350.0f` | Buzda kayma yavaşlama ivmesi (`px/s²`) |
| `MIN_ZIPLAMA_HIZI` | `120.0f` | Zıplamadan kaymaya geçiş eşiği (`px/s`) |
| `SEALION_MIN_BOOST_Y` | `420.0f` | *(Opsiyonel A)* Deniz aslanı minimum fırlatma hızı (`px/s`) |
| `SEALION_MAX_BOOST_Y` | `700.0f` | *(Opsiyonel A)* Deniz aslanı maksimum fırlatma hızı tavanı (`px/s`) |
| `SEALION_BOOST_X` | `50.0f` | *(Opsiyonel A)* Deniz aslanı ileri hız desteği (`hiz.x * 0.92f + 50.0f`) |
| `SEAL_BOUNCE_Y` | `260.0f` | *(Opsiyonel A)* Fok çarpışması dikey sekme hızı (`px/s`) |
| `SEAL_SLOW_X` | `0.55f` | *(Opsiyonel A)* Fok çarpışması yatay hız çarpanı (`%55` korunur) |
| `SLAM_FORCE` | `600.0f` | *(Opsiyonel B)* Havada dalış dikey hız artışı (`px/s`) |

---

## 5. Genel Hata Kontrol Listesi (Ders ve Öğrenci Pratiği İçin)

### A) C Dili ve Bellek Hataları
1. **Başlatılmamış yerel `struct`:** `Oyun oyun;` yerine `Oyun oyun = { 0 };` yazın; aksi halde `enUzunMesafe`, `nesneler[].aktif` ve sayaçlar çöp değerlerle başlar.
2. **`OyunuBaslat` içinde her şeyi sıfırlama tuzağı:** `*oyun = (Oyun){ 0 };` veya `memset` yaparsanız **`dokular[]` tanıtıcılarını ve `enUzunMesafe` rekorunu da silersiniz!** Yalnızca tur alanlarını (ve `vurus = (Vurus){0}`) sıfırlayın.
3. **Değerle vs işaretçiyle geçirme:** `void X(Oyun oyun)` kopya üzerinde çalışır, değişiklik kalıcı olmaz; daima `Oyun *oyun` kullanın.
4. **Tamsayı bölmesi (`int / int`):** `(sopaY - penguenY) / 45` veya `konum.x / 100` gibi ifadelerde iki taraf da tamsayıysa kesir kaybolur; `45.0f`, `100.0f` kullanın.
5. **`TextFormat` format belirteci uyuşmazlığı:** `float` değeri `%d` ile yazdırmak tanımsız davranıştır (`%.2f` kullanın).
6. **`fabsf(d)` unutulması:** Negatif `d` durumunda `1.0f - 0.5f * d` hızı artırır; mutlaka `fabsf(d)` kullanın.
7. **`#define` makro parantezleri:** `#define ZEMIN_Y EKRAN_YUKSEKLIGI - 60` parantezsiz bırakılırsa `ZEMIN_Y * 0.55f` hatalı hesaplanır; daima `#define ZEMIN_Y (EKRAN_YUKSEKLIGI - 60)` yazın ve sonuna `;` koymayın.

### B) Oyun Döngüsü ve Fizik Hataları
1. **Aynı karede çift durum geçişi:** Durum makinesini ardışık `if` bloklarıyla yazarsanız `BASLANGIC` içinde `SPACE` algılandıktan sonra aynı karede `DUSUS` de `SPACE`'i yakalar; mutlaka `switch (oyun->durum)` kullanın.
2. **`dt` kırpması eksikliği:** `PenguenGuncelle` içinde `if (dt > 0.05f) dt = 0.05f;` yoksa pencere sürüklendiğinde penguen tek karede zeminin altına geçer (tunneling).
3. **`DUSUS` ve `UCUS` zemin sabiti tutarsızlığı:** `DUSUS` ıska kontrolünde `EKRAN_YUKSEKLIGI` yerine mutlaka `ZEMIN_Y` kullanılmalıdır.
4. **Derece / Radyan karışıklığı:** `cosf`/`sinf` **radyan**, `DrawTexturePro` ve `atan2f * RAD2DEG` **derece** bekler (`DEG2RAD` / `RAD2DEG` unutulursa penguen ters yöne fırlar).
5. **Zemin koşulunda `hiz.y >= 0` ve `MIN_ZIPLAMA_HIZI`:** Yukarı fırlarken `hiz.y` sıfırlanmasın diye `hiz.y >= 0` **dış** `if` koşulunda olmalıdır. Zemin temasında önce `konum.y = ZEMIN_Y - yaricap` ile düzeltme yapılmazsa penguen zemine saplanır; `MIN_ZIPLAMA_HIZI` olmazsa tur hiç bitmez.
6. **Aynı engele art arda karelerde çarpma:** Deniz aslanı / fok çarpışmasında hem `hiz.y > 0` hem `!nesne->carpti` kontrolü yapılmazsa tek temas 3–4 kare üst üste tetiklenir.

### C) Raylib, Doku ve Kamera Hataları
1. **`InitWindow` öncesi `LoadTexture`:** OpenGL bağlamı oluşmadan doku yüklenmez; boş/bozuk doku verir.
2. **`DrawTexturePro` `origin` ve dönüş merkezi:** `origin = {0, 0}` ile çizilen bir penguene doğrudan açı (`penguen.aci`) verirseniz sol-üst köşesinden döner; döndürme için `origin = {yaricap, yaricap}` ve `hedef = {konum.x, konum.y, yaricap*2, yaricap*2}` gerekir.
3. **Zemin döşemesinde `basX` hizalaması:** Döngü doğrudan `solSinir`'dan başlatılırsa kamera ilerledikçe doku da kamerayla birlikte kayar; `basX = ((int)(solSinir / w) - 1) * w` ile daima dünya koordinatındaki `w` katlarına hizalanmalıdır.
4. **Katman sırası:** `ClearBackground` → `GokyuzuCiz` (`BeginMode2D` dışı) → `BeginMode2D..EndMode2D` (zemin, platform, karakterler, vuruş halkası) → `BilgiCizdir` (`EndMode2D` sonrası).
5. **Varsayılan font ASCII kısıtı:** Raylib varsayılan fontunda `ç, ğ, ı, İ, ö, ş, ü` `?` çıkar; ders içi `DrawText` metinlerinde ASCII Türkçe kullanın (veya `.ttf` yükleyin).
6. **Çalışma dizini (`cwd`) farkı:** Uygulama başka klasörden çalıştırılırsa `"img/..."` veya `"../BounceBounce/img/..."` bulunamaz; `DokuYukle` içindeki `id == 0` kontrolü hatayı anında gösterir.

### D) WebAssembly (`PLATFORM_WEB`) Hataları
1. **`emscripten_set_main_loop_arg` 4. parametresi:** `0` verilirse `main()` biter, yerel `oyun` bellekten silinir ve tarayıcı çöker; daima `1` verin.
2. **Dosya adlarında büyük/küçük harf duyarlılığı:** Windows'ta `"Img/Polar1.png"` çalışır ama Linux ve WebAssembly'de dosya bulunamaz; tüm yollar birebir küçük harfle yazılmalıdır.

---

## 6. Öğrenciler İçin Ders Sonrası Pratik / Geliştirme Görevleri

Ders bitiminde öğrencilerin kodu kopyalamak yerine kendilerinin deneyebileceği aşamalı pratikler:

- **Kolay:**
  1. Farklı `yerCekimi` ve `sopaGucu` değerleriyle "Ay Yüzeyi" / "Buz Fırtınası" modları (`1`, `2`, `3` tuşlarıyla seçim).
  2. Rüzgar kuvveti ekleme (`UCUS` sırasında `hiz.x += ruzgar * dt`; bulutların akış hızını da rüzgarla ilişkilendirme).
  3. Penguene `penguen.aci = atan2f(hiz.y, hiz.x) * RAD2DEG` ile hız yönünde dönme ve kayarken `0°`'ye yumuşatma (`Lerp`) ekleme.
- **Orta:**
  4. Opsiyonel A'daki sabit havuzu (`nesneler[MAX_NESNE]`) tamamen kendilerinin kodlaması ve fok için "engel" vs "zıplatıcı" davranışını denemesi.
  5. En yüksek skoru (`enUzunMesafe`) `fopen` / `fprintf` / `fscanf` ile `rekor.txt` dosyasına kalıcı kaydetme (C dosya işlemleri pratiği).
- **İleri:**
  6. `iz[15]` uçuş izini $O(n)$ dizi kaydırma yerine **dairesel tampon (ring buffer)** ile $O(1)$ sürede güncelleme.
  7. `gokyuzu[MAX_GOKYUZU]` dizisini `derinlik` alanına göre basit bir sıralama algoritmasıyla (Insertion/Bubble Sort) sıralayıp CENG111 sıralama konusunu oyun içi derinlik sıralamasına (Painter's Algorithm) bağlama.

---

## 7. Görsel Varlıklar ve Atıf Notu (`BounceBounce/img/`)

Klasörde toplam **19 PNG** dosyası bulunur. Karakter görselleri **`1024×1024`**, `ground.png` **`766×239`**, bulut/platform/martı görselleri **`1248×832`** boyutlarında **32-bit RGBA (şeffaf arka planlı) PNG** biçimindedir:

| Dosya Adı | `DokuId` İndeksi | Boyut | Oyundaki Kullanım |
|---|---|---|---|
| `img/polar1.png` | `DOKU_AYI_BEKLE` | `1024×1024` | Kutup ayısı `BASLANGIC` ve bekleme pozu |
| `img/polar2.png` | `DOKU_AYI_HAZIR` | `1024×1024` | Kutup ayısı `DUSUS` hazırlık pozu |
| `img/polar3.png` | `DOKU_AYI_VUR` | `1024×1024` | Kutup ayısı vuruş anı ve sonrası pozu |
| `img/penguinstanding.png` | `DOKU_PENGUEN_DURUS` | `1024×1024` | Penguen `BASLANGIC` pozu (platform üstünde) |
| `img/penguinjumping.png` | `DOKU_PENGUEN_DUSUS` | `1024×1024` | Penguen `DUSUS` pozu |
| `img/penguinflying.png` | `DOKU_PENGUEN_UCUS` | `1024×1024` | Penguen `UCUS` ve kayma ana karesi |
| `img/penguinflying2.png` | *(Bonus)* | `1024×1024` | İstenirse kanat çırpma animasyonu 2. kare |
| `img/ground.png` | `DOKU_ZEMIN` | `766×239` | Kesintisiz kar-buz zemini (yatayda doğrudan art arda basılır) |
| `img/platform1.png` | `DOKU_PLATFORM_1` | `1248×832` | Buz sarkıtlı kar atlama platformu (`BASLANGIC`) |
| `img/platform2.png` | `DOKU_PLATFORM_2` | `1248×832` | Alternatif karlı ahşap/taş atlama platformu |
| `img/sealion1.png` | `DOKU_DENIZ_ASLANI_1` | `1024×1024` | *(Opsiyonel A)* Deniz aslanı trambolin bekleme pozu |
| `img/sealion2.png` | `DOKU_DENIZ_ASLANI_2` | `1024×1024` | *(Opsiyonel A)* Deniz aslanı sekme sonrası tepki pozu |
| `img/seal1.png` | `DOKU_FOK_1` | `1024×1024` | *(Opsiyonel A)* Fok normal pozu |
| `img/seal2.png` | `DOKU_FOK_2` | `1024×1024` | *(Opsiyonel A)* Fok çarpışma sonrası tepki pozu |
| `img/cloud1.png` | `DOKU_BULUT_1` | `1248×832` | *(Opsiyonel D)* Kutup bulutu varyant 1 |
| `img/cloud2.png` | `DOKU_BULUT_2` | `1248×832` | *(Opsiyonel D)* Kutup bulutu varyant 2 |
| `img/cloud3.png` | `DOKU_BULUT_3` | `1248×832` | *(Opsiyonel D)* Kutup bulutu varyant 3 |
| `img/seagull1.png` | `DOKU_MARTI_1` | `1248×832` | *(Opsiyonel D)* Yakın/orta derinlikli tek beyaz martı (sağa dönük) |
| `img/seagull2.png` | `DOKU_MARTI_2` | `1248×832` | *(Opsiyonel D)* Uzak derinlikli 5'li martı sürüsü silueti (sağa dönük) |

### Ses ve Müzik Varlıkları (`BounceBounce/assets/`)

Klasörde toplam **4 ses/müzik** dosyası bulunur (`InitAudioDevice()` sonrası yüklenir, `CloseAudioDevice()` öncesi boşaltılır; döngü içinde müzik için `UpdateMusicStream(muzik)` çağrılır):

| Dosya Adı | Tür / Biçim | Boyut | Oyundaki Kullanım |
|---|---|---|---|
| `assets/jump.wav` | WAV (8-bit, mono, 44.1 kHz) | ~7.3 KB | `BASLANGIC -> DUSUS` atlayış efekti (`LoadSound` / `PlaySound`) |
| `assets/hit.wav` | WAV (8-bit, mono, 44.1 kHz) | ~2.1 KB | Sopayla isabetli vuruş efekti (`LoadSound` / `PlaySound`) |
| `assets/bounce.wav` | WAV (8-bit, mono, 44.1 kHz) | ~7.1 KB | Zemin / deniz aslanı sekme efekti (`LoadSound` / `PlaySound`) |
| `assets/IcyMarioRun.mp3` | MP3 (64 kbps, 48 kHz, stereo) | ~2.9 MB | Arka plan müziği (`LoadMusicStream` / `PlayMusicStream`) |

> **Dikkat:** Linux ve WebAssembly büyük/küçük harf duyarlı olduğu için müzik dosyası kodda birebir `"assets/IcyMarioRun.mp3"` olarak yazılmalıdır.

### Görsel, Müzik ve Ses Üretim / Atıf Notu
> Bu projedeki tüm görsel ve ses varlıkları CENG111 dersinde **yalnızca eğitim amaçlı (ticari olmayan)** kullanılmak üzere üretilmiştir:
> - **Görseller (`BounceBounce/img/`):** **Microsoft Bing Image Generator** ve metin istemleri (prompt) kullanılarak üretilmiş, ardından arka planları şeffaf PNG formatına dönüştürülmüştür (zemin görseli yatayda kesintisiz tekrarlanacak şekilde işlenmiştir).
> - **Arka plan müziği (`BounceBounce/assets/IcyMarioRun.mp3`):** **Suno AI** (`https://suno.com`) ile üretilmiştir.
> - **Ses efektleri (`BounceBounce/assets/jump.wav`, `hit.wav`, `bounce.wav`):** **sfxr** (`https://sfxr.me/`) üzerinden üretilmiştir.
