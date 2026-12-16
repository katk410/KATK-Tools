if (-not ('KATKPrn.NetPrinter' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
namespace KATKPrn
{
    public static class NetPrinter
    {
        /// <summary>Thử kết nối các cổng tới mọi địa chỉ cùng lúc. Trả về "ip|cổng,cổng".</summary>
        public static string[] Scan(string[] hosts, int[] ports, int timeoutMs)
        {
            List<TcpClient> s = new List<TcpClient>(); List<IAsyncResult> a = new List<IAsyncResult>(); List<string> h = new List<string>(); List<int> p = new List<int>();
            foreach (int port in ports) foreach (string ip in hosts)
            {
                TcpClient c = new TcpClient(AddressFamily.InterNetwork);
                try { a.Add(c.BeginConnect(IPAddress.Parse(ip), port, null, null)); s.Add(c); h.Add(ip); p.Add(port); } catch { c.Close(); }
            }
            DateTime end = DateTime.Now.AddMilliseconds(timeoutMs);
            SortedDictionary<string, string> r = new SortedDictionary<string, string>(StringComparer.Ordinal);
            for (int i = 0; i < s.Count; i++)
            {
                int left = Math.Max(0, (int)(end - DateTime.Now).TotalMilliseconds);
                try
                {
                    if (a[i].AsyncWaitHandle.WaitOne(left)) { s[i].EndConnect(a[i]); string o; r[h[i]] = r.TryGetValue(h[i], out o) ? o + "," + p[i] : "" + p[i]; }
                }
                catch { }
                try { s[i].Close(); } catch { }
            }
            List<string> res = new List<string>();
            foreach (KeyValuePair<string, string> k in r) res.Add(k.Key + "|" + k.Value);
            return res.ToArray();
        }

        public static string[] SelfIPs()
        {
            List<string> l = new List<string>(); l.Add("127.0.0.1");
            foreach (NetworkInterface ni in NetworkInterface.GetAllNetworkInterfaces())
                foreach (UnicastIPAddressInformation u in ni.GetIPProperties().UnicastAddresses)
                    if (u.Address.AddressFamily == AddressFamily.InterNetwork) l.Add(u.Address.ToString());
            return l.ToArray();
        }

        // ---- SNMP v1 (chỉ đọc, community "public") ----
        static byte[] Tlv(byte tag, byte[] v)
        {
            List<byte> b = new List<byte>(); b.Add(tag);
            if (v.Length < 128) b.Add((byte)v.Length);
            else if (v.Length < 256) { b.Add(0x81); b.Add((byte)v.Length); }
            else { b.Add(0x82); b.Add((byte)(v.Length >> 8)); b.Add((byte)v.Length); }
            b.AddRange(v); return b.ToArray();
        }
        static byte[] Cat(params byte[][] x) { List<byte> b = new List<byte>(); foreach (byte[] y in x) b.AddRange(y); return b.ToArray(); }
        static byte[] Oid(string s)
        {
            string[] p = s.Split('.'); List<byte> b = new List<byte>();
            b.Add((byte)(int.Parse(p[0]) * 40 + int.Parse(p[1])));
            for (int i = 2; i < p.Length; i++)
            {
                uint v = uint.Parse(p[i]); List<byte> t = new List<byte>(); t.Add((byte)(v & 127)); v >>= 7;
                while (v > 0) { t.Insert(0, (byte)((v & 127) | 128)); v >>= 7; }
                b.AddRange(t);
            }
            return Tlv(6, b.ToArray());
        }
        static bool Next(byte[] d, ref int i, int end, out byte tag, out int at, out int len)
        {
            tag = 0; at = 0; len = 0;
            if (i + 2 > end) return false;
            tag = d[i++]; int l = d[i++];
            if (l >= 128) { int n = l & 127; l = 0; if (n > 3 || i + n > end) return false; while (n-- > 0) l = (l << 8) | d[i++]; }
            if (i + l > end) return false;
            at = i; len = l; i += l; return true;
        }
        public static string SnmpGet(string ip, string oid, int timeoutMs)
        {
            byte[] nul = new byte[] { 5, 0 }, zero = new byte[] { 2, 1, 0 };
            byte[] pdu = Tlv(0xA0, Cat(new byte[] { 2, 1, 1 }, zero, zero, Tlv(0x30, Tlv(0x30, Cat(Oid(oid), nul)))));
            byte[] req = Tlv(0x30, Cat(zero, Tlv(4, Encoding.ASCII.GetBytes("public")), pdu));
            for (int n = 0; n < 2; n++)
            {
                try
                {
                    using (UdpClient u = new UdpClient())
                    {
                        u.Client.ReceiveTimeout = timeoutMs; u.Connect(ip, 161); u.Send(req, req.Length);
                        IPEndPoint ep = null; byte[] d = u.Receive(ref ep);
                        byte t; int at, len, i = 0;
                        if (!Next(d, ref i, d.Length, out t, out at, out len) || t != 0x30) return null;
                        i = at; int end = at + len;
                        Next(d, ref i, end, out t, out at, out len); Next(d, ref i, end, out t, out at, out len);
                        if (!Next(d, ref i, end, out t, out at, out len) || t != 0xA2) return null;
                        i = at; end = at + len;
                        Next(d, ref i, end, out t, out at, out len);
                        if (!Next(d, ref i, end, out t, out at, out len) || d[at] != 0) return null;
                        Next(d, ref i, end, out t, out at, out len);
                        if (!Next(d, ref i, end, out t, out at, out len)) return null;
                        i = at; end = at + len; if (!Next(d, ref i, end, out t, out at, out len)) return null;
                        i = at; end = at + len; if (!Next(d, ref i, end, out t, out at, out len)) return null;
                        if (!Next(d, ref i, end, out t, out at, out len) || t != 4) return null;
                        return Encoding.UTF8.GetString(d, at, len).Trim('\0', ' ', '\r', '\n');
                    }
                }
                catch (SocketException) { }
                catch { return null; }
            }
            return null;
        }

        // ---- IPP Get-Printer-Attributes ----
        static void IppAttr(MemoryStream m, byte tag, string name, string val)
        {
            byte[] n = Encoding.ASCII.GetBytes(name), v = Encoding.UTF8.GetBytes(val);
            m.WriteByte(tag); m.WriteByte((byte)(n.Length >> 8)); m.WriteByte((byte)n.Length); m.Write(n, 0, n.Length);
            m.WriteByte((byte)(v.Length >> 8)); m.WriteByte((byte)v.Length); m.Write(v, 0, v.Length);
        }
        public static Dictionary<string, string> Ipp(string ip, int port, string path, int timeoutMs)
        {
            try
            {
                MemoryStream m = new MemoryStream();
                m.Write(new byte[] { 1, 1, 0, 0x0B, 0, 0, 0, 1, 1 }, 0, 9);
                IppAttr(m, 0x47, "attributes-charset", "utf-8"); IppAttr(m, 0x48, "attributes-natural-language", "en");
                IppAttr(m, 0x45, "printer-uri", "ipp://" + ip + ":" + port + path);
                IppAttr(m, 0x44, "requested-attributes", "printer-make-and-model");
                foreach (string a in new string[] { "printer-device-id", "printer-name", "document-format-supported", "printer-info", "printer-state-reasons" }) IppAttr(m, 0x44, "", a);
                m.WriteByte(3);
                HttpWebRequest q = (HttpWebRequest)WebRequest.Create("http://" + ip + ":" + port + path);
                q.Method = "POST"; q.ContentType = "application/ipp"; q.Timeout = timeoutMs; q.ReadWriteTimeout = timeoutMs; q.Proxy = null; q.KeepAlive = false; q.AllowAutoRedirect = false; q.ServicePoint.Expect100Continue = false;
                byte[] b = m.ToArray(); q.ContentLength = b.Length;
                using (Stream s = q.GetRequestStream()) s.Write(b, 0, b.Length);
                byte[] d;
                using (WebResponse r = q.GetResponse()) using (Stream s = r.GetResponseStream())
                {
                    MemoryStream o = new MemoryStream(); byte[] t = new byte[8192]; int n;
                    while ((n = s.Read(t, 0, t.Length)) > 0 && o.Length < 1048576) o.Write(t, 0, n);
                    d = o.ToArray();
                }
                if (d.Length < 9 || d[2] >= 4) return null;
                Dictionary<string, string> res = new Dictionary<string, string>(); string last = ""; int i = 8;
                while (i < d.Length)
                {
                    byte tag = d[i++]; if (tag == 3) break; if (tag < 0x10) continue;
                    if (i + 2 > d.Length) break; int nl = (d[i] << 8) | d[i + 1]; i += 2; if (i + nl + 2 > d.Length) break;
                    if (nl > 0) last = Encoding.ASCII.GetString(d, i, nl); i += nl;
                    int vl = (d[i] << 8) | d[i + 1]; i += 2; if (i + vl > d.Length) break;
                    if (tag >= 0x40 && tag < 0x60) { string v = Encoding.UTF8.GetString(d, i, vl); res[last] = res.ContainsKey(last) ? res[last] + "," + v : v; }
                    i += vl;
                }
                return res;
            }
            catch { return null; }
        }

        public static string Crc(string s)
        {
            int r = 0;
            foreach (byte c in Encoding.GetEncoding(1252).GetBytes(s)) { r ^= c; for (int k = 0; k < 8; k++) r = (r & 1) != 0 ? (r >> 1) ^ 0xA001 : r >> 1; }
            return r.ToString("X");
        }
    }
}
"@
}

function global:ConvertFrom-KPDeviceId([string]$Text) {
    # Chuỗi IEEE 1284: "MFG:Canon;MDL:LBP2900;CMD:...;CID:...;"
    $h = @{}
    foreach ($kv in "$Text".Split(';')) { if ($kv -match '^\s*([^:]+?)\s*:\s*(.*?)\s*$') { $k = $Matches[1].ToUpper(); if (-not $h.ContainsKey($k)) { $h[$k] = $Matches[2] } } }
    return @{
        Mfg = "$(if ($h['MFG']) { $h['MFG'] } else { $h['MANUFACTURER'] })"; Mdl = "$(if ($h['MDL']) { $h['MDL'] } else { $h['MODEL'] })"
        Cmd = "$(if ($h['CMD']) { $h['CMD'] } else { $h['COMMAND SET'] })"; Cid = @("$(if ($h['CID']) { $h['CID'] } else { $h['COMPATIBLEID'] })".Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }
}

function global:Get-KPIdsFromDeviceId($Id) {
    # Windows đặt mã phần cứng = 20 ký tự đầu của hãng+model + CRC16
    if (-not $Id.Mfg -or -not $Id.Mdl) { return @() }
    $s = $Id.Mfg + $Id.Mdl
    $core = ($s.Substring(0, [Math]::Min(20, $s.Length)) + [KATKPrn.NetPrinter]::Crc($s)) -replace '[ ,]', '_'
    $out = @("USBPRINT\$core", "LPTENUM\$core", $core)
    foreach ($c in $Id.Cid) { $c = $c -replace '[ ,]', '_'; $out += "USBPRINT\1284_CID_$c"; $out += "1284_CID_$c" }
    return $out
}

function global:Get-KPNetPrinterInfo([string]$Ip, [int[]]$Ports) {
    $raw = $null; $ipp = $null; $ippUrl = $null; $name = $null; $fmt = ''
    if ($Ports -contains 631) {
        foreach ($p in '/ipp/print', '/ipp/printer', '/ipp', '/') {
            $a = [KATKPrn.NetPrinter]::Ipp($Ip, 631, $p, 2500)
            if ($a -and $a.Count -and $a.ContainsKey('printer-make-and-model')) { $ipp = $a; $ippUrl = "http://$($Ip):631$p"; break }
        }
        if ($ipp) { $name = $ipp['printer-make-and-model']; $raw = $ipp['printer-device-id']; $fmt = "$($ipp['document-format-supported'])" }
    }
    if (-not $raw) { $raw = [KATKPrn.NetPrinter]::SnmpGet($Ip, '1.3.6.1.4.1.2699.1.2.1.2.1.1.3.1', 1200) }
    if (-not $name) { $name = [KATKPrn.NetPrinter]::SnmpGet($Ip, '1.3.6.1.2.1.25.3.2.1.3.1', 1200) }
    if (-not $name -and $raw) { $x = ConvertFrom-KPDeviceId $raw; $name = "$($x.Mfg) $($x.Mdl)".Trim() }
    # Chỉ mở cổng 631 mà không trả lời kiểu máy in thì không phải máy in
    if (-not $name -and -not ($Ports -contains 9100)) { return $null }
    $id = ConvertFrom-KPDeviceId $raw
    if (-not $id.Mfg -and $name -match '^(HP|Canon|EPSON|Brother|Xerox|RICOH|KYOCERA|Lexmark|Samsung|Pantum|OKI|KONICA MINOLTA|SHARP|TOSHIBA|FUJIFILM)\s+(.+)$') { $id.Mfg = $Matches[1]; $id.Mdl = $Matches[2] }
    return [pscustomobject]@{
        IP = $Ip; Ports = @($Ports); Name = $(if ($name) { $name } else { "Máy in chưa rõ model" }); HwIds = @(Get-KPIdsFromDeviceId $id); IppUrl = $ippUrl
        Raw = [bool]($Ports -contains 9100); Pcl6 = ("$($id.Cmd) $fmt" -match '(?i)PCL\s?-?XL|PCL\s?6|PXL'); Ps = ("$($id.Cmd) $fmt" -match '(?i)POSTSCRIPT|\bPS\b')
    }
}

function global:Find-KPNetPrinters([int]$TimeoutMs = 3000, [switch]$IncludeSelf) {
    $self = [KATKPrn.NetPrinter]::SelfIPs()
    $hosts = @([KATKPrn.Net]::LanHosts() | ForEach-Object { $_.ToString() } | Where-Object { $IncludeSelf -or $self -notcontains $_ })
    if ($hosts.Count -eq 0) { return @() }
    $out = @()
    foreach ($l in [KATKPrn.NetPrinter]::Scan($hosts, @(9100, 631), $TimeoutMs)) {
        $ip, $ports = $l.Split('|')
        $i = Get-KPNetPrinterInfo $ip @($ports.Split(',') | ForEach-Object { [int]$_ })
        if ($i) { $out += $i }
    }
    return $out
}

function global:Install-KPNetDriver($Info) {
    # Trả về tên driver dùng được, $null nếu không có
    $arch = Get-KPArch
    if (@($Info.HwIds).Count -eq 0) { Write-Host "   Máy in không cho biết model, không tự chọn driver được" -ForegroundColor Yellow; return $null }
    $m = Find-KPStoreDriver $Info.HwIds $arch
    if ($m) { Write-Host "   ✔ Driver có sẵn trong Windows: $m" -ForegroundColor Green; return $m }
    foreach ($src in 'catalog', 'vendor') {
        $hit = if ($src -eq 'catalog') { Find-KPCatalogDriver -HwIds $Info.HwIds -Arch $arch } else { Find-KPVendorDriver -HwIds $Info.HwIds -Arch $arch }
        if (-not $hit) { continue }
        Write-Host "   Cài: $($hit.Model)" -ForegroundColor Gray
        $ok = Install-KPInfDriver -Dir $hit.Dir -Model $hit.Model
        Remove-Item $(if ($hit.Root) { $hit.Root } else { Split-Path $hit.Dir }) -Recurse -Force -ErrorAction SilentlyContinue
        if ($ok) { return $hit.Model }
    }
    return $null
}

function global:Get-KPFreeQueueName([string]$Name) {
    $n = ($Name -replace '[\\,!]', ' ').Trim(); if (-not $n) { $n = 'Máy in mạng' }
    $have = @((Get-Printer -ErrorAction SilentlyContinue).Name); $q = $n
    for ($i = 2; $have -contains $q; $i++) { $q = "$n ($i)" }
    return $q
}

function global:Add-KPNetPrinter($Info, [string]$Driver) {
    $port = "IP_$($Info.IP)"
    if (-not (Get-PrinterPort -ErrorAction SilentlyContinue | Where-Object Name -eq $port)) { Add-PrinterPort -Name $port -PrinterHostAddress $Info.IP -PortNumber 9100 -ErrorAction Stop }
    $old = Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.PortName -eq $port -and $_.DriverName -eq $Driver } | Select-Object -First 1
    if ($old) { return $old.Name }
    $q = Get-KPFreeQueueName $Info.Name
    Add-Printer -Name $q -DriverName $Driver -PortName $port -ErrorAction Stop
    return $q
}

function global:Test-KPIppSupported { return [bool]((Get-Command Add-Printer -ErrorAction SilentlyContinue).Parameters.ContainsKey('IppURL')) }

function global:Add-KPIppPrinter($Info) {
    # Driver chung của Windows (IPP), không phải tải gì
    $before = @((Get-Printer -ErrorAction SilentlyContinue).Name)
    # Windows có khi báo lỗi 0x80070057 dù vẫn tạo xong máy in: xem kết quả thật thay vì tin mã lỗi
    $err = $null
    try { Add-Printer -IppURL $Info.IppUrl -ErrorAction Stop } catch { $err = $_.Exception.Message }
    for ($i = 0; $i -lt 20; $i++) {
        $n = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $before -notcontains $_.Name }) | Select-Object -First 1
        if ($n) { return $n.Name }
        Start-Sleep -Milliseconds 500
    }
    throw "Windows không tạo được máy in$(if ($err) { ": $err" })"
}