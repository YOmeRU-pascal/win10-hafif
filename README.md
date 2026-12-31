# win10-hafif

This repository documents changes observed on one Windows 10 computer and provides scripts to compare or apply a limited subset of them. It makes no unmeasured claims about RAM, CPU, or gaming performance.

Windows 10’daki bazı isteğe bağlı hizmetleri, görevleri ve ayarları anlamak, karşılaştırmak ve sınırlı bir bölümünü yönetmek için hazırlanmış bir depodur.

## Budanmış Windows’umda ne farklı?

Aşağıdaki gözlemler Windows 10 Pro 22H2, derleme 19045.6466, 16 GB RAM bulunan **tek bir bilgisayara** aittir. Fabrika değerleri internet listelerinden değil, aynı Windows kurulumunun WinSxS bileşen manifestlerinden okundu. Budamanın hangi araçla yapıldığı bilinmiyor.

Tablolardaki “kazanç”, ölçülmüş hız veya bellek tasarrufu değil, ilgili işin yapılmaması gibi **işlevsel sonuçları** anlatır.

### Servisler

Servisler, Windows’un arka planda sunduğu işlevlerdir. “Elle” ayarı, servisin gerektiğinde başlatılabilmesi anlamına gelir; “devre dışı” ise normal başlatmayı engeller.

| Servis | Ne işe yarar? | Kapatınca veya elleye alınca kazanç | Bedel |
|---|---|---|---|
| DiagTrack | Tanılama ve telemetri verileriyle ilgilenir. | Bu servisin veri toplama ve gönderme faaliyeti durur. | Bazı tanılama özellikleri etkilenebilir; tüm telemetri bitmiş sayılmaz. |
| DusmSvc | Ağ veri kullanımını izler. | Veri kullanımı izleme işi yapılmaz. | Windows’un veri kullanımı bilgileri eksik kalabilir. |
| MapsBroker | Çevrimdışı haritaları yönetir. | Harita yönetimi işi yapılmaz. | Çevrimdışı haritalar çalışmayabilir veya güncellenmeyebilir. |
| SysMain | Kullanım alışkanlıklarına göre uygulama ve verileri önceden yüklemeye yardımcı olur. | Bu ön yükleme işi yapılmaz. | Bazı uygulamaların açılışı etkilenebilir. |
| WSearch | Dosya ve içerik aramaları için dizin oluşturur. | Arama dizini oluşturma ve güncelleme yazımları yapılmaz. | Özellikle içerik aramaları yavaşlayabilir veya bazı sonuçlar eksik olabilir. |
| DPS | Windows sorunlarını tanılamaya yardımcı olur. | Otomatik başlangıç yerine gerektiğinde başlatılması beklenir. | Bazı sorun gidericiler etkilenebilir. |
| FontCache | Yazı tipi verilerini önbelleğe alır. | Otomatik başlangıç yerine elle başlangıç kullanılır. | Yazı tipi işlemleri etkilenebilir; bu bilgisayarda servis şu anda çalışıyor. |
| Spooler | Yazdırma işlerini yönetir. | Otomatik başlatılmaz. | Yazdırma gerektiğinde servisin başlatılması gerekebilir. |
| StorSvc | Bazı depolama işlevlerini destekler. | Otomatik başlatılmaz. | Bazı depolama ve uygulama işlevleri etkilenebilir. |
| TrkWks | Ağ ortamında taşınan dosyalara verilen bazı bağlantıları izler. | Otomatik başlatılmaz. | İlgili bağlantı izleme işlevi etkilenebilir. |

Güvenlikle ilgili hizmetler bu sayılara dahil edilmedi. Bu on servis manifestte **Otomatik** görünürken bilgisayarda ilk beşi devre dışı, son beşi Elle durumunda. Bu, on servisin temiz kurulumda mutlaka aynı anda çalıştığı veya burada hiç çalışmadığı anlamına gelmez.

Ayrıca manifestte Elle olan CscService, dmwappushservice, lfsvc, RetailDemo, WerSvc ve WMPNetworkSvc devre dışı. Bunlar sırasıyla çevrimdışı dosyalar, bildirim altyapısının bir bölümü, konum, mağaza demosu, hata raporlama ve medya ağı paylaşımıyla ilişkilidir. Elle servisler boşta zaten çalışmayabileceğinden kapatılmalarından bellek kazancı varsayılmaz; ilgili özellikler ise etkilenebilir.

### Görevler

Zamanlanmış görevler, Windows’un belirli zamanlarda veya olaylarda çalıştırdığı işlerdir.

