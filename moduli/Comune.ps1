<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <https://www.gnu.org/licenses/>.

    ---------------------------------------------------------------------
    Comune.ps1: parte comune a menu e moduli.
      - catalogo delle opzioni e valori predefiniti
      - elenchi di attività pianificate e servizi (gli stessi per OTTIMIZZA e CONTROLLA)
      - funzioni di impostazioni, rapporti, stato del PC, registro di Windows
      - Invoke-Modifica: lo schema unico simula / applica / annota / conta di ogni modifica
    Le funzioni del rapporto usano le variabili del modulo che le carica:
      $Log (StringBuilder), $FileLog, $Registro, $Conteggio, $Simula, $Radice
#>

$TemperinoVersione         = '1.3'
$TemperinoVersioneGUI      = '1.0 RC'     # interfaccia grafica (gui\TemperinoGUI.ps1)
$TemperinoRadice           = Split-Path $PSScriptRoot -Parent
$TemperinoDati             = Join-Path $env:ProgramData 'Temperino'
$TemperinoFileImpostazioni = Join-Path $TemperinoRadice 'Impostazioni.json'
$TemperinoFileStato        = Join-Path $TemperinoDati 'stato.json'
$TemperinoMemo             = @{ Rapporti = $null; InizioSezione = -1 }   # valori ricordati durante l'esecuzione

# Gruppo, Chiave, Tipo (SiNo | Ora), Predefinito, Titolo (breve), Nota (una riga), Attenzione (non si annulla / da valutare)
$Catalogo = @(
    # ---------------- WINDOWS (vale per tutto il PC) ----------------
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Telemetria';              Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Telemetria al minimo';              Nota = 'dati diagnostici, pubblicità, cronologia attività, feedback' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'AttivitaPianificate';     Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Attività di raccolta dati';         Nota = 'attività pianificate che inviano dati a Microsoft' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Servizi';                 Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Servizi inutili spenti';            Nota = 'telemetria, Xbox, mappe, demo negozio, Insider, fax' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'WidgetCopilotRicerca';    Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Niente widget, Copilot e Bing';     Nota = 'niente notizie, Copilot e risultati web nella ricerca' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'AppInBackground';         Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'App dello Store ferme se chiuse';   Nota = 'meno RAM; le app chiuse non mandano notifiche' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Edge';                    Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Edge non resta in memoria';         Nota = 'niente avvio anticipato né esecuzione dopo la chiusura' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Chrome';                  Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Chrome non resta in memoria';       Nota = 'niente esecuzione dopo la chiusura né statistiche' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Firefox';                 Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Firefox senza telemetria';          Nota = 'niente telemetria, studi e agente browser predefinito' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'WindowsUpdate';           Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Orario attivo di Windows Update';   Nota = 'nessun riavvio automatico in orario di lezione' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'OraInizio';               Tipo = 'Ora';  Predefinito = 7;      Attenzione = $false; Titolo = '   orario attivo: inizio';          Nota = 'ora da 0 a 23' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'OraFine';                 Tipo = 'Ora';  Predefinito = 19;     Attenzione = $false; Titolo = '   orario attivo: fine';            Nota = 'ora da 0 a 23 (massimo 18 ore dopo l''inizio)' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'BloccaVersione';          Tipo = 'SiNo'; Predefinito = $false; Attenzione = $true;  Titolo = 'Blocca la versione di Windows';     Nota = 'solo aggiornamenti mensili; da sbloccare prima della fine supporto' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'RecapitoSoloInternet';    Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Aggiornamenti solo da Internet';    Nota = 'nessuno scambio di aggiornamenti tra i PC della rete' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'Energia';                 Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Avvio rapido e ibernazione spenti'; Nota = 'avvio sempre pulito, libera spazio sul disco' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'IndicizzazioneABatteria'; Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Indicizzazione ferma a batteria';   Nota = 'meno lavoro del disco quando il PC va a batteria' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'DefenderPUA';             Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Defender blocca app indesiderate';  Nota = 'protezione PUA attiva: più sicurezza' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'AppNuoviAccount';         Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $true;  Titolo = 'Nuovi account: app come Ammin.';    Nota = 'toglie ai nuovi account le app già tolte all''Amministratore' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'OneDriveRimozione';       Tipo = 'SiNo'; Predefinito = $false; Attenzione = $true;  Titolo = 'Elimina OneDrive';                  Nota = 'disinstalla, blocca e cancella OneDrive per tutti gli account' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'IndicizzazioneOff';       Tipo = 'SiNo'; Predefinito = $false; Attenzione = $false; Titolo = 'Ricerca di Windows spenta';         Nota = 'meno carico, ma la ricerca dei file diventa lenta' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'SysMainOff';              Tipo = 'SiNo'; Predefinito = $false; Attenzione = $false; Titolo = 'SysMain spento';                    Nota = 'di solito meglio acceso: velocizza l''apertura dei programmi' }
    [pscustomobject]@{ Gruppo = 'Windows'; Chiave = 'PuliziaComponenti';       Tipo = 'SiNo'; Predefinito = $false; Attenzione = $false; Titolo = 'Pulizia componenti (DISM)';         Nota = 'libera spazio; 10-30 minuti, utile prima di un''immagine' }
    # ---------------- ACCOUNT (Amministratore, nuovi account, account scelti) ----------------
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'Privacy';                 Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Privacy dell''account';             Nota = 'ID pubblicità, esperienze personalizzate, dati di tastiera e penna' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'Suggerimenti';            Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Niente suggerimenti e pubblicità';  Nota = 'app suggerite, consigli, contenuti promozionali' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'StartRicerca';            Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Start e ricerca puliti';            Nota = 'niente Bing, Copilot e file recenti nel menu Start' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'RicercaSoloIcona';        Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Ricerca solo come icona';           Nota = 'più spazio sulla barra delle applicazioni' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'EsploraRisorse';          Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Esplora file più chiaro';           Nota = 'apre "Questo PC", mostra le estensioni, niente file recenti' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'EffettiVisivi';           Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Effetti visivi ridotti';            Nota = 'niente animazioni, trasparenze e ombre: PC più reattivo' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'AppInBackground';         Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'App ferme anche per l''utente';     Nota = 'stesso blocco del sistema, impostato anche nell''account' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'BarraGiochi';             Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Barra giochi spenta';               Nota = 'niente Win+G e registrazione dei giochi' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'Office';                  Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Office senza telemetria';           Nota = 'telemetria, sondaggi e LinkedIn disattivati' }
    [pscustomobject]@{ Gruppo = 'Account'; Chiave = 'AvvioEdge';               Tipo = 'SiNo'; Predefinito = $true;  Attenzione = $false; Titolo = 'Edge non parte all''accesso';       Nota = 'toglie l''avvio automatico di Edge' }
)


