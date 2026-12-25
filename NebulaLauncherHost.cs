using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Cryptography;
using System.Net;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.Web.Script.Serialization;

[assembly: AssemblyVersion("__VERSION__.0")]
[assembly: AssemblyFileVersion("__VERSION__.0")]

internal static class NebulaLauncherHost
{
    private const string DefaultManifestUrl = "__MANIFEST_URL__";
    private const string ExpectedZenixPackageSha256 = "__ZENIX_PACKAGE_SHA256__";

    [STAThread]
    private static int Main()
    {
        string folder = AppDomain.CurrentDomain.BaseDirectory;
        string localRoot = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "NebulaLauncher", "runtime");
        string appRoot = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "NebulaLauncher");
        string script = Path.Combine(localRoot, "NebulaLauncher-" + Process.GetCurrentProcess().Id + ".ps1");
        string updateDir = Path.Combine(localRoot, "update-" + Process.GetCurrentProcess().Id);
        try
        {
            Directory.CreateDirectory(localRoot);
            AppendLog(appRoot, "Démarrage EXE " + Assembly.GetExecutingAssembly().GetName().Version.ToString());
            ExtractEmbeddedArt(appRoot, "NebulaHeroArt", "jason-lucia-robbery.jpg");
            ExtractEmbeddedArt(appRoot, "NebulaSpaceArt", "nebula-space.jpg");
            ExtractEmbeddedArt(appRoot, "NebulaEmblem", "nebula-emblem.png");
            ExtractEmbeddedZenixPackage(appRoot);

            byte[] scriptBytes;
            using (Stream resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("NebulaLauncherScript"))
            {
                if (resource == null) throw new InvalidDataException("Le script intégré de Nebula est absent.");
                using (MemoryStream buffer = new MemoryStream())
                {
                    resource.CopyTo(buffer);
                    scriptBytes = buffer.ToArray();
                }
            }

            string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            string powershell = Path.Combine(windows, "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
            if (!File.Exists(powershell)) powershell = "powershell.exe";

            ProcessStartInfo start = new ProcessStartInfo();
            start.FileName = powershell;
            start.Arguments = "-NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File \"" + script + "\"";
            start.WorkingDirectory = folder;
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            start.WindowStyle = ProcessWindowStyle.Hidden;
            start.RedirectStandardOutput = true;
            start.RedirectStandardError = true;

            File.WriteAllBytes(script, scriptBytes);
            // The home page offers the update and shows its progress; this process looks for it, downloads it
            // and puts it in place once the window is closed.
            CleanUpdateFolders(localRoot);
            Directory.CreateDirectory(updateDir);
            start.EnvironmentVariables["NEBULA_UPDATE_DIR"] = updateDir;
            Thread updater = new Thread(delegate() { ServeUpdate(appRoot, updateDir); });
            updater.IsBackground = true;
            updater.Start();
            using (Process process = new Process())
            {
                StringBuilder stdout = new StringBuilder();
                StringBuilder stderr = new StringBuilder();
                process.StartInfo = start;
                process.OutputDataReceived += delegate(object sender, DataReceivedEventArgs e) { if (e.Data != null) lock (stdout) stdout.AppendLine(e.Data); };
                process.ErrorDataReceived += delegate(object sender, DataReceivedEventArgs e) { if (e.Data != null) lock (stderr) stderr.AppendLine(e.Data); };
                process.Start();
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                process.WaitForExit();
                process.WaitForExit();
                int exitCode = process.ExitCode;
                string outputText, errorText;
                lock (stdout) outputText = stdout.ToString();
                lock (stderr) errorText = stderr.ToString();
                AppendLog(appRoot, "PowerShell terminé; code=" + exitCode + Environment.NewLine + "STDOUT:" + Environment.NewLine + outputText + "STDERR:" + Environment.NewLine + errorText);
                if (File.Exists(Path.Combine(updateDir, "restart")) && stagedUpdate != null)
                {
                    AppendLog(appRoot, "Mise à jour téléchargée; application après fermeture du processus.");
                    ApplyUpdate(appRoot, stagedUpdate);
                    return 0;
                }
                if (exitCode != 0)
                    MessageBox.Show("Nebula s’est arrêté avant d’afficher son interface (code " + exitCode + ").\nJournal : " + Path.Combine(appRoot, "startup-errors.log"), "Nebula Launcher", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return exitCode;
            }
        }
        catch (Exception ex)
        {
            AppendLog(appRoot, "Erreur de l’hôte : " + ex.ToString());
            MessageBox.Show("Impossible de démarrer PowerShell : " + ex.Message, "Nebula Launcher", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            try { if (File.Exists(script)) File.Delete(script); } catch { }
            try { if (Directory.Exists(updateDir)) Directory.Delete(updateDir, true); } catch { }
        }
    }

    private static void AppendLog(string appRoot, string message)
    {
        try
        {
            Directory.CreateDirectory(appRoot);
            File.AppendAllText(Path.Combine(appRoot, "startup-errors.log"), DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + Environment.NewLine + message + Environment.NewLine + Environment.NewLine, new UTF8Encoding(false));
        }
        catch { }
    }

    private static void ExtractEmbeddedArt(string appRoot, string resourceName, string fileName)
    {
        using (Stream resource = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName))
        {
            if (resource == null) return;
            using (MemoryStream buffer = new MemoryStream())
            {
                resource.CopyTo(buffer);
                byte[] art = buffer.ToArray();
                string assetDir = Path.Combine(appRoot, "assets");
                string assetPath = Path.Combine(assetDir, fileName);
                bool write = !File.Exists(assetPath);
                if (!write)
                {
                    byte[] current = File.ReadAllBytes(assetPath);
                    write = current.Length != art.Length;
                    if (!write)
                    {
                        for (int i = 0; i < art.Length; i++)
                        {
                            if (art[i] != current[i]) { write = true; break; }
                        }
                    }
                }
                if (write)
                {
                    Directory.CreateDirectory(assetDir);
                    File.WriteAllBytes(assetPath, art);
                }
            }
        }
    }

    private static void ExtractEmbeddedZenixPackage(string appRoot)
    {
        try
        {
            using (Stream resource = Assembly.GetExecutingAssembly().GetManifestResourceStream("NebulaZenixPackage"))
            {
                if (resource == null) return;
                using (MemoryStream buffer = new MemoryStream())
                {
                    resource.CopyTo(buffer);
                    byte[] package = buffer.ToArray();
                    string actualHash;
                    using (SHA256 sha = SHA256.Create())
                        actualHash = BitConverter.ToString(sha.ComputeHash(package)).Replace("-", "").ToLowerInvariant();
                    if (package.Length < 4096 || !String.Equals(actualHash, ExpectedZenixPackageSha256, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Le contrôle SHA-256 du paquet Zenix intégré a échoué.");

                    string assetDir = Path.Combine(appRoot, "mods");
                    string assetPath = Path.Combine(assetDir, "ZenixPackage.zip");
                    string hashPath = Path.Combine(assetDir, "ZenixPackage.sha256");
                    bool write = !File.Exists(assetPath);
                    if (!write)
                    {
                        using (FileStream current = File.OpenRead(assetPath))
                        using (SHA256 sha = SHA256.Create())
                        {
                            string currentHash = BitConverter.ToString(sha.ComputeHash(current)).Replace("-", "");
                            write = !String.Equals(currentHash, actualHash, StringComparison.OrdinalIgnoreCase);
                        }
                    }
                    if (write)
                    {
                        Directory.CreateDirectory(assetDir);
                        string staged = assetPath + ".new";
                        File.WriteAllBytes(staged, package);
                        if (File.Exists(assetPath)) File.Replace(staged, assetPath, null);
                        else File.Move(staged, assetPath);
                    }
                    File.WriteAllText(hashPath, actualHash + Environment.NewLine, new UTF8Encoding(false));
                }
            }
        }
        catch (Exception ex)
        {
            AppendLog(appRoot, "Extraction locale du paquet Zenix ignorée : " + ex.Message);
        }
    }
    /// <summary>The checked download, once it is whole; the window has closed before it is put in place.</summary>
    private static volatile string stagedUpdate;

    private sealed class UpdateOffer { public string Version; public string ExeUrl; public string Sha256; }

    /// <summary>What an interrupted run left: only folders of ours whose process is gone.</summary>
    private static void CleanUpdateFolders(string localRoot)
    {
        try
        {
            foreach (string old in Directory.GetDirectories(localRoot, "update-*"))
            {
                int id;
                if (!Int32.TryParse(Path.GetFileName(old).Substring(7), out id)) continue;
                try { using (Process.GetProcessById(id)) { } }
                catch (ArgumentException) { try { Directory.Delete(old, true); } catch { } }
            }
        }
        catch { }
    }

    /// <summary>
    /// Beside the window: writes offer.txt (the version) when a newer one is published, waits for the page's
    /// "yes" file, then says in status.txt how far the download is (0 to 100), "ready" or "error".
    /// </summary>
    private static void ServeUpdate(string appRoot, string updateDir)
    {
        try
        {
            UpdateOffer offer = FindUpdate(appRoot);
            if (offer == null) return;
            WriteWhole(updateDir, "offer.txt", offer.Version);
            string yes = Path.Combine(updateDir, "yes");
            while (true)
            {
                while (!File.Exists(yes)) { if (!Directory.Exists(updateDir)) return; Thread.Sleep(200); }
                File.Delete(yes);
                string staged = Process.GetCurrentProcess().MainModule.FileName + ".download";
                try
                {
                    WriteWhole(updateDir, "status.txt", "0");
                    int said = 0;
                    DownloadHttpsFile(offer.ExeUrl, staged, delegate(int percent)
                    {
                        if (percent <= said) return;
                        said = percent; WriteWhole(updateDir, "status.txt", percent.ToString());
                    });
                    string actualHash;
                    using (SHA256 sha = SHA256.Create())
                    using (FileStream stream = File.OpenRead(staged))
                        actualHash = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "");
                    if (!String.Equals(offer.Sha256, actualHash, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Le contrôle SHA-256 de la mise à jour a échoué.");
                    stagedUpdate = staged;
                    WriteWhole(updateDir, "status.txt", "ready");
                    return;
                }
                catch (Exception ex)
                {
                    AppendLog(appRoot, "Mise à jour non installée : " + ex.Message);
                    try { File.Delete(staged); } catch { }
                    WriteWhole(updateDir, "status.txt", "error");
                }
            }
        }
        catch (Exception ex) { if (Directory.Exists(updateDir)) AppendLog(appRoot, "Vérification de mise à jour ignorée : " + ex.Message); }
    }

    /// <summary>Never leaves a half-written file for the page to read.</summary>
    private static void WriteWhole(string dir, string name, string text)
    {
        string path = Path.Combine(dir, name), next = path + ".new";
        for (int attempt = 0; ; attempt++)
        {
            try
            {
                File.WriteAllText(next, text, new UTF8Encoding(false));
                if (File.Exists(path)) File.Replace(next, path, null); else File.Move(next, path);
                return;
            }
            catch (IOException) { if (attempt == 20 || !Directory.Exists(dir)) throw; Thread.Sleep(25); }
        }
    }

    private static UpdateOffer FindUpdate(string localRoot)
    {
        string feedFile = Path.Combine(localRoot, "update-feed.json");
        if (!File.Exists(feedFile))
            File.WriteAllText(feedFile, "{\"manifestUrl\":\"" + DefaultManifestUrl + "\"}" + Environment.NewLine, new UTF8Encoding(false));
        JavaScriptSerializer serializer = new JavaScriptSerializer();
        var feed = serializer.DeserializeObject(File.ReadAllText(feedFile, Encoding.UTF8)) as System.Collections.Generic.Dictionary<string, object>;
        if (feed == null || !feed.ContainsKey("manifestUrl")) return null;
        string manifestUrl = Convert.ToString(feed["manifestUrl"]);
        if (String.IsNullOrWhiteSpace(manifestUrl)) manifestUrl = DefaultManifestUrl;
        if (String.IsNullOrWhiteSpace(manifestUrl) || !manifestUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) return null;
        ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;
        string manifestText = ReadHttpsText(manifestUrl);
        if (String.IsNullOrWhiteSpace(manifestText)) return null;
        var manifest = serializer.DeserializeObject(manifestText) as System.Collections.Generic.Dictionary<string, object>;
        if (manifest == null || !manifest.ContainsKey("version") || !manifest.ContainsKey("exeUrl") || !manifest.ContainsKey("sha256")) return null;
        Version latest, current = Assembly.GetExecutingAssembly().GetName().Version;
        if (!Version.TryParse(Convert.ToString(manifest["version"]), out latest)) return null;
        // 1.41.0 and 1.41.0.0 are the same version: a missing number counts as zero.
        latest = new Version(latest.Major, latest.Minor, Math.Max(latest.Build, 0), Math.Max(latest.Revision, 0));
        if (latest <= current) return null;
        UpdateOffer offer = new UpdateOffer();
        offer.Version = latest.Revision > 0 ? latest.ToString() : latest.ToString(3);
        offer.ExeUrl = Convert.ToString(manifest["exeUrl"]);
        offer.Sha256 = Convert.ToString(manifest["sha256"]).Trim();
        if (!offer.ExeUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase) || offer.Sha256.Length != 64) return null;
        return offer;
    }

    private static void ApplyUpdate(string localRoot, string stagedExe)
    {
        string targetExe = Process.GetCurrentProcess().MainModule.FileName;
        string helper = Path.Combine(localRoot, "apply-update.ps1");
        string helperText = "param([int]$ParentPid,[string]$TargetExe,[string]$StagedExe)\r\n" +
            "$deadline=(Get-Date).AddSeconds(120)\r\n" +
            "while((Get-Process -Id $ParentPid -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline){Start-Sleep -Milliseconds 250}\r\n" +
            "$backup=$TargetExe+'.previous';$next=$TargetExe+'.new'\r\n" +
            "try{Copy-Item -LiteralPath $StagedExe -Destination $next -Force;if(Test-Path -LiteralPath $TargetExe){Move-Item -LiteralPath $TargetExe -Destination $backup -Force};Move-Item -LiteralPath $next -Destination $TargetExe -Force;Remove-Item -LiteralPath $StagedExe -Force -ErrorAction SilentlyContinue;Start-Process -FilePath $TargetExe -WorkingDirectory (Split-Path -Parent $TargetExe)}catch{if((Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $TargetExe)){Move-Item -LiteralPath $backup -Destination $TargetExe -Force}}\r\n";
        File.WriteAllText(helper, helperText, new UTF8Encoding(false));
        string powershell = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "System32", "WindowsPowerShell", "v1.0", "powershell.exe");
        if (!File.Exists(powershell)) powershell = "powershell.exe";
        ProcessStartInfo apply = new ProcessStartInfo();
        apply.FileName = powershell;
        apply.Arguments = "-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File " + Quote(helper) + " -ParentPid " + Process.GetCurrentProcess().Id + " -TargetExe " + Quote(targetExe) + " -StagedExe " + Quote(stagedExe);
        apply.WorkingDirectory = localRoot; apply.UseShellExecute = false; apply.CreateNoWindow = true; apply.WindowStyle = ProcessWindowStyle.Hidden;
        Process.Start(apply);
    }

    private static string ReadHttpsText(string url)
    {
        HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
        request.Method = "GET"; request.Timeout = 5000; request.ReadWriteTimeout = 5000; request.UserAgent = "NebulaLauncher/" + Assembly.GetExecutingAssembly().GetName().Version.ToString();
        using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
        using (Stream stream = response.GetResponseStream())
        using (StreamReader reader = new StreamReader(stream, Encoding.UTF8)) return reader.ReadToEnd();
    }

    private static bool DownloadHttpsFile(string url, string path, Action<int> progress)
    {
        HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
        request.Method = "GET"; request.Timeout = 20000; request.ReadWriteTimeout = 20000; request.UserAgent = "NebulaLauncher/" + Assembly.GetExecutingAssembly().GetName().Version.ToString();
        using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
        using (Stream input = response.GetResponseStream())
        using (FileStream output = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            byte[] buffer = new byte[65536]; int read; long total = 0, length = response.ContentLength;
            while ((read = input.Read(buffer, 0, buffer.Length)) > 0) { total += read; if (total > 150L * 1024L * 1024L) throw new InvalidDataException("Update package is too large."); output.Write(buffer, 0, read); if (length > 0) progress((int)Math.Min(99, total * 100 / length)); }
            if (length > 0 && total != length) throw new InvalidDataException("Le téléchargement est incomplet.");
        }
        return File.Exists(path) && new FileInfo(path).Length > 0;
    }

    private static string Quote(string value) { return "\"" + value.Replace("\"", "\\\"") + "\""; }
}

