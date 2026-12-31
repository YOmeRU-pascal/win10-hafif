import argparse
import ctypes as ct
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from ctypes import wintypes as wt

VERSION = re.compile(r"_(\d+\.\d+\.\d+\.\d+)_")
USER_SUFFIX = re.compile(r"_[0-9a-f]{4,}$")
TASK_ROOT = "\\Microsoft\\Windows\\"
START = {
    "boot": "Boot", "system": "System", "auto": "Auto",
    "delayedauto": "Auto", "demand": "Manual", "disabled": "Disabled",
}
MODES = {"Auto": "Otomatik", "Manual": "Elle", "Disabled": "Kapalı"}
DRIVERS = {"kerneldriver", "filesystemdriver"}
AUTO_NOTE = "Bazı servisleri kurulum sonradan otomatik yapar; budama sayılmaz."

POWERSHELL = r"""
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = $OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$services = @(Get-CimInstance -ClassName Win32_Service -Property Name,StartMode |
    Select-Object Name,StartMode)
$tasks = @(Get-ScheduledTask -TaskPath '\Microsoft\Windows\*' |
    Select-Object TaskPath,TaskName,@{Name='State';Expression={[string]$_.State}})
ConvertTo-Json -InputObject @{services=$services; tasks=$tasks} -Depth 4 -Compress
"""


class DeltaInput(ct.Structure):
    _fields_ = [("data", ct.c_void_p), ("size", ct.c_size_t), ("editable", wt.BOOL)]


class DeltaOutput(ct.Structure):
    _fields_ = [("data", ct.c_void_p), ("size", ct.c_size_t)]


def bind(dll, name, result, *args):
    fn = getattr(dll, name)
    fn.restype, fn.argtypes = result, args
    return fn


def version(name):
    match = VERSION.search(name)
    return tuple(map(int, match[1].split("."))) if match else (0, 0, 0, 0)


def manifest_decoder(winsxs, arch):
    candidates = winsxs.glob(f"{arch}_microsoft-windows-servicingstack_*/wcp.dll")
    wcp = max(candidates, key=lambda p: (version(p.parent.name), p.parent.name),
              default=None)
    if wcp is None:
        raise FileNotFoundError("WinSxS içinde Servicing Stack wcp.dll bulunamadı.")

    kernel = ct.WinDLL("kernel32.dll", use_last_error=True)
    handle, ptr = wt.HANDLE, ct.c_void_p
    load = bind(kernel, "LoadLibraryExW", handle, wt.LPCWSTR, handle, wt.DWORD)
    free = bind(kernel, "FreeLibrary", wt.BOOL, handle)
    find = bind(kernel, "FindResourceW", handle, handle, ptr, ptr)
    size_of = bind(kernel, "SizeofResource", wt.DWORD, handle, handle)
    load_res = bind(kernel, "LoadResource", handle, handle, handle)
    lock_res = bind(kernel, "LockResource", ptr, handle)
    module = load(str(wcp), None, 0x00000002)  # Yalnız veri olarak yükle.
    if not module:
        raise ct.WinError(ct.get_last_error())
    try:
        resource = find(module, 1, 614)
        if not resource:
            raise ct.WinError(ct.get_last_error())
        size = size_of(module, resource)
        loaded = load_res(module, resource)
        address = lock_res(loaded) if loaded else None
        if not size or not address:
            raise RuntimeError("wcp.dll içindeki 614/1 taban kaynağı okunamadı.")
        base = ct.string_at(address, size)
    finally:
        free(module)

    delta = ct.WinDLL("msdelta.dll", use_last_error=True)
    apply = bind(delta, "ApplyDeltaB", wt.BOOL, ct.c_int64,
                 DeltaInput, DeltaInput, ct.POINTER(DeltaOutput))
    release = bind(delta, "DeltaFree", wt.BOOL, ptr)

    def delta_input(data):
        return DeltaInput(ct.cast(ct.c_char_p(data), ptr), len(data), False)

    def decode(data):
        if data.startswith(b"DCM\x01"):
            data = data[4:]
            if not data.startswith(b"PA30"):
                raise ValueError("Geçersiz DCM/PA30 başlığı.")
        if not data.startswith(b"PA30"):
            return data
        output = DeltaOutput()
        if not apply(0, delta_input(base), delta_input(data), ct.byref(output)):
            raise ct.WinError(ct.get_last_error())
        try:
            if not output.data:
                raise ValueError("Delta çıktısı boş.")
            return ct.string_at(output.data, output.size)
        finally:
            if output.data:
                release(output.data)

    return decode


