<p align="right"><a href="README.md">English</a> · <b>Türkçe</b></p>

<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Tidymac ikonu">
</p>

<h1 align="center">Tidymac</h1>
<p align="center"><i>Eski adıyla MultiMac.</i></p>

<p align="center">
  <b>Küçük Mac'ler için yerel ve hafif bir bakım uygulaması.</b><br>
  Menü çubuğundan hızlı temizlik, kural bazlı önbellek temizliği, kullanıp bıraktıklarını öğrenen cihaz üstü küçük bir
  model, SpaceSniffer tarzı depolama haritası ve dürüst bir bellek yöneticisi — 8 GB / 256 GB bir MacBook için yazıldı.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-black?logo=apple" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20Silicon-yerel-black" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/SwiftUI-Electron%20yok-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/RAM-~55%20MB-brightgreen" alt="~55 MB RAM">
  <img src="https://img.shields.io/badge/CPU-bo%C5%9Ftayken%20%3C%251-brightgreen" alt="Boştayken <%1 CPU">
  <img src="https://img.shields.io/badge/Xcode-gerekmez-blue" alt="Xcode gerekmez">
  <a href="LICENSE"><img src="https://img.shields.io/badge/lisans-MIT-blue" alt="MIT lisansı"></a>
</p>

<p align="center">
  <img src="docs/images/tr/overview.png" width="820" alt="Tidymac Genel Bakış: sağlık özeti, RAM / swap / disk göstergeleri, disk dağılımı ve temizlenebilir alan">
</p>

> [!NOTE]
> Arayüz **Türkçe, İngilizce ve Rusça**. Bu sayfadaki görüntüler Türkçe arayüzü koyu temada gösterir;
> [İngilizce README](README.md) açık temada İngilizce arayüzü gösterir.

---

## İçindekiler

