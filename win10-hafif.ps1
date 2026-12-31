#Requires -Version 5.1
<#
  Windows 10 için küçük ve geri alınabilir arka plan sadeleştirmesi.
    .\win10-hafif.ps1 Durum     Yalnız gösterir, hiçbir şeyi değiştirmez (varsayılan).
    .\win10-hafif.ps1 Uygula    Önce yedekler, sonra aşağıdaki listeyi uygular.
    .\win10-hafif.ps1 GeriAl    Yedekteki eski değerleri geri yükler.
  Güvenlik özelliklerine, güncellemelere ve sürücülere dokunmaz; hiçbir şeyi silmez.
#>
param([ValidateSet('Durum', 'Uygula', 'GeriAl')][string]$Islem = 'Durum', [string]$Yedek = "$PSScriptRoot\yedek")
$ErrorActionPreference = 'Stop'

# --- DEĞİŞİKLİK LİSTESİ: istemediğin satırın başına # koy ---
$Servisler = @(
  @{ Ad = 'stisvc';          Yeni = 'demand';   Neden = 'Tarayıcı/kamera hizmeti; aygıt takılınca Windows başlatır' }
  @{ Ad = 'WSLService';      Yeni = 'demand';   Neden = 'WSL; wsl komutu çalışınca başlar' }
  @{ Ad = 'ProcessGovernor'; Yeni = 'disabled'; Neden = 'Process Lasso kaldırılmış ama hizmeti kalmışsa her açılışta hata verir'; YalnizDosyaYoksa = $true }
)
$Gorevler = @(
  @{ Yol = '\Microsoft\Windows\Feedback\Siuf\'; Ad = 'DmClient';                   Neden = 'Geri bildirim anketi' }
  @{ Yol = '\Microsoft\Windows\Feedback\Siuf\'; Ad = 'DmClientOnScenarioDownload'; Neden = 'Geri bildirim anketi' }
  @{ Yol = '\Microsoft\Windows\Flighting\FeatureConfig\'; Ad = 'UsageDataReporting'; Neden = 'Kullanım raporu' }
  @{ Yol = '\Microsoft\Windows\Windows Error Reporting\'; Ad = 'QueueReporting';   Neden = 'Hata raporu gönderimi'; YalnizServisKapaliysa = 'WerSvc' }
)

# Göreli yol, yönetici penceresinde başka klasöre çözülmesin.
$Yedek = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Yedek)
$dosya = Join-Path $Yedek 'orijinal.json'
function Get-Servis($ad) {
  $c = Get-CimInstance Win32_Service -Filter "Name='$ad'"
  if (-not $c) { return }
  $r = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$ad"
  $tur = switch ([int]$r.Start) { 2 { if ($r.DelayedAutostart -eq 1) { 'delayed-auto' } else { 'auto' } } 3 { 'demand' } 4 { 'disabled' } default { "desteklenmiyor($_)" } }
  [pscustomobject]@{ Tip = 'servis'; Ad = $ad; Baslangic = $tur; Calisiyor = $c.State -eq 'Running'; Komut = $c.PathName; Tetikleyici = (sc.exe qtriggerinfo $ad) -join "`n" }
}
function Get-Gorev($yol, $ad) {
  $t = Get-ScheduledTask -TaskPath $yol -TaskName $ad -ErrorAction SilentlyContinue
  if ($t) { [pscustomobject]@{ Tip = 'gorev'; Yol = $yol; Ad = $ad; Acik = [bool]$t.Settings.Enabled } }
}
function Set-Servis($ad, $tur) {
  $c = sc.exe config $ad start= $tur
  if ($LASTEXITCODE) { throw "sc.exe config $ad $tur -> $LASTEXITCODE $c" }
  if ((Get-Servis $ad).Baslangic -ne $tur) { throw "$ad istenen değere geçmedi" }
}
function Test-DosyaVar($komut) {
  # Yalnız çalıştırılan dosyaya bakar; yol tırnaklı değilse emin olunamaz, "var" sayılır.
  if ($komut -notmatch '^\s*"([^"]+\.exe)"') { return $true }
  Test-Path -LiteralPath ([Environment]::ExpandEnvironmentVariables($Matches[1]))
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
    $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" $Islem -Yedek `"$Yedek`""
    "Bitti, çıkış kodu $($p.ExitCode). Ayrıntı: $Yedek\gunluk.txt"; exit $p.ExitCode
  }
  
  $kilit = New-Object Threading.Mutex $false, 'Global\Win10Hafif'
  if (-not $kilit.WaitOne(0)) { 'Betik zaten çalışıyor.'; exit 1 }
}
$isler = @()
foreach ($s in $Servisler) {
  $e = Get-Servis $s.Ad
  $not = if (-not $e) { 'yok' } elseif ($e.Baslangic -eq $s.Yeni) { 'zaten uygun' } elseif ($e.Baslangic -notin 'auto', 'delayed-auto') { 'otomatik değil, atlandı' } elseif ($s.YalnizDosyaYoksa -and (Test-DosyaVar $e.Komut)) { 'program kurulu, atlandı' } else { '' }
  $isler += [pscustomobject]@{ Tip = 'servis'; Ad = $s.Ad; Eski = $e.Baslangic; Yeni = $s.Yeni; Not = $not; Neden = $s.Neden; Kayit = $e }
}
foreach ($g in $Gorevler) {
  $e = Get-Gorev $g.Yol $g.Ad
  $not = if (-not $e) { 'yok' } elseif (-not $e.Acik) { 'zaten kapalı' } elseif ($g.YalnizServisKapaliysa -and (Get-Servis $g.YalnizServisKapaliysa).Baslangic -ne 'disabled') { 'servisi açık, atlandı' } else { '' }
  $isler += [pscustomobject]@{ Tip = 'gorev'; Ad = $g.Yol + $g.Ad; Eski = $(if ($e.Acik) { 'açık' } else { 'kapalı' }); Yeni = 'kapalı'; Not = $not; Neden = $g.Neden; Kayit = $e }
}
if ($Islem -eq 'Durum') { $isler | Format-Table Tip, Ad, Eski, Yeni, Not, Neden -AutoSize -Wrap; "Yedek var mı: $(Test-Path -LiteralPath $dosya)"; exit 0 }

New-Item -ItemType Directory -Force $Yedek | Out-Null
$hata = 0
function Yaz($m) { $m; "$(Get-Date -Format s) $m" | Out-File -LiteralPath (Join-Path $Yedek 'gunluk.txt') -Append -Encoding utf8 }
Yaz "== $Islem =="
$kayit = @(); if (Test-Path -LiteralPath $dosya) { $kayit = @((Get-Content -LiteralPath $dosya -Raw -Encoding UTF8 | ConvertFrom-Json).Ogeler) }

if ($Islem -eq 'Uygula') {
  $yap = @($isler | Where-Object { -not $_.Not }); $onceki = $kayit.Count
  # Daha önce yedeklenmiş öğenin ilk (gerçek) eski değeri asla ezilmez.
  foreach ($i in $yap) { if (-not ($kayit | Where-Object { $_.Tip -eq $i.Tip -and "$($_.Yol)$($_.Ad)" -eq $i.Ad })) { $kayit += $i.Kayit } }
  if ($kayit.Count -gt $onceki) { Save-Yedek $kayit }
  # shortcut: çalışan WSL1 dağıtımı bu denetimde görünmez; WSL1 kullanılıyorsa önce 'wsl --shutdown'.
  $wslAcik = [bool](Get-Process vmmemWSL, vmmem, wsl, wslhost -ErrorAction SilentlyContinue)
  foreach ($i in $yap) {
    try {
      if ($i.Tip -eq 'gorev') { Disable-ScheduledTask -TaskPath $i.Kayit.Yol -TaskName $i.Kayit.Ad | Out-Null }
      else {
        Set-Servis $i.Ad $i.Yeni
        if ($i.Kayit.Calisiyor -and -not ($wslAcik -and $i.Ad -eq 'WSLService')) { Stop-Service $i.Ad }
      }
      Yaz "TAMAM $($i.Ad): $($i.Eski) -> $($i.Yeni)"
    } catch { $hata++; Yaz "HATA $($i.Ad): $_" }
  }
  foreach ($i in $isler | Where-Object Not) { Yaz "ATLANDI $($i.Ad): $($i.Not)" }
} else {
  if (-not $kayit) { Yaz 'Yedek yok, geri alınacak bir şey bulunamadı.'; exit 1 }
  $kalan = @()
  foreach ($k in $kayit) {
    try {
      if ($k.Tip -notin 'servis', 'gorev' -or ($k.Tip -eq 'servis' -and $k.Baslangic -notin 'auto', 'delayed-auto')) { throw 'yedek kaydı geçersiz' }
      if ($k.Tip -eq 'gorev') { if ($k.Acik) { Enable-ScheduledTask -TaskPath $k.Yol -TaskName $k.Ad | Out-Null } }
      else { if ((Get-Servis $k.Ad).Baslangic -ne $k.Baslangic) { Set-Servis $k.Ad $k.Baslangic }; if ($k.Calisiyor) { Start-Service $k.Ad } }
      Yaz "GERI ALINDI $($k.Yol)$($k.Ad)"
    } catch { $hata++; $kalan += $k; Yaz "HATA $($k.Yol)$($k.Ad): $_" }
  }
  # Geri alınamayanlar yedekte kalır ki yalnız onlar yeniden denensin.
  Copy-Item -LiteralPath $dosya (Join-Path $Yedek "geri-alindi-$(Get-Date -Format yyyyMMdd-HHmmss).json")
  if ($kalan) { Save-Yedek $kalan } else { Remove-Item -LiteralPath $dosya }
}
Yaz "Hata sayısı: $hata"
exit [int]($hata -gt 0)
