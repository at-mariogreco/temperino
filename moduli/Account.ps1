<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.
    Licenza: GNU GPL versione 3 o successiva (vedi LICENSE.txt). Nessuna garanzia.

    Account.ps1 - modulo Account: ottimizzazioni del registro dei singoli utenti.
    Di solito lo avvia il menu (Temperino.bat). Parametri:
      -Tutti              account corrente (Amministratore) + PROFILO PREDEFINITO, cioè il modello
                          da cui Windows crea i nuovi account: chi nasce dopo eredita tutto
      -SoloEsistenti      chiede quale account già esistente sistemare (es. Alunno)
      (nessuno dei due)   chiede su quale account lavorare, tra tutti
      -Simula             mostra cosa cambierebbe, senza toccare nulla
      -FileLog <percorso> rapporto .txt (predefinito: cartella Rapporti); se esiste, si aggiunge in fondo
      -NonAprire          non apre il rapporto alla fine
      -Account <nome>     con -SoloEsistenti: lavora su quell'account senza chiedere (interfaccia grafica)

    Registro delle modifiche (valori precedenti compresi), uno per account:
      C:\ProgramData\Temperino\Modifiche-Account-<nome>-<data>.csv

    Cosa cambia per chi usa il PC (in parole semplici):
      - niente suggerimenti, pubblicità e app "consigliate" in Start, Impostazioni e schermata di blocco
      - niente risultati web/Bing nella ricerca di Windows (restano app, file e impostazioni)
      - niente file recenti in Start e in Esplora file (utile su PC condivisi)
      - niente animazioni, trasparenze e ombre (il PC risponde prima; i caratteri restano smussati)
      - niente barra giochi (Win+G) e registrazione dei giochi
      - Edge non parte all'accesso
      - se "Elimina OneDrive" è attivo: OneDrive non si installa nei nuovi account

    Nota: al primo accesso di un nuovo account Windows può reimpostare alcuni valori
    (effetti visivi, ricerca). Per questo, dopo il primo accesso, si usa il menu [4].
#>
[CmdletBinding()]
param(
    [switch]$Simula,
    [switch]$Tutti,
    [switch]$SoloEsistenti,
    [string]$FileLog,
    [switch]$NonAprire,
    [string]$Account
)

# Catalogo, elenchi e funzioni comuni
. (Join-Path $PSScriptRoot 'Comune.ps1')
$Opzioni = Get-Opzioni 'Account'
# OneDrive segue la scelta "Elimina OneDrive" del gruppo Windows
$Opzioni['OneDrive'] = (Get-Opzioni 'Windows').OneDriveRimozione
$NomeHive   = 'OTT_Utente'
$AvvioTolti = New-Object System.Collections.Generic.List[string]   # in simulazione: voci che verrebbero tolte
$Radice     = ''
$Log        = New-Object System.Text.StringBuilder

# Toglie i valori di una chiave Run il cui nome corrisponde al modello
function Remove-Avvio([string]$Chiave, [string]$Modello, [string]$Etichetta = 'avvio automatico tolto') {
    $valori = Get-ValoriChiave $Chiave
    foreach ($n in @($valori.Keys | Where-Object { $_ -like $Modello })) {
        Invoke-Modifica "${Etichetta}: $n" {
            Remove-ItemProperty -LiteralPath "Registry::$Chiave" -Name $n -ErrorAction Stop
            Add-Voce 'RegTolto' $Chiave.Replace($Radice, '[utente]') $n $true ([string]$valori[$n]) 'String' ''
        }
        if ($Simula) { $AvvioTolti.Add($n) }
    }
}

