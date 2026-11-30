using GenteFit.Data;
using GenteFit.Models;
using GenteFit.Integraciones.Odoo.Xml;

namespace GenteFit.Services;

public sealed class IntercambioOdooService
{
    private readonly UsuarioAutenticado _usuario;

    public IntercambioOdooService(UsuarioAutenticado usuario)
    {
        usuario.ExigirAdministrador();
        _usuario = usuario;
    }

    public async Task<IntercambioGenteFitOdooXml> CrearLoteAsync(string nombre)
    {
        await using var contexto = new GenteFitContextFactory().CreateDbContext(Array.Empty<string>());
        await AutorizacionService.ExigirAdministradorActivoAsync(contexto, _usuario);
        var clientes = await new ClienteService(contexto).ConsultarTodasAsync();
        if (clientes.Count == 0)
            throw new InvalidOperationException("No hay clientes para exportar.");

        return new IntercambioGenteFitOdooXml
        {
            Cabecera = new CabeceraIntercambioXml
            {
                NombreLote = string.IsNullOrWhiteSpace(nombre) ? null : nombre.Trim(),
                Direccion = DireccionIntercambioXml.GenteFitAOdoo
            },
            Clientes = clientes.Select(ClienteIntercambioXmlMapper.DesdeGenteFit).ToList()
        };
    }

    public static void ValidarRespuesta(IntercambioGenteFitOdooXml original, IntercambioGenteFitOdooXml respuesta)
    {
        IntercambioXmlSerializer.Validar(original, DireccionIntercambioXml.GenteFitAOdoo);
        IntercambioXmlSerializer.Validar(respuesta, DireccionIntercambioXml.OdooAGenteFit);
        if (Guid.Parse(original.Cabecera.IdLote) != Guid.Parse(respuesta.Cabecera.IdLoteRelacionado!))
            throw new InvalidDataException("La respuesta no pertenece al lote original seleccionado.");
        var ids = original.Clientes.Select(c => c.IdGenteFit).ToHashSet();
        if (respuesta.Clientes.Any(c => !ids.Contains(c.IdGenteFit)))
            throw new InvalidDataException("La respuesta contiene clientes ajenos al lote original.");
    }

    public async Task<int> AplicarRespuestaAsync(IntercambioGenteFitOdooXml original, IntercambioGenteFitOdooXml respuesta)
    {
        ValidarRespuesta(original, respuesta);
        await using var contexto = new GenteFitContextFactory().CreateDbContext(Array.Empty<string>());
        await AutorizacionService.ExigirAdministradorActivoAsync(contexto, _usuario);
        var servicio = new ClienteService(contexto);
        foreach (var datos in respuesta.Clientes)
        {
            var cliente = await servicio.ConsultarPorIdAsync(datos.IdGenteFit)
                ?? throw new InvalidDataException($"No existe el cliente {datos.IdGenteFit} en GenteFit. No se ha aplicado el lote.");
            ClienteIntercambioXmlMapper.AplicarDatosDeOdoo(cliente, datos);
        }
        await contexto.SaveChangesAsync();
        return respuesta.Clientes.Count;
    }
}
