# win10-hafif

**A few Windows 10 background services and tasks were trimmed, RAM was measured before and after, and no gain was measurable.** This repo has the reversible script, the measuring tool and that result.

PowerShell 5.1 only: no executables, drivers or downloads. Script output and the rest of this page are in Turkish.

## Sonuç

Aynı açılışta, aynı uygulamalarla, 16 GB RAM'li bir bilgisayarda (Windows 10 22H2, 19045):

| | Önce (3 ölçüm) | Sonra (2 ölçüm) |
|---|---:|---:|
| Kullanılabilir RAM (yüksek olan iyi) | 11227-11256 MB | 11095-11132 MB |
| Çalışan servis | 94 | 90 |

Kullanılabilir RAM artmadı. Açık bir uygulama aynı sürede yaklaşık 45 MB büyüdü, bu yüzden küçük bir kazanç varsa bile ayırt edilemez. Servis farkının ikisi betikten, kalanı kendiliğinden kapanan hizmetlerden geliyor. İlk üç "sonra" ölçümü (11078-11102 MB) tabloya alınmadı, çünkü geri yükleme noktasının geçici hizmeti karışmıştı; sonucu değiştirmiyorlar.

Betiğin yararı RAM değil: geri bildirim ve kullanım raporu görevlerini kapatır, sık kullanılmayan iki hizmeti ihtiyaç olunca başlatır ve hepsini geri alabilir.

## Kullanım

Önce yalnız bak, hiçbir şey değişmez:

```powershell
powershell -ExecutionPolicy Bypass -File .\win10-hafif.ps1 Durum
```

Uygula (yönetici izni ister, önce yedek alır):

```powershell
powershell -ExecutionPolicy Bypass -File .\win10-hafif.ps1 Uygula
```

Geri al: `GERI-AL.cmd` dosyasına çift tıkla. `yedek` klasörünü silme, eski değerler orada durur. Başarılı geri almadan sonra yedek `geri-alindi-*.json` adıyla kalır.

## Neyi değiştirir

| Öğe | Yeni değer | Not |
|---|---|---|
| `stisvc` (tarayıcı/kamera) | Elle + aygıt tetikleyicisi | İlk erişimde kendiliğinden başlar |
| `WSLService` | Elle | `wsl` yazınca kendiliğinden başlar |
| `ProcessGovernor` | Kapalı | Yalnız Process Lasso'nun dosyası yoksa |
| `Siuf\DmClient`, `DmClientOnScenarioDownload` | Kapalı | Geri bildirim anketi gelmez |
| `UsageDataReporting` | Kapalı | Kullanım raporu gönderilmez |
| `QueueReporting` | Kapalı | Yalnız Hata Bildirimi hizmeti zaten kapalıysa |

Otomatik olmayan, bulunmayan veya zaten kapalı öğeler atlanır. İstemediğin satırın başına betikte `#` koy.

**Dokunmadıkları:** Defender, güvenlik duvarı, Windows Update, VBS, sürücüler, ağ, ses, disk belleği dosyası. Dosya veya program silmez.

## Dosyalar

- `win10-hafif.ps1`: Durum / Uygula / GeriAl
- `GERI-AL.cmd`: tek tıkla geri alma
- `olc.ps1`: ayar değiştirmeyen ölçüm. Yönetici olarak çalışırsa fiziksel belleği sayfa sayfa türüne göre sayar; bunun için belgelenmemiş bir Windows sorgusu kullanır. **Çıktısında çalışan program ve servislerin adları vardır, paylaşmadan önce bak.**
- `kontrol.ps1`: önce/sonra karşılaştırması için internet, ses, ekran kartı, USB, pano ve arama kontrolü

## Bilinen sınırlar

- Yalnız tek bir bilgisayarda denendi. Windows 11'de denenmedi.
- Geri alma dört turda denendi ve çalıştı. Bilgisayarı yeniden başlattıktan sonraki durum denenmedi.
- `WSLService` ve `stisvc`, iş bitince 80 saniye içinde kapanmadı.
- Betikler imzasızdır; çalıştırmadan önce oku.

## Nasıl yapıldı

Kodun çoğunu benim yönlendirmemle yapay zekâ modelleri yazdı; ölçümler benim bilgisayarımda alındı.

MIT lisansı.
