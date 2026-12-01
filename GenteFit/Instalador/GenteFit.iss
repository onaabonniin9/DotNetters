[Setup]
AppName=GenteFit
AppVersion=1.0
DefaultDirName={autopf}\GenteFit
DefaultGroupName=GenteFit
OutputDir=Salida
OutputBaseFilename=GenteFit_Setup
ChangesEnvironment=yes

[Files]
Source: "Aplicacion\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "BaseDatos\GenteFit_Inicial.bak"; Flags: dontcopy
Source: "BaseDatos\RestaurarBase.sql"; Flags: dontcopy
Source: "BaseDatos\RestaurarBase.ps1"; Flags: dontcopy
Source: "..\IntegracionOdooPython\gentefit_odoo\*.py"; DestDir: "{app}\IntegracionOdooPython\gentefit_odoo"; Flags: ignoreversion
Source: "..\IntegracionOdooPython\requirements.txt"; DestDir: "{app}\IntegracionOdooPython"; Flags: ignoreversion
Source: "Dependencias\python-3.13.17-amd64.exe"; Flags: dontcopy
Source: "Dependencias\wheels\*.whl"; DestDir: "{tmp}\GenteFitWheels"; Flags: deleteafterinstall
Source: "Configuracion\ConfigurarOdoo.ps1"; DestDir: "{app}\Configuracion"; Flags: ignoreversion
Source: "Odoo\InstalarOdoo.ps1"; DestDir: "{app}\Odoo"; Flags: ignoreversion
Source: "Odoo\docker-compose.yml"; DestDir: "{app}\Odoo"; Flags: ignoreversion

[Icons]
Name: "{group}\GenteFit"; Filename: "{app}\GenteFit.WPF.exe"
Name: "{group}\Configurar Odoo local"; Filename: "{win}\System32\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "{code:ParametrosOdooLocal}"; WorkingDir: "{app}\Odoo"; Check: InstalacionOdooLocal

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy RemoteSigned -File ""{app}\Odoo\InstalarOdoo.ps1"" -ServidorExistente"; Description: "Configurar la API key de Odoo"; Flags: postinstall skipifsilent runasoriginaluser waituntilterminated; Check: not InstalacionOdooLocal

[Registry]
Root: HKLM32; Subkey: "Software\GenteFit"; ValueType: string; ValueName: "Servidor"; ValueData: "{code:ObtenerServidor}"
Root: HKLM32; Subkey: "Software\GenteFit"; ValueType: string; ValueName: "BaseDatos"; ValueData: "{code:ObtenerBaseDatos}"
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; ValueType: string; ValueName: "GENTEFIT_ODOO_URL"; ValueData: "{code:ObtenerOdooUrl}"; Check: not InstalacionOdooLocal
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; ValueType: string; ValueName: "GENTEFIT_ODOO_DATABASE"; ValueData: "{code:ObtenerOdooDatabase}"; Check: not InstalacionOdooLocal
Root: HKLM; Subkey: "SYSTEM\CurrentControlSet\Control\Session Manager\Environment"; ValueType: string; ValueName: "GENTEFIT_ODOO_TIMEOUT_SECONDS"; ValueData: "{code:ObtenerOdooTimeout}"; Check: not InstalacionOdooLocal

[Code]
var
  PaginaBaseDatos: TInputOptionWizardPage;
  PaginaConexion: TInputQueryWizardPage;
  PaginaOdoo: TInputQueryWizardPage;
  PaginaTipoOdoo: TInputOptionWizardPage;
  ReinicioOdoo: Boolean;

function ObtenerServidor(Param: String): String;
begin
  Result := Trim(PaginaConexion.Values[0]);
end;

function ObtenerBaseDatos(Param: String): String;
begin
  Result := Trim(PaginaConexion.Values[1]);
end;

function ObtenerOdooUrl(Param: String): String;
begin
  if PaginaTipoOdoo.SelectedValueIndex = 1 then
    Result := 'http://localhost:8069'
  else
    Result := Trim(PaginaOdoo.Values[0]);
end;

function ObtenerOdooDatabase(Param: String): String;
begin
  if PaginaTipoOdoo.SelectedValueIndex = 1 then
    Result := 'gentefit'
  else
    Result := Trim(PaginaOdoo.Values[1]);
end;

function ObtenerOdooTimeout(Param: String): String;
begin
  if PaginaTipoOdoo.SelectedValueIndex = 1 then
    Result := '30'
  else
    Result := Trim(PaginaOdoo.Values[2]);
end;

