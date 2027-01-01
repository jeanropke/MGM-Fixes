using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;

internal static class Patcher
{
    static byte[] Hash(byte[] data)
    {
        using (var sha = SHA256.Create()) return sha.ComputeHash(data);
    }

    static byte[] Apply(BinaryReader patch, string path)
    {
        string name = Path.GetFileName(path);
        if (!File.Exists(path)) throw new FileNotFoundException("Missing " + name + " in the game folder.");
        byte[] source = File.ReadAllBytes(path);
        if (!Hash(source).SequenceEqual(patch.ReadBytes(32)))
            throw new InvalidDataException("Unsupported " + name + ". Use the original Minigolf Maniacs 1.0 files.");

        byte[] expected = patch.ReadBytes(32);
        int size = patch.ReadInt32();
        if (size <= 0 || size > source.Length + 65536) throw new InvalidDataException("Invalid output size.");
        byte[] output = new byte[size];
        int pos = 0;
        while (pos < size)
        {
            int length = patch.ReadInt32();
            int count = Math.Abs(length);
            if (count == 0 || count > size - pos) throw new InvalidDataException("Invalid patch block.");
            if (length > 0)
                Buffer.BlockCopy(source, patch.ReadInt32(), output, pos, count);
            else
                Buffer.BlockCopy(patch.ReadBytes(count), 0, output, pos, count);
            pos += count;
        }
        if (!Hash(output).SequenceEqual(expected))
            throw new InvalidDataException("Verification failed while patching " + name + ".");
        return output;
    }

    static bool NeedsFile(string path, byte[] data)
    {
        if (File.Exists(path) && File.ReadAllBytes(path).SequenceEqual(data)) return false;
        if (File.Exists(path) || Directory.Exists(path))
            throw new IOException("Move the existing " + Path.GetFileName(path) + " to a backup folder first.");
        return true;
    }

    // Publish complete files only. File.Move refuses to replace an existing file.
    static void InstallFile(string path, byte[] data)
    {
        string temp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        using (var file = new FileStream(temp, FileMode.CreateNew, FileAccess.Write))
        {
            try { file.Write(data, 0, data.Length); }
            catch { file.Close(); File.Delete(temp); throw; }
        }
        try { File.Move(temp, path); }
        finally { File.Delete(temp); }
    }

    static void Install(string folder)
    {
        Console.WriteLine("Checking game files in " + folder);
        byte[] exe, rbx;
        using (var patch = new BinaryReader(Assembly.GetExecutingAssembly().GetManifestResourceStream("changes.bin")))
        {
            if (new string(patch.ReadChars(4)) != "MGM1") throw new InvalidDataException("Invalid patch header.");
            exe = Apply(patch, Path.Combine(folder, "MINIGOLF.EXE"));
            rbx = Apply(patch, Path.Combine(folder, "scripts.rbx"));
            if (patch.BaseStream.Position != patch.BaseStream.Length)
                throw new InvalidDataException("Unexpected data at the end of the patch.");
        }

        string exePath = Path.Combine(folder, "MGM-Fixes.exe");
        string rbxPath = Path.Combine(folder, "MGM-Fixes.rbx");
        string cfgPath = Path.Combine(folder, "MGM-FIXES.CFG");
        bool writeExe = NeedsFile(exePath, exe);
        bool writeRbx = NeedsFile(rbxPath, rbx);
        if (!File.Exists(cfgPath))
        {
            string original = Path.Combine(folder, "MGM-WIDE.CFG");
            if (!File.Exists(original)) original = Path.Combine(folder, "MINIGOLF.CFG");
            if (!File.Exists(original))
                throw new FileNotFoundException("Missing MINIGOLF.CFG. Run MINIGOLFCONFIG.EXE and save the settings first.");
            InstallFile(cfgPath, File.ReadAllBytes(original));
            Console.WriteLine("Copied settings and progress from " + Path.GetFileName(original) + " to MGM-FIXES.CFG.");
        }
        else Console.WriteLine("Kept your existing MGM-FIXES.CFG.");

        if (writeRbx) InstallFile(rbxPath, rbx);
        if (writeExe) InstallFile(exePath, exe);
        Console.WriteLine("MGM-Fixes is ready. Start MGM-Fixes.exe and open Preferences.");
    }

    static int Main(string[] args)
    {
        bool interactive = args.Length == 0;
        try
        {
            if (args.Length > 1) throw new ArgumentException("Usage: MGM-Fixes-Patcher.exe [game-folder]");
            string folder = interactive ? AppDomain.CurrentDomain.BaseDirectory : args[0];
            if (interactive && !File.Exists(Path.Combine(folder, "MINIGOLF.EXE")))
            {
                Console.WriteLine("Drag the Minigolf Maniacs folder here or type its path, then press Enter.");
                folder = (Console.ReadLine() ?? "").Trim().Trim('"');
                if (folder.Length == 0) return 1;
            }
            Install(Path.GetFullPath(folder));
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine("Installation failed. " + error.Message);
            return 1;
        }
        finally
        {
            if (interactive)
            {
                Console.WriteLine("Press Enter to close.");
                Console.ReadLine();
            }
        }
    }
}