# Attività pianificate di raccolta dati: OTTIMIZZA le disattiva, CONTROLLA ne mostra lo stato
$TemperinoAttivita = @(
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser',
    '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser Exp',
    '\Microsoft\Windows\Application Experience\ProgramDataUpdater',
    '\Microsoft\Windows\Application Experience\MareBackup',
    '\Microsoft\Windows\Autochk\Proxy',
    '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator',
    '\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
    '\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask',
    '\Microsoft\Windows\Device Information\Device',
    '\Microsoft\Windows\Device Information\Device User',
    '\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector',
    '\Microsoft\Windows\Feedback\Siuf\DmClient',
    '\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload',
    '\Microsoft\Windows\Flighting\FeatureConfig\UsageDataReporting',
    '\Microsoft\Windows\Maps\MapsToastTask',
    '\Microsoft\Windows\Maps\MapsUpdateTask',
    '\Microsoft\Windows\Shell\FamilySafetyMonitor',
    '\Microsoft\Windows\Shell\FamilySafetyRefreshTask',
    '\Microsoft\Windows\Windows Error Reporting\QueueReporting',
    '\Microsoft\Windows\Windows Media Sharing\UpdateLibrary',
    '\Microsoft\XblGameSave\XblGameSaveTask',
    '\Microsoft\Office\OfficeTelemetryAgentLogOn2016',
    '\Microsoft\Office\OfficeTelemetryAgentFallBack2016'
)

# Servizi che OTTIMIZZA disattiva (CONTROLLA li mostra insieme ad altri di riferimento)
$TemperinoServizi = @('DiagTrack', 'dmwappushservice', 'MapsBroker', 'RetailDemo', 'XblAuthManager', 'XblGameSave',
                      'XboxNetApiSvc', 'XboxGipSvc', 'WpcMonSvc', 'wisvc', 'Fax', 'WMPNetworkSvc')

