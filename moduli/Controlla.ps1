<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.
    Licenza: GNU GPL versione 3 o successiva (vedi LICENSE.txt). Nessuna garanzia.

    Controlla.ps1 - modulo Controllo. SOLO LETTURA: non modifica nulla.
    Crea nella cartella Rapporti:
      - Controllo_<PC>_<data>.txt    rapporto completo (si apre da solo)
      - App-<utente>_<PC>.txt        elenco delle app rimaste, per confronti tra account o PC
    Da eseguire prima e dopo l'ottimizzazione, per confrontare.
    Le sezioni "utente corrente" riguardano l'account che ha avviato il programma come amministratore.
#>
[CmdletBinding()]
param([switch]$NonAprire)

. (Join-Path $PSScriptRoot 'Comune.ps1')

$Testo = New-Object System.Text.StringBuilder
function Out-Riga([string]$Riga = '') { [void]$Testo.AppendLine($Riga) }
function Out-Titolo([string]$Titolo) {
    Out-Riga ''
    Out-Riga ('=' * 78)
    Out-Riga $Titolo
    Out-Riga ('=' * 78)
    Write-Host "  $Titolo" -ForegroundColor Gray
}
function Get-Valore([string]$Chiave, [string]$Nome) {
    try { (Get-ItemProperty -LiteralPath "Registry::$Chiave" -Name $Nome -ErrorAction Stop).$Nome } catch { $null }
}
function Format-Valore($Valore, [string]$Vuoto = 'assente') { if ($null -eq $Valore) { $Vuoto } else { $Valore } }
function Out-Chiave([string]$Chiave) {
    $pp = "Registry::$Chiave"
    if (-not (Test-Path -LiteralPath $pp)) { Out-Riga "  $Chiave : (nessuna impostazione)"; return }
    $k = Get-Item -LiteralPath $pp
    try {
        Out-Riga "  $Chiave"
        foreach ($n in ($k.GetValueNames() | Sort-Object)) {
            $v = $k.GetValue($n)
            if ($v -is [byte[]]) { $v = ($v | ForEach-Object { '{0:X2}' -f $_ }) -join ' ' }
            $v = [string]$v
            if ($v.Length -gt 70) { $v = $v.Substring(0, 70) + '...' }
            Out-Riga ("      {0} = {1}" -f $n, $v)
        }
        $sotto = @($k.GetSubKeyNames())
        if ($sotto.Count -gt 0) { Out-Riga ("      (sottochiavi: {0})" -f ($sotto -join ', ')) }
    } finally { $k.Close() }
}

Write-Host 'Raccolta dello stato in corso (solo lettura)...' -ForegroundColor Cyan

# ------------------------------------------------------------------ SISTEMA
Out-Titolo ("TEMPERINO v{0}  -  CONTROLLO DEL PC" -f $TemperinoVersione)
$st = Get-StatoTemperino
Out-Riga ("Ultima ottimizzazione con Temperino: {0}" -f $(if ($st -and $st.UltimaOttimizzazione) { $st.UltimaOttimizzazione } else { 'mai' }))

