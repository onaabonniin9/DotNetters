param(
    [switch]$SoloComprobar,
    [switch]$ModoPrueba,
    [switch]$DesdeSetup,
    [switch]$Reanudacion,
    [switch]$ServidorExistente
)

# Inno Setup puede ejecutar PowerShell de 32 bits. Docker y WSL necesitan el nativo.
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $argumentosNativos = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $PSCommandPath)
    foreach ($nombre in @('SoloComprobar','ModoPrueba','DesdeSetup','Reanudacion','ServidorExistente')) {
        if ($PSBoundParameters.ContainsKey($nombre) -and $PSBoundParameters[$nombre]) {
            $argumentosNativos += "-$nombre"
        }
    }
    & "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe" @argumentosNativos
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'

function ComprobarEspacio {
    $disco = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))
    if ($disco.Free -lt 10GB) {
        throw "Se necesitan al menos 10 GB libres en el disco del sistema."
    }
    if ($disco.Free -lt 15GB) {
        Write-Host "Advertencia: se recomienda disponer de 15 GB libres." -ForegroundColor Yellow
    }
}

function SolicitarReinicio {
    if ($DesdeSetup -and -not $Reanudacion) {
        $rutaRunOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
        $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $comando = '"{0}" -NoProfile -ExecutionPolicy RemoteSigned -File "{1}" -DesdeSetup -Reanudacion' -f $ps, $PSCommandPath
        if ($ModoPrueba) { $comando += ' -ModoPrueba' }
        if ($comando.Length -le 260) {
            try {
                if (-not (Test-Path $rutaRunOnce)) { New-Item -Path $rutaRunOnce | Out-Null }
                New-ItemProperty -Path $rutaRunOnce -Name 'GenteFitOdoo' -Value $comando -PropertyType String -Force | Out-Null
                Write-Host "La configuracion se reanudara al iniciar sesion de nuevo." -ForegroundColor Yellow
            }
            catch {
                Write-Host "No se pudo programar la reanudacion automatica." -ForegroundColor Yellow
            }
        }
    }
    Write-Host "Reinicia Windows. Si no se reanuda, usa el acceso Configurar Odoo local del menu Inicio (o vuelve a ejecutar este script)." -ForegroundColor Yellow
    if (-not $DesdeSetup -or $Reanudacion) { Read-Host "Pulsa Enter para finalizar" | Out-Null }
    exit 3010
}

function GuardarConfiguracionLocal {
    param([string]$ApiKey, [int]$Puerto)
    if ($ModoPrueba -and -not $DesdeSetup) { return }
    [Environment]::SetEnvironmentVariable('GENTEFIT_ODOO_URL', "http://localhost:$Puerto", 'User')
    [Environment]::SetEnvironmentVariable('GENTEFIT_ODOO_DATABASE', 'gentefit', 'User')
    [Environment]::SetEnvironmentVariable('GENTEFIT_ODOO_TIMEOUT_SECONDS', '30', 'User')
    [Environment]::SetEnvironmentVariable('GENTEFIT_ODOO_API_KEY', $ApiKey, 'User')
}

function ConfigurarServidorExistente {
    # Leer expresamente la configuracion que acaba de guardar Setup en HKLM.
    foreach ($nombre in @('GENTEFIT_ODOO_URL','GENTEFIT_ODOO_DATABASE','GENTEFIT_ODOO_TIMEOUT_SECONDS')) {
        $valor = [Environment]::GetEnvironmentVariable($nombre, 'Machine')
        [Environment]::SetEnvironmentVariable($nombre, $valor, 'User')
    }
    Write-Host "Introduce la clave correspondiente al servidor seleccionado."
    $manual = Join-Path (Split-Path $PSScriptRoot -Parent) 'Configuracion\ConfigurarOdoo.ps1'
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy RemoteSigned -File $manual
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo completar la configuracion manual de Odoo.' }
}

function BuscarDocker {
    $rutas = @(
        "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe",
        "$env:LOCALAPPDATA\Programs\DockerDesktop\Docker Desktop.exe"
    )

    foreach ($ruta in $rutas) {
        if (Test-Path $ruta) {
            return $ruta
        }
    }

    return $null
}