| Görevler | Ne işe yarar? | Kapalı olmasının sonucu | Bedel |
|---|---|---|---|
| Application Experience: MareBackup, Microsoft Compatibility Appraiser, ProgramDataUpdater, StartupAppTask | Uygulama uyumluluğu ve ilgili bakım işleri | Bu görevler çalışmaz. | Uyumluluk değerlendirmesi ve ilgili bakım etkilenebilir. |
| Customer Experience Improvement Program: Consolidator | Kullanım deneyimi verilerini işler. | Bu görevin işi yapılmaz. | İlgili tanılama verileri azalabilir. |
| Power Efficiency Diagnostics: AnalyzeSystem | Güç verimliliği tanılaması yapar. | Bu analiz çalışmaz. | Güç sorunlarını incelemek için daha az bilgi bulunabilir. |
| AppxDeploymentClient: Pre-staged app cleanup | Önceden hazırlanmış uygulama paketlerini temizler. | Bu otomatik temizlik çalışmaz. | Gereksiz paketler kalabilir. |
| RecoveryEnvironment: VerifyWinRE | Windows Kurtarma Ortamı’nı doğrular. | Bu doğrulama görevi çalışmaz. | Kurtarma ortamındaki sorunlar otomatik olarak fark edilmeyebilir. |

Bunlar, manifestte açık bulunup bu bilgisayarda kapalı görülen 13 görevden sekizidir. Diğer beşten dördü bu deponun ilk sürümüyle kapatıldı; SvcRestartTaskLogon ise Windows’un kendisinin açıp kapattığı bir görevdir.

### Uygulamalar

| Uygulamalar | Ne işe yarar? | Kaldırılmasının sonucu | Bedel |
|---|---|---|---|
| Hava Durumu, Yardım Al, Solitaire, Yapışkan Notlar, yeni Outlook, Dev Home, Alarmlar, Geri Bildirim Merkezi, Ses Kaydedici, Groove/Medya Oynatıcı | Sırasıyla bilgi, yardım, oyun, not, e-posta, geliştirme, alarm, geri bildirim, kayıt ve medya işlevleri sunar. | Windows’un “Deprovisioned” kaydında bu on uygulama için kaldırma kaydı vardır. | Bu uygulamaların işlevleri kullanılamayabilir; ihtiyaç varsa yeniden kurulmaları gerekebilir. |
| Cortana, İpuçları, Office Hub, Paint 3D, Skype, Cüzdan, Telefon Bağlantısı ve altı Xbox bileşeni (toplam 13) | Sesli yardım, tanıtım, Office kısayolu, çizim, görüşme, kart, telefon eşleme ve oyun çubuğu işlevleri sunar. | Bu hesapta kurulu değiller ama Windows'ta hâlâ kayıtlılar. Baktığım dokuzunun klasörü diskte duruyor, yani **yer kazandırdıkları söylenemez**. | Bu işlevler yoktur; yeni açılan bir kullanıcı hesabında yeniden kurulabilirler. |
| OneDrive | Dosyaları bulutla eşitleyebilir. | Bu bilgisayarda kurulu değildir. | OneDrive üzerinden otomatik eşitleme yoktur. |

### Ayarlar

| Ayar | Ne işe yarar? | Mevcut ayarın sonucu | Bedel |
|---|---|---|---|
| SvcHostSplitThresholdInKB | Servislerin svchost süreçlerinde gruplandırılmasını etkiler. | 3670016 yerine 16777216 kullanıldığı için servisler gruplu süreçlerde çalışır; 23 svchost süreci görüldü. | Süreç ayrımı azalır; bir süreçteki sorun birlikte barındırılan servisleri etkileyebilir. |
| Hazırda bekletme ve hızlı başlatma | Oturumu diske kaydetmeyi veya açılışı buna dayanarak düzenlemeyi sağlar. | İkisi kapalı; hiberfil.sys yok. | Hazırda bekletme ve hızlı başlatma kullanılamaz. |
| Oyun kaydı | Oyunu arka planda kaydedebilir. | GameDVR ve arka plan kaydı kapalı. | Bu yolla oyun kaydı alınamaz. |
| Reklam kimliği, Başlat’ta Bing, Haberler ve ilgi alanları | Reklam kişiselleştirme, web araması ve haber görünümü sağlar. | İlgili özellikler kapalı. | Başlat’tan web sonuçları ve bu özellikler kullanılamaz. |
| Animasyonlar ve menü gecikmesi | Görsel geçişleri ve menü davranışını belirler. | Pencere animasyonu kapalı, MenuShowDelay 200. | Görünüm ve menü davranışı farklıdır. |
| Telemetri, teslim en iyileştirme, sürücüler | Tanılama, güncelleme dağıtımı ve sürücü edinimini düzenler. | AllowTelemetry=0; Pro’da gerekli düzey gibi davranır. DODownloadMode=0; eşler arası paylaşım yok. Sürücüler Windows Update’ten gelmiyor. | Telemetri tamamen kapanmış sayılmaz; sürücüler ayrıca takip edilmelidir. |

## Kazanım ne, ne değil?

Temiz kurulumla yan yana RAM, CPU veya FPS ölçümü **yapılmadı**. Bu nedenle kaç MB veya yüzde kazanıldığı, FPS arttığı ya da bilgisayarın hızlandığı söylenemez. Görülen 23 svchost süreci de tek başına karşılaştırmalı performans sonucu değildir.

