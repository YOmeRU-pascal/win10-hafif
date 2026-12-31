#Requires -Version 5.1
# Salt okunur ölçüm: bellek dökümü, CPU, işlem ve servis sayısı. Hiçbir ayarı değiştirmez.
# Yönetici olarak çalışırsa fiziksel bellek sayfalarını kullanım türüne göre de sayar.
param([string]$Etiket = 'olcum', [int]$Saniye = 60, [string]$Klasor = "$PSScriptRoot\olcumler")
$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Diagnostics;
public static class Pfn {
  [StructLayout(LayoutKind.Sequential)] struct SI { public uint Ver, Magic, Cls; public IntPtr Data; public uint Len; }
  [StructLayout(LayoutKind.Sequential, Pack=4)] struct TP { public uint Count; public long Luid; public uint Attr; }
  [DllImport("ntdll")] static extern int NtQuerySystemInformation(int c, ref SI i, int l, out int r);
  [DllImport("advapi32", SetLastError=true)] static extern bool OpenProcessToken(IntPtr h, uint a, out IntPtr t);
  [DllImport("advapi32", SetLastError=true, CharSet=CharSet.Unicode)] static extern bool LookupPrivilegeValue(string s, string n, out long l);
  [DllImport("advapi32", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref TP n, int l, IntPtr p, IntPtr r);
  static void Priv(string n) { IntPtr t; TP p = new TP(); p.Count=1; p.Attr=2;
    if(!OpenProcessToken(Process.GetCurrentProcess().Handle,0x28,out t)||!LookupPrivilegeValue(null,n,out p.Luid)||!AdjustTokenPrivileges(t,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0) throw new Exception("Yetki alinamadi: "+n); }
  static int Q(uint cls, IntPtr d, int len, out int ret) { SI s=new SI(); s.Ver=45; s.Magic=0x6B756843; s.Cls=cls; s.Data=d; s.Len=(uint)len; return NtQuerySystemInformation(79, ref s, Marshal.SizeOf(typeof(SI)), out ret); }
  // [kullanim turu, liste] -> sayfa sayisi. Liste 6 = Active (kullanimda).
  public static long[,] Say() {
    Priv("SeProfileSingleProcessPrivilege"); Priv("SeDebugPrivilege");
    long[,] n=new long[16,8]; int r, st=-1; IntPtr m=Marshal.AllocHGlobal(65536); int off=0, cnt=0;
    try {
      for(int v=2; v>=1 && st!=0; v--) { for(int i=0;i<65536;i+=8) Marshal.WriteInt64(m,i,0); Marshal.WriteInt32(m,0,v); st=Q(17,m,65536,out r);
        if(st==0){ cnt=Marshal.ReadInt32(m, v==2?8:4); off=v==2?16:8; } }
      if(st!=0) throw new Exception("Bellek araliklari okunamadi 0x"+st.ToString("x"));
      const int B=65536; int size=192+B*24; IntPtr p=Marshal.AllocHGlobal(size);
      try { for(int k=0;k<cnt;k++){ long b=Marshal.ReadInt64(m,off+k*16), c=Marshal.ReadInt64(m,off+k*16+8);
          for(long s=0;s<c;s+=B){ int q=(int)Math.Min(B,c-s); for(int i=0;i<192;i+=8) Marshal.WriteInt64(p,i,0);
            Marshal.WriteInt32(p,0,1); Marshal.WriteInt32(p,4,1); Marshal.WriteInt64(p,8,q);
            for(int i=0;i<q;i++){ Marshal.WriteInt64(p,192+i*24,0); Marshal.WriteInt64(p,200+i*24,b+s+i); Marshal.WriteInt64(p,208+i*24,0); }
            st=Q(6,p,192+q*24,out r); if(st!=0) throw new Exception("PFN sorgusu 0x"+st.ToString("x"));
            for(int i=0;i<q;i++){ int f=Marshal.ReadInt32(p,192+i*24); n[f&15,(f>>4)&7]++; } } }
      } finally { Marshal.FreeHGlobal(p); }
    } finally { Marshal.FreeHGlobal(m); }
    return n; }
}
'@

$snap = { @{ T = [Diagnostics.Stopwatch]::GetTimestamp(); P = @(Get-CimInstance Win32_PerfRawData_PerfProc_Process) } }
$a = & $snap; Start-Sleep $Saniye; $b = & $snap
$sn = ($b.T - $a.T) / [Diagnostics.Stopwatch]::Frequency; $cek = [Environment]::ProcessorCount
$eski = @{}; $a.P | ForEach-Object { $eski["$($_.IDProcess)|$($_.Name)"] = $_.PercentProcessorTime }
$isl = $b.P | Where-Object { $_.Name -notin '_Total', 'Idle' } | ForEach-Object {
  $k = "$($_.IDProcess)|$($_.Name)"
  [pscustomobject]@{ Ad = $_.Name -replace '#\d+$'; WS = $_.WorkingSetPrivate / 1MB
    CPU = $(if ($eski.ContainsKey($k)) { 100 * ($_.PercentProcessorTime - $eski[$k]) / 1e7 / $sn / $cek } else { 0 }) } }
$bosA = ($a.P | Where-Object Name -eq 'Idle').PercentProcessorTime; $bosB = ($b.P | Where-Object Name -eq 'Idle').PercentProcessorTime
$m = Get-CimInstance Win32_PerfRawData_PerfOS_Memory; $os = Get-CimInstance Win32_OperatingSystem
$srv = @(Get-CimInstance Win32_Service | Where-Object State -eq 'Running')
$toplam = $os.TotalVisibleMemorySize / 1KB
$grup = $isl | Group-Object Ad | ForEach-Object { [pscustomobject]@{ Ad = $_.Name; Adet = $_.Count
    OzelMB = [math]::Round(($_.Group | Measure-Object WS -Sum).Sum, 1); CPU = [math]::Round(($_.Group | Measure-Object CPU -Sum).Sum, 2) } } | Sort-Object OzelMB -Descending
$s = [ordered]@{
  Etiket = $Etiket; Zaman = (Get-Date -Format s); Acilis = $os.LastBootUpTime.ToString('s'); Yonetici = $admin
  ToplamMB = [int]$toplam; BostaMB = [int]($m.AvailableBytes / 1MB); KullanilanMB = [int]($toplam - $m.AvailableBytes / 1MB)
  CPUyuzde = [math]::Round(100 - 100 * ($bosB - $bosA) / 1e7 / $sn / $cek, 2)
  Islem = @($isl).Count; Servis = $srv.Count; IslemOzelMB = [int]($isl | Measure-Object WS -Sum).Sum
  SayfaliHavuzMB = [int]($m.PoolPagedResidentBytes / 1MB); SayfasizHavuzMB = [int]($m.PoolNonpagedBytes / 1MB)
  OnbellekMB = [int](($m.StandbyCacheCoreBytes + $m.StandbyCacheNormalPriorityBytes + $m.StandbyCacheReserveBytes) / 1MB)
  TamBosMB = [int]($m.FreeAndZeroPageListBytes / 1MB); Servisler = ($srv.Name | Sort-Object); Islemler = $grup }
if ($admin) {
  try {
    $n = [Pfn]::Say(); $ad = 'IslemOzel', 'EslenmisDosya', 'PaylasilanBellek', 'SayfaTablosu', 'SayfaliHavuz', 'SayfasizHavuz', 'SistemPTE', 'OturumOzel', 'DosyaSistemiMeta', 'AWE', 'SurucuKilitli', 'CekirdekYigini', 'T12', 'T13', 'T14', 'T15'
    $s.SayfaDokumuMB = @(0..15 | ForEach-Object { $u = $_; $t = 0; 0..7 | ForEach-Object { $t += $n.GetValue($u, $_) }
        if ($t) { [pscustomobject]@{ Tur = $ad[$u]; KullanimdaMB = [math]::Round($n.GetValue($u, 6) / 256, 1); BeklemeMB = [math]::Round(($n.GetValue($u, 2) + $n.GetValue($u, 3) + $n.GetValue($u, 4)) / 256, 1); BosMB = [math]::Round(($n.GetValue($u, 0) + $n.GetValue($u, 1)) / 256, 1); ToplamMB = [math]::Round($t / 256, 1) } } })
  } catch { $s.SayfaDokumuHata = "$_" }
  try { $s.BellekSikistirma = (Get-MMAgent).MemoryCompression } catch { $s.BellekSikistirma = "okunamadi: $_" }
}
New-Item -ItemType Directory -Force $Klasor | Out-Null
$dosya = Join-Path $Klasor ("{0}-{1}.json" -f $Etiket, (Get-Date -Format 'yyyyMMdd-HHmmss'))
$s | ConvertTo-Json -Depth 5 | Out-File $dosya -Encoding utf8
$dosya