Out-Titolo 'SISTEMA'
$cv  = $TemperinoCV
$cs  = Get-CimInstance Win32_ComputerSystem
$os  = Get-CimInstance Win32_OperatingSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$bios = Get-CimInstance Win32_BIOS
Out-Riga ("Data rapporto:  {0:dd/MM/yyyy HH:mm}" -f (Get-Date))
Out-Riga "PC:             $env:COMPUTERNAME   (utente: $env:USERNAME)"
Out-Riga "Modello:        $($cs.Manufacturer) $($cs.Model)   BIOS $($bios.SMBIOSBIOSVersion)"
Out-Riga "Sistema:        $($os.Caption)   [EditionID: $($cv.EditionID)]"
Out-Riga "Versione:       $($cv.DisplayVersion)   build $($cv.CurrentBuild).$($cv.UBR)"
Out-Riga "CPU:            $($cpu.Name.Trim())   ($($cpu.NumberOfCores) core / $($cpu.NumberOfLogicalProcessors) thread)"
Out-Riga ("RAM:            {0:N1} GB totali, {1:N1} GB liberi in questo momento" -f ($cs.TotalPhysicalMemory / 1GB), ($os.FreePhysicalMemory * 1KB / 1GB))
try {
    Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
        Out-Riga ("Disco:          {0}   bus {1}, tipo {2}, {3:N0} GB" -f $_.FriendlyName, $_.BusType, $_.MediaType, ($_.Size / 1GB))
    }
} catch { Out-Riga 'Disco:          informazioni non disponibili' }
$unita = $env:SystemDrive.TrimEnd(':')
$c = Get-PSDrive -Name $unita
Out-Riga ("Spazio su {0}:    {1:N1} GB liberi su {2:N1} GB" -f $unita, ($c.Free / 1GB), (($c.Used + $c.Free) / 1GB))
try { Out-Riga ("Spazio riservato agli aggiornamenti: {0}" -f (Get-WindowsReservedStorageState -ErrorAction Stop).ReservedStorageState) } catch { }
Out-Riga ("Ultimo avvio:   {0:dd/MM/yyyy HH:mm}" -f $os.LastBootUpTime)
Out-Riga ("Avvio rapido:   {0}   (0 = disattivato)" -f (Get-Valore 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled'))
# Get-ChildItem -Force vede anche i file di sistema nascosti in uso (Test-Path non è affidabile per hiberfil.sys)
$hibTxt = if (Get-ChildItem -LiteralPath "$env:SystemDrive\" -Filter 'hiberfil.sys' -Force -ErrorAction SilentlyContinue) { 'ATTIVA (hiberfil.sys presente)' } else { 'disattivata (nessun hiberfil.sys)' }
$pw = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Power'
Out-Riga ("Ibernazione:    {0}   [HibernateEnabled = {1}, predefinito = {2}]" -f $hibTxt, (Format-Valore (Get-Valore $pw 'HibernateEnabled')), (Format-Valore (Get-Valore $pw 'HibernateEnabledDefault')))
Out-Riga ("Combinazione risparmio energia: {0}" -f ((& powercfg.exe /getactivescheme) -join ' '))

try {
    $des  = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction Stop | Select-Object -First 1).DesignedCapacity
    $full = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1).FullChargedCapacity
    if ($des -gt 0) { Out-Riga ("Batteria:       capacità attuale {0}% di quella originale ({1} / {2} mWh)" -f [math]::Round($full * 100 / $des), $full, $des) }
    $b = Get-CimInstance Win32_Battery | Select-Object -First 1
    if ($b) { Out-Riga "                carica ora: $($b.EstimatedChargeRemaining)%" }
} catch {
    # Ripiego: rapporto batteria di powercfg in XML (file temporaneo, poi cancellato)
    try {
        $xmlFile = Join-Path $env:TEMP 'stato-batteria.xml'
        & powercfg.exe /batteryreport /xml /output "$xmlFile" | Out-Null
        [xml]$br = Get-Content -LiteralPath $xmlFile -Raw
        $bat = @($br.BatteryReport.Batteries.Battery)[0]
        $des = [double]$bat.DesignCapacity; $full = [double]$bat.FullChargeCapacity
        if ($des -gt 0) { Out-Riga ("Batteria:       capacità attuale {0}% di quella originale ({1} / {2} mWh, cicli: {3})" -f [math]::Round($full * 100 / $des), $full, $des, $bat.CycleCount) }
        else { Out-Riga 'Batteria:       dati non disponibili' }
        Remove-Item -LiteralPath $xmlFile -ErrorAction SilentlyContinue
    } catch { Out-Riga 'Batteria:       dati non disponibili' }
}

Out-Riga ''
Out-Riga 'Durata degli ultimi avvii (registro Diagnostics-Performance):'
try {
    Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = 100 } -MaxEvents 5 -ErrorAction Stop |
        ForEach-Object {
            $x = [xml]$_.ToXml()
            $bt = ($x.Event.EventData.Data | Where-Object { $_.Name -eq 'BootTime' }).'#text'
            Out-Riga ("  {0:dd/MM HH:mm}  {1,6:N1} secondi" -f $_.TimeCreated, ([double]$bt / 1000))
        }
} catch { Out-Riga '  non disponibile' }

# ------------------------------------------------------------------ MEMORIA E PROCESSI
Out-Titolo 'MEMORIA E PROCESSI (in questo momento)'
$tutti = @(Get-Process)
Out-Riga ("Processi in esecuzione: {0}" -f $tutti.Count)
Out-Riga 'I 15 che occupano più memoria:'
$tutti | Sort-Object WorkingSet64 -Descending | Select-Object -First 15 | ForEach-Object {
    Out-Riga ("  {0,-34} {1,7:N0} MB" -f $_.ProcessName, ($_.WorkingSet64 / 1MB))
}

