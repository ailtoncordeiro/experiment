# Wazuh Agent Installation and Configuration Script for Windows
# Automatiza instalação, configuração e teste de Wazuh + Sysmon
# Requer PowerShell como Administrador

# ==================== CONFIGURAÇÃO ====================

param(
    [string]$WazuhManagerIP = "192.168.1.100",  # Altere para o IP do seu Wazuh Manager
    [string]$AgentName = "WIN-LAB-LATERAL",
    [string]$WazuhVersion = "4.7.0",
    [bool]$SkipDownload = $false
)

# Cores para output
$Green = "Green"
$Red = "Red"
$Yellow = "Yellow"
$Blue = "Cyan"

function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )
    
    $Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    
    switch($Level) {
        "SUCCESS" { Write-Host "[$Timestamp] ✓ $Message" -ForegroundColor $Green }
        "ERROR"   { Write-Host "[$Timestamp] ✗ $Message" -ForegroundColor $Red }
        "WARNING" { Write-Host "[$Timestamp] ! $Message" -ForegroundColor $Yellow }
        "INFO"    { Write-Host "[$Timestamp] → $Message" -ForegroundColor $Blue }
    }
}

function Test-Administrator {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
    
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Log "Este script requer privilégios de Administrador!" -Level "ERROR"
        Write-Log "Execute como Administrator e tente novamente." -Level "ERROR"
        exit 1
    }
}

function Create-TempDirectory {
    $tempPath = "C:\Temp\Wazuh"
    
    if (-not (Test-Path $tempPath)) {
        New-Item -ItemType Directory -Path $tempPath -Force | Out-Null
        Write-Log "Diretório criado: $tempPath" -Level "SUCCESS"
    } else {
        Write-Log "Usando diretório: $tempPath" -Level "INFO"
    }
    
    return $tempPath
}

function Download-WazuhAgent {
    param([string]$TempPath)
    
    $downloadUrl = "https://packages.wazuh.com/4.x/windows/wazuh-agent-$WazuhVersion-1.msi"
    $msiPath = "$TempPath\wazuh-agent.msi"
    
    if ($SkipDownload -and (Test-Path $msiPath)) {
        Write-Log "Usando Wazuh Agent existente: $msiPath" -Level "INFO"
        return $msiPath
    }
    
    Write-Log "Baixando Wazuh Agent $WazuhVersion..." -Level "INFO"
    
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $downloadUrl -OutFile $msiPath -ErrorAction Stop
        Write-Log "Wazuh Agent baixado com sucesso: $msiPath" -Level "SUCCESS"
        return $msiPath
    } catch {
        Write-Log "Erro ao baixar Wazuh Agent: $_" -Level "ERROR"
        exit 1
    }
}

function Install-WazuhAgent {
    param([string]$MsiPath)
    
    Write-Log "Instalando Wazuh Agent..." -Level "INFO"
    
    try {
        $installArgs = @(
            "/i", $MsiPath,
            "/q",
            "WAZUH_MANAGER=$WazuhManagerIP",
            "WAZUH_AGENT_NAME=$AgentName",
            "WAZUH_REGISTRATION_SERVER=$WazuhManagerIP"
        )
        
        Start-Process -FilePath "msiexec.exe" -ArgumentList $installArgs -NoNewWindow -Wait -PassThru | Out-Null
        
        Start-Sleep -Seconds 2
        
        if (Get-Service -Name "OssecSvc" -ErrorAction SilentlyContinue) {
            Write-Log "Wazuh Agent instalado com sucesso!" -Level "SUCCESS"
            return $true
        } else {
            Write-Log "Erro: Serviço OssecSvc não encontrado após instalação" -Level "ERROR"
            return $false
        }
    } catch {
        Write-Log "Erro ao instalar Wazuh Agent: $_" -Level "ERROR"
        return $false
    }
}

function Get-OssecConfPath {
    $possiblePaths = @(
        "C:\Program Files (x86)\ossec-agent\ossec.conf",
        "C:\Program Files\ossec-agent\ossec.conf"
    )
    
    foreach ($path in $possiblePaths) {
        if (Test-Path $path) {
            return $path
        }
    }
    
    Write-Log "Arquivo ossec.conf não encontrado nos caminhos padrão" -Level "ERROR"
    return $null
}

