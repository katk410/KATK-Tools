using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO.Compression;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Text;
using System;
namespace KATKDriver
{
    public class KhoDevice
    {
        public string Name = "", Class = "", Instance = "";
        public string Kind = "";
        public string Inf = "";
        public bool Started;
        public List<string> Ids = new List<string>();
        public int HardwareCount;
        public IEnumerable<string> HardwareIds { get { return Ids.Take(HardwareCount); } }
    }
    public class InfId
    {
        public string Id, Name;
        public int Min, Max;
    }
    public class InfInfo
    {
        public string File = "", Class = "", Version = "";
        public DateTime Date;
        public List<InfId> Ids = new List<InfId>();
    }
    public static class InfReader
    {
        class Deco { public string Text; public int Build, Type; public bool Win10; }
        public static InfInfo ReadFile(string path, string arch)
        {
            string t;
            try { t = System.IO.File.ReadAllText(path, Encoding.Default); }
            catch { return null; }
            InfInfo i = Parse(t, arch);
            i.File = path;
            return i;
        }
        public static InfInfo Parse(string text, string arch)
        {
            var inf = new InfInfo();
            var sec = Sections(text);
            List<string> v;
            if (sec.TryGetValue("version", out v))
                foreach (string l in v)
                {
                    int e = l.IndexOf('='); if (e < 0) continue;
                    string k = l.Substring(0, e).Trim(), val = l.Substring(e + 1).Trim().Trim('"');
                    if (k.Equals("Class", StringComparison.OrdinalIgnoreCase)) inf.Class = val;
                    else if (k.Equals("DriverVer", StringComparison.OrdinalIgnoreCase))
                    {
                        string[] p = val.Split(',');
                        DateTime.TryParseExact(p[0].Trim(), new[] { "M/d/yyyy", "M-d-yyyy" }, CultureInfo.InvariantCulture, DateTimeStyles.None, out inf.Date);
                        if (p.Length > 1) inf.Version = p[1].Trim();
                    }
                }
            var strings = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            if (sec.TryGetValue("strings", out v))
                foreach (string l in v)
                {
                    int e = l.IndexOf('='); if (e <= 0) continue;
                    strings[l.Substring(0, e).Trim()] = l.Substring(e + 1).Trim().Trim('"');
                }
            if (!sec.TryGetValue("manufacturer", out v)) return inf;
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var empty = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
            foreach (string l in v)
            {
                int e = l.IndexOf('=');
                string[] p = (e < 0 ? Expand(l, strings) : l.Substring(e + 1)).Split(',');
                string root = p[0].Trim().Trim('"');
                var decos = p.Skip(1).Select(x => ParseDeco(x.Trim(), arch)).Where(x => x != null).OrderBy(x => x.Win10).ThenBy(x => x.Build).ThenBy(x => x.Type).ToList();
                for (int i = 0; i < decos.Count; i++)
                {
                    int max = i + 1 < decos.Count ? decos[i + 1].Build - 1 : int.MaxValue;
                    List<string> models;
                    if (max < decos[i].Build || !sec.TryGetValue(root + "." + decos[i].Text, out models)) continue;
                    foreach (string m in models)
                    {
                        int q = m.IndexOf('='); if (q < 0) continue;
                        string[] ids = m.Substring(q + 1).Split(',');
                        if (inf.Class.Equals("Display", StringComparison.OrdinalIgnoreCase) && IsEmpty(sec, ids[0].Trim(), arch, empty)) continue;
                        string name = null;
                        for (int j = 1; j < ids.Length; j++)
                        {
                            string id = (ids[j].IndexOf('%') < 0 ? ids[j].Trim().Trim('"') : Expand(ids[j], strings)).Trim().ToUpperInvariant();
                            if (id.Length < 4) continue;
                            if (name == null) name = Expand(m.Substring(0, q).Trim(), strings);
                            if (id[0] == '*') { Add(inf, seen, id, name, decos[i].Build, max); Add(inf, seen, @"ACPI\" + id.Substring(1), name, decos[i].Build, max); }
                            else if (id.IndexOf('\\') > 0) Add(inf, seen, id, name, decos[i].Build, max);
                        }
                    }
                }
            }
            return inf;
        }
        static bool IsEmpty(Dictionary<string, List<string>> sec, string install, string arch, Dictionary<string, bool> cache)
        {
            bool r;
            if (cache.TryGetValue(install, out r)) return r;
            foreach (string d in new[] { ".NT" + arch, ".NT", "" })
            {
                List<string> v;
                if (!sec.TryGetValue(install + d + ".Services", out v)) continue;
                List<string> add = v.Where(l => l.StartsWith("AddService", StringComparison.OrdinalIgnoreCase) && l.IndexOf('=') > 0).ToList();
                r = add.Count > 0 && add.All(l => l.Substring(l.IndexOf('=') + 1).TrimStart().StartsWith(","));
                break;
            }
            cache[install] = r;
            return r;
        }
        static void Add(InfInfo inf, HashSet<string> seen, string id, string name, int min, int max)
        {
            if (seen.Add(id + "|" + min + "|" + max)) inf.Ids.Add(new InfId { Id = id, Name = name, Min = min, Max = max });
        }
        static string Expand(string s, Dictionary<string, string> strings)
        {
            s = s.Trim().Trim('"');
            return Regex.Replace(s, "%([^%]+)%", m => { string r; return strings.TryGetValue(m.Groups[1].Value.Trim(), out r) ? r : m.Value; });
        }
        static Deco ParseDeco(string s, string arch)
        {
            string[] p = s.ToUpperInvariant().Split('.');
            if (p[0] != "NT" + arch) return null;
            int major = Num(p, 1), type = Num(p, 3), build = Num(p, 5);
            if (major > 10 || type > 1) return null;
            return new Deco { Text = s, Win10 = major == 10, Build = major == 10 ? build : 0, Type = type };
        }
        static int Num(string[] p, int i)
        {
            int n;
            if (i >= p.Length || p[i].Length == 0) return 0;
            return p[i].StartsWith("0X") ? (int.TryParse(p[i].Substring(2), NumberStyles.HexNumber, null, out n) ? n : 0) : int.TryParse(p[i], out n) ? n : 0;
        }
        static Dictionary<string, List<string>> Sections(string text)
        {
            var d = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
            List<string> cur = null;
            string carry = null;
            foreach (string raw in text.Split('\n'))
            {
                string l = StripComment(raw).Trim();
                if (carry != null) { l = carry + l; carry = null; }
                if (l.Length == 0) continue;
                if (l[0] == '[')
                {
                    int e = l.IndexOf(']');
                    string n = (e > 0 ? l.Substring(1, e - 1) : l.Substring(1)).Trim();
                    if (!d.TryGetValue(n, out cur)) d[n] = cur = new List<string>();
                    continue;
                }
                if (l[l.Length - 1] == '\\' && l.IndexOf('"') < 0 && l.IndexOf(',') > 0) { carry = l.Substring(0, l.Length - 1); continue; }
                if (cur != null) cur.Add(l);
            }
            return d;
        }
        static string StripComment(string l)
        {
            if (l.IndexOf(';') < 0) return l;
            bool q = false;
            for (int i = 0; i < l.Length; i++)
            {
                if (l[i] == '"') q = !q;
                else if (l[i] == ';' && !q) return l.Substring(0, i);
            }
            return l;
        }
    }
    public class DriverPack
    {
        public string Path = "", Title = "", Version = "", UpdateId = "";
        public DateTime Date;
        public long Size;
        public bool Folder;
        public bool Always;
        public bool Win11;
        public string Group = "";
        public string Model = "";
        public List<InfInfo> Infs = new List<InfInfo>();
    }
    public class DriverMatch
    {
        public DriverPack Pack;
        public InfInfo Inf;
        public InfId Id;
        public int Rank;
    }
    public static class Kho
    {
        public const string Label = "KATK DATABASE", FolderName = "KATK DATABASE", OldFolder = "KATK Drivers", Flag = "katk-database.txt";
        public const string IndexExt = ".idx";
        public const string FullGroup = "full-";
        const string Magic = "KATK-KHO 1";
        public static Action<string> Log = delegate { };
        public static bool IsDatabase(string driveRoot)
        {
            try
            {
                if (File.Exists(System.IO.Path.Combine(driveRoot, Flag))) return true;
                return Directory.Exists(System.IO.Path.Combine(driveRoot, "x64")) && string.Equals(new DriveInfo(driveRoot).VolumeLabel, Label, StringComparison.OrdinalIgnoreCase);
            }
            catch { return false; }
        }
        public static void WriteFlag(string driveRoot)
        {
            string f = System.IO.Path.Combine(driveRoot, Flag);
            if (File.Exists(f)) File.SetAttributes(f, FileAttributes.Normal);
            File.WriteAllText(f, "KATK DATABASE - USB kho driver cua KATK PE. Dung xoa tep nay: KATK PE dung no de nhan va uu tien USB nay.\r\n");
            File.SetAttributes(f, FileAttributes.Hidden);
            Directory.CreateDirectory(System.IO.Path.Combine(driveRoot, "x64"));
        }
        static string In(string driveRoot, string folder, string arch) { return System.IO.Path.Combine(System.IO.Path.Combine(driveRoot, folder), arch); }
        public static string Dir(string driveRoot, string arch)
        {
            if (IsDatabase(driveRoot)) return System.IO.Path.Combine(driveRoot, arch);
            string now = In(driveRoot, FolderName, arch), old = In(driveRoot, OldFolder, arch);
            return !Directory.Exists(now) && Directory.Exists(old) ? old : now;
        }
        public static List<string> On(string driveRoot, string arch)
        {
            var l = new List<string>();
            if (IsDatabase(driveRoot)) l.Add(System.IO.Path.Combine(driveRoot, arch));
            l.Add(In(driveRoot, FolderName, arch)); l.Add(In(driveRoot, OldFolder, arch));
            return l.Where(Directory.Exists).ToList();
        }
        public static int Count(string driveRoot)
        {
            string[] ext = { ".cab", ".7z", ".zip" };
            return new[] { "x64", "arm64" }.SelectMany(a => On(driveRoot, a)).Concat(May.Dirs(driveRoot)).Sum(k => Directory.GetFiles(k).Count(f => ext.Contains(System.IO.Path.GetExtension(f).ToLowerInvariant())) + Directory.GetDirectories(k).Count(d => Files(d, "*.inf").Any()));
        }
        public static void Rename(string driveRoot)
        {
            string old = System.IO.Path.Combine(driveRoot, OldFolder), now = System.IO.Path.Combine(driveRoot, FolderName);
            try { if (!IsDatabase(driveRoot) && Directory.Exists(old) && !Directory.Exists(now)) { Directory.Move(old, now); Log("Kho driver: đổi tên " + old + " -> " + now); } }
            catch (Exception ex) { Log("Kho driver: không đổi tên được " + old + ": " + ex.Message); }
        }
        public static List<string> Plugged(string arch, bool may = true)
        {
            var res = new List<string>(); int first = 0, own = 0;
            foreach (DriveInfo d in DriveInfo.GetDrives())
                try
                {
                    if (d.DriveType == DriveType.CDRom || d.DriveType == DriveType.Network || d.Name.StartsWith("X", StringComparison.OrdinalIgnoreCase) || !d.IsReady) continue;
                    List<string> l = On(d.Name, arch);
                    if (IsDatabase(d.Name)) { res.InsertRange(first, l); first += l.Count; } else res.AddRange(l);
                    if (may && arch == "x64") { List<string> t = May.Dirs(d.Name); res.InsertRange(own, t); own += t.Count; first += t.Count; }
                }
                catch { }
            return res;
        }
        public static bool Save(string cab, string storeDir, Func<long, bool> copied)
        {
            string to = System.IO.Path.Combine(storeDir, System.IO.Path.GetFileName(cab)), tmp = to + ".part";
            if (File.Exists(to) && File.Exists(to + IndexExt) && new FileInfo(to).Length == new FileInfo(cab).Length) return false;
            Directory.CreateDirectory(storeDir);
            try
            {
                using (var i = new FileStream(cab, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
                using (var o = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
                {
                    var b = new byte[1 << 20]; int n;
                    while ((n = i.Read(b, 0, b.Length)) > 0) { o.Write(b, 0, n); if (!copied(n)) throw new OperationCanceledException(); }
                    o.Flush(true);
                }
                if (File.Exists(to)) File.Delete(to);
                File.Move(tmp, to);
                File.Copy(cab + IndexExt, to + IndexExt, true);
                return true;
            }
            catch { try { File.Delete(tmp); } catch { } throw; }
        }
        public static void WriteIndex(DriverPack p, string file)
        {
            string tmp = file + ".tmp";
            File.WriteAllText(tmp, IndexText(p), new UTF8Encoding(false));
            if (File.Exists(file)) File.Delete(file);
            File.Move(tmp, file);
        }
        static string IndexText(DriverPack p)
        {
            var sb = new StringBuilder();
            sb.Append(Magic).Append("\r\n");
            sb.Append("title=").Append(p.Title).Append("\r\n");
            sb.Append("version=").Append(p.Version).Append("\r\n");
            sb.Append("date=").Append(p.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)).Append("\r\n");
            sb.Append("update=").Append(p.UpdateId).Append("\r\n");
            sb.Append("size=").Append(p.Size).Append("\r\n");
            if (p.Always) sb.Append("always=1\r\n");
            if (p.Win11) sb.Append("win11=1\r\n");
            if (p.Group.Length > 0) sb.Append("group=").Append(p.Group).Append("\r\n");
            if (p.Model.Length > 0) sb.Append("model=").Append(p.Model).Append("\r\n");
            foreach (InfInfo i in p.Infs)
            {
                sb.Append("inf=").Append(i.File).Append('|').Append(i.Class).Append('|').Append(i.Version).Append('|').Append(i.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)).Append("\r\n");
                foreach (InfId d in i.Ids)
                    sb.Append("id=").Append(d.Id).Append('|').Append(d.Min).Append('|').Append(d.Max == int.MaxValue ? 0 : d.Max).Append('|').Append((d.Name ?? "").Replace('|', '/')).Append("\r\n");
            }
            return sb.ToString();
        }
        public static DriverPack ReadIndex(string file, HashSet<string> wanted, bool head = false)
        {
            try { return ReadIndex(new StreamReader(file, Encoding.UTF8), file, wanted, head); }
            catch (Exception ex) { Log("Kho driver: chỉ mục hỏng " + file + ": " + ex.Message); return null; }
        }
        static DriverPack ReadIndex(TextReader text, string file, HashSet<string> wanted, bool head)
        {
            try
            {
                using (TextReader r = text)
                {
                    if (r.ReadLine() != Magic) return null;
                    var p = new DriverPack { Path = file.Substring(0, file.Length - IndexExt.Length) };
                    InfInfo cur = null;
                    string l;
                    while ((l = r.ReadLine()) != null)
                    {
                        if (l.StartsWith("id=", StringComparison.Ordinal))
                        {
                            int bar = l.IndexOf('|');
                            if (cur == null || bar < 0 || (wanted != null && !p.Always && !wanted.Contains(l.Substring(3, bar - 3)))) continue;
                            string[] a = l.Substring(3).Split('|');
                            if (a.Length < 4) continue;
                            int max = int.Parse(a[2]);
                            cur.Ids.Add(new InfId { Id = a[0], Min = int.Parse(a[1]), Max = max == 0 ? int.MaxValue : max, Name = a[3] });
                            continue;
                        }
                        int e = l.IndexOf('='); if (e < 0) continue;
                        string k = l.Substring(0, e), v = l.Substring(e + 1);
                        if (head && k == "inf") break;
                        if (k == "inf") { string[] a = v.Split('|'); cur = new InfInfo { File = a[0], Class = a[1], Version = a[2], Date = Day(a[3]) }; p.Infs.Add(cur); }
                        else if (k == "title") p.Title = v;
                        else if (k == "version") p.Version = v;
                        else if (k == "date") p.Date = Day(v);
                        else if (k == "update") p.UpdateId = v;
                        else if (k == "size") long.TryParse(v, out p.Size);
                        else if (k == "always") p.Always = v == "1";
                        else if (k == "win11") p.Win11 = v == "1";
                        else if (k == "group") p.Group = v;
                        else if (k == "model") p.Model = v;
                    }
                    return p;
                }
            }
            catch (Exception ex) { Log("Kho driver: chỉ mục hỏng " + file + ": " + ex.Message); return null; }
        }
        static DateTime Day(string s) { DateTime d; DateTime.TryParseExact(s, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d); return d; }
        public static List<DriverPack> Load(string dir, string arch, HashSet<string> wanted, string temp) { return Load(dir, arch, wanted, temp, null); }
        public static List<DriverPack> LoadStore(string dir, string arch, HashSet<string> wanted, string temp)
        {
            if (May.Owns(dir) || !Directory.Exists(dir)) return Load(dir, arch, wanted, temp);
            var sw = Stopwatch.StartNew();
            var m = new MucLuc(dir);
            List<DriverPack> res = Load(dir, arch, wanted, temp, m);
            m.Close(true);
            Log("Kho driver: đọc " + dir + ": " + res.Count + " gói, " + sw.ElapsedMilliseconds + " ms");
            return res;
        }
        public static List<DriverPack> Heads(string dir)
        {
            var res = new List<DriverPack>();
            if (!Directory.Exists(dir)) return res;
            var m = new MucLuc(dir);
            FileInfo[] fs = new DirectoryInfo(dir).GetFiles();
            Dictionary<string, FileInfo> idx = Indexes(fs);
            foreach (FileInfo f in fs)
            {
                FileInfo x;
                if (!f.Name.EndsWith(".cab", StringComparison.OrdinalIgnoreCase) || !idx.TryGetValue(f.Name + IndexExt, out x)) continue;
                DriverPack p = Cached(m, f, x, null, true);
                if (p != null && p.Size == f.Length) res.Add(p);
            }
            m.Close(false);
            return res;
        }
        static Dictionary<string, FileInfo> Indexes(FileInfo[] fs)
        {
            var d = new Dictionary<string, FileInfo>(StringComparer.OrdinalIgnoreCase);
            foreach (FileInfo f in fs) if (f.Name.EndsWith(IndexExt, StringComparison.OrdinalIgnoreCase)) d[f.Name] = f;
            return d;
        }
        static DriverPack Cached(MucLuc m, FileInfo pack, FileInfo idx, HashSet<string> wanted, bool head)
        {
            if (m == null) return ReadIndex(idx.FullName, wanted, head);
            string stamp = MucLuc.Stamp(pack) + " " + MucLuc.Stamp(idx);
            TextReader r = m.Get(pack.FullName, stamp);
            DriverPack p = r == null ? null : ReadIndex(r, idx.FullName, wanted, head);
            if (p != null) return p;
            byte[] b;
            try { b = File.ReadAllBytes(idx.FullName); } catch (Exception ex) { Log("Kho driver: không đọc được " + idx.FullName + ": " + ex.Message); return null; }
            p = ReadIndex(new StreamReader(new MemoryStream(b), Encoding.UTF8), idx.FullName, wanted, head);
            if (p != null && p.Size == pack.Length) m.Put(pack.FullName, stamp, b);
            return p;
        }
        static DriverPack CachedInf(MucLuc m, FileInfo f, string arch, HashSet<string> wanted)
        {
            string stamp = m == null ? "" : MucLuc.Stamp(f) + " " + arch;
            TextReader r = m == null ? null : m.Get(f.FullName, stamp);
            DriverPack p = r == null ? null : ReadIndex(r, f.FullName + IndexExt, wanted, false);
            if (p == null)
            {
                InfInfo i = InfReader.ReadFile(f.FullName, InfArch(arch));
                if (i == null) return null;
                p = new DriverPack { Version = i.Version, Date = i.Date, Always = UsbNet(i) };
                if (i.Ids.Count > 0) p.Infs.Add(i);
                if (m != null) m.Put(f.FullName, stamp, Encoding.UTF8.GetBytes(IndexText(p)));
            }
            if (p.Infs.Count == 0) return null;
            p.Infs[0].File = f.FullName;
            return p;
        }
        static List<DriverPack> Load(string dir, string arch, HashSet<string> wanted, string temp, MucLuc m)
        {
            var res = new List<DriverPack>();
            if (Directory.Exists(dir)) Load(dir, arch, wanted, temp, false, res, m);
            return res;
        }
        static void Load(string dir, string arch, HashSet<string> wanted, string temp, bool inDriver, List<DriverPack> res, MucLuc m)
        {
            FileInfo[] fs; string[] ds;
            try { fs = new DirectoryInfo(dir).GetFiles(); ds = Directory.GetDirectories(dir); } catch { return; }
            if (dir.EndsWith(".part", StringComparison.OrdinalIgnoreCase)) return;
            FileInfo[] infs = fs.Where(f => f.Name.EndsWith(".inf", StringComparison.OrdinalIgnoreCase)).ToArray();
            inDriver |= infs.Length > 0;
            string model = "";
            if (infs.Length > 0 && fs.Any(f => f.Name.Equals(ModelFile, StringComparison.OrdinalIgnoreCase))) try { model = File.ReadAllText(System.IO.Path.Combine(dir, ModelFile)).Trim(); } catch { }
            foreach (FileInfo f in infs)
            {
                DriverPack p = CachedInf(m, f, arch, wanted);
                if (p == null) continue;
                p.Path = dir; p.Folder = true; p.Model = model;
                p.Title = model.Length > 0 ? "Từ " + model : System.IO.Path.GetFileName(dir);
                res.Add(p);
            }
            if (!inDriver)
            {
                Dictionary<string, FileInfo> idx = Indexes(fs);
                foreach (FileInfo f in fs)
                {
                    string ext = f.Extension.ToLowerInvariant(); FileInfo x;
                    if (ext != ".cab" && ext != ".7z" && ext != ".zip") continue;
                    DriverPack p = idx.TryGetValue(f.Name + IndexExt, out x) ? Cached(m, f, x, wanted, false) : null;
                    if (p == null || p.Size != f.Length) p = Index(f.FullName, arch, temp);
                    if (p != null && p.Infs.Count > 0) res.Add(p);
                }
            }
            foreach (string d in ds) Load(d, arch, wanted, temp, inDriver, res, m);
        }
        public const string ModelFile = "katk-may.txt";
        static IEnumerable<string> Files(string dir, string pattern)
        {
            var todo = new Queue<string>(); todo.Enqueue(dir);
            while (todo.Count > 0)
            {
                string d = todo.Dequeue();
                string[] fs, ds;
                try { fs = Directory.GetFiles(d, pattern); ds = Directory.GetDirectories(d); } catch { continue; }
                foreach (string f in fs) yield return f;
                foreach (string s in ds) todo.Enqueue(s);
            }
        }
        public static string InfArch(string arch) { return arch == "arm64" ? "ARM64" : "AMD64"; }
        public static DriverPack Index(string pack, string arch, string temp)
        {
            string t = System.IO.Path.Combine(temp, "kho-" + Guid.NewGuid().ToString("N").Substring(0, 8));
            try
            {
                var sw = Stopwatch.StartNew();
                if (!Extract(pack, t, true)) { Log("Kho driver: không mở được " + pack); return null; }
                var p = new DriverPack { Path = pack, Title = System.IO.Path.GetFileNameWithoutExtension(pack), Size = new FileInfo(pack).Length };
                FillInfs(p, t, arch);
                Log("Kho driver: lập chỉ mục " + System.IO.Path.GetFileName(pack) + ": " + p.Infs.Count + " .inf, " + p.Infs.Sum(i => i.Ids.Count) + " mã, " + sw.ElapsedMilliseconds + " ms");
                try { WriteIndex(p, pack + IndexExt); } catch { }
                return p;
            }
            catch (Exception ex) { Log("Kho driver: lập chỉ mục " + pack + " lỗi: " + ex.Message); return null; }
            finally { try { if (Directory.Exists(t)) Directory.Delete(t, true); } catch { } }
        }
        static bool UsbNet(InfInfo i)
        {
            return i.Class.Equals("Net", StringComparison.OrdinalIgnoreCase) && i.Ids.Count(d => d.Id.StartsWith(@"USB\")) * 10 > i.Ids.Count * 8;
        }
        public static List<DriverPack> AlwaysPacks(IEnumerable<DriverPack> packs, int build)
        {
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            var res = new List<DriverPack>();
            foreach (DriverPack p in packs.Where(x => x.Always && !x.Group.StartsWith(FullGroup)).OrderBy(x => build < 22000 && x.Win11).ThenByDescending(x => x.Date))
                if (p.Infs.SelectMany(i => i.Ids).Where(i => i.Min <= build && i.Max >= build).Count(i => seen.Add(i.Id)) > 0) res.Add(p);
            return res;
        }
        public static void FillInfs(DriverPack p, string dir, string arch)
        {
            p.Infs.Clear();
            foreach (string f in Files(dir, "*.inf"))
            {
                InfInfo i = InfReader.ReadFile(f, InfArch(arch));
                if (i == null || i.Ids.Count == 0) continue;
                i.File = f.Substring(dir.Length).TrimStart('\\');
                p.Infs.Add(i);
            }
            InfInfo main = p.Infs.OrderByDescending(i => i.Class.Equals("Display", StringComparison.OrdinalIgnoreCase)).ThenByDescending(i => i.Ids.Count).FirstOrDefault();
            if (main == null) return;
            p.Always = p.Size < 30 << 20 && p.Infs.Any(UsbNet);
            if (p.Version.Length == 0) p.Version = main.Version;
            if (p.Date == default(DateTime)) p.Date = main.Date;
        }
        public static bool Extract(string pack, string dest, bool infOnly)
        {
            Directory.CreateDirectory(dest);
            int code;
            if (pack.EndsWith(".cab", StringComparison.OrdinalIgnoreCase))
                code = Exec(System.IO.Path.Combine(Environment.SystemDirectory, "expand.exe"), "-F:" + (infOnly ? "*.inf" : "*") + " \"" + pack + "\" \"" + dest + "\"", 1200);
            else
            {
                string tar = System.IO.Path.Combine(Environment.SystemDirectory, "tar.exe");
                if (SevenZip != null && File.Exists(SevenZip)) code = Exec(SevenZip, "x -y -bd \"-o" + dest + "\" \"" + pack + "\"" + (infOnly ? " *.inf -r" : ""), 1200);
                else if (File.Exists(tar)) code = Exec(tar, "-xf \"" + pack + "\" -C \"" + dest + "\"", 1200);
                else return false;
            }
            Writable(dest);
            return code == 0 && Files(dest, "*.inf").Any();
        }
        public static void Writable(string dir)
        {
            foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                try { if ((File.GetAttributes(f) & FileAttributes.ReadOnly) != 0) File.SetAttributes(f, FileAttributes.Normal); } catch { }
        }
        public static string SevenZip;
        static int Exec(string exe, string args, int seconds)
        {
            var psi = new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            using (Process pr = Process.Start(psi))
            {
                pr.OutputDataReceived += delegate { }; pr.ErrorDataReceived += delegate { };
                pr.BeginOutputReadLine(); pr.BeginErrorReadLine();
                if (pr.WaitForExit(seconds * 1000)) return pr.ExitCode;
                try { pr.Kill(); } catch { }
                return -1;
            }
        }
        public static DriverMatch Best(KhoDevice d, IEnumerable<DriverPack> packs, int build)
        {
            if (build >= 22000) return Top(d, packs, build);
            return Top(d, packs.Where(p => !p.Win11), build) ?? Top(d, packs.Where(p => p.Win11), build);
        }
        static DriverMatch Top(KhoDevice d, IEnumerable<DriverPack> packs, int build)
        {
            var rank = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < d.Ids.Count; i++) if (!rank.ContainsKey(d.Ids[i])) rank[d.Ids[i]] = i;
            DriverMatch best = null;
            foreach (DriverPack p in packs)
                foreach (InfInfo inf in p.Infs)
                {
                    if (inf.Class.Equals("Extension", StringComparison.OrdinalIgnoreCase)) continue;
                    foreach (InfId id in inf.Ids)
                    {
                        int r;
                        if (build < id.Min || build > id.Max || !rank.TryGetValue(id.Id, out r)) continue;
                        if (best != null && (r > best.Rank || (r == best.Rank && inf.Date <= best.Inf.Date))) continue;
                        best = new DriverMatch { Pack = p, Inf = inf, Id = id, Rank = r };
                    }
                }
            return best;
        }
        public const string Lan = "mạng dây", Wifi = "Wi-Fi", Display = "card màn hình", Audio = "âm thanh", Bt = "Bluetooth", Chipset = "chipset", Npu = "NPU",
                            Disk = "ổ cứng", Usb = "thiết bị USB", Input = "touchpad, bàn phím";
        public static readonly string[] Order = { Display, Lan, Wifi, Bt, Input, Disk, Usb, Audio, Chipset, Npu };
        public static bool IsBasic(string kind) { return kind != Audio && kind != Chipset && kind != Npu; }
        public static List<KhoDevice> ParsePnp(string text)
        {
            var res = new List<KhoDevice>();
            KhoDevice cur = null; int list = 0;
            foreach (string raw in (text ?? "").Replace("\r", "").Split('\n'))
            {
                string l = raw.Trim(), v;
                if ((v = After(l, "Instance ID:")) != null) { cur = new KhoDevice { Instance = v }; res.Add(cur); list = 0; continue; }
                if (cur == null) continue;
                if (l.Length == 0) { list = 0; continue; }
                if ((v = After(l, "Device Description:")) != null) { cur.Name = v; list = 0; }
                else if ((v = After(l, "Class Name:")) != null) { cur.Class = v; list = 0; }
                else if ((v = After(l, "Driver Name:")) != null) { cur.Inf = v; list = 0; }
                else if ((v = After(l, "Status:")) != null) { cur.Started = v.StartsWith("Started", StringComparison.OrdinalIgnoreCase); list = 0; }
                else if ((v = After(l, "Hardware IDs:")) != null) { list = 1; Put(cur, v, 1); }
                else if ((v = After(l, "Compatible IDs:")) != null) { list = 2; Put(cur, v, 2); }
                else if (list > 0 && !raw.StartsWith(" ")) list = 0;
                else if (list > 0) Put(cur, l, list);
            }
            string[] bus = { @"PCI\", @"USB\", @"ACPI\", @"HDAUDIO\", @"INTELAUDIO\", @"SD\" };
            res = res.Where(d => d.Ids.Count > 0 && bus.Any(b => d.Ids[0].StartsWith(b, StringComparison.OrdinalIgnoreCase))).ToList();
            foreach (KhoDevice d in res) d.Kind = KindOf(d);
            return res;
        }
        static void Put(KhoDevice d, string id, int list)
        {
            if (id.Length == 0) return;
            d.Ids.Add(id.ToUpperInvariant());
            if (list == 1) d.HardwareCount = d.Ids.Count;
        }
        static string After(string line, string label)
        {
            return line.StartsWith(label, StringComparison.OrdinalIgnoreCase) ? line.Substring(label.Length).Trim() : null;
        }
        const string TouchBus = @"^ACPI\\(VEN_)?(INT(&DEV_)?34[4-9A-F]|INTC(&DEV_)?10(5|7|8|B|D)|AMDI(&DEV_)?00)";
        public static string KindOf(KhoDevice d)
        {
            string cls = d.Class.ToLowerInvariant(), n = d.Name.ToLowerInvariant(), first = d.Ids[0];
            Func<string, bool> cc = c => d.Ids.Any(i => i.IndexOf("CC_" + c, StringComparison.OrdinalIgnoreCase) >= 0);
            if (cls == "bluetooth" || n.Contains("bluetooth") || cc("0D11") || d.Ids.Any(i => i.StartsWith(@"USB\CLASS_E0"))) return Bt;
            if (cc("0280") || cc("0D") || new[] { "wireless", "wi-fi", "wlan", "802.11" }.Any(n.Contains)) return Wifi;
            if (cls == "net" || cc("02") || n.Contains("ethernet")) return first.StartsWith(@"USB\") && !n.Contains("ethernet") && !n.Contains("gbe") ? Wifi : Lan;
            if (cls == "display" || cc("03")) return Display;
            if (cls == "media" || cc("04") || first.StartsWith("HDAUDIO") || first.StartsWith("INTELAUDIO")) return Audio;
            if (cls == "scsiadapter" || cls == "hdc" || cc("01")) return Disk;
            if (cc("12")) return Npu;
            if (cls == "keyboard" || cls == "mouse" || cls == "hidclass" || cc("0C80") || Regex.IsMatch(first, TouchBus)
                || n.Contains("touchpad") || n.Contains("i2c") || n.Contains("gpio") || n.Contains("serial io")) return Input;
            return first.StartsWith(@"USB\") || cc("0C03") ? Usb : Chipset;
        }
        public static string FriendlyName(KhoDevice d, DriverMatch m)
        {
            if (d.Started && d.Name.Length > 0 && !d.Name.StartsWith("Microsoft Basic", StringComparison.OrdinalIgnoreCase)) return d.Name;
            if (m != null && !string.IsNullOrEmpty(m.Id.Name) && m.Id.Name.IndexOf('%') < 0) return m.Id.Name;
            string hang = "";
            Match v = Regex.Match(d.Ids[0], @"^(?:PCI\\VEN|USB\\VID)_([0-9A-F]{4})");
            if (v.Success) Vendors.TryGetValue(v.Groups[1].Value, out hang);
            string name = d.Name.Length > 0 && d.Kind != Display ? d.Name : char.ToUpper(d.Kind[0]) + d.Kind.Substring(1);
            return string.IsNullOrEmpty(hang) || name.IndexOf(hang, StringComparison.OrdinalIgnoreCase) >= 0 ? name : name + " " + hang;
        }
        static readonly Dictionary<string, string> Vendors = new Dictionary<string, string>
        {
            { "10DE", "NVIDIA" }, { "1002", "AMD" }, { "1022", "AMD" }, { "8086", "Intel" }, { "8087", "Intel" }, { "10EC", "Realtek" }, { "0BDA", "Realtek" }, { "14C3", "MediaTek" }, { "0E8D", "MediaTek" },
            { "17CB", "Qualcomm" }, { "168C", "Qualcomm" }, { "14E4", "Broadcom" }, { "1D6A", "Aquantia" }, { "1B21", "ASMedia" }, { "2357", "TP-Link" }, { "15AD", "VMware" }, { "1AF4", "VirtIO" }, { "A69C", "AIC" }
        };
    }
}
namespace KATKDriver
{
    class MucLuc
    {
        public const string FileName = "katk-muc-luc.dat";
        const string Magic = "KATKML01";
        const int Enough = 30;
        class Block { public int At, Length, Body, BodyLength; public string Stamp; public bool Used; }
        readonly string _root, _file;
        readonly byte[] _data = new byte[0];
        readonly Dictionary<string, Block> _map = new Dictionary<string, Block>(StringComparer.OrdinalIgnoreCase);
        readonly MemoryStream _new = new MemoryStream();
        int _end, _blocks, _added;
        public MucLuc(string root)
        {
            _root = root; _file = Path.Combine(root, FileName);
            try
            {
                var f = new FileInfo(_file);
                if (!f.Exists || f.Length > 256 << 20) return;
                byte[] b = File.ReadAllBytes(_file);
                if (b.Length < 8 || Encoding.ASCII.GetString(b, 0, 8) != Magic) return;
                _data = b; _end = 8;
                while (_end + 8 <= b.Length)
                {
                    int head = BitConverter.ToInt32(b, _end), body = BitConverter.ToInt32(b, _end + 4);
                    if (head <= 0 || body < 0 || head > 4096 || body > b.Length || _end + 8L + head + body > b.Length) break;
                    string[] h = Encoding.UTF8.GetString(b, _end + 8, head).Split('\t');
                    if (h.Length != 2) break;
                    _map[h[0]] = new Block { At = _end, Length = 8 + head + body, Body = _end + 8 + head, BodyLength = body, Stamp = h[1] };
                    _end += 8 + head + body; _blocks++;
                }
            }
            catch (Exception ex) { Kho.Log("Kho driver: không đọc được mục lục " + _file + ": " + ex.Message); }
        }
        public static string Stamp(FileInfo f) { return f.Length + "/" + f.LastWriteTimeUtc.Ticks / TimeSpan.TicksPerSecond % 900 / 2; }
        string Key(string path) { return path.Substring(_root.Length).TrimStart('\\'); }
        public TextReader Get(string path, string stamp)
        {
            Block b;
            if (!_map.TryGetValue(Key(path), out b) || b.Stamp != stamp) return null;
            b.Used = true;
            return new StreamReader(new GZipStream(new MemoryStream(_data, b.Body, b.BodyLength), CompressionMode.Decompress), Encoding.UTF8);
        }
        public void Put(string path, string stamp, byte[] text)
        {
            byte[] head = Encoding.UTF8.GetBytes(Key(path) + "\t" + stamp);
            if (head.Length > 4096) return;
            var z = new MemoryStream();
            using (var g = new GZipStream(z, CompressionMode.Compress, true)) g.Write(text, 0, text.Length);
            _new.Write(BitConverter.GetBytes(head.Length), 0, 4); _new.Write(BitConverter.GetBytes((int)z.Length), 0, 4);
            _new.Write(head, 0, head.Length);
            z.WriteTo(_new);
            Block old;
            if (_map.TryGetValue(Key(path), out old)) old.Used = false;
            _added++;
        }
        public void Close(bool all)
        {
            int live = _map.Values.Count(b => b.Used);
            bool pack = _end > 0 && all && _blocks - live > live + _added + Enough;
            if (!pack && (_added == 0 || _end == 0 && _added < Enough)) return;
            string tmp = _file + ".part";
            try
            {
                if (_end > 0 && !pack)
                    using (var o = new FileStream(_file, FileMode.Open, FileAccess.Write, FileShare.None))
                    {
                        if (o.Length != _data.Length) return;
                        o.SetLength(_end); o.Position = _end;
                        _new.WriteTo(o); o.Flush(true);
                    }
                else
                {
                    using (var o = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
                    {
                        o.Write(Encoding.ASCII.GetBytes(Magic), 0, 8);
                        foreach (Block b in _map.Values.Where(x => x.Used)) o.Write(_data, b.At, b.Length);
                        _new.WriteTo(o); o.Flush(true);
                    }
                    if (File.Exists(_file)) File.Delete(_file);
                    File.Move(tmp, _file);
                    File.SetAttributes(_file, FileAttributes.Hidden);
                }
                Kho.Log("Kho driver: mục lục " + _file + " thêm " + _added + " mục" + (pack ? ", bỏ " + (_blocks - live) + " mục cũ" : "") + ".");
            }
            catch (Exception ex)
            {
                Kho.Log("Kho driver: không ghi được mục lục " + _file + ": " + ex.Message);
                try { File.Delete(tmp); } catch { }
            }
        }
    }
}
namespace KATKDriver
{
    public class MayDevice
    {
        public KhoDevice Dev = new KhoDevice();
        public bool Need;
    }
    public class May
    {
        public const string FolderName = "Driver Tools", OldFolder = "KATK DRIVER THEO MAY", Ext = ".katkhw";
        const string Magic = "KATK-MAY 1";
        public string Key = "", Name = "", Windows = "";
        public int Build;
        public DateTime Date;
        public bool Kept;
        public List<MayDevice> Devices = new List<MayDevice>();
        public List<string> Packs = new List<string>();
        public string Folder = FolderName;
        public string Root(string drive) { return Path.Combine(drive, Folder); }
        public string Dir(string drive) { return Path.Combine(Root(drive), "x64"); }
        static readonly string[] Names = { FolderName, OldFolder };
        public static List<string> Dirs(string drive) { return Names.Select(n => Path.Combine(Path.Combine(drive, n), "x64")).Where(Directory.Exists).ToList(); }
        public static bool Owns(string path) { return Names.Any(n => path.IndexOf(@":\" + n + @"\", StringComparison.OrdinalIgnoreCase) == 1); }
        public static string KeyOf(IEnumerable<KhoDevice> devs)
        {
            string s = string.Join("\n", devs.Select(d => d.Ids[0].ToUpperInvariant()).Where(i => i.StartsWith(@"PCI\")).Distinct().OrderBy(i => i, StringComparer.Ordinal).ToArray());
            using (var h = SHA1.Create()) return BitConverter.ToString(h.ComputeHash(Encoding.ASCII.GetBytes(s)), 0, 4).Replace("-", "");
        }
        string FileIn(string drive)
        {
            string n = Name;
            foreach (char c in Path.GetInvalidFileNameChars()) n = n.Replace(c, ' ');
            n = n.Trim(' ', '.');
            return Path.Combine(Root(drive), (n.Length > 60 ? n.Substring(0, 60).Trim() : n.Length > 0 ? n : "May") + " " + Key + Ext);
        }
        public void Write(string drive)
        {
            var sb = new StringBuilder(Magic + "\r\n");
            Action<string, string> add = (k, v) => sb.Append(k).Append('=').Append((v ?? "").Replace('\r', ' ').Replace('\n', ' ')).Append("\r\n");
            add("key", Key); add("name", Name); add("windows", Windows); add("build", Build.ToString(CultureInfo.InvariantCulture));
            add("date", Date.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture));
            if (Kept) add("kept", "1");
            foreach (string p in Packs) add("pack", p);
            foreach (MayDevice d in Devices)
            {
                add("dev", d.Dev.Name);
                add("kind", d.Dev.Kind); add("class", d.Dev.Class); add("need", d.Need ? "1" : "0");
                for (int i = 0; i < d.Dev.Ids.Count; i++) add(i < d.Dev.HardwareCount ? "hid" : "cid", d.Dev.Ids[i]);
            }
            Directory.CreateDirectory(Root(drive));
            string f = FileIn(drive), tmp = f + ".tmp";
            File.WriteAllText(tmp, sb.ToString(), new UTF8Encoding(true));
            foreach (string old in Files(drive)) if (!old.Equals(f, StringComparison.OrdinalIgnoreCase)) { May m = Read(old); if (m != null && m.Key == Key) { File.Delete(old); File.Delete(Path.ChangeExtension(old, ".txt")); } }
            if (File.Exists(f)) File.Delete(f);
            File.Move(tmp, f);
        }
        public static May Read(string file)
        {
            try
            {
                string[] ls = File.ReadAllLines(file, Encoding.UTF8);
                if (ls.Length == 0 || ls[0] != Magic) return null;
                var m = new May(); MayDevice d = null;
                if (OldFolder.Equals(Path.GetFileName(Path.GetDirectoryName(file)), StringComparison.OrdinalIgnoreCase)) m.Folder = OldFolder;
                foreach (string l in ls.Skip(1))
                {
                    int e = l.IndexOf('='); if (e < 0) continue;
                    string k = l.Substring(0, e), v = l.Substring(e + 1);
                    if (k == "dev") { m.Devices.Add(d = new MayDevice()); d.Dev.Name = v; }
                    else if (k == "key") m.Key = v;
                    else if (k == "name") m.Name = v;
                    else if (k == "windows") m.Windows = v;
                    else if (k == "build") int.TryParse(v, out m.Build);
                    else if (k == "date") DateTime.TryParseExact(v, "yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out m.Date);
                    else if (k == "kept") m.Kept = v == "1";
                    else if (k == "pack") { if (v.Length > 0 && v.IndexOfAny(Path.GetInvalidFileNameChars()) < 0) m.Packs.Add(v); }
                    else if (d == null) continue;
                    else if (k == "kind") d.Dev.Kind = v;
                    else if (k == "class") d.Dev.Class = v;
                    else if (k == "need") d.Need = v == "1";
                    else if (k == "hid" || k == "cid") { d.Dev.Ids.Add(v.ToUpperInvariant()); if (k == "hid") d.Dev.HardwareCount = d.Dev.Ids.Count; }
                }
                m.Devices.RemoveAll(x => x.Dev.Ids.Count == 0 || !Kho.Order.Contains(x.Dev.Kind));
                return m.Key.Length > 0 && m.Build > 0 ? m : null;
            }
            catch (Exception ex) { Kho.Log("Driver theo máy: không đọc được " + file + ": " + ex.Message); return null; }
        }
        static string[] Files(string drive)
        {
            var l = new List<string>();
            foreach (string n in Names)
                try { string d = Path.Combine(drive, n); if (Directory.Exists(d)) l.AddRange(Directory.GetFiles(d, "*" + Ext)); } catch { }
            return l.ToArray();
        }
        public static List<May> List(string drive) { return Files(drive).Select(Read).Where(m => m != null).OrderByDescending(m => m.Date).ToList(); }
        public List<string> PacksOn(string drive) { return Packs.Select(p => Path.Combine(Dir(drive), p)).Where(File.Exists).ToList(); }
        public static long SizeOf(IEnumerable<string> files) { return files.Sum(f => new FileInfo(f).Length); }
        public static bool HasKho(string drive) { return Kho.IsDatabase(drive) || Kho.On(drive, "x64").Count > 0; }
        public void Delete(string drive)
        {
            var others = new HashSet<string>(List(drive).Where(m => m.Key != Key).SelectMany(m => m.Packs), StringComparer.OrdinalIgnoreCase);
            foreach (string f in PacksOn(drive)) if (!others.Contains(Path.GetFileName(f))) { File.Delete(f); Index(f); }
            Forget(drive);
            Kho.Log("Driver theo máy: đã xoá " + Name + " " + Key + " trên " + drive);
        }
        public string Keep(string drive)
        {
            if (!HasKho(drive)) { Kept = true; Write(drive); return null; }
            return MoveTo(drive, drive);
        }
        public static string KhoElsewhere(string drive)
        {
            return Kho.Plugged("x64", false).Select(s => s.Substring(0, 3)).FirstOrDefault(r => !r.Equals(drive.Substring(0, 3), StringComparison.OrdinalIgnoreCase));
        }
        public string MoveTo(string drive, string khoDrive)
        {
            string to = Kho.Dir(khoDrive, "x64");
            Directory.CreateDirectory(to);
            bool same = drive.Substring(0, 1).Equals(khoDrive.Substring(0, 1), StringComparison.OrdinalIgnoreCase);
            var others = new HashSet<string>(List(drive).Where(m => m.Key != Key).SelectMany(m => m.Packs), StringComparer.OrdinalIgnoreCase);
            if (!same)
            {
                long need = SizeOf(PacksOn(drive)), free = new DriveInfo(khoDrive).AvailableFreeSpace;
                if (need + (50 << 20) > free) throw new IOException("Ổ " + khoDrive.Substring(0, 2) + " không đủ chỗ (cần " + ((need >> 20) + 50) + " MB, còn " + (free >> 20) + " MB).");
            }
            var ids = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (DriverPack p in Kho.Heads(to)) if (p.UpdateId.Length > 0) ids.Add(p.UpdateId);
            foreach (string f in PacksOn(drive))
            {
                DriverPack p = File.Exists(f + Kho.IndexExt) ? Kho.ReadIndex(f + Kho.IndexExt, null, true) : null;
                string t = Path.Combine(to, Path.GetFileName(f));
                bool have = p != null && p.UpdateId.Length > 0 && ids.Contains(p.UpdateId), shared = !same && others.Contains(Path.GetFileName(f));
                if (have) { if (!shared) File.Delete(f); }
                else if (!same)
                {
                    if (p == null) p = Kho.Index(f, "x64", Path.GetTempPath());
                    if (p == null) throw new IOException("Gói " + Path.GetFileName(f) + " bị hỏng.");
                    Kho.Save(f, to, n => true);
                    if (new FileInfo(t).Length != new FileInfo(f).Length) throw new IOException("Chép " + Path.GetFileName(f) + " chưa đủ.");
                    if (!shared) File.Delete(f);
                }
                else
                {
                    if (File.Exists(t)) File.Delete(t);
                    File.Move(f, t);
                    if (File.Exists(t + Kho.IndexExt)) File.Delete(t + Kho.IndexExt);
                    if (File.Exists(f + Kho.IndexExt)) File.Move(f + Kho.IndexExt, t + Kho.IndexExt);
                }
                if (!shared) Index(f);
            }
            Forget(drive);
            Kho.Log("Driver theo máy: đã dời gói của " + Name + " " + Key + " vào " + to);
            return to;
        }
        static void Index(string cab) { if (File.Exists(cab + Kho.IndexExt)) File.Delete(cab + Kho.IndexExt); }
        public void Forget(string drive)
        {
            foreach (string f in Files(drive)) { May m = Read(f); if (m != null && m.Key == Key) { File.Delete(f); File.Delete(Path.ChangeExtension(f, ".txt")); } }
            if (Files(drive).Any(f => Root(drive).Equals(Path.GetDirectoryName(f), StringComparison.OrdinalIgnoreCase))) return;
            try
            {
                if (!Directory.Exists(Root(drive))) return;
                if (Directory.Exists(Dir(drive)))
                {
                    foreach (string f in Directory.GetFiles(Dir(drive), "*.part*")) File.Delete(f);
                    if (!Directory.EnumerateFileSystemEntries(Dir(drive)).Any()) Directory.Delete(Dir(drive));
                }
                if (!Directory.EnumerateFileSystemEntries(Root(drive)).Any()) Directory.Delete(Root(drive));
            }
            catch (Exception ex) { Kho.Log("Driver theo máy: dọn " + Root(drive) + ": " + ex.Message); }
        }
    }
}
namespace KATKDriver
{
    public static class Api
    {
        [StructLayout(LayoutKind.Sequential)] struct DevInfo { public int Size; public Guid Class; public uint Inst; public IntPtr Res; }
        [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr w, string hwid, string inf, uint flags, out bool reboot);
        [DllImport("newdev.dll", SetLastError = true)] static extern bool DiRollbackDriver(IntPtr set, ref DevInfo d, IntPtr w, uint flags, out bool reboot);
        [DllImport("newdev.dll", SetLastError = true)] static extern bool DiUninstallDevice(IntPtr w, IntPtr set, ref DevInfo d, uint flags, out bool reboot);
        [DllImport("setupapi.dll", SetLastError = true)] static extern IntPtr SetupDiCreateDeviceInfoList(IntPtr cls, IntPtr w);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetupDiOpenDeviceInfoW(IntPtr set, string id, IntPtr w, uint flags, ref DevInfo d);
        [DllImport("setupapi.dll")] static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
        [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)] static extern int CM_Locate_DevNodeW(out uint inst, string id, uint flags);
        [DllImport("cfgmgr32.dll")] static extern int CM_Reenumerate_DevNode(uint inst, uint flags);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr SetupDiGetClassDevsW(IntPtr cls, string e, IntPtr w, uint flags);
        [DllImport("setupapi.dll", SetLastError = true)] static extern bool SetupDiEnumDeviceInfo(IntPtr set, uint i, ref DevInfo d);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetupDiGetDeviceInstanceIdW(IntPtr set, ref DevInfo d, StringBuilder id, int n, out int need);
        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetupDiGetDeviceRegistryPropertyW(IntPtr set, ref DevInfo d, uint prop, out uint type, byte[] b, int n, out int need);
        [DllImport("cfgmgr32.dll")] static extern int CM_Get_DevNode_Status(out uint status, out uint problem, uint inst, uint flags);
        static string[] Prop(IntPtr s, ref DevInfo d, uint p)
        {
            uint t; int n; byte[] b = new byte[16384];
            if (!SetupDiGetDeviceRegistryPropertyW(s, ref d, p, out t, b, b.Length, out n) || n < 2) return new string[0];
            return Encoding.Unicode.GetString(b, 0, n).Split(new[] { '\0' }, StringSplitOptions.RemoveEmptyEntries);
        }
        static string One(IntPtr s, ref DevInfo d, uint p) { string[] v = Prop(s, ref d, p); return v.Length > 0 ? v[0].Trim() : ""; }
        public static List<object[]> Devices()
        {
            var l = new List<object[]>();
            IntPtr s = SetupDiGetClassDevsW(IntPtr.Zero, null, IntPtr.Zero, 6);
            if (s == new IntPtr(-1)) return l;
            try
            {
                var d = new DevInfo(); d.Size = Marshal.SizeOf(typeof(DevInfo));
                for (uint i = 0; SetupDiEnumDeviceInfo(s, i, ref d); i++)
                {
                    var id = new StringBuilder(512); int n; uint st, pr;
                    if (!SetupDiGetDeviceInstanceIdW(s, ref d, id, id.Capacity, out n)) continue;
                    if (CM_Get_DevNode_Status(out st, out pr, d.Inst, 0) != 0) { st = 0; pr = 0; }
                    string name = One(s, ref d, 12);
                    l.Add(new object[] { id.ToString(), name.Length > 0 ? name : One(s, ref d, 0), One(s, ref d, 7), One(s, ref d, 4), One(s, ref d, 9), (st & 0x400) != 0 ? (int)pr : 0, Prop(s, ref d, 1), Prop(s, ref d, 2) });
                }
            }
            finally { SetupDiDestroyDeviceInfoList(s); }
            return l;
        }
        static int Err() { int e = Marshal.GetLastWin32Error(); return e == 0 ? -1 : e; }
        public static int Update(string hwid, string inf, bool force)
        {
            bool r;
            if (!UpdateDriverForPlugAndPlayDevicesW(IntPtr.Zero, hwid, inf, force ? 1u : 0u, out r)) return Err();
            return r ? 3010 : 0;
        }
        delegate bool Act(IntPtr set, ref DevInfo d, out bool reboot);
        static int Do(string id, Act a)
        {
            IntPtr s = SetupDiCreateDeviceInfoList(IntPtr.Zero, IntPtr.Zero);
            if (s == new IntPtr(-1)) return Err();
            try
            {
                var d = new DevInfo(); d.Size = Marshal.SizeOf(typeof(DevInfo));
                if (!SetupDiOpenDeviceInfoW(s, id, IntPtr.Zero, 0, ref d)) return Err();
                bool r;
                if (!a(s, ref d, out r)) return Err();
                return r ? 3010 : 0;
            }
            finally { SetupDiDestroyDeviceInfoList(s); }
        }
        static bool Back(IntPtr s, ref DevInfo d, out bool r) { return DiRollbackDriver(s, ref d, IntPtr.Zero, 1, out r); }
        static bool Gone(IntPtr s, ref DevInfo d, out bool r) { return DiUninstallDevice(IntPtr.Zero, s, ref d, 0, out r); }
        public static int Rollback(string id) { return Do(id, Back); }
        public static int Remove(string id) { return Do(id, Gone); }
        public static bool Rescan() { uint n; return CM_Locate_DevNodeW(out n, null, 0) == 0 && CM_Reenumerate_DevNode(n, 1) == 0; }
    }
}