Out-Riga ''
Out-Riga 'Edge e WebView2 (processo  <-  avviato da):'
$proc = @(Get-CimInstance Win32_Process)
$nomePerId = @{}
foreach ($p in $proc) { $nomePerId[[int]$p.ProcessId] = $p.Name }
$edge = @($proc | Where-Object { $_.Name -eq 'msedge.exe' -or $_.Name -eq 'msedgewebview2.exe' })
if ($edge.Count -eq 0) {
    Out-Riga '  Nessun processo di Edge o WebView2 in esecuzione.'
} else {
    $edge | ForEach-Object {
        $padre = $nomePerId[[int]$_.ParentProcessId]
        if (-not $padre) { $padre = '(processo già chiuso)' }
        "{0}  <-  {1}" -f $_.Name, $padre
    } | Group-Object | Sort-Object Count -Descending | ForEach-Object {
        Out-Riga ("  {0,3} x  {1}" -f $_.Count, $_.Name)
    }
    Out-Riga '  (msedge <- msedge sono processi figli; conta chi avvia il primo della catena)'
}

# ------------------------------------------------------------------ AVVIO AUTOMATICO
Out-Titolo 'AVVIO AUTOMATICO'
$SA = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
function Out-AvvioReg([string]$Chiave, [string]$Approvato) {
    $valori = Get-ValoriChiave $Chiave
    $approvati = Get-ValoriChiave $Approvato
    foreach ($n in @($valori.Keys | Where-Object { $_ })) {
        $ap = $approvati[$n]   # primo byte dispari = disattivato da Gestione attività
        $stato = if ($ap -is [byte[]] -and $ap.Length -gt 0 -and ($ap[0] -band 1)) { 'DISATTIVATO' } else { 'attivo     ' }
        Out-Riga ("  [{0}] {1} = {2}" -f $stato, $n, $valori[$n])
    }
}
Out-Riga 'Tutti gli utenti:'
Out-AvvioReg 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' "HKEY_LOCAL_MACHINE\$SA\Run"
Out-AvvioReg 'HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' "HKEY_LOCAL_MACHINE\$SA\Run32"
Out-Riga "Utente corrente ($env:USERNAME):"
Out-AvvioReg 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run' "HKEY_CURRENT_USER\$SA\Run"
Out-Riga 'Cartelle Esecuzione automatica:'
foreach ($cart in @([Environment]::GetFolderPath('CommonStartup'), [Environment]::GetFolderPath('Startup'))) {
    Get-ChildItem -LiteralPath $cart -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' } |
        ForEach-Object { Out-Riga "  $($_.FullName)" }
}
Out-Riga 'App dello Store con avvio automatico (utente corrente):'
$sad = 'Registry::HKEY_CURRENT_USER\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
Get-ChildItem -LiteralPath $sad -ErrorAction SilentlyContinue | ForEach-Object {
    $pkg = $_.PSChildName
    Get-ChildItem -LiteralPath $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
        $st = $_.GetValue('State')
        if ($null -ne $st) {
            $txt = switch ([int]$st) { 2 { 'attivo     ' } 4 { 'attivo (criterio)' } default { 'disattivato' } }
            Out-Riga ("  [{0}] {1} > {2}" -f $txt, $pkg, $_.PSChildName)
        }
    }
}

Out-Riga ''
Out-Riga 'Servizi ad avvio automatico fuori da C:\Windows (produttore, browser, Office, ecc.):'
Get-CimInstance Win32_Service -Filter "StartMode='Auto'" |
    Where-Object { $_.PathName -and $_.PathName -notmatch '(?i)\\Windows\\(system32|syswow64|servicing|microsoft\.net)' } |
    Sort-Object Name | ForEach-Object { Out-Riga ("  {0,-34} {1,-8} {2}" -f $_.Name, $_.State, $_.DisplayName) }