# Tipo di avvio dei servizi nella sintassi di sc.exe (usato dal fallback e da Annulla)
$TemperinoModiSc = @{ Automatic = 'auto'; Manual = 'demand'; Disabled = 'disabled' }

# Programmi installati: le tre chiavi Uninstall (per tutti, 32 bit, utente corrente)
$TemperinoChiaviProgrammi = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'

# Versione di Windows e avvisi sull'edizione (per menu e moduli)
$TemperinoCV = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$TemperinoAvvisi = @(
    if ([int]$TemperinoCV.CurrentBuild -lt 22000) { 'Temperino è pensato per Windows 11: alcune impostazioni potrebbero non avere effetto.' }
    if ($TemperinoCV.EditionID -like 'Core*') { 'Windows Home ignora molti criteri (policy): il risultato sarà parziale.' }
)

# ============================== IMPOSTAZIONI ==============================

# Legge le scelte: valori predefiniti, sostituiti da quelli salvati in Impostazioni.json (se non -Predefiniti)
function Get-Opzioni([string]$Gruppo, [switch]$Predefiniti) {
    $salvate = $null
    if (-not $Predefiniti) { $salvate = (Read-Json $TemperinoFileImpostazioni).$Gruppo }
    $r = [ordered]@{}
    foreach ($c in ($Catalogo | Where-Object { $_.Gruppo -eq $Gruppo })) {
        $v = if ($salvate -and ($salvate.PSObject.Properties.Name -contains $c.Chiave)) { $salvate.($c.Chiave) } else { $c.Predefinito }
        $r[$c.Chiave] = if ($c.Tipo -eq 'SiNo') { [bool]$v } else { [int]$v }
    }
    $r
}

# Salva le scelte; restituisce un testo di errore, oppure stringa vuota se tutto va bene
function Save-Opzioni([System.Collections.IDictionary]$Windows, [System.Collections.IDictionary]$Account) {
    $obj = [ordered]@{ Programma = 'Temperino'; Versione = $TemperinoVersione; Windows = $Windows; Account = $Account }
    try { Write-Json $TemperinoFileImpostazioni $obj; '' }
    catch { "Impossibile salvare in $TemperinoFileImpostazioni (chiavetta protetta da scrittura o cartella di sola lettura?). Dettaglio: $($_.Exception.Message)" }
}