- [Neden?](#neden)
- [Özellikler](#özellikler)
- [Ekran görüntüleri](#ekran-görüntüleri)
- [Otomasyon kuralları](#otomasyon-kuralları)
- [Akıllı Temizlik: nasıl öğrenir?](#akıllı-temizlik-nasıl-öğrenir)
- [RAM: neden "RAM temizleyici" yok?](#ram-neden-ram-temizleyici-yok)
- [Güvenlik modeli](#güvenlik-modeli)
- [Kurulum](#kurulum)
- [Gatekeeper: imzasız uygulamayı açmak](#gatekeeper-imzasız-uygulamayı-açmak)
- [Gerekli izinler](#gerekli-izinler)
- [Kullanım](#kullanım)
- [Nasıl çalışır?](#nasıl-çalışır)
- [Performans](#performans)
- [Sınırlamalar](#sınırlamalar)
- [Kaynaktan derleme](#kaynaktan-derleme)
- [Proje yapısı](#proje-yapısı)
- [Teşekkürler](#teşekkürler)
- [Lisans](#lisans)

---

## Neden?

8 GB RAM / 256 GB SSD bir Mac'te swap neredeyse hep doludur ve disk build kalıntılarıyla dolmaya devam eder:
`node_modules`, `.next`, `.venv`, npm / pip / Homebrew önbellekleri, tarayıcı önbellekleri… macOS'un kendi depolama ekranı
bunların çoğunu *Sistem Verisi* altına toplar; çoğu "temizleyici" uygulama da ağırdır, Electron tabanlıdır ya da sahte
bir "RAM hızlandırma" vaat eder.

Tidymac bunun tersi: alanın ve belleğin tam olarak nereye gittiğini gösteren, **sistem dosyalarına değil yalnızca
önbelleklere** dokunan ve menü çubuğunda sessizce duran küçük, yerel bir uygulama.

## Özellikler

| | |
| --- | --- |
| ⚡ **Menü çubuğundan hızlı temizlik** | Tek tıkla otomasyon kurallarının izin verdiği her şeyi tarar ve siler. Canlı RAM / swap / disk kutuları ve kapatma butonuyla en çok bellek kullanan uygulamalar. Varsayılan olarak yalnızca simge; çentiğin arkasında kaybolmaz. |
| 📊 **Genel Bakış** | Nedenleriyle sağlık özeti, büyük RAM / swap / disk göstergeleri, *disk nereye gidiyor?* (Kütüphane, Uygulamalar, Projeler, geliştirici araçları, İndirilenler…), kategori ve kipe göre temizlenebilir alan, bellek dağılımı, en büyük projeler ve çalışan dev server'lar. **Her yüzde tıklanabilir** ve doğru ekranı, filtrelenmiş olarak açar. |
| 🧩 **Cihaz üstünde yapay zekâ modeli** | İnce ayarlı bir Qwen3.5-0.8B (LoRA, Q4_K_M, ~535 MB) uygulamanın içinde gelir ve llama.cpp ile tamamen senin Mac'inde çalışır. Her yolu değerlendirir (ne olduğu, kişisel olup olmadığı, silinip silinemeyeceği) ve nedenini söyler. Kısa ömürlü bir yardımcı süreçte çalışır, son cevabından 30 sn sonra kapanır (çalışırken ~200 MB). Son söz her zaman sabit bir güvenlik kapısında: model ne derse desin kişisel ve sistem dosyaları asla "silinebilir" sayılmaz. |
| 💬 **Modele geri bildirim** | Her kararın yanında bir geri bildirim düğmesi var; modelin emin olmadıkları sarı **!** ile işaretlenir. *Gereksiz* ya da *önemli* de: *önemli* her zaman kazanır, *silinebilir* tekrar kontrol edilir (kullanımda mı, uygulaması kurulu mu, içinde fotoğraf, video ya da belge var mı) ve katılan ya da nedenini açıklayan bir cevap gelir. Kararların sonraki taramada hatırlanır. |
| 🧹 **Detaylı temizlik** | Uygulama önbellekleri, geliştirici önbellekleri, proje build kalıntıları, Xcode, günlükler, İndirilenler, büyük ve eski dosyalar, Çöp Kutusu. **Normal tarama** ya da **Yapay zekâ taraması** (model en büyük 80 öğeyi inceler ve ilk seçimi yapar; son karar senin). *Güvenli / Dengeli / Agresif / Yapay zekâ* kipleri, proje görünümü, arama, boyut ve yaş filtreleri, sıralama, alt klasörleri tek tek seçme, kalıcı silme veya Çöp Kutusuna taşıma. Silerken ortada açılan **Temizleniyor…** kartı öğe öğe ilerlemeyi ve açılan alanı, ardından yeniden taramayı gösterir. |
| 🗺️ **Depolama haritası** | Tüm diskin, ev klasörünün veya herhangi bir klasörün SpaceSniffer tarzı iç içe treemap'i. Renkli güvenlik işaretleri (sistem / dikkat / silinebilir / senin) ve korunan bir şeyi silmeden önce güçlü uyarı. Mühürlü **macOS sistem birimi** (`/System`, `/usr`…) ayrı ve silinemez bir blok olarak görünür; yalnızca root'un okuyabildiği klasörler (`/private/var/db`…) **Yönetici Olarak Tara** ile ölçülür (tek bir macOS parola penceresi, yalnızca okuma). |
| 🧠 **Bellek yöneticisi** | Yardımcı süreçleriyle gruplanmış uygulamalar, 30 dakikalık RAM ve swap grafiği, korunan uygulamalar, swap yüzdesi, kritik baskı ve sınırı aşan uygulamalar için uyarılar. Sade dilli **swap yorumu** swap'in gerçekten sorun olup olmadığını ve belleği geri almak için uzun süredir açık hangi uygulamayı **yeniden başlatman** gerektiğini söyler. Her tuşun üzerinde ne yaptığı yazar: *Yeniden Başlat*, *Kapat*, *Zorla Kapat*. Bellek, Etkinlik Monitörü gibi 1024 tabanlı birimle gösterilir; 8 GB RAM *8 GB* yazar. |
| 🛰️ **Dev server bulucu** | TCP portu dinleyen her süreç; proje klasörü, port (`localhost`'u açar), çalışma süresi ve bellekle. Üç gün önce unuttuğun `npm run dev`'i bul. |
| 🤖 **Otomasyon** | Tek tek açılıp kapatılabilen sekiz önbellek kuralı, zamanlama, disk azalınca tetikleme, *ne silinir?* önizlemesi bellek sıkıştığında senin seçtiğin uygulamaları kapatan isteğe bağlı RAM rahatlatma ve **Akıllı kip**: temizliği öğrenen modele bırak, yalnızca çok emin olduklarını temizlesin. |
| ✨ **Akıllı Temizlik** | Cihaz üstünde, yalnızca senin kararlarınla eğitilen bir model (lojistik model + küçük bir sinir ağı) kullanıp bıraktıklarını sıralar: boştaki projelerin `node_modules`'ı, sildiğin uygulamaların kalıntıları, eski Playwright / Node / Python / Homebrew / cihaz sembolü sürümleri, bir kere denediğin yapay zeka modelleri. Her öneri *neden* önerildiğini ve ne kadar emin olduğunu söyler. Temizlediklerinden, gizlediklerinden ve temizlenen klasörlerin geri dolup dolmadığından öğrenir; kararlarını uygulama, proje ve klasör bazında hatırlar. Hemen geri dolan önbellekleri "temizlemeye değmez" diye ayırır, eski ama önemli dosyaları asla önermez. |
| 🗑️ **Kaldırıcı** | Bir uygulamayı *bütün verileriyle* kaldırır: uygulamanın kendisi, Application Support, önbellekler, ayarlar, korumalı alan ve grup klasörleri, çerezler ve web verisi, pencere durumu, günlükler ve çökme raporları, başlangıç ajanları / servisleri ve yardımcı araçlar; hem senin hem sistem kütüphanesinde. Yalnızca adıyla eşleşenler gösterilir ama seçili gelmez; sistem genelindekiler için bir kez yönetici parolası istenir. Önceden sildiğin uygulamaların kalıntılarını da listeler. Apple uygulamaları hiç sunulmaz. **Tam kaldır** gizli yerlere de bakar (macOS'un `/var/folders` içindeki kullanıcı önbellekleri, `~/.config`, `~/.cache`, `/Users/Shared`, yedek kopyalar, uygulamanın başka kopyaları, İndirilenler'deki kurulum dosyaları) ve bulunanları model inceler. *Tümünü seç* hepsini bir kerede seçer. |
| 🛡️ **Asla dokunma listesi** | Bir öğeye veya projenin tamamına sağ tıklayıp kalıcı olarak hariç tut. Her tarama, kip, otomasyon ve silme motorunun kendisi buna uyar. |
| 🌓 **Cam görünüm: Açık, Koyu veya Sistem** | Yumuşak mor, pembe ve turkuaz bir zemin üstünde buzlu cam kartlar ve yarı saydam kenar çubuğu; ana eylemler için degrade butonlar. Zemin bir kez çizilir, sonra yalnızca ölçeklenir. Tema *Ayarlar › Görünüm ve dil* bölümünden seçilir. Kenar çubuğu kaybolmak yerine çerçeveli ince bir simge rayına daralır. |
| 🌐 **Türkçe, İngilizce ve Rusça** | Mac'in diline uyar (macOS Türkçe veya Rusçaysa o dil, değilse İngilizce); Ayarlar'dan istediğin an değiştirilebilir, yeniden başlatma gerekmez. |
| 🪶 **Hafif ve akıcı** | Yerel SwiftUI, ~55 MB RAM, boştayken < %1 CPU. Sayfalar ekranın tam yenileme hızında kayar: kartların arkasında canlı bulanıklık yok, ağır taramalar sırayla ve düşük öncelikte çalışır, kaydırırken üzerine gelme efektleri durur. Root yok, ayrıcalıklı yardımcı yok, arka plan servisi yok; yapay zekâ modeli yalnızca çalışırken yüklenir. Xcode olmadan derlenir. |

## Ekran görüntüleri

### Menü çubuğu

<p align="center">
  <img src="docs/images/tr/menubar.png" width="380" alt="Tidymac menü paneli: RAM, swap ve disk halkaları, Hızlı Temizlik, bellek önerisi ve en çok bellek kullanan uygulamalar">
</p>

Bellek baskısı yükselince menü çubuğundaki ikon uyarı simgesine dönüşür. Panelde RAM / swap / disk (her kutu ilgili
ekranı açar), son çalışmanın sonucuyla **Hızlı Temizlik**, sade bir bellek önerisi ve RAM payıyla birlikte en çok
bellek kullanan uygulamalar var. Swap çalkantılıysa veya bellek sıkışıksa, en çok yer açacak uygulamayı tek tıkla
yeniden başlatan küçük bir yorum kartı çıkar. Satırın üzerine gelince uygulamayı kapatabilir, tıklayınca ayrıntısını açabilirsin.

### Genel Bakış

En üstteki görüntü. *Disk nereye gidiyor?* ana klasörleri ölçer ve her birini diskin yüzdesi olarak gösterir;
*Temizlenebilir alan* her kipin ne kadar yer açacağını gösterir. Bir satıra tıklayınca tam o öğe için depolama
haritasına veya temizlik listesine gidersin.

### Detaylı temizlik

<p align="center">
  <img src="docs/images/tr/cleanup.png" width="820" alt="Kategori çubuğu, kipler, filtreler ve kategorilerle detaylı temizlik ekranı">
</p>

- **Kip:** *Güvenli* (yalnızca otomasyona uygun önbellekler) · *Dengeli* (+ Xcode verisi, kurulum dosyaları, 30+ gündür
  dokunulmayan projelerin kalıntıları) · *Agresif* (+ tüm `node_modules`, `.venv`, build çıktıları ve Çöp Kutusu;
  kullanımdaki öğeler, eski indirmeler, büyük dosyalar ve tanınmayan veriler asla).
- **Kategoriler / Projeler:** kategoriye veya projeye göre (`node_modules + .next + dist`) gruplama.
- **Otomatik** etiketi: bu öğe otomasyon tarafından da temizlenir.

### Depolama haritası

<p align="center">
  <img src="docs/images/tr/storage.png" width="820" alt="Depolama haritası: Projeler klasörünün iç içe treemap'i, inceleme paneli ve boyut listesi">
</p>

Her blok bir klasör veya dosya; büyüklüğü kapladığı alanla orantılı. Çift tıklayınca içine girersin, üstteki yol
çubuğuyla geri dönersin. Renkler: 🟩 silinebilir (önbellekler, `node_modules`…) · 🟦 senin dosyaların ·
🟧 dikkat (uygulama verisi / ayarlar) · 🟥 sistem veya korunan. İnceleme paneli rengin nedenini, Finder / silme
işlemlerini ve klasörün içeriğini gösterir.

### Bellek

<p align="center">
  <img src="docs/images/tr/memory.png" width="820" alt="Bellek ekranı: yeniden başlat tuşlu swap yorumu, dağılım, 30 dakikalık grafik, dev server'lar ve uygulama listesi">
</p>

En üstteki kart durumu sade bir dille yorumlar:

| Kart | Ne zaman | Ne önerir |
| --- | --- | --- |
| **Swap çalkantılı** | Son 5 dakikada swap'e ~0,75 GB'tan fazla veri girip çıktı | Şimdi bir şey kapat veya yeniden başlat; Mac'i takılatan budur |
| **Bellek sıkışık** | Bellek baskısı normal değil | 3 saatten uzun süredir açık en büyük uygulamayı yeniden başlat |
| **Swap durgun** | Swap kullanılıyor ama hareket etmiyor | Hiçbir şey; diskte bekleyen boşta sayfalar Mac'i yavaşlatmaz |

Her tuş ne yaptığını söyler, geri alınamayanlar kırmızıdır. Uygulama tuşları satırın üzerine gelince görünür; uzun süreç listesi böylece hafif kalır:

| Tuş | Nerede | Ne yapar |
| --- | --- | --- |
| **Yeniden Başlat** | Uygulamalar | Uygulamayı düzgünce kapatır, çıkmasını bekler, arka planda yeniden açar. Belleği sıfırdan başlar, swap'teki sayfaları atılır |
| **Kapat** | Uygulamalar | ⌘Q gibi uygulamadan kapanmasını ister; kaydedilmemiş belgeler için yine sorabilir |
| **Zorla Kapat** | Uygulamalar | Uygulamayı ve yardımcılarını anında öldürür (onay ister; kaydedilmemiş iş kaybolur) |
| **Sonlandır** | Tek bir yardımcı süreç | Yalnızca o süreci sonlandırır |
| **Durdur** / **Zorla Durdur** | Dev server'lar | Sunucuyu `SIGTERM` ile durdurur / `SIGKILL` ile öldürür |

### Otomasyon

<p align="center">
  <img src="docs/images/tr/automation.png" width="820" alt="Otomasyon ekranı: soru-cevap kurallı görev kartları, boyutlu kural kutucukları, Akıllı kip ve katlanan bölümler">
</p>

Sekmede üç iş var; her biri tek açma/kapama anahtarı ve sade bir soru-cevap kuralı olan bir kart:

- **Önbellekleri kendiliğinden temizle:** *Ne zaman?* (her saat … her hafta ya da zamanlama yok) · *Disk dolarsa?* (boş alan 5–50 GB'ın altına inince hemen temizle) · *Neler temizlensin?* (her birinin ne kadar yer açacağını gösteren kutucuklar; üzerine gelince ayrıntısı çıkar). Alt satır bir sonraki çalışmayı ve son yapılanı söyler; **Ne silinir?** tam listeyi gösterir, **Şimdi çalıştır** hemen uygular.
- **Akıllı kip: temizliği modele bırak:** *Ne sıklıkla?* (her gün, 3 günde bir, her hafta) · *Ne kadar emin olsun?* (%80 / %90 / %95). Yalnızca yeniden oluşturulabilen ve hem lojistik modelin hem sinir ağının eşiği geçtiği öğeleri temizler; kişisel dosya türlerine, açık uygulamalara ve üzerinde çalıştığın projelere dokunmaz. Model senin 10 kararını görmeden hiçbir şey yapmaz. **Ne silinir?** öğeleri güven yüzdeleriyle listeler.
- **Bellek sıkışınca uygulama kapat:** *Ne zaman?* (baskı yüksek / kritik / swap %X dolunca, N dakika sürerse) · *Hangi uygulamalar?* (senin listen) · *Hangileri kapansın?* (yalnızca N dakikadır kullanmadıkların). Alt satır koşulun şu an sağlanıp sağlanmadığını ve sırada kimin olduğunu gösterir.

*Asla dokunulmayanlar*, *Gelişmiş* (bildirimler, açık uygulamalar, günlük yaşı, bekleme süresi) ve *Geçmiş* gerekene kadar kapalı durur. Tüm işler **varsayılan olarak kapalı**.

### Kaldırıcı

<p align="center">
  <img src="docs/images/tr/uninstall.png" width="820" alt="Kaldırıcı: solda boyutlarıyla kurulu uygulamalar, sağda seçilen uygulamaya ait her şey">
</p>

- **Sol:** kurulu uygulamalar (Apple'ın kendi uygulamaları ve Tidymac hariç), boyut ve son kullanımla; sıralanabilir ve
  aranabilir. Altında **silinmiş uygulamaların kalıntıları**: uygulaması artık kurulu olmayan veri klasörleri.
- **Sağ:** seçilen uygulamaya ait her şey, gruplanmış olarak: uygulama, uygulama verisi, önbellekler, ayarlar, korumalı
  alanlar, paylaşılan grup verisi, web verisi ve çerezler, pencere durumu, günlükler ve çökme raporları, başlangıç ajanları /
  servisleri, yardımcı araçlar. Uygulama kimliğiyle eşleşenler seçili gelir. Yalnızca uygulamanın adıyla eşleşen klasörler
  (ör. `~/Library/Application Support/Code`, `~/.vscode`) *Ad eşleşmesi* etiketiyle gösterilir ve işaretlemek sana kalır;
  aynı adı, geliştirici grubunu ya da üretici klasörünü paylaşan başka bir kurulu uygulama varsa hiç önerilmez.
- **Kaldır:** açık uygulama önce kapatılır, başlangıç ajanları durdurulur, sonra hepsi Çöp Kutusu'na taşınır (ya da kalıcı
  silinir). `/Library` içinde root gerektirenler tek bir yönetici parolası penceresinden sonra silinir. Son bir güvenlik kapısı
  silmeden hemen önce her yolu yeniden kontrol eder.

### Akıllı Temizlik

<p align="center">
  <img src="docs/images/tr/smart.png" width="820" alt="Akıllı Temizlik: neye dikkat ettiğini gösteren model kartı ve nedenleri ile güven çubuklu öneriler">
</p>

- **Model kartı:** hâlâ başlangıç bilgisiyle mi çalıştığı yoksa öğrenmeye mi başladığı, kaç klasörü izlediği, kaç
  kararından öğrendiği, boyutu ve *neye dikkat ettiği*: en güçlü ağırlıkları (mor öneri olasılığını artırır, turuncu
  azaltır). *Öğrenileni sıfırla* başlangıç ağırlıklarına döner.
- **Kullanılıp bırakılanlar:** öneriler. Her satırda bir neden (*Proje 73 gündür boşta*, *Uygulaması artık yüklü
  değil*), güven çubuğu, boyut ve üzerine gelince **Önerme** ile Finder tuşu var. Homebrew ve Ollama kendi araçlarıyla
  silinir; bu satırlarda kutucuk yerine **Komutu kopyala** (`brew cleanup`, `ollama rm …`) çıkar.
- **Son temizlikten bu yana ne doldu:** modelden bağımsız. Her temizlikten sonra (hangi ekrandan olursa olsun, otomatikler
  dahil) ev klasöründeki (üç seviye) ve Uygulamalar'daki klasör boyutları arka planda kaydedilir; bu kart onları bugünle
  karşılaştırır, 50 MB'tan fazla büyüyen klasörleri asıl sorumlu en alt klasöre inerek listeler ve o zamandan beri ne
  kadar boş alan kaybettiğini söyler. Her satır depolama haritasında ya da Finder'da açılır.
- **Hızlı geri dolanlar · temizlemeye değmez:** son temizlikten birkaç gün sonra geri dolan önbellekler.
- **Dokunulmayan ama önemli görünenler:** belge, fotoğraf veya kod içeren eski klasörler, hiç kabul etmediğin türler ve
  yalnızca bilgi olanlar: 120+ gündür açılmamış uygulamalar, iPhone yedekleri ve Mail ekleri. Asla önerilmez.

## Otomasyon kuralları

Tüm otomatik davranış **Otomasyon** sekmesinde ve her kural kapatılabilir:

| Kural | Ne siler |
| --- | --- |
| Uygulama önbellekleri | `~/Library/Caches` altındaki üçüncü parti önbellekler (Apple'ınkiler asla) |
| Tarayıcı ve Electron önbellekleri | Chrome, Brave, Edge, Arc, Vivaldi, VS Code, Slack, Discord… için yalnızca `Cache`, `Code Cache`, `GPUCache`, `ShaderCache`, `Service Worker` önbellekleri ve `Crashpad/completed`. **Geçmiş, çerez ve şifrelere asla dokunulmaz.** |
| Geliştirici araç önbellekleri | eslint, prettier, vite, webpack, prisma, typescript, node-gyp, go-build, expo, Android build önbelleği, kube, docker buildx… (~40 araç) |
| Paket yöneticisi indirmeleri | npm, yarn, pnpm, pip, uv, poetry, Homebrew, CocoaPods, Cargo, gem, composer |
| Proje framework önbellekleri | `.next`, `.turbo`, `.parcel-cache`, `.svelte-kit`, `.pytest_cache`, `.mypy_cache` — projede süreç çalışıyorsa atlanır |
| Xcode ve simülatör önbellekleri | DerivedData, CoreSimulator önbellekleri, SwiftUI önizlemeleri — Xcode veya Simülatör açıkken atlanır |
| Eski günlükler ve çökme raporları | `~/Library/Logs` içinde N günden eski dosyalar (varsayılan 7) |
| Eski kayıtlı pencere durumları | `~/Library/Saved Application State` içinde 30 günden eskiler |

- Saatte birden haftada bire zamanlama ve *boş alan X GB'ın altına düşünce hemen temizle*.
- *Açık uygulamaların önbelleklerini atla* (varsayılan açık).
- **Önizleme**, hiçbir şey silmeden tam olarak neyin ve ne kadarının silineceğini listeler.

**Asla otomatik silinmeyenler:** sistem klasörleri, Apple önbellekleri, uygulama verisi ve ayarları, tarayıcı
geçmişi / çerezleri / şifreleri, `node_modules`, `.venv`, İndirilenler, büyük dosyalar, Çöp Kutusu ve *Asla dokunma*
listen.

## Akıllı Temizlik: nasıl öğrenir?

İki model var; ikisi de yalnızca senin Mac'inde, senin kararlarınla eğitilir. Core ML, indirme ya da bulut yok.

- **Lojistik regresyon:** yaklaşık 15 ağırlık ve her öneri türü için bir başlangıç sabiti. Elle ayarlanmış ağırlıklarla
  başladığı için ilk günden makul öneri verir, her kararda küçük bir adım öğrenir ve *neden* satırını yazar.
- **Sinir ağı:** 29 girdi → 32 → 16 → 1. Girdiler aynı özellikler, öneri türü ve dört hafıza girdisidir: bu türü ne
  sıklıkla kabul ettiğin, aynı uygulama / proje / klasörden gelenleri ne sıklıkla kabul ettiğin, o grup için ne kadar
  kanıt olduğu ve diskin ne kadar dolu olduğu. Her karar bir örnek arşivinde tutulur (en çok 40.000, yaklaşık 7 MB) ve
  ağ her karardan sonra hepsiyle yeniden eğitilir (bir saniyenin çok altında). Nihai puandaki payı örnek sayısıyla artar
  (en çok %75); iki yönde de kararın olana kadar sıfırdır.

| Parça | Ne |
| --- | --- |
| Özellikler | Kaç gündür değişmedi, kaç gündür açılmadı (veya *bilinmiyor*), boyut, bu haftaki büyüme, *hızla büyüyüp durması*, *temizlendikten sonra geri dolması*, uygulaması silinmiş / açık, proje boşta / projede iş sürüyor, daha yeni sürümü var, yeniden indirilebilir, daha önce temizlemişsin |
| Başlangıç | Temizlik kurallarından elle ayarlanmış ağırlıklar; ilk günden makul öneriler verir |
| Neyden öğrenir | Öneriyi temizlemen (evet) · **Önerme** (hayır, o yol susturulur) · temizlenen klasörün 7 gün içinde geri dolması (hayır) · 30 gün boyunca geri gelmemesi (evet) · **Detaylı Temizlik**'te sildiklerin (evet) ve **depolama haritası**ndan sildiklerin (evet, biraz daha zayıf) · kipin seçip senin bilerek kaldırdığın öğeler (zayıf bir hayır) |
| Korkuluklar | Her güncelleme küçüktür ve başlangıç ağırlıklarına doğru geri çekilir; tek bir tıklama modeli bozamaz |
| Bellek | Lojistik model ~1 KB, sinir ağı ~18 KB, örnek arşivi en çok ~7 MB; boyut geçmişi (yol başına en fazla 45 ölçüm) birkaç on KB. Yalnızca analiz ve öğrenme sırasında yüklenir |
| Ne zaman çalışır | Sekmeyi açınca (en fazla 6 saatte bir), normal ve hızlı temizliklerden sonra ve otomasyon kontrolüyle arka planda günde bir kez. Arka plan servisi yok |
| Açıklamalar | Neden satırı, puanı en çok yükselten özelliklerden üretilir |

Normal temizlik taramasının ötesinde baktığı yerler:

- **Silinmiş uygulama kalıntıları:** Application Support, Caches, HTTPStorages, WebKit, Logs ve Saved Application State
  içinde uygulaması artık yüklü olmayan ve 30+ gündür dokunulmayan ters alan adlı klasörler (`com.firma.uygulama`).
  Uygulama adıyla adlandırılmış klasörler (`Spotify`) belirsiz olduğu için atlanır; `~/Library/Containers` okumak macOS
  gizlilik izni istediği için taranmaz.
- **Eski sürümler:** daha yeni revizyonu olan Playwright tarayıcıları, nvm Node ve pyenv Python sürümleri (varsayılan /
  genel sürüm, projelerindeki `.nvmrc` / `.python-version` dosyalarında anılanlar ve içinde sanal ortam olan pyenv
  sürümleri korunur), eski iOS sürümlerinin Xcode cihaz sembolleri, çalışma ortamı silinmiş simülatörler, Homebrew
  Cellar'daki eski sürümler.
- **Yapay zeka modelleri:** Hugging Face modelleri ve veri setleri, LM Studio, Whisper, PyTorch Hub ve Ollama modelleri.
- **Yalnızca bilgi:** 120+ gündür açılmamış uygulamalar (macOS'un *son kullanılma* tarihinden), iPhone yedekleri, Mail
  ekleri (Tam Disk Erişimi varsa).

macOS'un *son kullanılma* tarihi her zaman güncellenmez; yoksa *bilinmiyor* sayılır, asla *hiç kullanılmamış* değil.
*Hızla büyüyüp durma* ve *hızla geri dolma* sinyallerinin işe yaraması için bir iki haftalık geçmiş gerekir.

## RAM: neden "RAM temizleyici" yok?

`purge` gibi komutlar yalnızca macOS'un bir uygulama belleğe ihtiyaç duyduğu an zaten kendisi boşalttığı dosya
önbelleğini siler; root ister ve sistemi bir süre yavaşlatır. Sanal belleğe doğrudan müdahale etmek de sistemi
çökertme riski taşır.

Gerçekten bellek açmanın tek güvenli yolu kullanmadığın uygulamaları kapatmak. Tidymac bunu kolaylaştırır ve
istersen otomatikleştirir:

- **Gör:** baskı, swap, 30 dakikalık grafik ve tüm yardımcı süreçleriyle gruplanmış uygulamalar.
- **Müdahale et:** menü çubuğundan veya Bellek sekmesinden yeniden başlat, kapat / zorla kapat; unutulan dev server'ları durdur.
- **RAM rahatlatma (varsayılan kapalı):** bellek baskısı (veya swap) *N* dakika yüksek kalırsa, *senin* listene
  eklediğin ve en az *M* dakikadır arka planda olan uygulamaları düzgünce kapatır. Uygulamalar kaydedilmemiş belgeler
  için yine sorabilir; öndeki uygulama ve korunan uygulamalar asla kapatılmaz; her işlem kaydedilir ve bildirim
  gönderebilir.

### Swap tekrar RAM'e alınabilir mi?

Bir uygulamadan alınamaz, güvenli bir yolu da yok. macOS swap'e atılmış belleği ancak sahibi olan süreç ona tekrar
dokunduğunda RAM'e geri getirir; bunu zorlayan herkese açık bir API yok. Pager'ı kapatmak ya da sayfalamayı tetiklemek için
bellek doldurmak gibi hileler root ister ve durumu kötüleştirir. Hareketsiz duran swap disk alanı dışında hiçbir şeye
mal olmaz.

İşe yarayan: **swap'in sahibi olan uygulamayı yeniden başlatmak.** Swap'teki sayfaları atılır ve uygulama daha küçük,
taze bir bellekle geri gelir. Swap yorum kartı en iyi adayı (3 saatten uzun süredir açık en büyük uygulama) gösterir,
**Yeniden Başlat** bunu tek tıkla yapar. macOS'u yeniden başlatmak swap'i tamamen temizler.

## Güvenlik modeli

Tidymac şüphede kalınca silmez:

1. **İzin listesi.** Otomasyon yalnızca bilinen önbellek konumlarını siler ve klasörlerin kendisini değil *içeriğini*
   siler.
2. **Kullanımda koruması.** Açık uygulamaların önbellekleri, Xcode açıkken DerivedData ve dev server çalışırken
   `.next` atlanır.
3. **Silme motorunda son kapı.** Yalnızca ev klasörü içindeki yollar silinebilir; üst düzey klasörler (`~/Library`,
   `~/Documents`, …) asla bütün olarak silinmez; *Asla dokunma* yolları silmeden hemen önce yeniden kontrol edilir ve
   hariç tutulan bir yol içeren klasör silinmez.
4. Günlükler ve pencere durumları için **yaş sınırları**.
5. Depolama haritasındaki **güvenlik sınıflandırıcısı**, sistem, uygulama verisi ve kişisel yolları silmeden önce işaretler.
6. **Akıllı Temizlik, Akıllı kip açılmadıkça yalnızca önerir.** Önerileri yalnızca silme motorunun son kapısının izin
   verdiği yollardan gelir, kişisel görünen klasörler asla önerilmez ve sen onaylamadan hiçbir şey silinmez. Akıllı kip
   yalnızca iki modelin de emin olduğu, yeniden oluşturulabilen öğeleri ve ancak en az 10 kararından sonra siler; kendi
   temizlikleri senin kararın sayılmaz, yalnızca sonuçları (geri doldu mu?) öğrenilir.

## Kurulum

### İndir (en kolayı)

1. [Son sürümden](https://github.com/dormhi/tidymac/releases/latest) `Tidymac-<sürüm>.dmg` dosyasını indir.
2. Aç ve **Tidymac**'i **Applications** (Uygulamalar) klasörüne sürükle.
3. Uygulama notarize edilmediği için ilk açılış engellenir. *Sistem Ayarları › Gizlilik ve Güvenlik*'i aç, aşağı
   kaydır ve **Yine de Aç**'a tıkla (aşağıdaki [Gatekeeper](#gatekeeper-imzasız-uygulamayı-açmak) bölümüne bak).

macOS 15 Sequoia veya üstü ve Apple silicon gerekir. Yapay zekâ modeli uygulamanın içinde olduğu için indirme yaklaşık 535 MB.

### Derlemek için gereksinimler

- macOS 15 Sequoia veya üstü, Apple silicon
- Xcode **Command Line Tools** (`xcode-select --install`). Xcode'un kendisi **gerekmez**.

### Derle ve kur

```bash
git clone https://github.com/dormhi/tidymac.git
cd tidymac
./scripts/build.sh --install
```

Bu komut uygulamayı derler, `/Applications/Tidymac.app`'e kopyalar ve başlatır. Ana pencere açılır, ikon menü
çubuğunda belirir; Dock'ta tutmak için *sağ tık › Seçenekler › Dock'ta Tut*.

<p align="center"><img src="docs/images/dock-icon.jpg" width="110" alt="Dock'ta Tidymac ikonu"></p>

## Gatekeeper: imzasız uygulamayı açmak

Tidymac ad-hoc imzalıdır ve notarize edilmemiştir. Kendin derlediğinde normal açılır. Sürüm DMG'sinden kurarsan
ya da başka bir Mac'ten derlenmiş `Tidymac.app` kopyalarsan ve macOS *açılamıyor* derse:

1. *Sistem Ayarları › Gizlilik ve Güvenlik* → aşağı kaydır → **Yine de Aç**, ya da
2. karantina işaretini kaldır:

```bash
xattr -dr com.apple.quarantine /Applications/Tidymac.app
```

## Gerekli izinler

- **Tam Disk Erişimi** (önerilir), depolama haritasının tüm diski okuyabilmesi için:
  *Sistem Ayarları › Gizlilik ve Güvenlik › Tam Disk Erişimi* → `/Applications/Tidymac.app`'i ekle, sonra yeniden başlat.
- **Bildirimler**: otomatik temizlik, bellek uyarıları ve RAM rahatlatma için.
- Tarama sırasında macOS bir kez Masaüstü, Belgeler, İndirilenler veya diğer uygulamaların verisi için izin isteyebilir.

## Kullanım

| Nerede | Ne |
| --- | --- |
| `⌘1` … `⌘8` | Genel Bakış, Temizlik, Kaldırıcı, Depolama, Bellek, Otomasyon, Akıllı Temizlik, Ayarlar |
| `⌃⌘S` veya kenar çubuğu tuşu | Kenar çubuğunu simge rayına daralt ve geri aç |
| Menü çubuğu › **Hızlı Temizlik** | Otomasyon kurallarını şimdi çalıştır |
| Genel Bakış | Herhangi bir yüzdeye tıkla; o öğe depolama haritasında veya temizlik listesinde açılır |
| Temizlik | Bir kip seç veya öğeleri işaretle, sonra **Temizle**. Sağ tık › *Asla dokunma* |
| Kaldırıcı | Bir uygulama seç, bulunanlara bak, **Kaldır** · silinmiş uygulamaların kalıntıları uygulamaların altında listelenir |
| Depolama | *Tüm Disk / Ev Klasörü / Klasör…* seç, tara, bloklara çift tıklayarak içine gir |
| Bellek | *Yeniden Başlat* uygulamayı yeniden başlatır, *Kapat* kapatır, *Zorla Kapat* zorla kapatır. Uygulamaya sağ tık › korunanlara ekle. *Durdur* bir dev server'ı kapatır |
| Otomasyon | Bir işi aç, sorularını yanıtla, temizlenecekleri kutucuklara tıklayarak seç. **Ne silinir?** önizler, **Şimdi çalıştır** uygular |
| Akıllı Temizlik | Önerileri işaretle ve **Seçilenleri temizle**, ya da **Önerme** diyerek öğret. **Yeniden analiz et** yeniden tarar |
| Ayarlar | Proje klasörleri, kullanılmayan proje eşiği, büyük/eski dosya eşikleri, uyarılar, korunan uygulamalar, menü çubuğu görünümü, girişte başlatma |

## Nasıl çalışır?

| Veri | Kaynak |
| --- | --- |
| Kullanılan bellek, wired, sıkıştırılmış, önbellek | `host_statistics64` — Etkinlik Monitörü ile aynı formül; Etkinlik Monitörü gibi 1024 tabanlı birimle gösterilir (disk boyutları Finder gibi 1000 tabanlı) |
| Swap | `sysctl vm.swapusage` |
| Bellek baskısı | `sysctl kern.memorystatus_vm_pressure_level` |
| Uygulama başına bellek | `proc_pid_rusage` (`phys_footprint`); XPC yardımcıları (ör. WebKit sekmeleri) `responsibility_get_pid_responsible_for_pid` ile sahibine yazılır |
| Dinlenen portlar / dev server'lar | `proc_pidinfo` + `proc_pidfdinfo` (`lsof` yok), çalışma dizini `PROC_PIDVNODEPATHINFO` ile |
| Klasör boyutları | `fts(3)` ile diskte kaplanan alan (`st_blocks`), sabit bağlantılar bir kez sayılır |
| Boş disk alanı | `URLResourceKey.volumeAvailableCapacity` |
| Son kullanılma tarihi (Akıllı Temizlik) | Spotlight `kMDItemLastUsedDate`; yoksa dosyaların en yeni erişim / değişiklik zamanı |

## Performans

| | |
| --- | --- |
| Bellek | Pencere açıkken ~55 MB (`phys_footprint`) |
| Boştayken CPU | < %1 (3 saniyelik güncellemeler) |
| Temizlik taraması | Önbellekler ve build kalıntıları ~7 sn, büyük dosya aramasıyla ~17 sn |
| Depolama haritası | ~630 bin dosya ~17 sn'de taranır, bellekte ~16 bin düğüm olarak tutulur |
| Akıllı Temizlik | ~60 aday ~12 sn'de analiz edilir; sinir ağı 40.000 örneklik dolu arşivle bile 0,3 sn'nin altında yeniden eğitilir |

Depolama haritasındaki küçük klasörler katlanır ve gerektiğinde yeniden taranır; görünümler yalnızca gösterdikleri
veriyi izler; pencerenin minimum boyut hesabı kesilir, böylece canlı güncellemeler tüm pencereyi yeniden
yerleştirmez; uzun listeler lazy'dir.

## Sınırlamalar

- Akıllı Temizlik'in geri dolan önbellekleri bırakılmış klasörlerden ayırabilmesi için bir iki haftalık geçmiş gerekir.
- Ad-hoc imzalı, notarize edilmemiş; yerelde derlenmek için.
- Root yardımcısı yok: sistem geneli önbellekler (`/Library/Caches`, `/private/var`) gösterilir ama asla temizlenmez.
  Yalnızca root'un okuyabildiği klasörler istenince standart yönetici penceresiyle, yalnızca okunarak ölçülür.
- Yalnızca Apple silicon ve macOS 15+.
- Varsayılan ad-hoc imzayla yeniden derlemek Tam Disk Erişimi'ni sıfırlar; önlemek için sabit bir kimlikle imzala (aşağıda).

## Kaynaktan derleme

```bash
./scripts/build.sh            # → build/app.noindex/Tidymac.app
./scripts/build.sh --install  # ayrıca /Applications'a kopyala ve başlat
./scripts/make-dmg.sh         # kurulum görüntüsü: build/Tidymac-<sürüm>.dmg
DEBUG=1 ./scripts/build.sh    # daha hızlı, optimizasyonsuz derleme
SIGN_IDENTITY="Tidymac Local" ./scripts/build.sh --install   # izinler derlemeler arasında korunsun
./scripts/make-icon.sh        # ikonu yeniden üret (kodda çiziliyor)
```

`build.sh`, `Sources/` içindeki her dosyayı `swiftc` ile derler — Xcode projesi yok, SwiftPM yok —, `.app`'i
`Resources/Info.plist` ve ikonla oluşturur ve imzalar.

### Command Line Tools bozuksa

Bazı CLT güncellemeleri geride eski bir `usr/include/swift/module.modulemap` bırakır; bu, yeni `bridging.modulemap` ile
çakışır (`redefinition of module 'SwiftBridging'`) ve SwiftPM'i de bozar. `build.sh` bunu fark eder ve eski dosyayı bir
VFS overlay ile gizler, `sudo` gerekmez. Kalıcı çözüm:

```bash
sudo rm /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
```

### Hata ayıklama bayrakları

```bash
# Bellek, disk, süreçler, temizlik taraması, kipler, otomasyon önizlemesi, dev server'lar ve depolama taramasını yazdırır.
# Hiçbir şey silmez.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --selftest ~/Projects

# Yalnızca Akıllı Temizlik analizini yazdırır: adaylar, puanlar, bölümler ve nedenler. Hiçbir şey silmez.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --selftest --smart

# Her sekmeyi ve menü panelini PNG olarak kaydeder (bu README'deki görüntüler böyle alındı).
/Applications/Tidymac.app/Contents/MacOS/Tidymac --snapshot /tmp/tidymac-shots

# Ana pencereyi belirli bir sekmede açar (overview, cleanup, storage, memory, automation, smart, settings); `sample` ile ölçüm için.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --tab memory

# Bir sayfayı birkaç saniye kendisi kaydırır ve kare sürelerini yazar (kare, fps, geciken kare, en kötü kare).
/Applications/Tidymac.app/Contents/MacOS/Tidymac --scrolltest overview
```

README ekran görüntüleri `TIDY_DEMO=1` ve örnek projelerle dolu bir klasörü gösteren `-projectRoots '("~/Developer")'`
ile alınır; gerçek proje ve dosya adları görünmez.

## Proje yapısı

```
Sources/Tidymac/
├── App/        Giriş noktası, AppState ve yönlendirme, --selftest / --snapshot
├── Core/       Bellek, disk ve süreç okuyucuları, dev server bulucu, uyarılar, RAM rahatlatma, genel bakış verisi
├── Cleanup/    Modeller ve otomasyon kuralları, tarayıcı, büyük dosya bulucu, silme motoru ve store
├── Uninstall/  Uygulama kaldırıcı: kurulu uygulamalar, veri bulucu (kimlik, ad, ekip, üretici), güvenli silme, kalıntılar
├── Storage/    fts(3) gezgini, disk tarayıcı, sistem birimi ve yönetici taraması, güvenlik sınıflandırıcısı, treemap yerleşimi, depolama store'u
├── Smart/      Akıllı Temizlik: özellikler, lojistik model ve sinir ağı, boyut geçmişi, dedektörler, analiz, akıllı otomasyon
└── UI/         Menü paneli, ana pencere, Genel Bakış, Temizlik, Depolama, Bellek, Otomasyon, Akıllı Temizlik, Ayarlar, tema
Resources/      Info.plist, AppIcon.icns
scripts/        build.sh, make-dmg.sh, make-icon.sh / .swift, toolchain-fix (bozuk CLT için VFS overlay)
docs/images/    README görselleri (İngilizce, açık tema; tr/ altında Türkçe, koyu tema)
```

## Teşekkürler

- Otomasyondaki önbellek hedef listeleri, yaş sınırları ve *sistem dosyası değil önbellek* yaklaşımı tw93'ün
  [Mole](https://github.com/tw93/Mole) (MIT) projesinden ilham aldı. Kod kopyalanmadı; Tidymac bağımsız bir Swift
  uygulamasıdır.
- Treemap yerleşimi: *Squarified Treemaps* — Bruls, Huijsing ve van Wijk.
- Cihaz üzerindeki dil modeli, Alibaba Cloud'un [Qwen3.5-0.8B](https://huggingface.co/Qwen/Qwen3.5-0.8B) modelinin
  ince ayarlı bir sürümüdür (Apache 2.0). [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT) ile çalışır.

## Lisans

Uygulamanın kaynak kodu: [MIT](LICENSE).
Model dosyası bu depoda yer almaz, yalnızca uygulamanın içinde gelir. Temel modelin lisansı ve bildirimler
[Resources/Licenses](Resources/Licenses) klasöründedir.