function Backup-OssecConf {
    param([string]$ConfPath)
    
    $backupPath = "$ConfPath.backup.$(Get-Date -Format 'yyyyMMdd_HHmmss')"
    
    try {
        Copy-Item -Path $ConfPath -Destination $backupPath -Force
        Write-Log "Backup criado: $backupPath" -Level "SUCCESS"
        return $backupPath
    } catch {
        Write-Log "Erro ao criar backup: $_" -Level "ERROR"
        return $null
    }
}

function Update-OssecConf {
    param([string]$ConfPath)
    
    Write-Log "Atualizando ossec.conf com coleta de Sysmon..." -Level "INFO"
    
    $sysmonConfig = @'
  <!-- ==================== SYSMON EVENTS ==================== -->
  
  <!-- Event ID 1: Process Creation -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=1]</query>
  </localfile>

  <!-- Event ID 3: Network Connection -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=3]</query>
  </localfile>

  <!-- Event ID 8: CreateRemoteThread -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=8]</query>
  </localfile>

  <!-- Event ID 10: ProcessAccess -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=10]</query>
  </localfile>

  <!-- Event ID 17/18: Named Pipes -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=17 or EventID=18]</query>
  </localfile>

  <!-- Event ID 21: WmiEvent -->
  <localfile>
    <location>Microsoft-Windows-Sysmon/Operational</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=21]</query>
  </localfile>

  <!-- ==================== WINDOWS SECURITY LOG ==================== -->
  
  <!-- Event ID 4624: Logon Success -->
  <localfile>
    <location>Security</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=4624]</query>
  </localfile>

  <!-- Event ID 4688: Process Created -->
  <localfile>
    <location>Security</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=4688]</query>
  </localfile>

  <!-- Event ID 5140: Network Share Accessed -->
  <localfile>
    <location>Security</location>
    <log_format>eventchannel</log_format>
    <query>Event/System[EventID=5140]</query>
  </localfile>

  <!-- ==================== POWERSHELL LOG ==================== -->
  
  <localfile>
    <location>Microsoft-Windows-PowerShell/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>

  <!-- ==================== WINRM LOG ==================== -->
  
  <localfile>
    <location>Microsoft-Windows-WinRM/Operational</location>
    <log_format>eventchannel</log_format>
  </localfile>
'@

    try {
        $content = Get-Content -Path $ConfPath -Raw
        
        if ($content -like "*Sysmon EVENTS*") {
            Write-Log "Configuração de Sysmon já existe em ossec.conf" -Level "WARNING"
            return $true
        }
        
        # Encontrar a tag de fechamento </ossec_config>
        if ($content -match '(.*)</ossec_config>') {
            $newContent = $matches[1] + "`n" + $sysmonConfig + "`n`n</ossec_config>"
            Set-Content -Path $ConfPath -Value $newContent -Encoding UTF8
            Write-Log "ossec.conf atualizado com sucesso!" -Level "SUCCESS"
            return $true
        } else {
            Write-Log "Erro: Não foi possível encontrar tag </ossec_config>" -Level "ERROR"
            return $false
        }
    } catch {
        Write-Log "Erro ao atualizar ossec.conf: $_" -Level "ERROR"
        return $false
    }
}

function Restart-WazuhService {
    Write-Log "Reiniciando serviço Wazuh..." -Level "INFO"
    
    try {
        Restart-Service -Name "OssecSvc" -Force
        Start-Sleep -Seconds 2
        
        $service = Get-Service -Name "OssecSvc"
        if ($service.Status -eq "Running") {
            Write-Log "Serviço Wazuh reiniciado com sucesso!" -Level "SUCCESS"
            return $true
        } else {
            Write-Log "Erro: Serviço Wazuh não está rodando" -Level "ERROR"
            return $false
        }
    } catch {
        Write-Log "Erro ao reiniciar serviço: $_" -Level "ERROR"
        return $false
    }
}