Out-Riga ''
Out-Riga 'Attività pianificate attive non di Windows:'
Get-ScheduledTask -ErrorAction SilentlyContinue |
    Where-Object { $_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\Windows\*' } |
    Sort-Object TaskPath, TaskName | ForEach-Object { Out-Riga ("  {0}{1}   [{2}]" -f $_.TaskPath, $_.TaskName, $_.State) }

# ------------------------------------------------------------------ TELEMETRIA E SERVIZI
Out-Titolo 'SERVIZI CONTROLLATI'
# I servizi che Temperino spegne, più alcuni di riferimento (aggiornamenti, Defender, browser, stampa, touch)
$servizi = $TemperinoServizi + @('WSearch', 'SysMain', 'wuauserv', 'UsoSvc', 'WinDefend', 'edgeupdate', 'edgeupdatem',
           'MicrosoftEdgeElevationService', 'ClickToRunSvc', 'Spooler', 'SensorService', 'TabletInputService',
           'bthserv', 'WerSvc', 'lfsvc', 'DoSvc')
foreach ($n in $servizi) {
    $s = Get-Service -Name $n -ErrorAction SilentlyContinue
    if ($s) {
        $avvio = [string]$s.StartType
        if ($avvio -eq 'Automatic' -and (Get-Valore "HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\$n" 'DelayedAutostart') -eq 1) { $avvio = 'Auto-ritard' }
        Out-Riga ("  {0,-32} {1,-9} {2,-11} {3}" -f $n, $s.Status, $avvio, $s.DisplayName)
    }
    else    { Out-Riga ("  {0,-32} (non presente)" -f $n) }
}

Out-Titolo 'ATTIVITÀ PIANIFICATE DI RACCOLTA DATI'
foreach ($a in $TemperinoAttivita) {
    $t = Get-Attivita $a
    Out-Riga ("  {0,-15} {1}" -f $(if ($t) { [string]$t.State } else { '(non presente)' }), $a)
}

# ------------------------------------------------------------------ CRITERI (POLICY)
Out-Titolo 'CRITERI IMPOSTATI (registro)'
$P = 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft'
'DataCollection', 'CloudContent', 'System', 'Windows Search', 'Explorer', 'AppPrivacy', 'WindowsUpdate', 'DeliveryOptimization' |
    ForEach-Object { Out-Chiave "$P\Windows\$_" }
"$P\Dsh", "$P\Edge", "$P\EdgeUpdate", 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Google\Chrome', 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Mozilla\Firefox' |
    ForEach-Object { Out-Chiave $_ }

Out-Titolo 'MICROSOFT DEFENDER'
try {
    $mp = Get-MpComputerStatus -ErrorAction Stop
    $pr = Get-MpPreference -ErrorAction Stop
    Out-Riga "Modalità:                     $($mp.AMRunningMode)"
    Out-Riga "Protezione in tempo reale:    $($mp.RealTimeProtectionEnabled)"
    Out-Riga "Protezione anti-manomissione: $($mp.IsTamperProtected)"
    Out-Riga ("Firme aggiornate il:          {0:dd/MM/yyyy HH:mm}" -f $mp.AntivirusSignatureLastUpdated)
    Out-Riga "App indesiderate (PUA):       $($pr.PUAProtection)   (0 = no, 1 = blocca, 2 = solo controllo)"
    Out-Riga "Protezione cloud (MAPS):      $($pr.MAPSReporting)   (resta attiva: serve alla sicurezza)"
} catch { Out-Riga 'Defender: stato non leggibile' }

Out-Titolo 'ULTIMI AGGIORNAMENTI INSTALLATI'
Get-HotFix -ErrorAction SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 5 |
    ForEach-Object { Out-Riga ("  {0,-12} {1,-16} {2:dd/MM/yyyy}" -f $_.HotFixID, $_.Description, $_.InstalledOn) }

# ------------------------------------------------------------------ ONEDRIVE
Out-Titolo 'ONEDRIVE (obiettivo: nessuna traccia)'
$trovato = 0
$tracce = Get-TracceOneDrive
function Out-Traccia([string]$Testo) { Out-Riga "  [PRESENTE] $Testo"; $script:trovato++ }
Get-Process -Name $tracce.Processi -ErrorAction SilentlyContinue | ForEach-Object { Out-Traccia "processo in esecuzione: $($_.Name)" }
# Programmi installati: letti una volta sola, servono qui e nella sezione PROGRAMMI INSTALLATI
$programmi = @(Get-ItemProperty -Path $TemperinoChiaviProgrammi -ErrorAction SilentlyContinue)
$programmi | Where-Object { $_.DisplayName -like 'Microsoft OneDrive*' } | ForEach-Object { Out-Traccia "installato: $($_.DisplayName) $($_.DisplayVersion)" }
$tracce.Programma + $tracce.Documenti + $tracce.Setup | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Out-Traccia $_ }
Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'OneDrive*' } | ForEach-Object { Out-Traccia "attività pianificata: $($_.TaskName)" }
(Get-ValoriChiave 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run').Keys | Where-Object { $_ -like 'OneDrive*' } | ForEach-Object { Out-Traccia "avvio utente corrente: $_" }
# Profilo predefinito (modello dei nuovi account): aperto in sola lettura e richiuso subito
$defVerificato = Mount-RegistroUtente 'OTT_Stato' (Join-Path (Get-ProfiloPredefinito) 'NTUSER.DAT')
if ($defVerificato) {
    foreach ($sub in 'Run', 'RunOnce') {
        (Get-ValoriChiave "HKEY_USERS\OTT_Stato\Software\Microsoft\Windows\CurrentVersion\$sub").Keys | Where-Object { $_ -like 'OneDrive*' } | ForEach-Object { Out-Traccia "profilo predefinito ($sub): $_" }
    }
    if (-not (Dismount-RegistroUtente 'OTT_Stato')) { Out-Riga '  Attenzione: il profilo predefinito è rimasto aperto: riavvia il PC prima di creare nuovi account.' }
} else {
    Out-Riga '  [NON VERIFICABILE] profilo predefinito: il suo registro non si è aperto'
}
Out-Riga ("  Criterio DisableFileSyncNGSC: {0}" -f (Format-Valore (Get-Valore 'HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\OneDrive' 'DisableFileSyncNGSC') '(non impostato)'))
if ($trovato -gt 0)      { Out-Riga "  Tracce trovate: $trovato" }
elseif ($defVerificato)  { Out-Riga '  Nessuna traccia di OneDrive.' }
else                     { Out-Riga '  Nessuna traccia trovata, ma il profilo predefinito non è stato verificato.' }

# ------------------------------------------------------------------ APP
Out-Titolo "APP DELLO STORE RIMASTE PER L'UTENTE $env:USERNAME"
$tutteApp = @(Get-AppxPackage)   # letto una volta sola: su PC lenti richiede alcuni secondi
$mie = @($tutteApp | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable } | Sort-Object Name)
Out-Riga "Totale: $($mie.Count)"
$mie | ForEach-Object { Out-Riga ("  {0,-58} {1}" -f $_.Name, $_.Version) }