procedure InitializeWizard;
begin
  PaginaBaseDatos := CreateInputOptionPage(
    wpSelectDir,
    'Configuración de la base de datos',
    '¿Cómo quieres configurar GenteFit?',
    'Selecciona una opción para continuar.',
    True, False);

  PaginaBaseDatos.Add('Crear una base de datos nueva');
  PaginaBaseDatos.Add('Conectarse a una base de datos existente');
  PaginaBaseDatos.SelectedValueIndex := 0;

  PaginaConexion := CreateInputQueryPage(
    PaginaBaseDatos.ID,
    'Conexión con SQL Server',
    'Indica dónde se guardan los datos de GenteFit.',
    'La conexión utilizará la cuenta de Windows.');

  PaginaConexion.Add('Instancia de SQL Server:', False);
  PaginaConexion.Add('Nombre de la base de datos:', False);

  PaginaConexion.Values[0] := 'localhost\SQLEXPRESS';
  PaginaConexion.Values[1] := 'GenteFitDB';

  PaginaTipoOdoo := CreateInputOptionPage(
    PaginaConexion.ID,
    'Tipo de instalación de Odoo',
    'Selecciona cómo deseas configurar Odoo.',
    'Selecciona una de las siguientes opciones:',
    True, False);

  PaginaTipoOdoo.Add(
    'Utilizar un servidor Odoo existente');

  PaginaTipoOdoo.Add(
    'Instalar y configurar Odoo automáticamente');

  PaginaTipoOdoo.SelectedValueIndex := 0;

  PaginaOdoo := CreateInputQueryPage(
    PaginaTipoOdoo.ID,
    'Configuración de Odoo',
    'Indica los parámetros de conexión con Odoo.',
    'Introduce los datos del servidor Odoo.');

  PaginaOdoo.Add('Dirección del servidor:', False);
  PaginaOdoo.Add('Base de datos de Odoo (opcional):', False);
  PaginaOdoo.Add('Tiempo máximo de espera (segundos):', False);

  PaginaOdoo.Values[0] := 'http://localhost:8069';
  PaginaOdoo.Values[1] := '';
  PaginaOdoo.Values[2] := '30';
end;

function InstalacionOdooLocal: Boolean;
begin
  Result := PaginaTipoOdoo.SelectedValueIndex = 1;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;

  if PageID = PaginaOdoo.ID then
    Result := InstalacionOdooLocal;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = PaginaConexion.ID then
  begin
    if PaginaBaseDatos.SelectedValueIndex = 0 then
      PaginaConexion.SubCaptionLabel.Caption :=
        'Escribe la instancia y el nombre que tendrá la nueva base de datos.'
    else
      PaginaConexion.SubCaptionLabel.Caption :=
        'Escribe la instancia y el nombre de la base de GenteFit que ya existe.';
  end;
end;

function ComprobarBaseExistente(Servidor, BaseDatos: String): Boolean;
var
  Conexion, Consulta: Variant;
begin
  Result := False;

  try
    Conexion := CreateOleObject('ADODB.Connection');
    Conexion.Provider := 'SQLOLEDB';
    Conexion.Properties['Data Source'].Value := Servidor;
    Conexion.Properties['Initial Catalog'].Value := BaseDatos;
    Conexion.Properties['Integrated Security'].Value := 'SSPI';
    Conexion.ConnectionTimeout := 5;
    Conexion.CommandTimeout := 5;
    Conexion.Open;

    try
      Consulta := CreateOleObject('ADODB.Recordset');

      { Comprueba que las tablas y columnas del inicio de sesión son accesibles. }
      Consulta.Open(
        'SELECT TOP (0) u.Username, u.Active ' +
        'FROM dbo.usuarios AS u ' +
        'INNER JOIN dbo.administradores AS a ON a.Id = u.Id',
        Conexion, 0, 1, 1);

      Consulta.Close;
      Result := True;
    finally
      Conexion.Close;
    end;
  except
        MsgBox(
      'No se ha podido validar la base de datos seleccionada.' + #13#10 +
      'Comprueba la instancia, el nombre de la base y los permisos de Windows.' + #13#10#13#10 +
      'Detalle: ' + GetExceptionMessage,
      mbError, MB_OK);
  end;
end;

function ComprobarNombreDisponible(Servidor, BaseDatos: String): Boolean;
var
  Conexion, Consulta: Variant;
  NombreSQL: String;
