param(
    [string]$OriginalUser = "",
    [string]$OriginalProfile = ""
)

# ==============================================================================
# CONFIGURADOR UNIVERSAL - TIA PORTAL V19 OPENNESS + SKILL DE IA (ANTIGRAVITY)
# Repositorio: https://github.com/bsarante-crypto/tia-portal-ia
# Funciona em qualquer Windows 10/11 (64 bits) e para qualquer nome de usuario.
# Como usar:
#   Clique com o botao direito no arquivo Configurar-TiaOpenness-V19.ps1 e
#   escolha "Executar com o PowerShell" (pede Administrador automaticamente).
# ==============================================================================

$ErrorActionPreference = "Stop"

# 1. Captura o usuario real antes de elevar para Administrador
if ([string]::IsNullOrWhiteSpace($OriginalUser)) {
    $OriginalUser = $env:USERNAME
}
if ([string]::IsNullOrWhiteSpace($OriginalProfile)) {
    $OriginalProfile = $env:USERPROFILE
}

# 2. Auto-elevacao automatica para Administrador (UAC)
$currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
$currentPrincipal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
$isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    Write-Host "Solicitando permissao de Administrador (clique em SIM na janela do Windows)..." -ForegroundColor Yellow
    $scriptPath = $MyInvocation.MyCommand.Definition
    $argList = @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", "`"$scriptPath`"",
        "-OriginalUser", "`"$OriginalUser`"",
        "-OriginalProfile", "`"$OriginalProfile`""
    )
    try {
        Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList $argList
    } catch {
        Write-Host ""
        Write-Host "[ERRO] A permissao de Administrador foi cancelada." -ForegroundColor Red
        Read-Host "Pressione ENTER para sair"
    }
    exit 0
}

# Detecta tambem o usuario real dono da Area de Trabalho (explorer.exe)
$targetUsers = New-Object System.Collections.Generic.List[string]
if (-not [string]::IsNullOrWhiteSpace($OriginalUser)) {
    $targetUsers.Add($OriginalUser)
}
try {
    $explorers = Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue
    foreach ($exp in $explorers) {
        $owner = Invoke-CimMethod -InputObject $exp -MethodName GetOwner -ErrorAction SilentlyContinue
        if ($null -ne $owner -and -not [string]::IsNullOrWhiteSpace($owner.User)) {
            if (-not $targetUsers.Contains($owner.User)) {
                $targetUsers.Add($owner.User)
            }
            $candidateProfile = Join-Path "C:\Users" $owner.User
            if (($OriginalUser -ne $owner.User) -and (Test-Path $candidateProfile)) {
                $OriginalProfile = $candidateProfile
                $OriginalUser = $owner.User
            }
        }
    }
} catch { }

if (-not $targetUsers.Contains($env:USERNAME)) {
    $targetUsers.Add($env:USERNAME)
}

Clear-Host
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "   CONFIGURACAO AUTOMATICA: TIA PORTAL V19 + SKILL DE IA (LADDER)     " -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "Usuario detectado : $OriginalUser"
Write-Host "Pasta de perfil   : $OriginalProfile"
Write-Host ""

$hadFatalError = $false

