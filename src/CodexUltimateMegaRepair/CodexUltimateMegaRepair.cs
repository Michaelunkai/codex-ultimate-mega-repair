using System;
using System.Diagnostics;
using System.IO;

internal static class CodexUltimateMegaRepair
{
    private const int MissingScriptExitCode = 9001;
    private const int LaunchFailureExitCode = 9002;

    private static int Main(string[] args)
    {
        string exePath = typeof(CodexUltimateMegaRepair).Assembly.Location;
        string exeDir = Path.GetDirectoryName(exePath) ?? Environment.CurrentDirectory;
        DirectoryInfo parent = Directory.GetParent(exeDir);
        string projectRoot = parent == null ? exeDir : parent.FullName;
        string scriptPath = Path.Combine(projectRoot, "Invoke-CodexUltimateMegaRepair.ps1");
        string powershellPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.Windows),
            "System32",
            "WindowsPowerShell",
            "v1.0",
            "powershell.exe");

        if (!File.Exists(scriptPath))
        {
            Console.Error.WriteLine("CodexUltimateMegaRepair: missing script");
            Console.Error.WriteLine("SCRIPT=" + scriptPath);
            return MissingScriptExitCode;
        }

        if (!File.Exists(powershellPath))
        {
            Console.Error.WriteLine("CodexUltimateMegaRepair: missing Windows PowerShell 5");
            Console.Error.WriteLine("POWERSHELL=" + powershellPath);
            return LaunchFailureExitCode;
        }

        var startInfo = new ProcessStartInfo
        {
            FileName = powershellPath,
            UseShellExecute = false,
            CreateNoWindow = false
        };

        startInfo.Arguments = BuildArguments(scriptPath, args);

        try
        {
            using (var process = Process.Start(startInfo))
            {
                if (process == null)
                {
                    Console.Error.WriteLine("CodexUltimateMegaRepair: process did not start");
                    return LaunchFailureExitCode;
                }

                process.WaitForExit();
                return process.ExitCode;
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("CodexUltimateMegaRepair: launch failed");
            Console.Error.WriteLine(ex.Message);
            return LaunchFailureExitCode;
        }
    }

    private static string BuildArguments(string scriptPath, string[] args)
    {
        string built = "-NoProfile -ExecutionPolicy Bypass -File " + Quote(scriptPath);
        foreach (string arg in args)
        {
            built += " " + Quote(arg);
        }

        return built;
    }

    private static string Quote(string value)
    {
        if (value == null)
        {
            return "\"\"";
        }

        return "\"" + value.Replace("\"", "\\\"") + "\"";
    }
}
