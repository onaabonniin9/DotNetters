using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Text.Json;
using Microsoft.Win32;
using GenteFit.Models;
using GenteFit.Services;
using GenteFit.Integraciones.Odoo.Xml;

namespace GenteFit.WPF;

public partial class IntegracionOdooAdminWindow : UserControl
{
    public event EventHandler? SolicitarInicio;
    private readonly IntercambioOdooService _servicio;
    private bool _ocupado;
    private bool _envioValido;
    private bool _originalValido;
    private bool _respuestaValida;
    private string? _destinoEnvio;
    private string? _destinoRespuesta;

    public IntegracionOdooAdminWindow(UsuarioAutenticado usuarioActual)
    {
        ArgumentNullException.ThrowIfNull(usuarioActual);
        _servicio = new IntercambioOdooService(usuarioActual);
        InitializeComponent();
        ActualizarBotones();
    }

    private void ActualizarBotones()
    {
        EnviarOdooButton.IsEnabled = !_ocupado && _envioValido;
        ObtenerXmlOdooButton.IsEnabled = !_ocupado && _originalValido;
        ImportarGenteFitButton.IsEnabled = !_ocupado && _originalValido && _respuestaValida;
        CerrarButton.IsEnabled = !_ocupado;
    }

    private void Resultado(string mensaje, bool error = false)
    {
        ResultadoTextBlock.Text = OdooPythonService.OcultarClave(mensaje);
        ResultadoTextBlock.Foreground = error ? Brushes.DarkRed : Brushes.DarkGreen;
    }

    private async Task OperarAsync(Func<Task> accion)
    {
        if (_ocupado) return;
        _ocupado = true;
        ContenidoOperaciones.IsEnabled = false;
        ActualizarBotones();
        var ventana = Window.GetWindow(this);
        var menu = ventana?.FindName("MenuButton") as Button;
        bool menuHabilitado = menu?.IsEnabled ?? false;
        if (menu != null) menu.IsEnabled = false;
        System.ComponentModel.CancelEventHandler impedirCierre = (_, e) => e.Cancel = true;
        if (ventana != null) ventana.Closing += impedirCierre;
        ResultadoTextBlock.Text = "Operación en curso…";
        ResultadoTextBlock.Foreground = Brushes.DimGray;
        try { await accion(); }
        catch (Microsoft.Data.SqlClient.SqlException)
        { Resultado("No se pudo acceder a SQL Server. Comprueba la conexión e inténtalo de nuevo.", true); }
        catch (Microsoft.EntityFrameworkCore.DbUpdateException)
        { Resultado("No se pudieron guardar los cambios en SQL Server. Revisa los datos y la conexión.", true); }
        catch (Exception ex)
        { Resultado(ex.Message, true); }
        finally
        {
            if (ventana != null) ventana.Closing -= impedirCierre;
            if (menu != null) menu.IsEnabled = menuHabilitado;
            _ocupado = false;
            ContenidoOperaciones.IsEnabled = true;
            ActualizarBotones();
        }
    }

    private string? Abrir()
    {
        var dialogo = new OpenFileDialog { Filter = "Archivos XML (*.xml)|*.xml", CheckFileExists = true };
        return dialogo.ShowDialog(Window.GetWindow(this)) == true ? dialogo.FileName : null;
    }

    private string? Guardar(string nombre)
    {
        var dialogo = new SaveFileDialog { Filter = "Archivos XML (*.xml)|*.xml", DefaultExt = ".xml", AddExtension = true, FileName = nombre, OverwritePrompt = false };
        return dialogo.ShowDialog(Window.GetWindow(this)) == true ? dialogo.FileName : null;
    }

    private bool Confirmar(string mensaje) => MessageBox.Show(Window.GetWindow(this), mensaje, "Integración con Odoo", MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) == MessageBoxResult.Yes;