# File JSON: lettura ($null se manca o è rovinato) e scrittura in UTF-8 senza BOM
function Read-Json([string]$File) {
    try { Get-Content -LiteralPath $File -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { $null }
}
function Write-Json([string]$File, $Oggetto) {
    [IO.File]::WriteAllText($File, ($Oggetto | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
}

# ============================== RAPPORTI E STATO ==============================

# Cartella dei rapporti: accanto al programma (comoda su chiavetta); se non scrivibile, sul Desktop.
# Il controllo si fa una volta sola per esecuzione.
function Get-CartellaRapporti {
    if (-not $TemperinoMemo.Rapporti) {
        $c = Join-Path $TemperinoRadice 'Rapporti'
        try {
            [void][IO.Directory]::CreateDirectory($c)
            $prova = Join-Path $c '.prova-scrittura'
            [IO.File]::WriteAllText($prova, '')
            Remove-Item -LiteralPath $prova -Force
        } catch {
            $c = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Temperino-Rapporti'
            [void][IO.Directory]::CreateDirectory($c)
        }
        $TemperinoMemo.Rapporti = $c
    }
    $TemperinoMemo.Rapporti
}

# Nome del rapporto: <Tipo>_<PC>_<data-ora>.txt nella cartella Rapporti (con i secondi: due rapporti
# dello stesso minuto non si mescolano)
function New-NomeRapporto([string]$Tipo) {
    Join-Path (Get-CartellaRapporti) ('{0}_{1}_{2:yyyyMMdd-HHmmss}.txt' -f $Tipo, $env:COMPUTERNAME, (Get-Date))
}

# Apre il rapporto nel Blocco note (se non -NonAprire)
function Open-Rapporto([string]$File) {
    Write-Host ''
    Write-Host "Rapporto salvato: $File" -ForegroundColor Green
    if (-not $NonAprire) { Start-Process notepad.exe -ArgumentList "`"$File`"" }
}

# Stato del PC (date dei passi fatti): sta in C:\ProgramData\Temperino, perché riguarda questo PC
function Get-StatoTemperino { Read-Json $TemperinoFileStato }

# Annota nel file di stato la data di un passo fatto (UltimoControllo, UltimaProva, UltimaOttimizzazione)
function Set-StatoTemperino([string]$Campo) {
    [void][IO.Directory]::CreateDirectory($TemperinoDati)
    $s = [ordered]@{}
    $vecchio = Get-StatoTemperino
    if ($vecchio) { foreach ($p in $vecchio.PSObject.Properties) { $s[$p.Name] = $p.Value } }
    $s[$Campo] = (Get-Date).ToString("yyyy-MM-dd'T'HH:mm:ss", [Globalization.CultureInfo]::InvariantCulture)
    $s['Versione'] = $TemperinoVersione
    Write-Json $TemperinoFileStato $s
}

# ============================== FUNZIONI DEI MODULI ==============================

# Vero se PowerShell gira con i permessi di amministratore
function Test-Amministratore {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Scrive a schermo e nel rapporto .txt
function Write-Log {
    param([Parameter(Position = 0)][string]$Testo = '', [string]$ForegroundColor = 'Gray')
    Write-Host $Testo -ForegroundColor $ForegroundColor
    [void]$Log.AppendLine($Testo)
}

# Aggiunge al rapporto .txt (UTF-8 con BOM) quanto scritto finora e svuota il testo in memoria
function Save-Log {
    [IO.File]::AppendAllText($FileLog, $Log.ToString(), (New-Object System.Text.UTF8Encoding($true)))
    [void]$Log.Clear()
    $TemperinoMemo.InizioSezione = -1
}

# Intestazione del rapporto di un modulo
function Write-Intestazione([string]$Titolo, [string]$Dettagli) {
    Write-Log ('=' * 78)
    Write-Log ("TEMPERINO v{0}  -  {1}  -  {2:dd/MM/yyyy HH:mm}" -f $TemperinoVersione, $Titolo, (Get-Date)) -ForegroundColor Cyan
    Write-Log $Dettagli
    Write-Log ('=' * 78)
    if ($Simula) { Write-Log 'SIMULAZIONE: viene solo mostrato cosa cambierebbe.' -ForegroundColor Yellow }
}

# Elenco delle opzioni di un gruppo, come sono in questa esecuzione
function Write-OpzioniAttive([string]$Gruppo, [System.Collections.IDictionary]$Opzioni) {
    Write-Log 'Opzioni attive in questa esecuzione:'
    foreach ($c in ($Catalogo | Where-Object { $_.Gruppo -eq $Gruppo })) {
        $v = $Opzioni[$c.Chiave]
        Write-Log ("  {0,-4} {1}" -f $(if ($c.Tipo -eq 'Ora') { $v } elseif ($v) { 'SI' } else { 'no' }), $c.Titolo.Trim())
    }
}

# Chiude la sezione aperta: se non ha scritto nulla, lo dice
function Close-Sezione {
    if ($TemperinoMemo.InizioSezione -ge 0 -and $Log.Length -eq $TemperinoMemo.InizioSezione) {
        Write-Log '  (tutto già a posto)' -ForegroundColor DarkGray
    }
    $TemperinoMemo.InizioSezione = -1
}

# Apre una nuova sezione del rapporto (== Titolo ==) dopo aver chiuso la precedente
function Write-Sezione([string]$Titolo) {
    Close-Sezione
    Write-Log ''
    Write-Log "== $Titolo ==" -ForegroundColor Cyan
    $TemperinoMemo.InizioSezione = $Log.Length
}

# Riepilogo dei conteggi; "Non presenti" solo se il modulo li conta
function Write-Riepilogo([string]$Titolo, [string]$FileCsv) {
    Close-Sezione
    Write-Log ''
    Write-Log $Titolo -ForegroundColor Cyan
    Write-Log ("  Impostazioni {0}: {1}" -f $(if ($Simula) { 'da cambiare' } else { 'cambiate' }), $Conteggio.Modifiche)
    Write-Log ("  Già a posto:            {0}" -f $Conteggio.GiaOk)
    if ($Conteggio.ContainsKey('Assenti')) { Write-Log ("  Non presenti nel PC:    {0}" -f $Conteggio.Assenti) }
    Write-Log ("  Errori:                 {0}" -f $Conteggio.Errori) -ForegroundColor $(if ($Conteggio.Errori) { 'Red' } else { 'Gray' })
    if (-not $Simula -and $Registro.Count -gt 0) { Write-Log "  Registro modifiche:     $FileCsv" }
}

# Salva il registro delle modifiche (.csv), che serve ad Annulla
function Save-Registro([string]$FileCsv) {
    if (-not $Simula -and $Registro.Count -gt 0) { $Registro | Export-Csv -LiteralPath $FileCsv -NoTypeInformation -Encoding UTF8 }
}

# Annota una modifica nel registro (.csv) usato da Annulla: tipo, percorso, nome, se esisteva,
# valore e tipo precedenti, valore nuovo
function Add-Voce($Tipo, $Percorso, $Nome, $Esisteva, $Precedente, $TipoPrecedente, $Nuovo) {
    $Registro.Add([pscustomobject]@{
        Tipo = $Tipo; Percorso = $Percorso; Nome = $Nome; Esisteva = $Esisteva
        Precedente = $Precedente; TipoPrecedente = $TipoPrecedente; Nuovo = $Nuovo
    })
}

# Esegue una modifica. In simulazione la descrive soltanto; altrimenti esegue $Azione
# (che segnala i problemi con un errore) e scrive [ok] o [errore] con la stessa descrizione.
# $Azione vede le variabili della funzione che chiama Invoke-Modifica.
function Invoke-Modifica([string]$Descrizione, [scriptblock]$Azione) {
    if ($Simula) { Write-Log "  [simula] $Descrizione" -ForegroundColor Yellow; $Conteggio.Modifiche++; return }
    try {
        $null = & $Azione
        Write-Log "  [ok] $Descrizione" -ForegroundColor Green
        $Conteggio.Modifiche++
    } catch {
        Write-Log "  [errore] $Descrizione : $($_.Exception.Message)" -ForegroundColor Red
        $Conteggio.Errori++
    }
}

# Valori di registro <-> testo, per confrontarli e per scriverli nel registro .csv
# (Binary in esadecimale, MultiString separato da |, DWord anche oltre 2^31)
function ConvertTo-Testo($Valore, [string]$Tipo) {
    if ($null -eq $Valore) { return '' }
    switch ($Tipo) {
        'Binary'      { [BitConverter]::ToString([byte[]]$Valore).Replace('-', '') }
        'MultiString' { $Valore -join '|' }
        default       { [string]$Valore }
    }
}

function ConvertFrom-Testo([string]$Testo, [string]$Tipo) {
    switch ($Tipo) {
        'DWord'       { $n = [int64]$Testo; [int32]$(if ($n -gt [int32]::MaxValue) { $n - 4294967296 } else { $n }) }
        'QWord'       { [int64]$Testo }
        'Binary'      { ,[byte[]]@($Testo -split '(..)' -ne '' | ForEach-Object { [Convert]::ToByte($_, 16) }) }
        'MultiString' { ,[string[]]($Testo -split '\|') }
        default       { $Testo }
    }
}

# Legge tutti i valori di una chiave (nome -> valore) e la richiude subito:
# una chiave lasciata aperta impedisce di chiudere il registro di un account
function Get-ValoriChiave([string]$Chiave) {
    $r = [ordered]@{}
    $k = Get-Item -LiteralPath "Registry::$Chiave" -ErrorAction SilentlyContinue
    if ($k) { try { foreach ($n in $k.GetValueNames()) { $r[$n] = $k.GetValue($n, $null, 'DoNotExpandEnvironmentNames') } } finally { $k.Close() } }
    $r
}

# Scrive un valore di registro solo se diverso e annota il valore precedente.
# Se il modulo lavora sul registro di un account ($Radice), nel rapporto la radice diventa [utente].
function Set-Reg {
    param([string]$Chiave, [string]$Nome, $Valore, [string]$Tipo = 'DWord')
    $pp = "Registry::$Chiave"
    $esisteva = $false; $prec = $null; $precTipo = ''
    $k = Get-Item -LiteralPath $pp -ErrorAction SilentlyContinue
    if ($k) {
        try {
            if ($k.GetValueNames() -contains $Nome) {
                $esisteva = $true
                $precTipo = $k.GetValueKind($Nome).ToString()
                $prec = $k.GetValue($Nome, $null, 'DoNotExpandEnvironmentNames')
            }
        } finally { $k.Close() }
    }
    $precTesto  = ConvertTo-Testo $prec $precTipo
    $nuovoTesto = ConvertTo-Testo $Valore $Tipo
    if ($esisteva -and $precTipo -eq $Tipo -and $precTesto -eq $nuovoTesto) { $Conteggio.GiaOk++; return }

    $breve = if ($Radice) { $Chiave.Replace($Radice, '[utente]') } else { $Chiave }
    Invoke-Modifica ("$breve\$Nome = $nuovoTesto" + $(if ($esisteva) { "  (prima: $precTesto)" } else { '  (nuovo)' })) {
        if (-not (Test-Path -LiteralPath $pp)) { New-Item -Path $pp -Force -ErrorAction Stop | Out-Null }
        New-ItemProperty -LiteralPath $pp -Name $Nome -Value $Valore -PropertyType $Tipo -Force -ErrorAction Stop | Out-Null
        Add-Voce 'Reg' $breve $Nome $esisteva $precTesto $precTipo $nuovoTesto
    }
}

# Più valori DWord nella stessa chiave: tabella ordinata nome = valore
function Set-Dword([string]$Chiave, [System.Collections.IDictionary]$Valori) {
    foreach ($n in $Valori.Keys) { Set-Reg $Chiave $n $Valori[$n] 'DWord' }
}

# Attività pianificata dal percorso completo (\Cartella\Nome); $null se non c'è
function Get-Attivita([string]$Completo) {
    $i = $Completo.LastIndexOf('\')
    Get-ScheduledTask -TaskPath $Completo.Substring(0, $i + 1) -TaskName $Completo.Substring($i + 1) -ErrorAction SilentlyContinue
}

# Cartella del profilo predefinito (modello dei nuovi account)
function Get-ProfiloPredefinito {
    [Environment]::ExpandEnvironmentVariables((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList').Default)
}

# Dove OneDrive lascia tracce. Programma: si cancella sempre. Documenti: cartelle degli utenti, solo se vuote.
function Get-TracceOneDrive {
    $t = @{
        Processi  = 'OneDrive', 'OneDriveSetup', 'FileCoAuth', 'OneDriveStandaloneUpdater'
        Programma = @("$env:ProgramFiles\Microsoft OneDrive", "$env:ProgramData\Microsoft OneDrive", "$env:SystemDrive\OneDriveTemp")
        Documenti = @()
        Setup     = @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe")
    }
    if (${env:ProgramFiles(x86)}) { $t.Programma += "${env:ProgramFiles(x86)}\Microsoft OneDrive" }
    foreach ($u in (Get-ChildItem -LiteralPath "$env:SystemDrive\Users" -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($u.Name -in 'Public', 'All Users', 'Default User') { continue }
        $t.Programma += Join-Path $u.FullName 'AppData\Local\Microsoft\OneDrive'
        $t.Documenti += Join-Path $u.FullName 'OneDrive'
    }
    $t
}

# Apre il registro di un account (NTUSER.DAT) con un nome fisso.
# Se il nome è rimasto aperto da un'esecuzione interrotta, prima lo chiude.
# Restituisce $true se il registro è aperto.
function Mount-RegistroUtente([string]$Nome, [string]$FileDat) {
    if (Test-Path -LiteralPath "Registry::HKEY_USERS\$Nome") { Dismount-RegistroUtente $Nome | Out-Null }
    if (Test-Path -LiteralPath "Registry::HKEY_USERS\$Nome") { return $false }
    & reg.exe load "HKU\$Nome" "$FileDat" 2>&1 | Out-Null
    $LASTEXITCODE -eq 0
}

# Chiude il registro di un account; restituisce $true se ci riesce
function Dismount-RegistroUtente([string]$Nome) {
    for ($t = 1; $t -le 3; $t++) {
        [gc]::Collect()
        [gc]::WaitForPendingFinalizers()
        Start-Sleep -Milliseconds (500 * $t)
        & reg.exe unload "HKU\$Nome" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { return $true }
    }
    $false
}