def child(element, name):
    return element.find(f"{{*}}{name}")


def scan_manifests(winsxs, arch):
    decode = manifest_decoder(winsxs, arch)
    services, tasks, failed = {}, {}, 0
    prefixes = (arch + "_", "wow64_")

    def record(table, key, value, priority):
        if key not in table or priority > table[key][0]:
            table[key] = priority, value

    for path in (winsxs / "Manifests").iterdir():
        name = path.name.casefold()
        if not name.endswith(".manifest") or not name.startswith(prefixes):
            continue
        try:
            root = ET.fromstring(decode(path.read_bytes()))
        except (OSError, ValueError, LookupError, ET.ParseError):
            failed += 1
            continue
        priority = version(name), name.startswith(arch + "_"), name
        for element in root.iter():
            tag = element.tag.rsplit("}", 1)[-1]
            if tag == "serviceData":
                attrs = element.attrib
                key = attrs.get("name", "").strip().casefold()
                mode = START.get(attrs.get("start", "").strip().casefold())
                types = re.split(r"[\s,|;+]+", attrs.get("type", "").casefold())
                if key and mode and DRIVERS.isdisjoint(types):
                    record(services, key, mode, priority)
            elif tag == "Task":
                registration = child(element, "RegistrationInfo")
                uri = child(registration, "URI") if registration is not None else None
                key = (uri.text or "").strip().casefold() if uri is not None else ""
                if key.startswith(TASK_ROOT.casefold()):
                    settings = child(element, "Settings")
                    flag = child(settings, "Enabled") if settings is not None else None
                    enabled = flag is None or (flag.text or "").strip().lower() not in {
                        "false", "0",
                    }
                    record(tasks, key, enabled, priority)
    return ({k: v[1] for k, v in services.items()},
            {k: v[1] for k, v in tasks.items()}, failed)


def current_state(windows):
    system = windows / "Sysnative"
    if not system.is_dir():
        system = windows / "System32"
    exe = system / "WindowsPowerShell" / "v1.0" / "powershell.exe"
    result = subprocess.run(
        [str(exe), "-NoProfile", "-NonInteractive", "-Command", POWERSHELL],
        capture_output=True,
    )
    if result.returncode:
        detail = result.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"PowerShell sorgusu başarısız ({result.returncode}): {detail}")
    return json.loads(result.stdout.decode("utf-8-sig"))


def app_store_keys(sub):
    import winreg

    path = rf"SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\{sub}"
    try:
        key = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, path, 0,
                             winreg.KEY_READ | winreg.KEY_WOW64_64KEY)
    except FileNotFoundError:
        return []
    with key:
        return sorted(
            (winreg.EnumKey(key, i) for i in range(winreg.QueryInfoKey(key)[0])),
            key=str.casefold,
        )


def missing_apps():
    """Windows'ta kayıtlı olduğu hâlde bu hesapta kurulu olmayan Microsoft uygulamaları."""
    import winreg

    path = r"Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages"
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, path) as key:
        mine = {winreg.EnumKey(key, i).split("_")[0].casefold() for i in range(winreg.QueryInfoKey(key)[0])}
    return sorted({n for n in (k.split("_")[0] for k in app_store_keys("Applications"))
                   if n.startswith("Microsoft.") and n.casefold() not in mine}, key=str.casefold)