Elimdeki tek bellek ölçümü bu deponun ilk, daha küçük sürümüne ait. Aynı açılışta, aynı uygulamalarla, önce ve sonra:

| | Önce (3 ölçüm) | Sonra (2 ölçüm) |
|---|---:|---:|
| Kullanılabilir RAM (yüksek olan iyi) | 11227-11256 MB | 11095-11132 MB |

Kullanılabilir RAM artmadı. Açık bir uygulama aynı sürede yaklaşık 45 MB büyüdüğü için küçük bir kazanç varsa bile ayırt edilemez. İlk üç "sonra" ölçümü (11078-11102 MB) geçici bir hizmet karıştığı için tabloda yok; sonucu değiştirmiyorlar. O sürüm farklı öğeleri değiştiriyordu; bugünkü listenin bellek etkisi ölçülmedi.

Söylenebilenler; başlangıç türü değişen servislerin sayısı, kapatılan görevler ve özelliklerin işlevsel sonuçlarıdır. Örneğin arama dizini yazımları yapılmaz; karşılığında arama yavaşlayabilir.

## Şaşırtan bulgu

Windows klasöründeki 43 kapalı görevin **20’si manifestte zaten kapalıydı**; bunlar budama sayılmadı. On üçü fabrikada açık görünüyordu, onunun fabrika durumu ise manifestte bulunamadı.

## Kendi bilgisayarında karşılaştır

Depo klasöründe Python kuruluysa şu komutu çalıştır:

```powershell
python karsilastir.py
```

Karşılaştırma salt okunurdur ve yönetici yetkisi istemez. Sonuçları kendi kurulumunun koşulları içinde değerlendir; manifestte bulunan bir değer her zaman kurulum sonrası son değer değildir.

## Uygula ve geri al

PowerShell’i depo klasöründe aç. Önce durumu gör:

```powershell
powershell -ExecutionPolicy Bypass -File .\win10-hafif.ps1 Durum
```

Temel değişiklikler için:

```powershell
powershell -ExecutionPolicy Bypass -File .\win10-hafif.ps1 Uygula
```

Daha kapsamlı seçenek için:

```powershell
powershell -ExecutionPolicy Bypass -File .\win10-hafif.ps1 Uygula -Tam
```

Geri almak için `GERI-AL.cmd` dosyasına çift tıkla. `yedek` klasörünü silme, eski değerler orada durur. İstemediğin öğenin satırına betikte `Atla = $true;` ekle.

Temel uygulama yalnızca DiagTrack, DusmSvc ve MapsBroker’ı kapatır; Application Experience’ın tabloda sayılan dört görevini, Consolidator ve AnalyzeSystem’ı kapatır; reklam kimliğini, oyun kaydıyla ilgili iki değeri ve Bing aramasını düzenler. Servisler yalnız o anda Otomatik veya Gecikmeli Otomatik ise değiştirilir. `-Tam` ayrıca SysMain ve WSearch’ü kapatır, TrkWks’yi Elle yapar.

Tablolardaki diğer farklar **belgelenmiştir ama betiğe alınmamıştır**: yan etkileri kişinin kullanımına göre değişir.

## Sınırlar

- Bulgular tek bilgisayara aittir. Manifest değeri kurulum sonrası son değerle her zaman aynı değildir: örneğin ses servisi manifestte Elle görünürken normalde Otomatik olabilir.
- Bu sürümün `Durum` adımı gerçek bilgisayarda çalıştırıldı. `Uygula` ve `GeriAl` yalnız deneme amaçlı kayıt defteri değerlerinde sınandı ve eski değerler aynen geri geldi. Servis ve görev değiştiren bölüm ilk sürümde dört turda denenmişti, yeni listeyle denenmedi. Temiz kurulumda ve Windows 11'de hiç denenmedi.
- Betikler imzasızdır. Çalıştırmadan önce içeriğini incele; `ExecutionPolicy Bypass` komutu bu çalıştırma için yürütme ilkesini atlar.
- Defender, güvenlik duvarı, UAC, VBS ve güncellemeler bu sayfanın kapsamı dışındadır. Bunların kapatılması önerilmez.

## Dosyalar

- `karsilastir.py` — salt okunur karşılaştırma.
- `win10-hafif.ps1` — durum, uygulama ve tam uygulama adımları.
- `GERI-AL.cmd` — geri alma.
- `olc.ps1` — ayar değiştirmeyen bellek ölçümü. **Çıktısında çalışan program ve servislerin adları vardır, paylaşmadan önce bak.**
- `kontrol.ps1` — önce/sonra için internet, ses, ekran kartı, USB, pano ve arama kontrolü.

## Nasıl yapıldı?

Kodun çoğunu benim yönlendirmemle yapay zekâ modelleri yazdı; karşılaştırma benim bilgisayarımda yapıldı.

Lisans: **MIT**.
