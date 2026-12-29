using System;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

Console.WriteLine("OPENSSL_SMOKE_ENTERED");
if (Environment.Version != new Version(10, 0, 16))
{
    Console.Error.WriteLine($"Unexpected runtime version: {Environment.Version}");
    return 1;
}
Console.WriteLine("OPENSSL_SMOKE_VERSION_OK");

string? month = null;
var worker = new Thread(() =>
{
    var culture = CultureInfo.GetCultureInfo("fr-FR");
    month = culture.DateTimeFormat.GetMonthName(1);
});
worker.Start();
if (!worker.Join(TimeSpan.FromSeconds(30)) || month != "janvier")
{
    Console.Error.WriteLine("Runtime thread or ICU check failed.");
    return 2;
}
Console.WriteLine("OPENSSL_SMOKE_THREAD_ICU_OK");

Console.WriteLine("OPENSSL_SMOKE_SHA256_BEGIN");
using (var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256))
{
    hash.AppendData(Encoding.ASCII.GetBytes("abc"));
    const string expected = "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD";
    if (Convert.ToHexString(hash.GetHashAndReset()) != expected)
    {
        Console.Error.WriteLine("IncrementalHash SHA-256 known-answer check failed.");
        return 3;
    }
}
Console.WriteLine("OPENSSL_SMOKE_SHA256_OK");
Console.WriteLine("OPENSSL_SMOKE_PASS");
return 0;