begin
  Result := False;

  try
    Conexion := CreateOleObject('ADODB.Connection');
    Conexion.Provider := 'SQLOLEDB';
    Conexion.Properties['Data Source'].Value := Servidor;
    Conexion.Properties['Initial Catalog'].Value := 'master';
    Conexion.Properties['Integrated Security'].Value := 'SSPI';
    Conexion.ConnectionTimeout := 5;
    Conexion.CommandTimeout := 5;
    Conexion.Open;

    try
      NombreSQL := BaseDatos;
      StringChangeEx(NombreSQL, '''', '''''', True);

            Consulta := CreateOleObject('ADODB.Recordset');
      Consulta.Open(
        'SELECT CASE WHEN DB_ID(N''' + NombreSQL + ''') IS NULL ' +
        'THEN 1 ELSE 0 END AS Disponible',
        Conexion, 0, 1, 1);

      Result := (Consulta.Fields.Item[0].Value = 1);
      Consulta.Close;

      if Result then
        MsgBox(
          'El nombre "' + BaseDatos + '" está libre. Pulsa Aceptar para continuar.',
          mbInformation, MB_OK)
      else
        MsgBox(
          'Ya existe una base de datos con el nombre "' + BaseDatos + '".',
          mbInformation, MB_OK);
    finally
      Conexion.Close;
    end;
  except
    MsgBox(
      'No se ha podido comprobar el nombre en SQL Server.' + #13#10 +
      'Detalle: ' + GetExceptionMessage,
      mbError, MB_OK);
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Servidor, BaseDatos: String;
  UrlOdoo: String;
  Timeout: Integer;
begin
  Result := True;

  if CurPageID = PaginaOdoo.ID then
  begin
    UrlOdoo := Trim(PaginaOdoo.Values[0]);
    Timeout := StrToIntDef(
      Trim(PaginaOdoo.Values[2]), 0);

    if (Pos('http://', Lowercase(UrlOdoo)) <> 1)
      and (Pos('https://', Lowercase(UrlOdoo)) <> 1) then
    begin
      MsgBox('Introduce una URL válida de Odoo.',
        mbError, MB_OK);
      Result := False;
      Exit;
    end;

    if (Timeout < 1) or (Timeout > 300) then
    begin
      MsgBox('El tiempo de espera debe estar entre 1 y 300 segundos.',
        mbError, MB_OK);
      Result := False;
      Exit;
    end;

    PaginaOdoo.Values[0] := UrlOdoo;
    PaginaOdoo.Values[2] := IntToStr(Timeout);
    Exit;
  end;

  if CurPageID <> PaginaConexion.ID then
    Exit;

  Servidor := Trim(PaginaConexion.Values[0]);
  BaseDatos := Trim(PaginaConexion.Values[1]);

  PaginaConexion.Values[0] := Servidor;
  PaginaConexion.Values[1] := BaseDatos;

  if (Servidor = '') or (BaseDatos = '') then
  begin
    MsgBox('Introduce la instancia de SQL Server y el nombre de la base de datos.',
      mbInformation, MB_OK);
    Result := False;
    Exit;
  end;

    if PaginaBaseDatos.SelectedValueIndex = 1 then
    Result := ComprobarBaseExistente(Servidor, BaseDatos)
  else
    Result := ComprobarNombreDisponible(Servidor, BaseDatos);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Datos: TArrayOfString;
  Codigo: Integer;
  Carpeta, PowerShell, Argumentos, ArchivoError: String;
  Detalle: TArrayOfString;
begin
  Result := '';

  { La segunda opción utiliza una base que ya existe. }
  if PaginaBaseDatos.SelectedValueIndex = 1 then
    Exit;

  try
    Carpeta := ExpandConstant('{tmp}');
    ExtractTemporaryFile('GenteFit_Inicial.bak');
    ExtractTemporaryFile('RestaurarBase.sql');
    ExtractTemporaryFile('RestaurarBase.ps1');

    SetArrayLength(Datos, 2);
    Datos[0] := PaginaConexion.Values[0];
    Datos[1] := PaginaConexion.Values[1];

    if not SaveStringsToUTF8File(Carpeta + '\conexion.txt', Datos, False) then
    begin
      Result := 'No se han podido preparar los datos de conexión.';
      Exit;
    end;

    ArchivoError := Carpeta + '\error-restauracion.txt';
    DeleteFile(ArchivoError);

    PowerShell := ExpandConstant(
      '{sys}\WindowsPowerShell\v1.0\powershell.exe');
    Argumentos := '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' +
      Carpeta + '\RestaurarBase.ps1"';

    if not Exec(PowerShell, Argumentos, Carpeta, SW_HIDE,
      ewWaitUntilTerminated, Codigo) then
    begin
      Result := 'No se ha podido iniciar Windows PowerShell.';
      Exit;
    end;

    if Codigo <> 0 then
    begin
      Result := 'No se ha podido crear la base de datos.';
      if LoadStringsFromFile(ArchivoError, Detalle) then
        if GetArrayLength(Detalle) > 0 then
          Result := Result + ' ' + Detalle[0];
    end;
  except
    Result := 'Error al preparar la restauración. ' + GetExceptionMessage;
  end;
end;

function BuscarPython(): String;
var
  Ruta: String;
begin
  Result := '';

  if RegQueryStringValue(
    HKLM64,
    'SOFTWARE\Python\PythonCore\3.13\InstallPath',
    '',
    Ruta) then
  begin
    if FileExists(AddBackslash(Ruta) + 'python.exe') then
      Result := AddBackslash(Ruta) + 'python.exe';
  end;
end;

procedure EjecutarComando(Ejecutable, Argumentos, Carpeta: String);
var
  Codigo: Integer;
begin
  if not Exec(Ejecutable, Argumentos, Carpeta,
    SW_HIDE, ewWaitUntilTerminated, Codigo) then
  begin
    RaiseException('No se pudo ejecutar: ' + Ejecutable);
  end;

  if Codigo <> 0 then
  begin
    RaiseException('Error al ejecutar: ' + Ejecutable +
      '. Código: ' + IntToStr(Codigo));
  end;
end;

procedure InstalarPython;
var
  PythonExe, Instalador, Modulo, VenvPython, Wheels: String;
begin
  Modulo := ExpandConstant('{app}\IntegracionOdooPython');
  Wheels := ExpandConstant('{tmp}\GenteFitWheels');

  WizardForm.StatusLabel.Caption :=
    'Comprobando la instalación de Python...';

  PythonExe := BuscarPython();

  if PythonExe = '' then
  begin
    WizardForm.StatusLabel.Caption :=
      'Instalando Python...';

    ExtractTemporaryFile('python-3.13.17-amd64.exe');

    Instalador := ExpandConstant(
      '{tmp}\python-3.13.17-amd64.exe');

    EjecutarComando(
      Instalador,
      '/quiet /norestart InstallAllUsers=1 ' +
      'PrependPath=0 Include_pip=1 ' +
      'Include_test=0 Include_launcher=0 ' +
      'Shortcuts=0',
      ExpandConstant('{tmp}'));

    PythonExe := BuscarPython();

    if PythonExe = '' then
      RaiseException('No se encuentra Python tras instalarlo.');
  end;

  WizardForm.StatusLabel.Caption :=
    'Creando el entorno virtual de Python...';

  EjecutarComando(
    PythonExe,
    '-m venv "' + Modulo + '\.venv"',
    Modulo);

  VenvPython := Modulo + '\.venv\Scripts\python.exe';

  WizardForm.StatusLabel.Caption :=
    'Instalando las dependencias de Python...';

  EjecutarComando(
    VenvPython,
    '-m pip install --no-index --find-links="' +
    Wheels + '" -r "' +
    Modulo + '\requirements.txt"',
    Modulo);

  EjecutarComando(
    VenvPython,
    '-c "import requests"',
    Modulo);

  WizardForm.StatusLabel.Caption :=
    'Dependencias de Python instaladas correctamente.';
end;

function ParametrosOdooLocal(Param: String): String;
begin
  Result := '-NoProfile -ExecutionPolicy RemoteSigned -File "' +
    ExpandConstant('{app}\Odoo\InstalarOdoo.ps1') + '" -DesdeSetup';
  { Opción de pruebas: reutiliza el proyecto aislado del puerto 8070. }
  if ExpandConstant('{param:ODOOPRUEBA|0}') = '1' then
    Result := Result + ' -ModoPrueba';
end;

procedure ConfigurarOdooLocal;
var
  Codigo: Integer;
  PowerShell: String;
begin
  WizardForm.StatusLabel.Caption := 'Preparando Odoo local...';
  PowerShell := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  if not ExecAsOriginalUser(PowerShell, ParametrosOdooLocal(''),
    ExpandConstant('{app}\Odoo'), SW_SHOWNORMAL, ewWaitUntilTerminated, Codigo) then
  begin
    MsgBox('GenteFit está instalado, pero no se pudo iniciar la configuración de Odoo. ' +
      'Usa el acceso Configurar Odoo local del menú Inicio.', mbError, MB_OK);
    Exit;
  end;

  if (Codigo = 3010) or (Codigo = 1641) then
  begin
    ReinicioOdoo := True;
    MsgBox('GenteFit está instalado. Para terminar la configuración de Odoo, reinicia Windows. ' +
      'Si no continúa automáticamente, usa Configurar Odoo local del menú Inicio.', mbInformation, MB_OK);
  end
  else if Codigo <> 0 then
    MsgBox('GenteFit está instalado, pero Odoo no se ha configurado correctamente. ' +
      'Código: ' + IntToStr(Codigo) + '. Revisa el error y usa Configurar Odoo local del menú Inicio.', mbError, MB_OK)
  else
    MsgBox('Odoo se ha configurado correctamente para tu usuario de Windows.', mbInformation, MB_OK);
end;

function NeedRestart: Boolean;
begin
  Result := ReinicioOdoo;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    InstalarPython;
    if InstalacionOdooLocal then
      ConfigurarOdooLocal;
  end;
end;