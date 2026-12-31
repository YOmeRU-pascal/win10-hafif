#Requires -Version 5.1
<#
  Windows 10 için küçük ve geri alınabilir arka plan sadeleştirmesi.
    .\win10-hafif.ps1 Durum          Yalnız gösterir, hiçbir şeyi değiştirmez (varsayılan).
    .\win10-hafif.ps1 Durum -Tam     Ek servis değişikliklerini de gösterir.
    .\win10-hafif.ps1 Uygula         Önce yedekler, sonra temel listeyi uygular.
    .\win10-hafif.ps1 Uygula -Tam    Ek servis değişikliklerini de uygular.
    .\win10-hafif.ps1 GeriAl         -Tam gerekmeksizin yedekteki tüm eski değerleri geri yükler.
  Güvenlik özelliklerine, güncellemelere ve sürücülere dokunmaz.
#>
param(
  [ValidateSet('Durum', 'Uygula', 'GeriAl')][string]$Islem = 'Durum',
  [string]$Yedek = "$PSScriptRoot\yedek",
  [switch]$Tam,
  [string]$CagiranSid = ''
)
$ErrorActionPreference = 'Stop'

# Yükseltme başka hesapla yapılırsa HKCU yanlış kullanıcıya ait olur.
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
if ($CagiranSid -and $CagiranSid -ne $sid) {
  'Yönetici hesabı çağıran kullanıcıdan farklı. Hiçbir değişiklik yapılmadı.'
  exit 1
}
$CagiranSid = $sid

