$ErrorActionPreference = 'Stop'

Write-Host "Configuracion de Odoo - GenteFit"
Write-Host "--------------------------------"
Write-Host ""

$clave = Read-Host "Introduce la API key de Odoo" -AsSecureString

if ($clave.Length -eq 0) {
    Write-Host "No se ha modificado la API key."
    exit 0
}

$puntero = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($clave)

try {
    $apiKey = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($puntero)

    [Environment]::SetEnvironmentVariable(
        "GENTEFIT_ODOO_API_KEY",
        $apiKey.Trim(),
        "User"
    )

    Write-Host ""
    Write-Host "API key configurada correctamente." -ForegroundColor Green
}
finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($puntero)
    Remove-Variable apiKey -ErrorAction SilentlyContinue
}

Read-Host "Pulsa Enter para finalizar"