function InstalarDocker {
    Write-Host "Comprobando Docker Desktop..."

    $docker = BuscarDocker

    if ($docker) {
        Write-Host "Docker Desktop ya esta instalado." -ForegroundColor Green
        return
    }

    if ($SoloComprobar) {
        Write-Host "Docker Desktop no esta instalado." -ForegroundColor Yellow
        return
    }

    ComprobarEspacio

    $url = "https://desktop.docker.com/win/main/amd64/Docker%20Desktop%20Installer.exe"

    $carpetaTemporal = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $carpetaTemporal | Out-Null

    $instalador = Join-Path $carpetaTemporal "DockerDesktopInstaller.exe"

    try {
        Write-Host "Descargando Docker Desktop..."

        Invoke-WebRequest -Uri $url -OutFile $instalador -UseBasicParsing

        $firma = Get-AuthenticodeSignature $instalador

        if ($firma.Status -ne 'Valid' -or
            $firma.SignerCertificate.Subject -notmatch '\bDocker\b') {
            throw "No se ha podido verificar la firma del instalador."
        }

        Write-Host "Instalando Docker Desktop..."

        $proceso = Start-Process `
            -FilePath $instalador `
            -ArgumentList 'install', '--user', '--quiet', '--backend=wsl-2' `
            -Wait `
            -PassThru

        if ($proceso.ExitCode -in @(3010, 1641)) {
            SolicitarReinicio
        }

        if ($proceso.ExitCode -ne 0) {
            throw "Error instalando Docker. Codigo: $($proceso.ExitCode)"
        }

        if (-not (BuscarDocker)) {
            throw "No se encuentra Docker tras la instalacion."
        }

        Write-Host "Docker instalado correctamente." -ForegroundColor Green
    }
    finally {
        Remove-Item $carpetaTemporal -Recurse -Force -ErrorAction SilentlyContinue
    }
}
function ComprobarMotorDocker {
    param([string]$DockerCli)

    $ErrorActionPreference = 'Continue'

    $resultado = & $DockerCli --context desktop-linux info `
        --format '{{.OSType}}' 2>$null

    return ($LASTEXITCODE -eq 0 -and $resultado -eq 'linux')
}

function IniciarDocker {
    Write-Host "Comprobando el motor de Docker..."

    $docker = BuscarDocker

    if (-not $docker) {
        throw "Docker Desktop no esta instalado."
    }

    $dockerCli = Join-Path (Split-Path $docker) "resources\bin\docker.exe"

    if (-not (Test-Path $dockerCli)) {
        throw "No se encuentra el ejecutable de Docker."
    }

    if (ComprobarMotorDocker $dockerCli) {
        Write-Host "Docker ya esta funcionando." -ForegroundColor Green
        return
    }

    Write-Host "Iniciando Docker Desktop... Si aparecen las condiciones de uso, debes aceptarlas en Docker para continuar."

    Start-Process -FilePath $docker

    for ($i = 1; $i -le 36; $i++) {
        if (ComprobarMotorDocker $dockerCli) {
            Write-Host "Docker iniciado correctamente." -ForegroundColor Green
            return
        }

        Write-Host "Esperando al motor de Docker ($i/36)..."
        Start-Sleep -Seconds 5
    }

    throw "Docker no ha arrancado correctamente. Comprueba WSL 2 y los avisos de Docker Desktop."
}
function DesplegarOdoo {
    Write-Host "Preparando Odoo y PostgreSQL..."

    $docker = BuscarDocker
    $dockerCli = Join-Path (Split-Path $docker) "resources\bin\docker.exe"

    $compose = Join-Path $PSScriptRoot "docker-compose.yml"

    if (-not (Test-Path $compose)) {
        throw "No se encuentra docker-compose.yml."
    }

    $proyecto = "gentefit-odoo"
    $puerto = 8069

    if ($ModoPrueba) {
        $proyecto = "gentefit-odoo-prueba"
        $puerto = 8070
    }

    $env:GENTEFIT_ODOO_PORT = "$puerto"

    # No modificar ni parar servicios de otros proyectos que ocupen el puerto.
    $escuchando = @([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq $puerto })
    $ErrorActionPreference = 'Continue'
    $publicado = & $dockerCli --context desktop-linux compose -p $proyecto -f $compose port odoo 8069 2>$null
    $codigoPuerto = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $puertoPropio = $codigoPuerto -eq 0 -and (($publicado -join "`n") -match (':' + $puerto + '(\s|$)'))
    if ($escuchando.Count -gt 0 -and -not $puertoPropio) {
        throw "El puerto $puerto esta ocupado por otro servicio. No se modificara. Usa un servidor existente o libera el puerto y reanuda la configuracion."
    }

    # Comprobar espacio tambien cuando Docker existe pero faltan las imagenes.
    $faltanImagenes = $false
    foreach ($imagen in @('odoo:19.0','postgres:16')) {
        $ErrorActionPreference = 'Continue'
        & $dockerCli --context desktop-linux image inspect $imagen 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { $faltanImagenes = $true }
        $ErrorActionPreference = 'Stop'
    }
    if ($faltanImagenes) { ComprobarEspacio }

    Write-Host "Desplegando los contenedores..."

    & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose up -d

    if ($LASTEXITCODE -ne 0) {
        throw "Error al desplegar Odoo y PostgreSQL."
    }

    $publicado = & $dockerCli --context desktop-linux compose -p $proyecto -f $compose port odoo 8069
    if ($LASTEXITCODE -ne 0 -or (($publicado -join "`n") -notmatch ('127\.0\.0\.1:' + $puerto + '(\s|$)'))) {
        throw "El contenedor no esta publicado en el puerto local previsto. Revisa docker-compose.yml."
    }

    Write-Host "Comprobando la disponibilidad de Odoo..."

    $url = "http://127.0.0.1:$puerto"

    for ($i = 1; $i -le 36; $i++) {
        try {
            $respuesta = Invoke-WebRequest `
                -Uri $url `
                -UseBasicParsing `
                -TimeoutSec 5

            if ($respuesta.StatusCode -eq 200) {
                Write-Host "Odoo disponible correctamente." -ForegroundColor Green
                Write-Host "URL: $url"
                return
            }
        }
        catch {
            Write-Host "Esperando a Odoo ($i/36)..."
        }

        Start-Sleep -Seconds 5
    }

    throw "Odoo no responde correctamente."
}
function CrearBaseDatosOdoo {
    Write-Host "Comprobando la base de datos de Odoo..."

    $docker = BuscarDocker
    $dockerCli = Join-Path (Split-Path $docker) "resources\bin\docker.exe"
    $compose = Join-Path $PSScriptRoot "docker-compose.yml"

    $proyecto = "gentefit-odoo"

    if ($ModoPrueba) {
        $proyecto = "gentefit-odoo-prueba"
    }

    $existe = & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose exec -T db `
        psql -U odoo -d postgres -tAc `
        "SELECT 1 FROM pg_database WHERE datname = 'gentefit'"

    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo consultar PostgreSQL."
    }

    if ("$existe".Trim() -eq "1") {
        Write-Host "La base de datos gentefit ya existe." -ForegroundColor Green
        return
    }

    Write-Host "Creando la base de datos gentefit..."

    $password = [guid]::NewGuid().ToString("N")

    & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose exec -T odoo `
        odoo db --db_host db --db_user odoo --db_password odoo `
        init gentefit --language es_ES --country ES `
        --username admin --password $password

    if ($LASTEXITCODE -ne 0) {
        throw "Error al crear la base de datos de Odoo."
    }

    Write-Host "Base de datos creada correctamente." -ForegroundColor Green
    Write-Host ""
    Write-Host "Usuario de Odoo: admin"
    Write-Host "Contrasena de Odoo: $password"
    Write-Host "Guarda la contrasena en un lugar privado. No la incluyas en capturas ni en el repositorio."
    if ($DesdeSetup) { Read-Host "Pulsa Enter cuando hayas guardado la contrasena" | Out-Null }
}
function ActivarContactosOdoo {
    Write-Host "Comprobando el modulo Contactos..."

    $docker = BuscarDocker
    $dockerCli = Join-Path (Split-Path $docker) "resources\bin\docker.exe"
    $compose = Join-Path $PSScriptRoot "docker-compose.yml"

    $proyecto = "gentefit-odoo"

    if ($ModoPrueba) {
        $proyecto = "gentefit-odoo-prueba"
    }

    $estado = & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose exec -T db `
        psql -U odoo -d gentefit -tAc `
        "SELECT state FROM ir_module_module WHERE name = 'contacts'"

    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo comprobar el modulo Contactos."
    }

    if ("$estado".Trim() -eq "installed") {
        Write-Host "Contactos ya esta instalado." -ForegroundColor Green
        return
    }

    Write-Host "Instalando el modulo Contactos..."

    & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose exec -T odoo `
        odoo -d gentefit -i contacts `
        --db_host db --db_user odoo --db_password odoo `
        --without-demo --stop-after-init --no-http

    if ($LASTEXITCODE -ne 0) {
        throw "Error al instalar el modulo Contactos."
    }

    $estado = & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose exec -T db `
        psql -U odoo -d gentefit -tAc `
        "SELECT state FROM ir_module_module WHERE name = 'contacts'"

    if ($LASTEXITCODE -ne 0 -or "$estado".Trim() -ne "installed") {
        throw "No se pudo confirmar la instalacion de Contactos."
    }

    Write-Host "Reiniciando Odoo..."

    & $dockerCli --context desktop-linux compose `
        -p $proyecto -f $compose restart odoo

    if ($LASTEXITCODE -ne 0) {
        throw "Error al reiniciar Odoo."
    }

    DesplegarOdoo

    Write-Host "Contactos instalado correctamente." -ForegroundColor Green
}
function ConfigurarApiOdoo {
    Write-Host "Configurando la autenticacion de Odoo..."

    $docker = BuscarDocker
    $dockerCli = Join-Path (Split-Path $docker) "resources\bin\docker.exe"
    $compose = Join-Path $PSScriptRoot "docker-compose.yml"

    $proyecto = "gentefit-odoo"
    $puerto = 8069
    $variable = "GENTEFIT_ODOO_LOCAL_API_KEY"

    if ($ModoPrueba) {
        $proyecto = "gentefit-odoo-prueba"
        $puerto = 8070
        $variable = "GENTEFIT_ODOO_TEST_API_KEY"
    }

    $url = "http://127.0.0.1:$puerto/json/2/res.partner/search_count"

    $apiKey = [Environment]::GetEnvironmentVariable(
        $variable, "User"
    )

    if ($apiKey) {
        try {
            Invoke-RestMethod -Uri $url `
                -Method Post `
                -Headers @{
                    Authorization = "Bearer $apiKey"
                    "X-Odoo-Database" = "gentefit"
                } `
                -ContentType "application/json" `
                -Body '{"domain":[]}' `
                -TimeoutSec 30 `
                -MaximumRedirection 0 | Out-Null

            GuardarConfiguracionLocal -ApiKey $apiKey -Puerto $puerto
            Write-Host "La API key existente funciona correctamente." -ForegroundColor Green
            return
        }
        catch {
            Write-Host "Generando una nueva API key..."
        }
    }

    $codigoPython = @'
from datetime import datetime, timedelta
from secrets import token_urlsafe
from odoo import Command

usuario = env['res.users'].sudo().search(
    [('login', '=', 'gentefit_api')], limit=1
)

if not usuario:
    usuario = env['res.users'].sudo().create({
        'name': 'Integracion GenteFit',
        'login': 'gentefit_api',
        'password': token_urlsafe(32),
        'group_ids': [Command.set([
            env.ref('base.group_user').id,
            env.ref('base.group_partner_manager').id
        ])]
    })

clave = env['res.users.apikeys'].with_user(usuario).sudo()._generate(
    None,
    'GenteFit Setup',
    datetime.utcnow() + timedelta(days=90)
)

env.cr.commit()

print('GENTEFIT_KEY=' + clave)
'@

    $resultado = $codigoPython | & $dockerCli `
        --context desktop-linux compose `
        -p $proyecto -f $compose exec -T odoo `
        odoo shell -d gentefit `
        --db_host db --db_user odoo --db_password odoo `
        --no-http

    if ($LASTEXITCODE -ne 0) {
        throw "Error al generar la API key."
    }

    $linea = $resultado | Where-Object {
        $_ -match '^GENTEFIT_KEY=[a-f0-9]{40}$'
    } | Select-Object -Last 1

    if (-not $linea) {
        throw "No se pudo recuperar la API key."
    }

    $apiKey = $linea.Substring("GENTEFIT_KEY=".Length)

    Invoke-RestMethod -Uri $url `
        -Method Post `
        -Headers @{
            Authorization = "Bearer $apiKey"
            "X-Odoo-Database" = "gentefit"
        } `
        -ContentType "application/json" `
        -Body '{"domain":[]}' `
        -TimeoutSec 30 `
        -MaximumRedirection 0 | Out-Null

    [Environment]::SetEnvironmentVariable(
        $variable, $apiKey, "User"
    )

    GuardarConfiguracionLocal -ApiKey $apiKey -Puerto $puerto
    Write-Host "API key generada correctamente." -ForegroundColor Green
    Write-Host "Conexion autenticada con Odoo correcta." -ForegroundColor Green
}
function PrepararWSL {
    Write-Host "Comprobando WSL 2..."

    $versionMinima = [version]"2.1.5"
    $wsl = "$env:SystemRoot\System32\wsl.exe"
    $version = $null

    if (Test-Path $wsl) {
        $ErrorActionPreference = 'Continue'
        $salida = & $wsl --version 2>$null
        $codigo = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'

        if ($codigo -eq 0) {
            $texto = ($salida -join "`n") -replace "`0", ""

            if ($texto -match '\d+\.\d+\.\d+(?:\.\d+)?') {
                $version = [version]$Matches[0]
            }
        }
    }

    $vmp = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='VirtualMachinePlatform'" -ErrorAction SilentlyContinue
    $plataformaDesactivada = $null -ne $vmp -and $vmp.InstallState -ne 1

    if ($version -and $version -ge $versionMinima -and -not $plataformaDesactivada) {
        Write-Host "WSL $version instalado correctamente." -ForegroundColor Green
        return
    }

    ComprobarEspacio
    if (-not (Test-Path $wsl)) { throw 'No se encuentra wsl.exe. Comprueba la version de Windows y Windows Update.' }

    if ($version -and -not $plataformaDesactivada) {
        Write-Host "Actualizando WSL..."
        $argumentos = '--update'
    }
    else {
        Write-Host "Instalando WSL 2..."
        $argumentos = '--install --no-distribution'
    }

    $proceso = Start-Process `
        -FilePath $wsl `
        -ArgumentList $argumentos `
        -Verb RunAs `
        -Wait `
        -PassThru

    if ($proceso.ExitCode -notin @(0, 3010, 1641)) {
        throw "Error preparando WSL. Codigo: $($proceso.ExitCode)"
    }

    SolicitarReinicio
}
try {
    Write-Host "======================================"
    Write-Host " GenteFit - Instalacion de Odoo"
    Write-Host "======================================"
    Write-Host ""

    if ($ServidorExistente) {
        ConfigurarServidorExistente
        exit 0
    }

    if (-not $SoloComprobar) { PrepararWSL }
    InstalarDocker

    if (-not $SoloComprobar) {
        IniciarDocker
        DesplegarOdoo
        CrearBaseDatosOdoo
        ActivarContactosOdoo
        ConfigurarApiOdoo
        Write-Host "Odoo configurado correctamente." -ForegroundColor Green
        if ($Reanudacion) { Read-Host "Pulsa Enter para finalizar" | Out-Null }
    }
    exit 0
}
catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    if ($DesdeSetup) { Read-Host "Pulsa Enter para finalizar" | Out-Null }
    exit 1
}
