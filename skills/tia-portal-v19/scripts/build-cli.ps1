param(
    [string]$OpennessApiDir = "C:\Program Files\Siemens\Automation\Portal V19\PublicAPI\V19",
    [switch]$RegisterWhitelist
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$csPath = Join-Path $scriptDir "TiaOpennessCli.cs"
$binDir = Join-Path $scriptDir "bin"
$exePath = Join-Path $binDir "TiaOpennessCli.exe"

$engDll = Join-Path $OpennessApiDir "Siemens.Engineering.dll"
if (-not (Test-Path $engDll)) {
    $regKey = "HKLM:\SOFTWARE\Siemens\Automation\Openness\19.0\PublicAPI\19.0.0.0"
    if (Test-Path $regKey) {
        $regDll = (Get-ItemProperty -Path $regKey -ErrorAction SilentlyContinue)."Siemens.Engineering"
        if (-not [string]::IsNullOrWhiteSpace($regDll) -and (Test-Path $regDll)) {
            $engDll = $regDll
            $OpennessApiDir = Split-Path -Parent $regDll
        }
    }
}

if (-not (Test-Path $engDll)) {
    Write-Warning "Siemens.Engineering.dll ainda nao esta presente em '$OpennessApiDir'."
    Write-Warning "Instale o componente 'TIA Portal Openness V19' (DVD 1 -> Start.exe -> Modify -> marcar TIA Portal Openness) e rode este script novamente."
    exit 2
}

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) {
    throw "Compilador nativo .NET Framework 4.8 x64 (csc.exe) nao encontrado em: $csc"
}

New-Item -ItemType Directory -Force -Path $binDir | Out-Null

Write-Host "Compilando TiaOpennessCli.exe (.NET Framework 4.8 x64)..." -ForegroundColor Cyan
& $csc /nologo /target:exe /platform:x64 /optimize+ `
    /out:"$exePath" `
    /reference:"$engDll" `
    /reference:"System.Web.Extensions.dll" `
    /reference:"System.Xml.Linq.dll" `
    "$csPath"

if ($LASTEXITCODE -ne 0) {
    throw "Falha ao compilar TiaOpennessCli.cs (codigo $LASTEXITCODE)."
}

Write-Host "Compilado com sucesso: $exePath" -ForegroundColor Green

if ($RegisterWhitelist) {
    $isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($isAdmin) {
        $item = Get-Item $exePath
        $utcDate = $item.LastWriteTimeUtc.ToString("yyyy/MM/dd HH:mm:ss.fff", [System.Globalization.CultureInfo]::InvariantCulture)
        $sha256Bytes = [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.IO.File]::ReadAllBytes($exePath))
        $hashBase64 = [Convert]::ToBase64String($sha256Bytes)

        foreach ($verKey in @("19.0", "V19.0")) {
            $regPath = "HKLM:\SOFTWARE\Siemens\Automation\Openness\$verKey\Whitelist\TiaOpennessCli.exe\Entry"
            New-Item -Path $regPath -Force | Out-Null
            Set-ItemProperty -Path $regPath -Name "Path" -Value $exePath -Type String
            Set-ItemProperty -Path $regPath -Name "DateModified" -Value $utcDate -Type String
            Set-ItemProperty -Path $regPath -Name "FileHash" -Value $hashBase64 -Type String
        }
        Write-Host "Whitelist do TIA Portal Openness V19 registrado no Windows Registry para TiaOpennessCli.exe!" -ForegroundColor Green
    } else {
        Write-Warning "Para registrar automaticamente no Whitelist sem popup, execute como Administrador (ou clique 'Yes to all' na 1a execucao no TIA Portal)."
    }
}