Out-Titolo 'APP CHE RICEVERÀ OGNI NUOVO ACCOUNT (preinstallate nel sistema)'
$nomiMie = @($tutteApp | ForEach-Object { $_.Name })
try {
    $prov = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Sort-Object DisplayName)
    Out-Riga "Totale: $($prov.Count)"
    $prov | ForEach-Object {
        $segno = if ($nomiMie -contains $_.DisplayName) { '   ' } else { ' ! ' }
        Out-Riga ("{0} {1}" -f $segno, $_.DisplayName)
    }
    Out-Riga ''
    Out-Riga ' ! = tolta all''utente corrente ma ancora presente per i nuovi account'
    Out-Riga '     (con l''opzione "Nuovi account: app come Ammin." Temperino le toglie)'
} catch { Out-Riga 'Elenco non leggibile: serve PowerShell come amministratore.' }

Out-Titolo 'PROGRAMMI INSTALLATI (desktop)'
$programmi |
    Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 -and -not $_.ParentKeyName } |
    Sort-Object DisplayName -Unique |
    ForEach-Object { Out-Riga ("  {0,-58} {1}" -f $_.DisplayName, $_.DisplayVersion) }

# ------------------------------------------------------------------ SALVATAGGIO
$file    = New-NomeRapporto 'Controllo'
$fileApp = Join-Path (Get-CartellaRapporti) ('App-{0}_{1}.txt' -f $env:USERNAME, $env:COMPUTERNAME)
$utf8bom = New-Object System.Text.UTF8Encoding($true)
[IO.File]::WriteAllText($file, $Testo.ToString(), $utf8bom)
[IO.File]::WriteAllText($fileApp, (($mie | ForEach-Object { $_.Name }) -join "`r`n"), $utf8bom)

Write-Host ''
Write-Host "Elenco app: $fileApp" -ForegroundColor Green
Open-Rapporto $file
