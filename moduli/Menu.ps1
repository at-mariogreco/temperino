<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.
    Licenza: GNU GPL versione 3 o successiva (vedi LICENSE.txt). Nessuna garanzia.

    Menu.ps1 - menu guidato. Si avvia da Temperino.bat, che chiede i permessi di amministratore.
#>

. (Join-Path $PSScriptRoot 'Comune.ps1')
if (-not (Test-Amministratore)) {
    Write-Host 'Temperino va avviato con Temperino.bat (servono i permessi di amministratore).' -ForegroundColor Red
    Read-Host 'Premi INVIO per chiudere' | Out-Null
    exit 1
}
try { $Host.UI.RawUI.WindowTitle = "Temperino $TemperinoVersione" } catch { }

$OS = Get-CimInstance Win32_OperatingSystem

function Write-Riga([string]$Testo = '', [string]$Colore = 'Gray') { Write-Host $Testo -ForegroundColor $Colore }

function Wait-Invio { Write-Host ''; Read-Host '   Premi INVIO per tornare al menu' | Out-Null }

function Request-Riavvio {
    if ((Read-Host '    Riavviare adesso? [S/N]') -match '^[sS]') {
        & shutdown.exe /r /t 5 /c 'Temperino: riavvio per completare l''ottimizzazione'
        exit 0
    }
}

function Show-Intestazione([string]$Sottotitolo = '') {
    Clear-Host
    Write-Riga ''
    Write-Riga '   ================================================================' Cyan
    Write-Riga ("    TEMPERINO {0}  -  Windows 11 leggero per i PC della scuola" -f $TemperinoVersione) Cyan
    Write-Riga '   ================================================================' Cyan
    Write-Riga ("    PC: {0}   {1} {2}   utente: {3}" -f $env:COMPUTERNAME, $OS.Caption.Replace('Microsoft ', ''), $TemperinoCV.DisplayVersion, $env:USERNAME)
    $TemperinoAvvisi | ForEach-Object { Write-Riga "    Attenzione: $_" Yellow }
    if ($Sottotitolo) { Write-Riga ''; Write-Riga "    $Sottotitolo" White }
    Write-Riga ''
}

# Data di un passo già fatto su questo PC (dal file di stato), oppure $null
function Get-DataPasso([string]$Campo) {
    $t = (Get-StatoTemperino).$Campo
    if ($t -is [datetime]) { return $t }
    try { [datetime]::ParseExact([string]$t, "yyyy-MM-dd'T'HH:mm:ss", [Globalization.CultureInfo]::InvariantCulture) } catch { $null }
}

# Vero se manca una PROVA fatta con le impostazioni attuali
function Test-ProvaDaFare {
    $prov = Get-DataPasso 'UltimaProva'
    $imp  = (Get-Item -LiteralPath $TemperinoFileImpostazioni -ErrorAction SilentlyContinue).LastWriteTime
    -not $prov -or ($imp -and $imp -gt $prov)
}

# Vero se dopo l'ultima ottimizzazione il PC non è stato riavviato
function Test-RiavvioDaFare { $ott = Get-DataPasso 'UltimaOttimizzazione'; $ott -and $ott -gt $OS.LastBootUpTime }

# Il prossimo passo da suggerire, in base a cosa è già stato fatto su questo PC
function Get-PassoConsigliato {
    $ctrl = Get-DataPasso 'UltimoControllo'
    $ott  = Get-DataPasso 'UltimaOttimizzazione'
    if ($ott) {
        if (Test-RiavvioDaFare)            { return 'Riavvia il PC per completare l''ottimizzazione (tasto R)' }
        $imp = (Get-Item -LiteralPath $TemperinoFileImpostazioni -ErrorAction SilentlyContinue).LastWriteTime
        if ($imp -and $imp -gt $ott)       { return 'Hai cambiato le impostazioni: [2] PROVA, poi [3] OTTIMIZZA' }
        if (-not $ctrl -or $ctrl -lt $ott) { return '[1] CONTROLLA, per confrontare il PC con prima dell''ottimizzazione' }
        return 'Il PC è ottimizzato. Nuovo account? Primo accesso, uscita, poi [4]'
    }
    if (-not $ctrl)      { return '[1] CONTROLLA: fotografa il PC prima di cambiare qualcosa' }
    if (Test-ProvaDaFare) { return '[2] PROVA: guarda cosa cambierebbe, senza toccare nulla' }
    '[3] OTTIMIZZA: applica le modifiche'
}