function Test-Configuration {
    Write-Log "Testando configuração..." -Level "INFO"
    
    # Verificar serviço
    $service = Get-Service -Name "OssecSvc" -ErrorAction SilentlyContinue
    if ($service) {
        Write-Log "✓ Serviço Wazuh: $($service.Status)" -Level "SUCCESS"
    } else {
        Write-Log "✗ Serviço Wazuh não encontrado" -Level "ERROR"
    }
    
    # Verificar log do agente
    $logPath = "C:\Program Files (x86)\ossec-agent\ossec.log"
    if (Test-Path $logPath) {
        $recentLog = Get-Content -Path $logPath -Tail 5
        Write-Log "Últimos 5 eventos do log:" -Level "INFO"
        $recentLog | ForEach-Object { Write-Host "  $_" }
    }
    
    # Verificar conectividade ao Manager
    Write-Log "Testando conectividade ao Wazuh Manager ($WazuhManagerIP:1514)..." -Level "INFO"
    if (Test-NetConnection -ComputerName $WazuhManagerIP -Port 1514 -ErrorAction SilentlyContinue | Where-Object {$_.TcpTestSucceeded}) {
        Write-Log "✓ Conectividade com Wazuh Manager: OK" -Level "SUCCESS"
    } else {
        Write-Log "! Não foi possível conectar ao Wazuh Manager" -Level "WARNING"
        Write-Log "  Verifique o IP do Manager e a configuração de firewall" -Level "WARNING"
    }
}

function Show-Summary {
    Write-Host "`n" -ForegroundColor Green
    Write-Host "╔════════════════════════════════════════════════════════════╗" -ForegroundColor Green
    Write-Host "║     Instalação do Wazuh Agent Concluída com Sucesso!      ║" -ForegroundColor Green
    Write-Host "╚════════════════════════════════════════════════════════════╝" -ForegroundColor Green
    Write-Host ""
    Write-Host "Informações da Instalação:" -ForegroundColor Cyan
    Write-Host "  • Agent Name: $AgentName" -ForegroundColor White
    Write-Host "  • Wazuh Manager: $WazuhManagerIP" -ForegroundColor White
    Write-Host "  • Versão: $WazuhVersion" -ForegroundColor White
    Write-Host "  • Status: Instalado e Rodando" -ForegroundColor White
    Write-Host ""
    Write-Host "Próximos Passos:" -ForegroundColor Cyan
    Write-Host "  1. Configure o Wazuh Manager com decoders e rules" -ForegroundColor White
    Write-Host "  2. Acesse o Dashboard Wazuh para monitorar eventos" -ForegroundColor White
    Write-Host "  3. Execute testes com Caldera para gerar lateral movement traffic" -ForegroundColor White
    Write-Host "  4. Exporte os eventos para análise com Incognito Miner" -ForegroundColor White
    Write-Host ""
    Write-Host "Localização do Agent:" -ForegroundColor Cyan
    Write-Host "  • Instalado em: C:\Program Files (x86)\ossec-agent\" -ForegroundColor White
    Write-Host "  • Configuração: C:\Program Files (x86)\ossec-agent\ossec.conf" -ForegroundColor White
    Write-Host "  • Logs: C:\Program Files (x86)\ossec-agent\ossec.log" -ForegroundColor White
    Write-Host ""
}

# ==================== EXECUÇÃO PRINCIPAL ====================

Write-Log "Iniciando instalação do Wazuh Agent com suporte a Sysmon..." -Level "INFO"
Write-Log "Parameters: Manager=$WazuhManagerIP, Agent=$AgentName, Version=$WazuhVersion" -Level "INFO"

# Verificar privilégios
Test-Administrator

# Criar diretório temporário
$tempPath = Create-TempDirectory

# Baixar Wazuh Agent
$msiPath = Download-WazuhAgent -TempPath $tempPath

# Instalar Wazuh Agent
if (Install-WazuhAgent -MsiPath $msiPath) {
    # Obter caminho do ossec.conf
    $confPath = Get-OssecConfPath
    
    if ($confPath) {
        # Fazer backup
        Backup-OssecConf -ConfPath $confPath
        
        # Atualizar configuração
        if (Update-OssecConf -ConfPath $confPath) {
            # Reiniciar serviço
            if (Restart-WazuhService) {
                # Testar configuração
                Test-Configuration
                
                # Mostrar resumo
                Show-Summary
                
                Write-Log "Script finalizado com sucesso!" -Level "SUCCESS"
            }
        }
    }
} else {
    Write-Log "Falha na instalação do Wazuh Agent" -Level "ERROR"
    exit 1
}
