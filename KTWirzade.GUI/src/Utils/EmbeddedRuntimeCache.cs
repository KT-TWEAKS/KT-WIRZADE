using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;

namespace KTWirzade.GUI.Utils
{
    internal static class EmbeddedRuntimeCache
    {
        internal static FileStream OpenVerified(string path, Func<Stream> openPackaged)
        {
            string directory = Path.GetDirectoryName(path);
            Directory.CreateDirectory(directory);
            RejectLinks(directory);
            byte[] hash;
            using (Stream packaged = openPackaged())
            using (SHA256 sha = SHA256.Create())
                hash = sha.ComputeHash(packaged);

            FileStream matching = OpenMatching(path, hash);
            if (matching != null)
                return matching;

            // Write to a new file first, never truncate an existing runtime DLL.
            string staged = Path.Combine(directory, ".kt-runtime-" + Guid.NewGuid().ToString("N"));
            try
            {
                using (Stream packaged = openPackaged())
                using (FileStream output = new FileStream(staged, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                {
                    packaged.CopyTo(output);
                    output.Flush(true);
                }

                using (FileStream checkedStage = OpenMatching(staged, hash))
                    if (checkedStage == null)
                        throw new IOException("Staged runtime file failed verification.");

                RejectLinks(path);
                try
                {
                    if (File.Exists(path))
                        File.Replace(staged, path, null);
                    else
                        File.Move(staged, path);
                }
                catch (IOException)
                {
                    // A competing instance may have installed the same verified bytes.
                    // A locked stale file, on the other hand, must never be reused.
                    matching = OpenMatching(path, hash);
                    if (matching == null)
                        throw;
                    return matching;
                }

                matching = OpenMatching(path, hash);
                if (matching == null)
                    throw new IOException("Updated runtime file failed verification: " + Path.GetFileName(path));
                return matching;
            }
            finally
            {
                if (File.Exists(staged))
                    File.Delete(staged);
            }
        }

        private static FileStream OpenMatching(string path, byte[] expected)
        {
            RejectLinks(path);
            FileStream file;
            try
            {
                file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
            }
            catch (FileNotFoundException)
            {
                return null;
            }

            try
            {
                using (SHA256 sha = SHA256.Create())
                    if (sha.ComputeHash(file).SequenceEqual(expected))
                    {
                        file.Position = 0;
                        return file;
                    }
            }
            catch
            {
                file.Dispose();
                throw;
            }

            file.Dispose();
            return null;
        }

        private static void RejectLinks(string path)
        {
            try
            {
                if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
                    throw new IOException("Runtime cache cannot use a reparse point: " + Path.GetFileName(path));
            }
            catch (FileNotFoundException) { }
            catch (DirectoryNotFoundException) { }
        }
    }
}