function Show-Menu {
    Show-Intestazione
    $ott = Get-DataPasso 'UltimaOttimizzazione'
    Write-Riga ('    Stato: ' + $(if ($ott) { 'ottimizzato con Temperino il {0:dd/MM/yyyy HH:mm}' -f $ott } else { 'mai ottimizzato con Temperino' }))
    Write-Riga ''
    Write-Riga '    Primo utilizzo? Segui i passi 1, 2 e 3 nell''ordine.' White
    Write-Riga ''
    Write-Riga '    [1] CONTROLLA    fotografa lo stato del PC                 (non cambia nulla)' White
    Write-Riga '    [2] PROVA        mostra cosa cambierebbe, voce per voce    (non cambia nulla)' White
    Write-Riga '    [3] OTTIMIZZA    applica a Windows, all''Amministratore e ai nuovi account' White
    Write-Riga '    ----------------------------------------------------------------'
    Write-Riga '    [4] Account esistente   sistema un account già creato (es. Alunno)'
    Write-Riga '    [5] Impostazioni        scegli cosa fa Temperino'
    Write-Riga '    [6] Annulla             riporta Windows com''era (non gli account)'
    Write-Riga '    [7] Guida               come funziona, in breve'
    Write-Riga '    [0] Esci'
    Write-Riga ''
    Write-Riga ("    >> Passo consigliato: {0}" -f (Get-PassoConsigliato)) Green
    Write-Riga ("    Rapporti: {0}" -f (Get-CartellaRapporti)) DarkGray
    Write-Riga ''
}

function Show-Guida {
    Show-Intestazione 'GUIDA'
    Write-Riga '    COSA FA: alleggerisce Windows 11 sui PC della scuola. Spegne telemetria, pubblicità,'
    Write-Riga '    widget, programmi che restano in memoria e servizi inutili. Non tocca antivirus,'
    Write-Riga '    aggiornamenti di sicurezza, stampa, rete, touch e penna.'
    Write-Riga ''
    Write-Riga '    I TRE PASSI' White
    Write-Riga '    1 CONTROLLA  crea un rapporto sul PC: memoria, durata dell''avvio, servizi, app.'
    Write-Riga '    2 PROVA      elenca cosa verrebbe cambiato con le impostazioni scelte.'
    Write-Riga '    3 OTTIMIZZA  applica a Windows, all''account con cui sei entrato e al PROFILO'
    Write-Riga '                 PREDEFINITO, il modello da cui Windows crea i nuovi account.'
    Write-Riga '                 Poi riavvia il PC e rifai CONTROLLA per confrontare.'
    Write-Riga ''
    Write-Riga '    ALTRE VOCI' White
    Write-Riga '    4 Account esistente: per gli account già creati (es. Alunno). Fai prima il primo'
    Write-Riga '      accesso con quell''account ed esci: al primo accesso Windows reimposta alcuni valori.'
    Write-Riga '    5 Impostazioni: SI/no per ogni voce. Le scelte si salvano in Impostazioni.json,'
    Write-Riga '      accanto a Temperino.bat: se lo usi da chiavetta, valgono su tutti i PC.'
    Write-Riga '    6 Annulla: riporta registro, servizi e attività di Windows com''erano prima.'
    Write-Riga '      NON tornano: app tolte ai nuovi account, OneDrive eliminato, modifiche agli account.'
    Write-Riga ''
    Write-Riga '    Ogni voce lascia un rapporto .txt (nome del PC e data) nella cartella Rapporti.'
    Write-Riga '    Consiglio: prima di ottimizzare un PC importante, fai un''immagine del disco.'
    Write-Riga '    Temperino è software libero (GNU GPL v3), senza alcuna garanzia.'
    Wait-Invio
}

