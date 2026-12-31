#Requires -Version 5.1
# Salt okunur işlev kontrolü. Yeniden başlattıktan sonra çalıştır; öncekiyle karşılaştır.
$k = [ordered]@{}
function Dene($ad, [scriptblock]$b) { try { $k[$ad] = & $b } catch { $k[$ad] = "HATA: $_" } }
$srv = { param($n) (Get-Service $n).Status.ToString() }
Dene 'Internet (HTTPS)' { [int](Invoke-WebRequest 'https://www.microsoft.com' -UseBasicParsing -TimeoutSec 15).StatusCode }
Dene 'DNS' { [bool][Net.Dns]::GetHostAddresses('www.microsoft.com') }
Dene 'Ses hizmeti' { & $srv Audiosrv }
Dene 'Ses aygıtı' { (Get-PnpDevice -Class AudioEndpoint -PresentOnly -Status OK).FriendlyName -join '; ' }
Dene 'Ekran kartı' { (Get-CimInstance Win32_VideoController | ForEach-Object { "$($_.Name) $($_.DriverVersion) $($_.Status)" }) -join '; ' }
Dene 'USB sorunlu aygıt' { @(Get-PnpDevice -Class USB, HIDClass, Keyboard, Mouse -PresentOnly | Where-Object Status -ne 'OK').Count }
Dene 'Bluetooth aygıtı' { @(Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue).Count }
Dene 'Pano hizmeti' { & $srv 'cbdhsvc_*' }
Dene 'Arama dizini (WSearch)' { "$(& $srv WSearch) / $((Get-Service WSearch).StartType)" }
Dene 'Arama arayüzü' { (Get-AppxPackage Microsoft.Windows.Search).Status.ToString() }
Dene 'Güvenlik duvarı' { & $srv mpssvc }
Dene 'Defender' { "$(& $srv WinDefend) / $((Get-Service WinDefend).StartType)" }
Dene 'Windows Update' { (Get-Service wuauserv).StartType.ToString() }
[pscustomobject]$k | Format-List

