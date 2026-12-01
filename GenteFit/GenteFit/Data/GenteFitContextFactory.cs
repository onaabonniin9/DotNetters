using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
using Microsoft.Data.SqlClient;
using Microsoft.Win32;

namespace GenteFit.Data;

public class GenteFitContextFactory : IDesignTimeDbContextFactory<GenteFitContext>
{
    public GenteFitContext CreateDbContext(string[] args)
    {
        string? servidor = null;
        string? baseDatos = null;

        if (OperatingSystem.IsWindows())
        {
            using var registro = RegistryKey.OpenBaseKey(
                RegistryHive.LocalMachine,
                RegistryView.Registry32);

            using var clave = registro.OpenSubKey(@"SOFTWARE\GenteFit");

            servidor = clave?.GetValue("Servidor") as string;
            baseDatos = clave?.GetValue("BaseDatos") as string;
        }

        if (string.IsNullOrWhiteSpace(servidor))
            servidor = Environment.GetEnvironmentVariable("GENTEFIT_SQL_SERVER")
                ?? @"localhost\SQLEXPRESS";

        if (string.IsNullOrWhiteSpace(baseDatos))
            baseDatos = "GenteFitDB";

        var cadenaConexion = new SqlConnectionStringBuilder
        {
            DataSource = servidor,
            InitialCatalog = baseDatos,
            IntegratedSecurity = true,
            TrustServerCertificate = true
        };

        var opciones = new DbContextOptionsBuilder<GenteFitContext>()
            .UseSqlServer(cadenaConexion.ConnectionString)
            .Options;

        return new GenteFitContext(opciones);
    }
}