function Show-Impostazioni {
    $scelte = @{ Windows = (Get-Opzioni 'Windows'); Account = (Get-Opzioni 'Account') }
    $titoli = @{ Windows = 'WINDOWS (vale per tutto il PC)'; Account = 'ACCOUNT (Amministratore, nuovi account e account sistemati con [4])' }
    $modificato = $false
    $messaggio = ''
    while ($true) {
        Show-Intestazione 'IMPOSTAZIONI  -  scegli cosa fa Temperino'
        $voci = @()
        foreach ($g in 'Windows', 'Account') {
            Write-Riga "    $($titoli[$g])" Cyan
            foreach ($c in ($Catalogo | Where-Object { $_.Gruppo -eq $g })) {
                $voci += $c
                $v = $scelte[$g][$c.Chiave]
                if ($c.Tipo -eq 'Ora') { $val = '{0,2}' -f $v; $col = 'White' }
                elseif ($v) { $val = 'SI'; $col = 'Green' } else { $val = 'no'; $col = 'DarkGray' }
                Write-Host ('    [{0,2}] ' -f $voci.Count) -NoNewline
                Write-Host ('{0,-3}' -f $val) -ForegroundColor $col -NoNewline
                Write-Host (' {0,-34}' -f $c.Titolo) -ForegroundColor White -NoNewline
                Write-Host $(if ($c.Attenzione) { '(!) ' } else { '    ' }) -ForegroundColor Yellow -NoNewline
                Write-Host $c.Nota -ForegroundColor DarkGray
            }
            Write-Riga ''
        }
        Write-Riga '    (!) = da valutare: non si annulla o richiede attenzione nel tempo' Yellow
        Write-Riga '    numero = cambia SI/no     P = valori predefiniti     S = salva e torna     0 = torna senza salvare'
        if ($modificato) { Write-Riga '    * Ci sono modifiche non ancora salvate' Yellow }
        if ($messaggio)  { Write-Riga "    $messaggio" Yellow; $messaggio = '' }
        $r = (Read-Host '    Scelta').Trim().ToUpper()
        if ($r -eq '0') {
            if (-not $modificato -or (Read-Host '    Uscire senza salvare? [S/N]') -match '^[sS]') { return }
            continue
        }
        if ($r -eq 'S') {
            $messaggio = Save-Opzioni $scelte.Windows $scelte.Account
            if ($messaggio) { continue }
            Write-Riga '    Impostazioni salvate.' Green
            Start-Sleep -Seconds 1
            return
        }
        if ($r -eq 'P') {
            $scelte = @{ Windows = (Get-Opzioni 'Windows' -Predefiniti); Account = (Get-Opzioni 'Account' -Predefiniti) }
            $modificato = $true
            $messaggio = 'Valori predefiniti ripristinati (premi S per salvarli).'
            continue
        }
        $n = 0
        if (-not [int]::TryParse($r, [ref]$n) -or $n -lt 1 -or $n -gt $voci.Count) { continue }
        $c = $voci[$n - 1]
        $d = $scelte[$c.Gruppo]
        if ($c.Tipo -eq 'Ora') {
            $o = 0
            if (-not [int]::TryParse((Read-Host ("    {0} (0-23)" -f $c.Titolo.Trim())), [ref]$o) -or $o -lt 0 -or $o -gt 23) { $messaggio = 'Ora non valida: scrivi un numero da 0 a 23.'; continue }
            $inizio = if ($c.Chiave -eq 'OraInizio') { $o } else { $d.OraInizio }
            $fine   = if ($c.Chiave -eq 'OraFine')   { $o } else { $d.OraFine }
            $durata = ($fine - $inizio + 24) % 24
            if ($durata -lt 1 -or $durata -gt 18) { $messaggio = 'Windows accetta un orario attivo da 1 a 18 ore: controlla inizio e fine.'; continue }
            $d[$c.Chiave] = $o
        } else {
            $d[$c.Chiave] = -not $d[$c.Chiave]
            if ($d[$c.Chiave] -and $c.Attenzione) { $messaggio = "Attivato '$($c.Titolo.Trim())': $($c.Nota)" }
        }
        $modificato = $true
    }
}

