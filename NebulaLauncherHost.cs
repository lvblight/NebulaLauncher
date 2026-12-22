using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Security.Cryptography;
using System.Net;
using System.Text;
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
        try
        {
            Directory.CreateDirectory(localRoot);
            AppendLog(appRoot, "Démarrage EXE " + Assembly.GetExecutingAssembly().GetName().Version.ToString());
            if (TryInstallUpdate())
            {
                AppendLog(appRoot, "Mise à jour téléchargée; application après fermeture du processus.");
                return 0;
            }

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
    private static bool TryInstallUpdate()
    {
        string localRoot = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "NebulaLauncher");
        string feedFile = Path.Combine(localRoot, "update-feed.json");
        try
        {
            Directory.CreateDirectory(localRoot);
            if (!File.Exists(feedFile))
            {
                File.WriteAllText(feedFile, "{\"manifestUrl\":\"" + DefaultManifestUrl + "\"}" + Environment.NewLine, new UTF8Encoding(false));
                if (String.IsNullOrWhiteSpace(DefaultManifestUrl)) return false;
            }
            JavaScriptSerializer serializer = new JavaScriptSerializer();
            var feed = serializer.DeserializeObject(File.ReadAllText(feedFile, Encoding.UTF8)) as System.Collections.Generic.Dictionary<string, object>;
            if (feed == null || !feed.ContainsKey("manifestUrl")) return false;
            string manifestUrl = Convert.ToString(feed["manifestUrl"]);
            if (String.IsNullOrWhiteSpace(manifestUrl)) manifestUrl = DefaultManifestUrl;
            if (String.IsNullOrWhiteSpace(manifestUrl) || !manifestUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) return false;
            ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072;
            string manifestText = ReadHttpsText(manifestUrl);
            if (String.IsNullOrWhiteSpace(manifestText)) return false;
            var manifest = serializer.DeserializeObject(manifestText) as System.Collections.Generic.Dictionary<string, object>;
            if (manifest == null || !manifest.ContainsKey("version") || !manifest.ContainsKey("exeUrl") || !manifest.ContainsKey("sha256")) return false;
            Version latest, current = Assembly.GetExecutingAssembly().GetName().Version;
            if (!Version.TryParse(Convert.ToString(manifest["version"]), out latest) || latest <= current) return false;
            DialogResult choice = MessageBox.Show(
                "Une mise à jour Nebula Launcher " + latest.ToString() + " est disponible (version actuelle : " + current.ToString() + ").\r\n\r\nOui : télécharger, installer puis relancer Nebula.\r\nNon : ouvrir cette version pour l'instant.",
                "Mise à jour Nebula disponible", MessageBoxButtons.YesNo, MessageBoxIcon.Information, MessageBoxDefaultButton.Button2);
            if (choice != DialogResult.Yes) return false;
            string exeUrl = Convert.ToString(manifest["exeUrl"]);
            string expectedHash = Convert.ToString(manifest["sha256"]).Trim().ToUpperInvariant();
            if (!exeUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase) || expectedHash.Length != 64) return false;
            string targetExe = Process.GetCurrentProcess().MainModule.FileName;
            string stagedExe = targetExe + ".download";
            if (!DownloadHttpsFile(exeUrl, stagedExe)) return false;
            string actualHash;
            using (SHA256 sha = SHA256.Create())
            using (FileStream stream = File.OpenRead(stagedExe))
                actualHash = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "");
            if (!String.Equals(expectedHash, actualHash, StringComparison.OrdinalIgnoreCase)) { try { File.Delete(stagedExe); } catch { } return false; }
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
            return true;
        }
        catch (Exception ex) { AppendLog(localRoot, "Vérification de mise à jour ignorée : " + ex.Message); return false; }
    }

    private static string ReadHttpsText(string url)
    {
        HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
        request.Method = "GET"; request.Timeout = 5000; request.ReadWriteTimeout = 5000; request.UserAgent = "NebulaLauncher/" + Assembly.GetExecutingAssembly().GetName().Version.ToString();
        using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
        using (Stream stream = response.GetResponseStream())
        using (StreamReader reader = new StreamReader(stream, Encoding.UTF8)) return reader.ReadToEnd();
    }

    private static bool DownloadHttpsFile(string url, string path)
    {
        HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
        request.Method = "GET"; request.Timeout = 20000; request.ReadWriteTimeout = 20000; request.UserAgent = "NebulaLauncher/" + Assembly.GetExecutingAssembly().GetName().Version.ToString();
        using (HttpWebResponse response = (HttpWebResponse)request.GetResponse())
        using (Stream input = response.GetResponseStream())
        using (FileStream output = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            byte[] buffer = new byte[65536]; int read; long total = 0;
            while ((read = input.Read(buffer, 0, buffer.Length)) > 0) { total += read; if (total > 150L * 1024L * 1024L) throw new InvalidDataException("Update package is too large."); output.Write(buffer, 0, read); }
        }
        return File.Exists(path) && new FileInfo(path).Length > 0;
    }

    private static string Quote(string value) { return "\"" + value.Replace("\"", "\\\"") + "\""; }
}