# Tutte le impostazioni, applicate al registro che inizia da $Radice
function Invoke-Impostazioni {
    $R   = $Radice
    $CV  = "$R\Software\Microsoft\Windows\CurrentVersion"
    $ADV = "$CV\Explorer\Advanced"

    if ($Opzioni.Privacy) {
        Write-Sezione 'Privacy'
        Set-Dword "$CV\AdvertisingInfo" ([ordered]@{ Enabled = 0 })
        Set-Dword "$CV\Privacy"         ([ordered]@{ TailoredExperiencesWithDiagnosticDataEnabled = 0 })
        Set-Dword "$R\Software\Microsoft\Siuf\Rules" ([ordered]@{ NumberOfSIUFInPeriod = 0 })
        # La penna e il riconoscimento della scrittura continuano a funzionare: si ferma solo l'invio dei dati
        Set-Dword "$R\Software\Microsoft\InputPersonalization" ([ordered]@{ RestrictImplicitInkCollection = 1; RestrictImplicitTextCollection = 1 })
        Set-Dword "$R\Software\Microsoft\InputPersonalization\TrainedDataStore" ([ordered]@{ HarvestContacts = 0 })
        Set-Dword "$R\Software\Microsoft\Personalization\Settings" ([ordered]@{ AcceptedPrivacyPolicy = 0 })
        Set-Dword "$R\Software\Policies\Microsoft\Windows\CloudContent" ([ordered]@{
            DisableTailoredExperiencesWithDiagnosticData = 1
            DisableWindowsSpotlightFeatures              = 1
            DisableThirdPartySuggestions                 = 1
        })
        Set-Dword $ADV ([ordered]@{ Start_TrackProgs = 0 })
    }

    if ($Opzioni.Suggerimenti) {
        Write-Sezione 'Suggerimenti e contenuti promozionali'
        Set-Dword "$CV\ContentDeliveryManager" ([ordered]@{
            ContentDeliveryAllowed              = 0
            FeatureManagementEnabled            = 0
            OemPreInstalledAppsEnabled          = 0
            PreInstalledAppsEnabled             = 0
            PreInstalledAppsEverEnabled         = 0
            SilentInstalledAppsEnabled          = 0   # niente app installate di nascosto
            SoftLandingEnabled                  = 0
            SystemPaneSuggestionsEnabled        = 0
            RotatingLockScreenEnabled           = 0
            RotatingLockScreenOverlayEnabled    = 0
            SubscribedContentEnabled            = 0
            'SubscribedContent-310093Enabled'   = 0   # schermata "benvenuto" dopo gli aggiornamenti
            'SubscribedContent-338387Enabled'   = 0
            'SubscribedContent-338388Enabled'   = 0
            'SubscribedContent-338389Enabled'   = 0   # consigli e trucchi
            'SubscribedContent-338393Enabled'   = 0
            'SubscribedContent-353694Enabled'   = 0
            'SubscribedContent-353696Enabled'   = 0
            'SubscribedContent-353698Enabled'   = 0
        })
        Set-Dword "$CV\UserProfileEngagement" ([ordered]@{ ScoobeSystemSettingEnabled = 0 })   # "completa la configurazione"
        Set-Dword "$CV\Notifications\Settings\Windows.SystemToast.Suggested" ([ordered]@{ Enabled = 0 })
        Set-Dword $ADV ([ordered]@{
            Start_IrisRecommendations      = 0
            Start_AccountNotifications     = 0
            ShowSyncProviderNotifications  = 0   # pubblicità in Esplora file
        })
    }

    if ($Opzioni.StartRicerca) {
        Write-Sezione 'Start e ricerca'
        Set-Dword "$CV\Search" ([ordered]@{ BingSearchEnabled = 0 })
        Set-Dword "$CV\SearchSettings" ([ordered]@{
            IsDynamicSearchBoxEnabled    = 0
            IsDeviceSearchHistoryEnabled = 0
            IsAADCloudSearchEnabled      = 0
            IsMSACloudSearchEnabled      = 0
        })
        Set-Dword "$R\Software\Policies\Microsoft\Windows\Explorer" ([ordered]@{ DisableSearchBoxSuggestions = 1; HideRecommendedSection = 1 })
        Set-Dword "$R\Software\Policies\Microsoft\Windows\WindowsCopilot" ([ordered]@{ TurnOffWindowsCopilot = 1 })
        Set-Dword $ADV ([ordered]@{ ShowCopilotButton = 0; Start_TrackDocs = 0 })
    }
    if ($Opzioni.RicercaSoloIcona) {
        Set-Dword "$CV\Search" ([ordered]@{ SearchboxTaskbarMode = 1 })
    }

    if ($Opzioni.EsploraRisorse) {
        Write-Sezione 'Esplora file'
        Set-Dword $ADV ([ordered]@{ LaunchTo = 1; HideFileExt = 0 })
        Set-Dword "$CV\Explorer" ([ordered]@{ ShowRecent = 0; ShowFrequent = 0 })
    }

    if ($Opzioni.EffettiVisivi) {
        Write-Sezione 'Effetti visivi (prestazioni)'
        Set-Dword "$CV\Explorer\VisualEffects" ([ordered]@{ VisualFXSetting = 3 })   # 3 = personalizzato
        Set-Reg "$R\Control Panel\Desktop" 'UserPreferencesMask' ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) 'Binary'
        Set-Reg "$R\Control Panel\Desktop" 'MenuShowDelay' '200' 'String'
        Set-Reg "$R\Control Panel\Desktop" 'FontSmoothing' '2' 'String'   # caratteri smussati: restano
        Set-Reg "$R\Control Panel\Desktop\WindowMetrics" 'MinAnimate' '0' 'String'
        Set-Dword $ADV ([ordered]@{ TaskbarAnimations = 0; ListviewAlphaSelect = 0; ListviewShadow = 0; IconsOnly = 0 })   # anteprime delle immagini: restano
        Set-Dword "$CV\Themes\Personalize" ([ordered]@{ EnableTransparency = 0 })
        Set-Dword "$R\Software\Microsoft\Windows\DWM" ([ordered]@{ EnableAeroPeek = 0 })
    }

    if ($Opzioni.AppInBackground) {
        Write-Sezione 'App in background'
        Set-Dword "$CV\BackgroundAccessApplications" ([ordered]@{ GlobalUserDisabled = 1 })
        Set-Dword "$CV\Search" ([ordered]@{ BackgroundAppGlobalToggle = 0 })
    }

    if ($Opzioni.BarraGiochi) {
        Write-Sezione 'Barra giochi'
        Set-Dword "$R\System\GameConfigStore" ([ordered]@{ GameDVR_Enabled = 0 })
        Set-Dword "$CV\GameDVR" ([ordered]@{ AppCaptureEnabled = 0 })
        Set-Dword "$R\Software\Microsoft\GameBar" ([ordered]@{ UseNexusForGameBarEnabled = 0; ShowStartupPanel = 0 })
    }

    if ($Opzioni.Office) {
        Write-Sezione 'Office'
        $OF = "$R\Software\Policies\Microsoft\Office\16.0\Common"
        Set-Dword "$OF\ClientTelemetry" ([ordered]@{ DisableTelemetry = 1; SendTelemetry = 3 })
        Set-Dword $OF                   ([ordered]@{ QMEnable = 0; LinkedIn = 0 })
        Set-Dword "$OF\Feedback"        ([ordered]@{ Enabled = 0; SurveyEnabled = 0 })
    }

    if ($Opzioni.OneDrive) {
        Write-Sezione 'OneDrive'
        Remove-Avvio "$CV\RunOnce" 'OneDrive*' 'installazione al primo accesso tolta'
        Remove-Avvio "$R\Environment" 'OneDrive*' 'variabile d''ambiente tolta'
        $ns = "$R\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
        if (Test-Path -LiteralPath "Registry::$ns") { Set-Reg $ns 'System.IsPinnedToNameSpaceTree' 0 'DWord' }
        Set-Dword "$R\Software\Policies\Microsoft\OneDrive" ([ordered]@{ DisablePersonalSync = 1 })
    }

    Write-Sezione 'Avvio automatico'
    if ($Opzioni.AvvioEdge) { Remove-Avvio "$CV\Run" 'MicrosoftEdgeAutoLaunch*' }
    if ($Opzioni.OneDrive)  { Remove-Avvio "$CV\Run" 'OneDrive*' 'avvio/installazione OneDrive tolto' }
    $resto = @((Get-ValoriChiave "$CV\Run").Keys | Where-Object { $_ -and -not $AvvioTolti.Contains($_) })
    if ($resto.Count -gt 0) { Write-Log "  Restano in avvio per questo account: $($resto -join ', ')" }
    else { Write-Log '  Nessun programma in avvio automatico per questo account.' }
}