function Invoke-Ottimizza {
    $win = Get-Opzioni 'Windows'
    $acc = Get-Opzioni 'Account'
    Show-Intestazione 'OTTIMIZZA  -  prima di cominciare'
    $nWin = @($Catalogo | Where-Object { $_.Gruppo -eq 'Windows' -and $_.Tipo -eq 'SiNo' -and $win[$_.Chiave] }).Count
    $nAcc = @($Catalogo | Where-Object { $_.Gruppo -eq 'Account' -and $acc[$_.Chiave] }).Count
    Write-Riga ("    Verranno applicate {0} voci a Windows e {1} voci agli account:" -f $nWin, $nAcc)
    Write-Riga ("    - account con cui sei entrato ({0})" -f $env:USERNAME)
    Write-Riga '    - PROFILO PREDEFINITO: gli account creati da adesso nasceranno già ottimizzati'
    Write-Riga ''
    $attenzione = @($Catalogo | Where-Object { $_.Attenzione -and $_.Tipo -eq 'SiNo' -and $win[$_.Chiave] })
    if ($attenzione.Count -gt 0) {
        Write-Riga '    DA SAPERE PRIMA:' Yellow
        foreach ($c in $attenzione) { Write-Riga ("    (!) {0}: {1}" -f $c.Titolo.Trim(), $c.Nota) Yellow }
        Write-Riga ''
    }
    Write-Riga '    Tutto il resto si annulla con [6]. Le voci si cambiano in [5] Impostazioni.'
    if (Test-ProvaDaFare) { Write-Riga ''; Write-Riga '    Consiglio: non hai ancora fatto [2] PROVA con queste impostazioni.' Yellow }
    Write-Riga ''
    if ((Read-Host '    Scrivi SI per ottimizzare (qualsiasi altra risposta annulla)').Trim().ToUpper() -ne 'SI') {
        Write-Riga '    Annullato: nessuna modifica.'; Wait-Invio; return
    }
    & (Join-Path $PSScriptRoot 'Windows.ps1') -ConAccount
    Set-StatoTemperino 'UltimaOttimizzazione'
    Write-Riga ''
    Write-Riga '    Ottimizzazione completata. Serve un riavvio per completare.' Green
    Request-Riavvio
}

# Avvia un modulo dopo l'intestazione e, se indicato, annota il passo nel file di stato
function Invoke-Modulo([string]$Titolo, [string]$Modulo, [hashtable]$Parametri = @{}, [string]$Passo) {
    Show-Intestazione $Titolo
    & (Join-Path $PSScriptRoot $Modulo) @Parametri
    if ($Passo) { Set-StatoTemperino $Passo }
    Wait-Invio
}

# ============================== CICLO DEL MENU ==============================
while ($true) {
    Show-Menu
    switch ((Read-Host '    Scelta').Trim().ToUpper()) {
        '1' { Invoke-Modulo 'CONTROLLA  -  sola lettura, attendi qualche secondo' 'Controlla.ps1' -Passo 'UltimoControllo' }
        '2' { Invoke-Modulo 'PROVA  -  nessuna modifica: viene solo mostrato cosa cambierebbe' 'Windows.ps1' @{ Simula = $true; ConAccount = $true } 'UltimaProva' }
        '3' { Invoke-Ottimizza }
        '4' {
            Show-Intestazione 'ACCOUNT ESISTENTE'
            Write-Riga '    Prima: fai il primo accesso con l''account ed esci (meglio se è disconnesso).'
            Write-Riga '    Le impostazioni usate sono quelle della sezione ACCOUNT in [5].'
            & (Join-Path $PSScriptRoot 'Account.ps1') -SoloEsistenti
            Wait-Invio
        }
        '5' { Show-Impostazioni }
        '6' { Invoke-Modulo 'ANNULLA  -  riporta Windows com''era prima dell''ultima ottimizzazione' 'Windows.ps1' @{ Annulla = 'Ultimo' } }
        '7' { Show-Guida }
        'R' { if (Test-RiavvioDaFare) { Request-Riavvio } }
        '0' { exit 0 }
    }
}
