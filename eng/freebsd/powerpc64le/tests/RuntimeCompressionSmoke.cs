using System;
using System.IO;
using System.IO.Compression;
using System.Text;

Console.WriteLine("COMPRESSION_SMOKE_ENTERED");
if (Environment.Version != new Version(10, 0, 16))
{
    Console.Error.WriteLine($"Unexpected runtime version: {Environment.Version}");
    return 1;
}
Console.WriteLine("COMPRESSION_SMOKE_VERSION_OK");

byte[] payload = Encoding.UTF8.GetBytes(new string('F', 8192) + "\nFreeBSD powerpc64le\n");
bool gzip = CheckRoundTrip("GZIP", payload, (stream, mode) => new GZipStream(stream, mode, leaveOpen: true));
bool brotli = CheckRoundTrip("BROTLI", payload, (stream, mode) => new BrotliStream(stream, mode, leaveOpen: true));
if (!gzip || !brotli)
    return 2;

Console.WriteLine("COMPRESSION_SMOKE_PASS");
return 0;

static bool CheckRoundTrip(string codec, byte[] payload, Func<Stream, CompressionMode, Stream> createStream)
{
    Console.WriteLine($"COMPRESSION_SMOKE_{codec}_BEGIN");
    try
    {
        using var encoded = new MemoryStream();
        using (Stream encoder = createStream(encoded, CompressionMode.Compress))
            encoder.Write(payload);

        encoded.Position = 0;
        using var decoded = new MemoryStream();
        using (Stream decoder = createStream(encoded, CompressionMode.Decompress))
            decoder.CopyTo(decoded);

        if (encoded.Length == 0 || !payload.AsSpan().SequenceEqual(decoded.ToArray()))
        {
            Console.Error.WriteLine($"COMPRESSION_SMOKE_{codec}_ERROR=round-trip data differs");
            return false;
        }
    }
    catch (Exception error)
    {
        Console.Error.WriteLine($"COMPRESSION_SMOKE_{codec}_ERROR={error.GetType().Name}: {error.Message}");
        return false;
    }

    Console.WriteLine($"COMPRESSION_SMOKE_{codec}_OK");
    return true;
}