# Apre il registro dell'account, applica, salva il registro modifiche e chiude
function Invoke-Destinazione($Dest) {
    $script:Registro  = New-Object System.Collections.Generic.List[object]
    $script:Conteggio = @{ Modifiche = 0; GiaOk = 0; Errori = 0 }
    $AvvioTolti.Clear()

    Write-Log ''
    Write-Log ('-' * 78)
    Write-Log "ACCOUNT: $($Dest.Etichetta)" -ForegroundColor Cyan
    Write-Log ('-' * 78)

    $montato = $false
    if ($Dest.Tipo -eq 'Corrente') {
        $script:Radice = 'HKEY_CURRENT_USER'
    } elseif ($Dest.Tipo -eq 'Altro' -and $Dest.Caricato) {
        $script:Radice = "HKEY_USERS\$($Dest.Sid)"
        Write-Log 'Attenzione: l''account è connesso. Alcune modifiche si vedranno dopo la sua disconnessione.' -ForegroundColor Yellow
    } else {
        $dat = Join-Path $Dest.Percorso 'NTUSER.DAT'
        if (-not (Mount-RegistroUtente $NomeHive $dat)) {
            Write-Log "  [errore] impossibile aprire $dat" -ForegroundColor Red
            Write-Log '  Se l''account è connesso, disconnettilo; se il problema resta, riavvia il PC e riprova.' -ForegroundColor Yellow
            return
        }
        $montato = $true
        $script:Radice = "HKEY_USERS\$NomeHive"
    }

    $fileCsv = Join-Path $TemperinoDati ('Modifiche-Account-{0}-{1:yyyyMMdd-HHmmss}.csv' -f $Dest.Nome, (Get-Date))
    try { Invoke-Impostazioni }
    finally {
        Save-Registro $fileCsv
        if ($montato -and -not (Dismount-RegistroUtente $NomeHive)) {
            Write-Log "ATTENZIONE: il registro dell'account è ancora aperto. Riavvia il PC prima di usarlo." -ForegroundColor Red
        }
    }
    Write-Riepilogo "Riepilogo $($Dest.Nome):" $fileCsv
}