    private static bool MismaRuta(string a, string b) => string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase);

    private static IntercambioGenteFitOdooXml LeerEnvio(string ruta) => IntercambioXmlSerializer.LeerArchivo(ruta, DireccionIntercambioXml.GenteFitAOdoo);
    private static IntercambioGenteFitOdooXml LeerRespuesta(string ruta) => IntercambioXmlSerializer.LeerArchivo(ruta, DireccionIntercambioXml.OdooAGenteFit);

    private void MostrarEnvio(string ruta, IntercambioGenteFitOdooXml lote)
    {
        RutaEnvioTextBox.Text = ruta;
        NombreLoteEnvioTextBox.Text = lote.Cabecera.NombreLote ?? "";
        IdLoteEnvioTextBox.Text = lote.Cabecera.IdLote;
        CantidadClientesTextBlock.Text = $"Clientes del lote: {lote.Clientes.Count}";
        _envioValido = true;
    }

    private void InvalidarEnvio()
    {
        _envioValido = false;
        IdLoteEnvioTextBox.Text = "Se asignará al generar el lote";
        CantidadClientesTextBlock.Text = "Clientes del lote: —";
    }

    private void DestinoEnvio_Click(object sender, RoutedEventArgs e)
    {
        var ruta = Guardar("clientes_gentefit.xml");
        if (ruta == null) return;
        _destinoEnvio = ruta;
        RutaEnvioTextBox.Text = ruta;
        InvalidarEnvio();
        ActualizarBotones();
        Resultado("Destino seleccionado. Pulsa Generar XML para crear un lote nuevo.");
    }

    private async void AbrirEnvio_Click(object sender, RoutedEventArgs e)
    {
        var ruta = Abrir();
        if (ruta == null) return;
        await OperarAsync(async () =>
        {
            InvalidarEnvio();
            _destinoEnvio = null;
            RutaEnvioTextBox.Text = ruta;
            var lote = await Task.Run(() => LeerEnvio(ruta));
            MostrarEnvio(ruta, lote);
            Resultado("Lote de envío válido. Puedes enviarlo a Odoo o generar un lote nuevo.");
        });
    }

    private async void GenerarXml_Click(object sender, RoutedEventArgs e)
    {
        var ruta = _destinoEnvio ?? Guardar("clientes_gentefit.xml");
        if (ruta == null || (File.Exists(ruta) && !Confirmar("El fichero existe. ¿Deseas reemplazarlo?"))) return;
        var nombre = NombreLoteEnvioTextBox.Text;
        await OperarAsync(async () =>
        {
            InvalidarEnvio();
            RutaEnvioTextBox.Text = ruta;
            var lote = await _servicio.CrearLoteAsync(nombre);
            await Task.Run(() =>
            {
                var temporal = Path.Combine(Path.GetDirectoryName(ruta)!, $".{Guid.NewGuid():N}.xml");
                try
                {
                    IntercambioXmlSerializer.GuardarArchivo(temporal, lote);
                    LeerEnvio(temporal);
                    File.Move(temporal, ruta, true);
                }
                finally { if (File.Exists(temporal)) File.Delete(temporal); }
            });
            _destinoEnvio = ruta;
            MostrarEnvio(ruta, lote);
            Resultado($"XML generado correctamente. Clientes: {lote.Clientes.Count}.\nLote: {lote.Cabecera.IdLote}");
        });
    }

    private async void ComprobarConexion_Click(object sender, RoutedEventArgs e)
    {
        await OperarAsync(async () =>
        {
            EstadoConexionTextBlock.Text = "Comprobando…";
            try
            {
                var resultado = await OdooPythonService.EjecutarAsync("probar-conexion");
                ExigirExito(resultado);
                EstadoConexionTextBlock.Text = "Conexión comprobada correctamente";
                Resultado(resultado.Salida.Trim());
            }
            catch { EstadoConexionTextBlock.Text = "No disponible o configuración incorrecta"; throw; }
        });
    }

    private static void ExigirExito(ResultadoPython resultado)
    {
        if (resultado.Codigo != 0)
            throw new InvalidOperationException($"Python terminó con código {resultado.Codigo}.\n{resultado.Error}\n{resultado.Salida}".Trim());
    }

    private async void EnviarOdoo_Click(object sender, RoutedEventArgs e)
    {
        var ruta = RutaEnvioTextBox.Text;
        await OperarAsync(async () =>
        {
            var lote = await Task.Run(() => LeerEnvio(ruta));
            if (NombreLoteEnvioTextBox.Text.Trim() != (lote.Cabecera.NombreLote ?? "").Trim())
                throw new InvalidOperationException("El nombre ha cambiado. Genera un lote nuevo o vuelve a abrir el XML antes de enviarlo.");
            MostrarEnvio(ruta, lote);
            if (!Confirmar($"¿Enviar {lote.Clientes.Count} clientes a Odoo? Se crearán o actualizarán contactos.")) { Resultado("Envío cancelado."); return; }
            var resultado = await OdooPythonService.EjecutarAsync("importar", ruta);
            if (resultado.Codigo != 0 && resultado.Codigo != 2) ExigirExito(resultado);
            using var json = JsonDocument.Parse(resultado.Salida);
            var r = json.RootElement;
            var detalle = string.Join("\n", r.GetProperty("detalleErrores").EnumerateArray().Select(x => x.GetString()));
            Resultado($"Leídos: {r.GetProperty("leidos")} · Creados: {r.GetProperty("creados")} · Actualizados: {r.GetProperty("actualizados")} · Errores: {r.GetProperty("errores")}\n{detalle}".Trim(), resultado.Codigo == 2);
        });
    }

    private async void AbrirOriginal_Click(object sender, RoutedEventArgs e)
    {
        var ruta = Abrir();
        if (ruta == null) return;
        await OperarAsync(async () =>
        {
            _originalValido = _respuestaValida = false;
            RutaOriginalTextBox.Text = ruta;
            RutaRespuestaTextBox.Clear();
            _destinoRespuesta = null;
            IdLoteRelacionadoTextBox.Text = "Se obtiene del XML original";
            var lote = await Task.Run(() => LeerEnvio(ruta));
            IdLoteRelacionadoTextBox.Text = lote.Cabecera.IdLote;
            _originalValido = true;
            Resultado($"Lote original válido. Clientes: {lote.Clientes.Count}.");
        });
    }

    private void DestinoRespuesta_Click(object sender, RoutedEventArgs e)
    {
        var ruta = Guardar("respuesta_odoo.xml");
        if (ruta == null) return;
        if (_originalValido && MismaRuta(ruta, RutaOriginalTextBox.Text)) { Resultado("El fichero de respuesta debe ser distinto del original.", true); return; }
        _destinoRespuesta = ruta;
        RutaRespuestaTextBox.Text = ruta;
        _respuestaValida = false;
        ActualizarBotones();
        Resultado("Destino seleccionado. Pulsa Obtener XML de Odoo.");
    }

    private async void AbrirRespuesta_Click(object sender, RoutedEventArgs e)
    {
        if (!_originalValido) { Resultado("Selecciona primero el XML del lote original.", true); return; }
        var ruta = Abrir();
        if (ruta == null) return;
        await OperarAsync(async () =>
        {
            _respuestaValida = false;
            _destinoRespuesta = null;
            RutaRespuestaTextBox.Text = ruta;
            var originalRuta = RutaOriginalTextBox.Text;
            var original = await Task.Run(() => LeerEnvio(originalRuta));
            var respuesta = await Task.Run(() => LeerRespuesta(ruta));
            IntercambioOdooService.ValidarRespuesta(original, respuesta);
            NombreLoteRespuestaTextBox.Text = respuesta.Cabecera.NombreLote ?? "";
            _respuestaValida = true;
            Resultado($"Respuesta válida. Recibidos: {respuesta.Clientes.Count} de {original.Clientes.Count} clientes.");
        });
    }

    private async void ObtenerXmlOdoo_Click(object sender, RoutedEventArgs e)
    {
        var originalRuta = RutaOriginalTextBox.Text;
        var ruta = _destinoRespuesta ?? Guardar("respuesta_odoo.xml");
        if (ruta == null) return;
        if (MismaRuta(ruta, originalRuta)) { Resultado("El fichero de respuesta debe ser distinto del original.", true); return; }
        if (File.Exists(ruta) && !Confirmar("El fichero de respuesta existe. ¿Deseas reemplazarlo?")) return;
        var nombre = NombreLoteRespuestaTextBox.Text.Trim();
        await OperarAsync(async () =>
        {
            _respuestaValida = false;
            RutaRespuestaTextBox.Text = ruta;
            var original = await Task.Run(() => LeerEnvio(originalRuta));
            var temporal = Path.Combine(Path.GetDirectoryName(ruta)!, $".{Guid.NewGuid():N}.xml");
            try
            {
                var args = string.IsNullOrEmpty(nombre) ? new[] { "exportar", originalRuta, temporal } : new[] { "exportar", originalRuta, temporal, "--nombre-lote", nombre };
                ExigirExito(await OdooPythonService.EjecutarAsync(args));
                var respuesta = await Task.Run(() => LeerRespuesta(temporal));
                IntercambioOdooService.ValidarRespuesta(original, respuesta);
                File.Move(temporal, ruta, true);
                _destinoRespuesta = ruta;
                NombreLoteRespuestaTextBox.Text = respuesta.Cabecera.NombreLote ?? "";
                IdLoteRelacionadoTextBox.Text = original.Cabecera.IdLote;
                _respuestaValida = true;
                Resultado($"XML recibido. Clientes: {respuesta.Clientes.Count} de {original.Clientes.Count}. No encontrados en Odoo: {original.Clientes.Count - respuesta.Clientes.Count}.");
            }
            finally { if (File.Exists(temporal)) File.Delete(temporal); }
        });
    }

    private async void ImportarGenteFit_Click(object sender, RoutedEventArgs e)
    {
        var originalRuta = RutaOriginalTextBox.Text;
        var respuestaRuta = RutaRespuestaTextBox.Text;
        await OperarAsync(async () =>
        {
            var original = await Task.Run(() => LeerEnvio(originalRuta));
            var respuesta = await Task.Run(() => LeerRespuesta(respuestaRuta));
            IntercambioOdooService.ValidarRespuesta(original, respuesta);
            if (respuesta.Clientes.Count == 0) { Resultado("La respuesta no contiene clientes. No se ha modificado GenteFit."); return; }
            if (!Confirmar($"¿Actualizar los datos de contacto y el estado activo de {respuesta.Clientes.Count} clientes en GenteFit?")) { Resultado("Importación cancelada."); return; }
            var cantidad = await _servicio.AplicarRespuestaAsync(original, respuesta);
            Resultado($"Importación completada. Clientes procesados: {cantidad}. No recibidos: {original.Clientes.Count - cantidad}.");
        });
    }

    private void Cerrar_Click(object sender, RoutedEventArgs e)
    {
        if (!_ocupado) SolicitarInicio?.Invoke(this, EventArgs.Empty);
    }
}