def compare(services, tasks, failed, live):
    auto_to_other, manual_to_disabled = [], []
    matched = now_auto = 0
    for row in sorted(live["services"], key=lambda r: r["Name"].casefold()):
        name, current = row["Name"], row["StartMode"]
        key = name.casefold()
        factory = services.get(key) or services.get(USER_SUFFIX.sub("", key))
        if factory is None:
            continue
        matched += 1
        if factory == "Auto" and current in {"Manual", "Disabled"}:
            auto_to_other.append({"ad": name, "şimdi": MODES[current]})
        elif factory == "Manual" and current == "Disabled":
            manual_to_disabled.append(name)
        elif factory != "Auto" and current == "Auto":
            now_auto += 1

    groups = {"fabrikada açık": [], "fabrikada da kapalı": [], "bilinmiyor": []}
    labels = {True: "fabrikada açık", False: "fabrikada da kapalı", None: "bilinmiyor"}
    for row in live["tasks"]:
        path = row["TaskPath"] + row["TaskName"]
        key = path.casefold()
        if row["State"] == "Disabled" and key.startswith(TASK_ROOT.casefold()):
            groups[labels[tasks.get(key)]].append(path)
    for names in groups.values():
        names.sort(key=str.casefold)

    return {
        "manifest servis tanımı": len(services),
        "eşleşen servis": matched,
        "açılamayan manifest": failed,
        "otomatikten elle veya kapalıya": auto_to_other,
        "elleden kapalıya": manual_to_disabled,
        "sonradan otomatik olan servis sayısı": now_auto,
        "uyarı": AUTO_NOTE,
        "kapalı görevler": groups,
        "kaldırılan hazır uygulamalar": app_store_keys("Deprovisioned"),
        "bu hesapta kurulu olmayan uygulamalar": missing_apps(),
    }


def print_list(title, rows):
    print(f"\n{title} ({len(rows)})")
    for row in rows:
        print(f"  {row}")


def main():
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description="WinSxS fabrika değerlerini güncel durumla karşılaştır.")
    parser.add_argument("--json", type=Path, metavar="DOSYA", help="Raporu yeni bir JSON dosyasına da yaz.")
    args = parser.parse_args()
    if sys.platform != "win32":
        raise RuntimeError("Bu betik yalnızca Windows 10 ve Windows 11'de çalışır.")
    ver = sys.getwindowsversion()
    if (ver.major, ver.minor) != (10, 0) or ver.build < 10240 or ver.product_type != 1:
        raise RuntimeError("Bu betik yalnızca Windows 10 ve Windows 11'de çalışır.")

    windows = Path(os.environ["SystemRoot"])
    arch = (os.environ.get("PROCESSOR_ARCHITEW6432") or
            os.environ["PROCESSOR_ARCHITECTURE"]).lower()
    defaults = scan_manifests(windows / "WinSxS", arch)
    report = compare(*defaults, current_state(windows))

    print(f"Manifest servis tanımı: {report['manifest servis tanımı']}")
    print(f"Eşleşen servis: {report['eşleşen servis']}")
    print(f"Açılamayan manifest: {report['açılamayan manifest']}")
    print_list("Fabrikada otomatik, şimdi elle veya kapalı", [
        f"{row['ad']} — {row['şimdi']}" for row in report["otomatikten elle veya kapalıya"]
    ])
    print_list("Fabrikada elle, şimdi kapalı", report["elleden kapalıya"])
    print(f"\nFabrikada otomatik değil, şimdi otomatik: {report['sonradan otomatik olan servis sayısı']}")
    print(report["uyarı"])
    for label, names in report["kapalı görevler"].items():
        print_list(f"Kapalı görevler — {label}", names)
    print_list("Kaldırılan hazır uygulamalar (paket aile adları)",
               report["kaldırılan hazır uygulamalar"])
    print_list("Windows'ta kayıtlı ama bu hesapta kurulu olmayan uygulamalar",
               report["bu hesapta kurulu olmayan uygulamalar"])

    if args.json:
        with args.json.open("x", encoding="utf-8") as file:
            json.dump(report, file, ensure_ascii=False, indent=2)
            file.write("\n")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError) as error:
        print(f"Hata: {error}", file=sys.stderr)
        sys.exit(1)