try {
    # --------------------------------------------------------------------------
    # PASSO 1: Localizar TIA Portal Openness V19 (Siemens.Engineering.dll)
    # --------------------------------------------------------------------------
    Write-Host "[PASSO 1/4] Procurando instalacao do TIA Portal Openness V19..." -ForegroundColor Yellow
    $engDll = $null

    $regApiKey = "HKLM:\SOFTWARE\Siemens\Automation\Openness\19.0\PublicAPI\19.0.0.0"
    if (Test-Path $regApiKey) {
        $regVal = (Get-ItemProperty -Path $regApiKey -ErrorAction SilentlyContinue)."Siemens.Engineering"
        if (-not [string]::IsNullOrWhiteSpace($regVal) -and (Test-Path $regVal)) {
            $engDll = $regVal
        }
    }

    if ($null -eq $engDll) {
        $drives = Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue
        foreach ($d in $drives) {
            $cand = Join-Path $d.Root "Program Files\Siemens\Automation\Portal V19\PublicAPI\V19\Siemens.Engineering.dll"
            if (Test-Path $cand) {
                $engDll = $cand
                break
            }
        }
    }

    if ($null -eq $engDll) {
        Write-Host "   [ATENCAO] O componente 'TIA Portal Openness V19' nao foi encontrado!" -ForegroundColor Red
        Write-Host "   -> Como resolver: Monte o DVD 1 do TIA Portal V19, execute Start.exe," -ForegroundColor Gray
        Write-Host "      escolha 'Modify' (Modificar) e marque a opcao 'TIA Portal Openness'." -ForegroundColor Gray
        $hadFatalError = $true
    } else {
        Write-Host "   [OK] Openness V19 encontrado em: $engDll" -ForegroundColor Green
    }

    # --------------------------------------------------------------------------
    # PASSO 2: Adicionar usuario(s) ao grupo 'Siemens TIA Openness'
    # --------------------------------------------------------------------------
    Write-Host ""
    Write-Host "[PASSO 2/4] Configurando permissao no grupo 'Siemens TIA Openness'..." -ForegroundColor Yellow
    $groupName = "Siemens TIA Openness"
    $groupObj = Get-LocalGroup -Name $groupName -ErrorAction SilentlyContinue

    if ($null -eq $groupObj) {
        Write-Host "   [ATENCAO] O grupo '$groupName' ainda nao existe no Windows." -ForegroundColor Red
        Write-Host "   -> Ele e criado automaticamente quando voce instala o TIA Portal Openness V19." -ForegroundColor Gray
        $hadFatalError = $true
    } else {
        foreach ($usr in $targetUsers) {
            $addedOk = $false
            try {
                Add-LocalGroupMember -Group $groupName -Member $usr -ErrorAction Stop
                $addedOk = $true
                Write-Host "   [OK] Usuario '$usr' adicionado ao grupo '$groupName'!" -ForegroundColor Green
            } catch {
                if ($_.Exception.Message -match "1378|already a member|ja e membro") {
                    $addedOk = $true
                    Write-Host "   [OK] Usuario '$usr' ja faz parte do grupo '$groupName'." -ForegroundColor Green
                }
            }

            if (-not $addedOk) {
                try {
                    $adsiGroup = [ADSI]"WinNT://./$groupName,group"
                    $escapedUser = $usr.Replace("\", "/")
                    if ($escapedUser -notmatch "/") {
                        $adsiGroup.Add("WinNT://$env:COMPUTERNAME/$escapedUser,user")
                    } else {
                        $adsiGroup.Add("WinNT://$escapedUser,user")
                    }
                    Write-Host "   [OK] Usuario '$usr' adicionado via ADSI ao grupo '$groupName'!" -ForegroundColor Green
                } catch {
                    if ($_.Exception.Message -match "1378|80070562") {
                        Write-Host "   [OK] Usuario '$usr' ja faz parte do grupo '$groupName'." -ForegroundColor Green
                    } else {
                        Write-Host "   [AVISO] Nao foi possivel confirmar adicao de '$usr': $($_.Exception.Message)" -ForegroundColor Yellow
                    }
                }
            }
        }
    }

    # --------------------------------------------------------------------------
    # PASSO 3: Localizar / Instalar o Plugin Global no Antigravity do Aluno
    # --------------------------------------------------------------------------
    Write-Host ""
    Write-Host "[PASSO 3/4] Verificando Plugin/Skill no Antigravity..." -ForegroundColor Yellow
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition
    $pluginsRoot = Join-Path $OriginalProfile ".gemini\config\plugins"
    $defaultPluginDest = Join-Path $pluginsRoot "tia-portal-v19"

    # Caso o script esteja rodando de dentro de skills\tia-portal-v19\scripts ou da raiz do pacote
    $foundPluginSource = $null
    $threeUp = [System.IO.Path]::GetFullPath((Join-Path $scriptDir "..\..\.."))
    if (Test-Path (Join-Path $scriptDir "plugin.json")) {
        $foundPluginSource = $scriptDir
    } elseif (Test-Path (Join-Path $scriptDir "tia-portal-v19\plugin.json")) {
        $foundPluginSource = Join-Path $scriptDir "tia-portal-v19"
    } elseif (Test-Path (Join-Path $scriptDir "tia-portal-ia\plugin.json")) {
        $foundPluginSource = Join-Path $scriptDir "tia-portal-ia"
    } elseif (Test-Path (Join-Path $threeUp "plugin.json")) {
        $foundPluginSource = $threeUp
    }

    $activePluginDirs = New-Object System.Collections.Generic.List[string]
    foreach ($dirName in @("tia-portal-v19", "tia-portal-ia")) {
        $candPlugin = Join-Path $pluginsRoot $dirName
        if (Test-Path (Join-Path $candPlugin "plugin.json")) {
            $activePluginDirs.Add($candPlugin)
        }
    }

    if (($null -ne $foundPluginSource) -and ($activePluginDirs.Count -eq 0)) {
        New-Item -ItemType Directory -Force -Path $defaultPluginDest | Out-Null
        Copy-Item -Path (Join-Path $foundPluginSource "*") -Destination $defaultPluginDest -Recurse -Force
        $activePluginDirs.Add($defaultPluginDest)
        Write-Host "   [OK] Plugin instalado no Antigravity em: $defaultPluginDest" -ForegroundColor Green
    } elseif (($null -ne $foundPluginSource) -and (-not $activePluginDirs.Contains($foundPluginSource))) {
        # Atualiza a copia instalada
        $destToUpdate = $activePluginDirs[0]
        Copy-Item -Path (Join-Path $foundPluginSource "*") -Destination $destToUpdate -Recurse -Force
        Write-Host "   [OK] Plugin atualizado no Antigravity em: $destToUpdate" -ForegroundColor Green
    } elseif ($activePluginDirs.Count -gt 0) {
        Write-Host "   [OK] Plugin detectado em: $($activePluginDirs[0])" -ForegroundColor Green
    } else {
        Write-Host "   [INFO] Plugin ainda nao instalado no Antigravity." -ForegroundColor Yellow
        Write-Host "   -> Instale com: agy plugin install https://github.com/bsarante-crypto/tia-portal-ia" -ForegroundColor Cyan
    }

    # Espelha skill para outros agentes compativeis se instalados no computador
    if ($activePluginDirs.Count -gt 0) {
        $primarySkillDir = Join-Path $activePluginDirs[0] "skills\tia-portal-v19"
        if (Test-Path $primarySkillDir) {
            foreach ($agentRel in @(".claude\skills", ".cursor\skills", ".codex\skills")) {
                $agentBase = Split-Path -Parent (Join-Path $OriginalProfile $agentRel)
                if (Test-Path $agentBase) {
                    $targetAgentSkill = Join-Path (Join-Path $OriginalProfile $agentRel) "tia-portal-v19"
                    New-Item -ItemType Directory -Force -Path $targetAgentSkill | Out-Null
                    Copy-Item -Path (Join-Path $primarySkillDir "*") -Destination $targetAgentSkill -Recurse -Force
                }
            }
        }
    }

    # --------------------------------------------------------------------------
    # PASSO 4: Compilar TiaOpennessCli.exe e Registrar Whitelist no Registry
    # --------------------------------------------------------------------------
    Write-Host ""
    Write-Host "[PASSO 4/4] Compilando motor C# e liberando Whitelist do TIA Portal V19..." -ForegroundColor Yellow
    $csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"

    if (($null -ne $engDll) -and ($activePluginDirs.Count -gt 0)) {
        if (-not (Test-Path $csc)) {
            Write-Host "   [ERRO] Compilador .NET Framework 4.8 (csc.exe) nao encontrado em $csc" -ForegroundColor Red
            $hadFatalError = $true
        } else {
            foreach ($pDir in $activePluginDirs) {
                $skillFolder = Join-Path $pDir "skills\tia-portal-v19"
                $csPath = Join-Path $skillFolder "scripts\TiaOpennessCli.cs"
                $binDir = Join-Path $skillFolder "scripts\bin"
                $exePath = Join-Path $binDir "TiaOpennessCli.exe"

                if (Test-Path $csPath) {
                    New-Item -ItemType Directory -Force -Path $binDir | Out-Null
                    & $csc /nologo /target:exe /platform:x64 /optimize+ `
                        /out:"$exePath" `
                        /reference:"$engDll" `
                        /reference:"System.Web.Extensions.dll" `
                        /reference:"System.Xml.Linq.dll" `
                        "$csPath"

                    if ($LASTEXITCODE -ne 0) {
                        Write-Host "   [ERRO] Falha ao compilar TiaOpennessCli.exe (codigo $LASTEXITCODE)." -ForegroundColor Red
                        $hadFatalError = $true
                    } else {
                        Write-Host "   [OK] Motor compilado com sucesso: $exePath" -ForegroundColor Green

                        $exeItem = Get-Item $exePath
                        $utcDate = $exeItem.LastWriteTimeUtc.ToString("yyyy/MM/dd HH:mm:ss.fff", [System.Globalization.CultureInfo]::InvariantCulture)
                        $sha256Bytes = [System.Security.Cryptography.SHA256]::Create().ComputeHash([System.IO.File]::ReadAllBytes($exePath))
                        $hashBase64 = [Convert]::ToBase64String($sha256Bytes)

                        foreach ($verKey in @("19.0", "V19.0")) {
                            $wlPath = "HKLM:\SOFTWARE\Siemens\Automation\Openness\$verKey\Whitelist\TiaOpennessCli.exe\Entry"
                            New-Item -Path $wlPath -Force | Out-Null
                            Set-ItemProperty -Path $wlPath -Name "Path" -Value $exePath -Type String
                            Set-ItemProperty -Path $wlPath -Name "DateModified" -Value $utcDate -Type String
                            Set-ItemProperty -Path $wlPath -Name "FileHash" -Value $hashBase64 -Type String
                        }
                        Write-Host "   [OK] Whitelist registrado no Windows Registry (zero popups no TIA Portal)!" -ForegroundColor Green
                    }
                }
            }
        }
    } else {
        Write-Host "   [PENDENTE] Compilacao do CLI aguardando Openness V19 e instalacao do Plugin." -ForegroundColor Yellow
    }
} catch {
    Write-Host ""
    Write-Host "[ERRO INESPERADO] $($_.Exception.Message)" -ForegroundColor Red
    $hadFatalError = $true
}

Write-Host ""
Write-Host "======================================================================" -ForegroundColor Cyan
if (-not $hadFatalError) {
    Write-Host "   TUDO CONFIGURADO COM SUCESSO!                                      " -ForegroundColor Green
    Write-Host "   IMPORTANTE: Reinicie o Windows (ou faca Logoff/Login) UMA VEZ      " -ForegroundColor Yellow
    Write-Host "   agora para ativar a permissao do grupo 'Siemens TIA Openness'.     " -ForegroundColor Yellow
} else {
    Write-Host "   CONFIGURACAO FINALIZADA COM AVISOS (verifique as mensagens acima). " -ForegroundColor Yellow
}
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host ""
Read-Host "Pressione ENTER para fechar esta janela"
