using System;
using System.Globalization;
using System.Threading;

if (Environment.Version != new Version(10, 0, 16))
{
    Console.Error.WriteLine($"Unexpected runtime version: {Environment.Version}");
    return 1;
}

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

Console.WriteLine("PASS .NET 10.0.16 runtime, thread and ICU");
return 0;
