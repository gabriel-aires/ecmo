using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

// No shell or command-line forwarding. Only an optional SSH alias or --check.
internal static class Launcher {
    [STAThread]
    static int Main(string[] args) {
        bool check = args.Length == 1 && args[0] == "--check";
        if (args.Length > 1 || (args.Length == 1 && !check &&
            !System.Text.RegularExpressions.Regex.IsMatch(args[0], @"\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z"))) return 2;

        string root = AppDomain.CurrentDomain.BaseDirectory;
        string bin = Path.Combine(root, "runtime", "bin");
        var start = new ProcessStartInfo {
            FileName = Path.Combine(bin, check ? "ruby.exe" : "rubyw.exe"),
            WorkingDirectory = root,
            Arguments = "start.rb" + (args.Length == 1 ? " " + args[0] : ""),
            UseShellExecute = false,
            CreateNoWindow = !check
        };
        var env = start.EnvironmentVariables;
        foreach (string name in new [] { "RUBYOPT", "RUBYLIB", "RUBYGEMS_GEMDEPS", "LIBUIDIR",
                                        "BUNDLE_GEMFILE", "BUNDLE_BIN_PATH", "BUNDLE_PATH", "RUBY_DLL_PATH",
                                        "RI_DEVKIT", "MSYS2_PATH_TYPE" })
            env.Remove(name);
        env["GEM_HOME"] = env["GEM_PATH"] = Path.Combine(root, "gems");
        env["PATH"] = bin + ";" + Environment.SystemDirectory + ";" + Environment.GetFolderPath(Environment.SpecialFolder.Windows);
        try {
            using (Process child = Process.Start(start)) {
                child.WaitForExit();
                return child.ExitCode;
            }
        } catch (System.ComponentModel.Win32Exception) {
            if (!check) MessageBox.Show("Could not start the bundled Ruby runtime.", "ECMO Desktop");
            return 1;
        }
    }
}
