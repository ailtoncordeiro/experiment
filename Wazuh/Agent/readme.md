# Wazuh + Sysmon para Detecção de Movimentação Lateral

## 📋 Arquivos Inclusos

Este pacote contém uma solução completa para monitorar e detectar movimentação lateral (lateral movement) em redes Windows usando Wazuh + Sysmon.

### Arquivos e Descrição

1. **`install-wazuh-agent.ps1`** ⭐ (COMECE POR AQUI!)
   - Script PowerShell automatizado para instalação completa
   - Baixa, instala e configura Wazuh Agent automaticamente
   - Atualiza ossec.conf para coletar eventos Sysmon
   - Executa em PowerShell como Administrador

2. **`wazuh-windows-setup-guide.md`**
   - Guia detalhado passo-a-passo (manual)
   - Instruções para instalação no Windows
   - Configuração no Wazuh Manager
   - Testes e troubleshooting
   - Para quem prefere instalação manual

3. **`wazuh-agent-ossec.conf`**
   - Configuração completa do agente para Sysmon
   - Define quais eventos coletar (EventID 1, 3, 8, 10, 17, 18, 21, etc.)
   - Coleta também Windows Security Log e PowerShell Log
   - Copie/merge com seu ossec.conf existente

4. **`wazuh-sysmon-decoders.xml`**
   - Decoders customizados para parsear eventos Sysmon
   - Extrai campos importantes: image, command_line, destination_ip, etc.
   - Vai no Wazuh Manager em `/var/ossec/etc/decoders/`

5. **`wazuh-lateral-movement-rules.xml`**
   - Rules de detecção focadas em lateral movement
   - 91 regras mapeadas para MITRE ATT&CK
   - Detecta: PowerShell Remoting, WinRM, RDP, credential dumping, WMI, etc.
   - Vai no Wazuh Manager em `/var/ossec/etc/rules/`

---

## 🚀 Quick Start (5 minutos)

### No Windows (Agent)

```powershell
# 1. Abra PowerShell como Administrador
# 2. Edite o script para colocar seu IP do Wazuh Manager:
notepad install-wazuh-agent.ps1
# (Altere: $WazuhManagerIP = "seu_ip_aqui")

# 3. Execute
.\install-wazuh-agent.ps1

# 4. Pronto! O agente está instalado e rodando
Get-Service OssecSvc
```

### No Wazuh Manager (Linux)

```bash
# 1. Copie os decoders
sudo cp wazuh-sysmon-decoders.xml /var/ossec/etc/decoders/

# 2. Copie as rules
sudo cp wazuh-lateral-movement-rules.xml /var/ossec/etc/rules/

# 3. Edite ossec.conf para incluir a nova rule
sudo nano /var/ossec/etc/ossec.conf
# Adicione antes de </ossec_config>:
# <include>rules/lateral_movement.xml</include>

# 4. Valide
sudo /var/ossec/bin/wazuh-control validate

# 5. Reinicie
sudo /var/ossec/bin/wazuh-control restart
```

---

## 📊 O Que Você Consegue Detectar

### PowerShell Remoting (T1021.006)
- ✅ Conexões a portas 5985/5986 (WinRM)
- ✅ PowerShell com flags `-Session`, `-ComputerName`
- ✅ Execução de comandos codificados (`-EncodedCommand`)
- ✅ Processos filhos de `wsmprovhost.exe`

### Credential Access (T1003)
- ✅ Acesso a LSASS com granted_access suspeito
- ✅ Tentativas de credential dumping (ProcdDump, Mimikatz)
- ✅ NTDS extraction

### Process Injection (T1055)
- ✅ CreateRemoteThread detectado
- ✅ Injeção em processos críticos (svchost, lsass, explorer)

### Persistence (T1547)
- ✅ Modificações em registry Run keys
- ✅ Criação de serviços Windows via remote execution

### Evidence Removal (T1070)
- ✅ Deleção de Event Logs
- ✅ Execução de wevtutil para limpar logs

### WMI Execution (T1047)
- ✅ Criação remota de objetos WMI
- ✅ Execução via WMIC

---

## 🔧 Instalação Detalhada

### Opção 1: Automática (Recomendado)

```powershell
# Requiere PowerShell como Admin
.\install-wazuh-agent.ps1 -WazuhManagerIP "192.168.1.100" -AgentName "SEU-AGENTE"
```

### Opção 2: Manual (Ver `wazuh-windows-setup-guide.md`)