# --- DEĞİŞİKLİK LİSTESİ: istemediğin satıra  Atla = $true;  ekle. Satırı silme: geri alma da bu listeye bakar. ---
$Servisler = @(
  @{ Ad = 'DiagTrack';  Yeni = 'disabled'; Neden = 'Tanılama ve telemetri hizmeti; bazı tanılama verileri ve raporları kullanılamaz' }
  @{ Ad = 'DusmSvc';    Yeni = 'disabled'; Neden = 'Veri kullanımı takibi; ağ kullanım istatistikleri ve veri sınırı özellikleri etkilenebilir' }
  @{ Ad = 'MapsBroker'; Yeni = 'disabled'; Neden = 'Çevrimdışı harita yönetimi; indirilen haritaların kullanımı ve güncellenmesi etkilenir' }

  # Yalnız -Tam ile uygulanır.
  @{ Ad = 'SysMain';    Yeni = 'disabled'; Tam = $true; Neden = 'Uygulama ön yüklemesi kapanır; bazı uygulamalar daha geç açılabilir' }
  @{ Ad = 'WSearch';    Yeni = 'disabled'; Tam = $true; Neden = 'Arama dizini oluşturulmaz; dosya ve içerik aramaları yavaşlayabilir veya eksik sonuç verebilir' }
  @{ Ad = 'TrkWks';     Yeni = 'demand';   Tam = $true; Neden = 'Dağıtılmış bağlantı izleme elle başlatılır; taşınan dosyalara giden bağlantılar otomatik güncellenmeyebilir' }
)
$Gorevler = @(
  @{ Yol = '\Microsoft\Windows\Application Experience\';                 Ad = 'Microsoft Compatibility Appraiser'; Neden = 'Uyumluluk değerlendirmesi; yükseltme öncesi uyumluluk bilgileri eksik kalabilir' }
  @{ Yol = '\Microsoft\Windows\Application Experience\';                 Ad = 'ProgramDataUpdater';                Neden = 'Program uyumluluk verilerinin zamanlanmış toplanması durur' }
  @{ Yol = '\Microsoft\Windows\Application Experience\';                 Ad = 'MareBackup';                        Neden = 'Uygulama deneyimiyle ilgili zamanlanmış yedekleme çalışmaz' }
  @{ Yol = '\Microsoft\Windows\Application Experience\';                 Ad = 'StartupAppTask';                    Neden = 'Başlangıç uygulamalarının değerlendirilmesi ve ilgili bildirimler etkilenebilir' }
  @{ Yol = '\Microsoft\Windows\Customer Experience Improvement Program\'; Ad = 'Consolidator';                      Neden = 'Müşteri deneyimi programının zamanlanmış veri gönderimi durur' }
  @{ Yol = '\Microsoft\Windows\Power Efficiency Diagnostics\';            Ad = 'AnalyzeSystem';                     Neden = 'Otomatik güç verimliliği analizi çalışmaz; ilgili tanılama bilgileri azalır' }
)
$Ayarlar = @(
  @{ Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Ad = 'Enabled';           Yeni = 0; Neden = 'Reklam kimliği kapatılır; uygulamalarda kişiselleştirilmiş reklamlar sınırlanır, reklamlar tamamen kalkmaz' }
  @{ Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR';         Ad = 'AppCaptureEnabled'; Yeni = 0; Neden = 'Oyun yakalama kapatılır; Windows üzerinden oyun kaydı etkilenir' }
  @{ Yol = 'HKCU:\System\GameConfigStore';                                  Ad = 'GameDVR_Enabled';   Yeni = 0; Neden = 'Game DVR kapatılır; arka plan oyun kaydı kullanılamayabilir' }
  @{ Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search';          Ad = 'BingSearchEnabled'; Yeni = 0; Neden = 'Destekleyen sürümlerde Başlat aramasındaki Bing web sonuçları kapatılır' }
)

# Göreli yol, yönetici penceresinde başka klasöre çözülmesin.
$Yedek = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Yedek)
$dosya = Join-Path $Yedek 'orijinal.json'
function Get-Servis($ad) {
  $c = Get-CimInstance Win32_Service -Filter "Name='$ad'"
  if (-not $c) { return }
  $r = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$ad"
  $tur = switch ([int]$r.Start) { 2 { if ($r.DelayedAutostart -eq 1) { 'delayed-auto' } else { 'auto' } } 3 { 'demand' } 4 { 'disabled' } default { "desteklenmiyor($_)" } }
  [pscustomobject]@{ Tip = 'servis'; Ad = $ad; Baslangic = $tur; Calisiyor = $c.State -eq 'Running'; Tetikleyici = (sc.exe qtriggerinfo $ad) -join "`n" }
}
function Get-Gorev($yol, $ad) {
  $t = Get-ScheduledTask -TaskPath $yol -TaskName $ad -ErrorAction SilentlyContinue
  if ($t) { [pscustomobject]@{ Tip = 'gorev'; Yol = $yol; Ad = $ad; Acik = [bool]$t.Settings.Enabled } }
}
function Get-Ayar($yol, $ad) {
  $anahtar = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($yol.Substring(6))
  $var = $false; $tur = $null; $deger = $null
  try {
    if ($null -ne $anahtar -and $anahtar.GetValueNames() -contains $ad) {
      $var = $true
      $tur = $anahtar.GetValueKind($ad).ToString()
      # ExpandString içindeki ortam değişkenleri açılmadan saklanır.
      $deger = $anahtar.GetValue($ad, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      if ($tur -eq 'QWord') { $deger = $deger.ToString([Globalization.CultureInfo]::InvariantCulture) }
    }
  } finally {
    if ($null -ne $anahtar) { $anahtar.Dispose() }
  }
  [pscustomobject]@{ Tip = 'ayar'; Yol = $yol; Ad = $ad; Var = $var; Tur = $tur; Deger = $deger; Sid = $sid }
}
function Set-Servis($ad, $tur) {
  $c = sc.exe config $ad start= $tur
  if ($LASTEXITCODE) { throw "sc.exe config $ad $tur -> $LASTEXITCODE $c" }
  if ((Get-Servis $ad).Baslangic -ne $tur) { throw "$ad istenen değere geçmedi" }
}
function Set-Ayar($yol, $ad, $tur, $deger) {
  # Kayıt defterine yalnız listede tanımlı yol ve ad çiftleri yazılır.
  $a = $Ayarlar | Where-Object { $_.Yol -eq $yol -and $_.Ad -eq $ad }
  if (-not $a) { throw 'Ayar listede tanımlı değil.' }
  switch ($tur) {
    'DWord'        { $deger = [int]$deger }
    'QWord'        { $deger = [long]::Parse([string]$deger, [Globalization.CultureInfo]::InvariantCulture) }
    'String'       { $deger = [string]$deger }
    'ExpandString' { $deger = [string]$deger }
    'MultiString'  { $deger = [string[]]$deger }
    'Binary'       { $deger = [byte[]]$deger }
    'None'         { $deger = [byte[]]$deger }
    default        { throw "Desteklenmeyen kayıt defteri türü: $tur" }
  }
  $anahtar = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($a.Yol.Substring(6))
  try {
    $anahtar.SetValue($a.Ad, $deger, [Microsoft.Win32.RegistryValueKind]$tur)
  } finally {
    $anahtar.Dispose()
  }
}
function Remove-Ayar($yol, $ad) {
  $a = $Ayarlar | Where-Object { $_.Yol -eq $yol -and $_.Ad -eq $ad }
  if (-not $a) { throw 'Ayar listede tanımlı değil.' }
  # Eskiden olmayan değeri sil; anahtarın kendisine ve diğer değerlere dokunma.
  $anahtar = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($a.Yol.Substring(6), $true)
  if ($null -ne $anahtar) {
    try { $anahtar.DeleteValue($a.Ad, $false) } finally { $anahtar.Dispose() }
  }
}
function Save-Yedek($ogeler) {
  $ogeler = @($ogeler)
  [pscustomobject]@{ Tarih = (Get-Date -Format s); Ogeler = $ogeler } | ConvertTo-Json -Depth 5 | Out-File -LiteralPath "$dosya.yeni" -Encoding utf8
  if (@((Get-Content -LiteralPath "$dosya.yeni" -Raw -Encoding UTF8 | ConvertFrom-Json).Ogeler).Count -ne $ogeler.Count) { throw 'Yedek doğrulanamadı.' }
  if (Test-Path -LiteralPath $dosya) { [IO.File]::Replace("$dosya.yeni", $dosya, "$dosya.onceki") } else { Move-Item -LiteralPath "$dosya.yeni" $dosya }
}

if ($Islem -ne 'Durum') {
  $ben = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not $ben.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $parametreler = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $Islem -Yedek `"$Yedek`" -CagiranSid `"$CagiranSid`""
    if ($Tam) { $parametreler += ' -Tam' }
    $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList $parametreler
    "Bitti, çıkış kodu $($p.ExitCode). Ayrıntı: $Yedek\gunluk.txt"; exit $p.ExitCode
  }

  $kilit = New-Object Threading.Mutex $false, 'Global\Win10Hafif'
  if (-not $kilit.WaitOne(0)) { 'Betik zaten çalışıyor.'; exit 1 }
}
$isler = @()
if ($Islem -ne 'GeriAl') {
  foreach ($s in $Servisler) {
    if ($s.Atla -or ($s.Tam -and -not $Tam)) { continue }
    $e = Get-Servis $s.Ad
    $not = if (-not $e) { 'yok' } elseif ($e.Baslangic -eq $s.Yeni) { 'zaten uygun' } elseif ($e.Baslangic -notin 'auto', 'delayed-auto') { 'otomatik değil, atlandı' } else { '' }
    $isler += [pscustomobject]@{ Tip = 'servis'; Ad = $s.Ad; Eski = $e.Baslangic; Yeni = $s.Yeni; Not = $not; Neden = $s.Neden; Kayit = $e }
  }
  foreach ($g in $Gorevler) {
    if ($g.Atla) { continue }
    $e = Get-Gorev $g.Yol $g.Ad
    $not = if (-not $e) { 'yok' } elseif (-not $e.Acik) { 'zaten kapalı' } else { '' }
    $isler += [pscustomobject]@{ Tip = 'gorev'; Ad = $g.Yol + $g.Ad; Eski = $(if (-not $e) { 'yok' } elseif ($e.Acik) { 'açık' } else { 'kapalı' }); Yeni = 'kapalı'; Not = $not; Neden = $g.Neden; Kayit = $e }
  }
  foreach ($a in $Ayarlar) {
    if ($a.Atla) { continue }
    $e = Get-Ayar $a.Yol $a.Ad
    $not = if ($e.Var -and $e.Tur -eq 'DWord' -and $e.Deger -eq $a.Yeni) { 'zaten uygun' } elseif ($e.Var -and $e.Tur -notin 'DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary', 'None') { 'desteklenmeyen tür, atlandı' } else { '' }
    $eski = if ($e.Var) { "$($e.Tur): $($e.Deger)" } else { 'yok' }
    $isler += [pscustomobject]@{ Tip = 'ayar'; Ad = "$($a.Yol)\$($a.Ad)"; Eski = $eski; Yeni = $a.Yeni; Not = $not; Neden = $a.Neden; Kayit = $e }
  }
}
if ($Islem -eq 'Durum') { foreach ($i in $isler) { "[$($i.Tip)] $($i.Ad): $($i.Eski) -> $($i.Yeni)$(if ($i.Not) { "  ($($i.Not))" })"; "    $($i.Neden)" }; "Yedek var mı: $(Test-Path -LiteralPath $dosya)"; exit 0 }

New-Item -ItemType Directory -Force $Yedek | Out-Null
$hata = 0
function Yaz($m) { $m; "$(Get-Date -Format s) $m" | Out-File -LiteralPath (Join-Path $Yedek 'gunluk.txt') -Append -Encoding utf8 }
Yaz "== $Islem =="
$kayit = @(); if (Test-Path -LiteralPath $dosya) { $kayit = @((Get-Content -LiteralPath $dosya -Raw -Encoding UTF8 | ConvertFrom-Json).Ogeler) }

# Başka kullanıcının HKCU yedeğini bu kullanıcının ayarlarıyla karıştırma.
if ($kayit | Where-Object { $_.Tip -eq 'ayar' -and $_.Sid -ne $sid }) {
  Yaz 'HATA Yedekteki kullanıcı ayarları bu hesaba ait değil. İşlem durduruldu.'
  exit 1
}

if ($Islem -eq 'Uygula') {
  $yap = @($isler | Where-Object { -not $_.Not }); $onceki = $kayit.Count
  # Daha önce yedeklenmiş öğenin ilk (gerçek) eski değeri asla ezilmez.
  foreach ($i in $yap) {
    if (-not ($kayit | Where-Object { $_.Tip -eq $i.Tip -and $_.Yol -eq $i.Kayit.Yol -and $_.Ad -eq $i.Kayit.Ad })) { $kayit += $i.Kayit }
  }
  if ($kayit.Count -gt $onceki) { Save-Yedek $kayit }
  foreach ($i in $yap) {
    try {
      if ($i.Tip -eq 'gorev') { Disable-ScheduledTask -TaskPath $i.Kayit.Yol -TaskName $i.Kayit.Ad | Out-Null }
      elseif ($i.Tip -eq 'ayar') {
        Set-Ayar $i.Kayit.Yol $i.Kayit.Ad 'DWord' $i.Yeni
        $son = Get-Ayar $i.Kayit.Yol $i.Kayit.Ad
        if (-not $son.Var -or $son.Tur -ne 'DWord' -or $son.Deger -ne $i.Yeni) { throw 'Ayar istenen değere geçmedi.' }
      }
      else {
        Set-Servis $i.Ad $i.Yeni
        if ($i.Kayit.Calisiyor) { Stop-Service $i.Ad }
      }
      Yaz "TAMAM $($i.Ad): $($i.Eski) -> $($i.Yeni)"
    } catch { $hata++; Yaz "HATA $($i.Ad): $_" }
  }
  foreach ($i in $isler | Where-Object Not) { Yaz "ATLANDI $($i.Ad): $($i.Not)" }
} else {
  if (-not $kayit) { Yaz 'Yedek yok, geri alınacak bir şey bulunamadı.'; exit 1 }
  $kalan = @()
  # Geri alırken -Tam ayrımı yapılmaz; tüm liste doğrulama için kullanılır.
  foreach ($k in $kayit) {
    $ad = if ($k.Tip -eq 'ayar') { "$($k.Yol)\$($k.Ad)" } else { "$($k.Yol)$($k.Ad)" }
    try {
      if ($k.Tip -isnot [string] -or $k.Ad -isnot [string] -or $k.Tip -notin 'servis', 'gorev', 'ayar') { throw 'Yedek kaydı geçersiz.' }
      if ($k.Tip -eq 'gorev') {
        if ($k.Yol -isnot [string] -or $k.Acik -isnot [bool]) { throw 'Görev yedeği geçersiz.' }
        $g = $Gorevler | Where-Object { $_.Yol -eq $k.Yol -and $_.Ad -eq $k.Ad }
        if (-not $g) { throw 'Görev listede tanımlı değil.' }
        if ($k.Acik) { Enable-ScheduledTask -TaskPath $g.Yol -TaskName $g.Ad | Out-Null }
      }
      elseif ($k.Tip -eq 'ayar') {
        if ($k.Yol -isnot [string] -or $k.Var -isnot [bool] -or $k.Sid -isnot [string] -or $k.Sid -ne $sid) { throw 'Ayar yedeği geçersiz.' }
        $a = $Ayarlar | Where-Object { $_.Yol -eq $k.Yol -and $_.Ad -eq $k.Ad }
        if (-not $a) { throw 'Ayar listede tanımlı değil.' }
        if ($k.Var) {
          if ($k.Tur -isnot [string] -or $k.Tur -notin 'DWord', 'QWord', 'String', 'ExpandString', 'MultiString', 'Binary', 'None' -or $null -eq $k.Deger) { throw 'Yedekteki ayar türü veya değeri geçersiz.' }
          Set-Ayar $a.Yol $a.Ad $k.Tur $k.Deger
        } else {
          Remove-Ayar $a.Yol $a.Ad
        }
      }
      else {
        $s = $Servisler | Where-Object { $_.Ad -eq $k.Ad }
        if (-not $s) { throw 'Servis listede tanımlı değil.' }
        if ($k.Baslangic -isnot [string] -or $k.Baslangic -notin 'auto', 'delayed-auto' -or $k.Calisiyor -isnot [bool]) { throw 'Servis yedeği geçersiz.' }
        if ((Get-Servis $s.Ad).Baslangic -ne $k.Baslangic) { Set-Servis $s.Ad $k.Baslangic }
        if ($k.Calisiyor) { Start-Service $s.Ad }
      }
      Yaz "GERİ ALINDI $ad"
    } catch { $hata++; $kalan += $k; Yaz "HATA ${ad}: $_" }
  }
  # Geri alınamayanlar yedekte kalır ki yalnız onlar yeniden denensin.
  Copy-Item -LiteralPath $dosya (Join-Path $Yedek "geri-alindi-$(Get-Date -Format yyyyMMdd-HHmmss).json")
  if ($kalan) { Save-Yedek $kalan } else { Remove-Item -LiteralPath $dosya }
}
Yaz "Hata sayısı: $hata"
exit [int]($hata -gt 0)
