using System.ComponentModel;
using System.Diagnostics;
using System.Text;

namespace GenteFit.Services;

public sealed record ResultadoPython(int Codigo, string Salida, string Error);

public static class OdooPythonService
{
    public static async Task<ResultadoPython> EjecutarAsync(params string[] argumentos)
    {
        var carpeta = BuscarModulo();
        string? ejecutable = Environment.GetEnvironmentVariable("GENTEFIT_PYTHON_EXE");
        if (string.IsNullOrWhiteSpace(ejecutable))
        {
            var venv = Path.Combine(carpeta, ".venv", "Scripts", "python.exe");
            ejecutable = File.Exists(venv) ? venv : "python.exe";
        }
        var inicio = new ProcessStartInfo
        {
            FileName = ejecutable,
            WorkingDirectory = carpeta,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };
        inicio.Environment["PYTHONIOENCODING"] = "utf-8";
        inicio.ArgumentList.Add("-m");
        inicio.ArgumentList.Add("gentefit_odoo.cli");
        foreach (string argumento in argumentos)
            inicio.ArgumentList.Add(argumento);
        using var proceso = new Process { StartInfo = inicio };
        try
        {
            if (!proceso.Start()) throw new InvalidOperationException("No se pudo iniciar Python.");
        }
        catch (Win32Exception ex)
        {
            throw new InvalidOperationException("No se encuentra Python. Comprueba su instalación y GENTEFIT_PYTHON_EXE.", ex);
        }
        var salida = proceso.StandardOutput.ReadToEndAsync();
        var error = proceso.StandardError.ReadToEndAsync();
        await proceso.WaitForExitAsync();
        return new ResultadoPython(proceso.ExitCode, OcultarClave(await salida), OcultarClave(await error));
    }

    public static string OcultarClave(string texto)
    {
        var clave = Environment.GetEnvironmentVariable("GENTEFIT_ODOO_API_KEY")?.Trim();
        return string.IsNullOrEmpty(clave) ? texto : texto.Replace(clave, "[oculto]", StringComparison.Ordinal);
    }

    private static string BuscarModulo()
    {
        var configurada = Environment.GetEnvironmentVariable("GENTEFIT_ODOO_MODULE_DIR");
        if (!string.IsNullOrWhiteSpace(configurada))
        {
            var ruta = Path.GetFullPath(configurada);
            if (File.Exists(Path.Combine(ruta, "gentefit_odoo", "cli.py"))) return ruta;
            throw new DirectoryNotFoundException("GENTEFIT_ODOO_MODULE_DIR no contiene el módulo Python.");
        }
        for (var directorio = new DirectoryInfo(AppContext.BaseDirectory); directorio != null; directorio = directorio.Parent)
        {
            var ruta = Path.Combine(directorio.FullName, "IntegracionOdooPython");
            if (File.Exists(Path.Combine(ruta, "gentefit_odoo", "cli.py"))) return ruta;
        }
        throw new DirectoryNotFoundException("No se encuentra IntegracionOdooPython. Comprueba la instalación.");
    }
}