1. Baixar Wazuh Agent manualmente
2. Instalar via MSI
3. Editar `C:\Program Files (x86)\ossec-agent\ossec.conf`
4. Copiar conteúdo de `wazuh-agent-ossec.conf`
5. Reiniciar serviço

---

## 📡 Integração com Seus Experimentos Caldera

Para seus testes de movimentação lateral com Caldera:

### 1. Preparar Ambiente

```powershell
# No Windows Agent - instale Sysmon (se não tiver)
.\sysmon.exe -i sysmonconfig.xml

# Instale Wazuh Agent
.\install-wazuh-agent.ps1
```

### 2. Executar Campanha Caldera

```
Abra Caldera e execute uma operação de lateral movement
Exemplo: PowerShell Remoting para outro host
```

### 3. Coletar Eventos

**No Wazuh Dashboard:**
```
1. Vá para Discover
2. Filtre: group:lateral_movement
3. Veja alertas em tempo real
```

**Via API Wazuh (para Incognito Miner):**
```bash
# Exportar eventos para análise
curl -u admin:admin \
  "https://seu-wazuh:55000/api/events?query=group:lateral_movement" \
  > events.json
```

## 🧪 Testar a Instalação

### No Windows (Agent)

```powershell
# Verificar serviço rodando
Get-Service OssecSvc | Select-Object Status

# Ver últimos 10 eventos do agent
Get-Content "C:\Program Files (x86)\ossec-agent\ossec.log" -Tail 10

# Testar coleta de Sysmon
Get-WinEvent -LogName "Microsoft-Windows-Sysmon/Operational" -MaxEvents 5
```

### No Wazuh Manager

```bash
# Verificar se agente conectou
sudo /var/ossec/bin/agent_control -l

# Ver alertas recebidos
sudo tail -f /var/ossec/logs/alerts/alerts.log | grep lateral_movement

# Testar uma rule manualmente
sudo /var/ossec/bin/wazuh-control validate
```

### Simular Lateral Movement (Lab Only!)

```powershell
# PowerShell Remoting para localhost
$sess = New-PSSession -ComputerName localhost
Invoke-Command -Session $sess -ScriptBlock {whoami}
Remove-PSSession $sess

# Resultado esperado no Wazuh:
# Rule 101001 ou 101011 disparada
```

---

## 🎯 Mapeamento MITRE ATT&CK

As regras detectam:

| Técnica | Rule ID | Descrição |
|---------|---------|-----------|
| T1021.006 | 101010-101012 | WinRM Remoting |
| T1021 | 101020-101024 | Lateral Movement (geral) |
| T1059.001 | 101001-101003 | PowerShell |
| T1047 | 101060-101061 | WMI Execution |
| T1003 | 101040-101042 | Credential Dumping |
| T1055 | 101030-101031 | Process Injection |
| T1547 | 101070-101071 | Persistence |
| T1070 | 101080-101081 | Evidence Removal |

---

## 📈 Dashboard Wazuh

Após configurar, crie visualizações:

### 1. Lateral Movement Timeline
```
Filtre: group:lateral_movement
Visualize: Timeline com Agent + Rule ID
```

### 2. Top Attack Techniques
```
Filtre: group:lateral_movement
Visualize: Bar chart com MITRE IDs
```

### 3. Network Connections (WinRM)
```
Filtre: DestinationPort:(5985 OR 5986)
Visualize: Sankey com source/destination
```

### 4. Process Chain (Parent/Child)
```
Filtre: EventID:1
Visualize: Tree com image + parent_image
```

---

## 🔍 Troubleshooting

### Agente não conecta

```powershell
# 1. Verificar conectividade
Test-NetConnection -ComputerName seu-wazuh-manager -Port 1514

# 2. Ver logs do agente
Get-Content "C:\Program Files (x86)\ossec-agent\ossec.log"

# 3. Reiniciar
Restart-Service OssecSvc -Force
```

### Não vê eventos Sysmon

```bash
# No Manager, validar decoders
sudo /var/ossec/bin/wazuh-control validate

# Reiniciar manager
sudo /var/ossec/bin/wazuh-control restart

# Ver logs
sudo tail -f /var/ossec/logs/ossec.log | grep sysmon
```

### Muitos false positives

1. Ajustar níveis de alerta nas rules
2. Adicionar whitelist em ossec.conf
3. Criar exceções para processos legítimos

---

## 📚 Recursos Adicionais

- Wazuh Documentation: https://documentation.wazuh.com/
- Sysmon-modular: https://github.com/olafhartong/sysmon-modular
- MITRE ATT&CK: https://attack.mitre.org/
- Caldera: https://github.com/mitre/caldera