# ============================== AVVIO ==============================
if (-not (Test-Amministratore)) {
    Write-Host 'Serve PowerShell avviato come amministratore (usa Temperino.bat).' -ForegroundColor Red
    exit 1
}
[void][IO.Directory]::CreateDirectory($TemperinoDati)

$Modo = if ($Simula) { 'Simulazione' } else { 'Ottimizzazione' }
if (-not $FileLog) { $FileLog = New-NomeRapporto "$Modo-Account" }

Write-Log ''
Write-Intestazione "$($Modo.ToUpper()) ACCOUNT" "PC: $env:COMPUTERNAME   avviato da: $env:USERNAME"
Write-OpzioniAttive 'Account' $Opzioni
Write-Log ("  {0,-4} {1}" -f $(if ($Opzioni.OneDrive) { 'SI' } else { 'no' }), 'Elimina OneDrive (dal gruppo Windows)')

# --- Destinazioni possibili ---
$mioSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value

$Corrente = [pscustomobject]@{ Etichetta = "Account corrente ($env:USERNAME)"; Tipo = 'Corrente'; Sid = $mioSid; Percorso = $env:USERPROFILE; Caricato = $true; Nome = $env:USERNAME }
$Predef   = [pscustomobject]@{ Etichetta = 'PROFILO PREDEFINITO (modello per gli account che creerai d''ora in poi)'; Tipo = 'Default'; Sid = ''; Percorso = (Get-ProfiloPredefinito); Caricato = $false; Nome = 'Predefinito' }

if ($Tutti) {
    $destinazioni = @($Corrente, $Predef)
} else {
    $scelte = @()
    if (-not $SoloEsistenti) { $scelte = @($Corrente, $Predef) }
    $altri = @(Get-CimInstance Win32_UserProfile |
        Where-Object { -not $_.Special -and $_.SID -ne $mioSid -and $_.LocalPath -and (Test-Path -LiteralPath (Join-Path $_.LocalPath 'NTUSER.DAT')) } |
        Sort-Object LocalPath)
    foreach ($p in $altri) {
        $nome  = Split-Path $p.LocalPath -Leaf
        $stato = if ($p.Loaded) { 'connesso' } else { 'disconnesso' }
        $scelte += [pscustomobject]@{ Etichetta = "Account $nome ($stato)"; Tipo = 'Altro'; Sid = $p.SID; Percorso = $p.LocalPath; Caricato = [bool]$p.Loaded; Nome = $nome }
    }
    if ($scelte.Count -eq 0) {
        Write-Host ''
        Write-Host 'Non ci sono altri account su questo PC.' -ForegroundColor Yellow
        Write-Host 'Crea l''account, fai il primo accesso, esci e poi torna a questa voce.'
        exit 0
    }
    if ($Account) {
        $destinazioni = @($scelte | Where-Object { $_.Nome -eq $Account })
        if ($destinazioni.Count -ne 1) { Write-Host "Account non trovato su questo PC: $Account" -ForegroundColor Red; exit 1 }
    } else {
        Write-Host ''
        Write-Host 'Su quale account lavorare? (meglio se l''account è disconnesso)' -ForegroundColor White
        for ($i = 0; $i -lt $scelte.Count; $i++) { Write-Host ("  [{0}] {1}" -f ($i + 1), $scelte[$i].Etichetta) }
        Write-Host '  [0] Annulla'
        $r = Read-Host 'Scelta'
        $n = 0
        if (-not [int]::TryParse($r, [ref]$n) -or $n -lt 1 -or $n -gt $scelte.Count) { Write-Host 'Nessuna modifica.'; exit 0 }
        $destinazioni = @($scelte[$n - 1])
    }
}

foreach ($d in $destinazioni) { Invoke-Destinazione $d }

Write-Log ''
if (-not $Simula) {
    if ($destinazioni.Tipo -contains 'Corrente') { Write-Log 'Account corrente: esci e rientra (o riavvia) per vedere tutto applicato.' -ForegroundColor Cyan }
    if ($destinazioni.Tipo -contains 'Default')  { Write-Log 'Profilo predefinito: gli account creati da adesso partiranno già ottimizzati.' -ForegroundColor Cyan }
}
Save-Log
if (-not $NonAprire) { Open-Rapporto $FileLog }
