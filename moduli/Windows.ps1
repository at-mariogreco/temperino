<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.
    Licenza: GNU GPL versione 3 o successiva (vedi LICENSE.txt). Nessuna garanzia.

    Windows.ps1 - modulo Windows: ottimizzazioni valide per tutto il PC.
    Di solito lo avvia il menu (Temperino.bat). Parametri:
      -Simula                 mostra cosa cambierebbe, senza toccare nulla
      (nessun parametro)      applica
      -Annulla Ultimo         riporta Windows com'era prima dell'ultima ottimizzazione
      -ConAccount             subito dopo esegue il modulo Account (Amministratore + profilo
                              predefinito) nello stesso modo, con un unico rapporto
      -FileLog <percorso>     rapporto .txt (predefinito: cartella Rapporti)
      -NonAprire              non apre il rapporto alla fine
      -SenzaDomande           risponde SI da solo alle conferme (le usa l'interfaccia grafica,
                              che le chiede prima nella finestra)

    Le opzioni si scelgono dal menu (pagina Impostazioni) e stanno in Impostazioni.json.
    Ogni modifica viene annotata, con il valore precedente, in
      C:\ProgramData\Temperino\Modifiche-Windows-<data>.csv
    e si annulla con -Annulla. Non si annullano: app tolte ai nuovi account e OneDrive eliminato.

    NON tocca: Defender (solo il blocco PUA), Windows Update (resta attivo), aggiornamenti
    dei browser e di Office, file hosts e DNS, sensori (rotazione schermo), tastiera touch
    e penna, stampa, Bluetooth.
#>
[CmdletBinding()]
param(
    [switch]$Simula,
    [string]$Annulla,
    [switch]$ConAccount,
    [string]$FileLog,
    [switch]$NonAprire,
    [switch]$SenzaDomande
)

# Catalogo, elenchi e funzioni comuni
. (Join-Path $PSScriptRoot 'Comune.ps1')
$Opzioni   = Get-Opzioni 'Windows'
$Registro  = New-Object System.Collections.Generic.List[object]
$Conteggio = @{ Modifiche = 0; GiaOk = 0; Assenti = 0; Errori = 0 }
$Log       = New-Object System.Text.StringBuilder
$Radice    = ''   # il modulo Windows lavora su tutto il PC, non sul registro di un account

$HKLM = 'HKEY_LOCAL_MACHINE'
$POL  = "$HKLM\SOFTWARE\Policies\Microsoft"
$POLW = "$POL\Windows"

# Cambia il tipo di avvio di un servizio; annota anche l'eventuale avvio ritardato (per Annulla)
function Set-Servizio([string]$Nome, [string]$Avvio) {
    $s = Get-Service -Name $Nome -ErrorAction SilentlyContinue
    if (-not $s) { $Conteggio.Assenti++; return }
    $prec = $s.StartType.ToString()
    if ($prec -eq $Avvio) { $Conteggio.GiaOk++; return }
    $ritardato = (Get-ItemProperty -LiteralPath "Registry::$HKLM\SYSTEM\CurrentControlSet\Services\$Nome" -Name 'DelayedAutostart' -ErrorAction SilentlyContinue).DelayedAutostart -eq 1
    Invoke-Modifica "servizio $Nome ($($s.DisplayName)): $prec$(if ($ritardato) { ' (ritardato)' }) -> $Avvio" {
        try { Set-Service -Name $Nome -StartupType $Avvio -ErrorAction Stop }
        catch {
            & sc.exe config $Nome start= $TemperinoModiSc[$Avvio] | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'modifica rifiutata' }
        }
        if ($Avvio -eq 'Disabled' -and $s.Status -eq 'Running') { Stop-Service -Name $Nome -Force -ErrorAction SilentlyContinue }
        Add-Voce 'Servizio' $Nome '' $true $prec $(if ($ritardato) { 'Ritardato' } else { '' }) $Avvio
    }
}

function Disable-Attivita([string]$Completo) {
    $t = Get-Attivita $Completo
    if (-not $t) { $Conteggio.Assenti++; return }
    if ($t.State -eq 'Disabled') { $Conteggio.GiaOk++; return }
    Invoke-Modifica "disattiva l'attività $Completo" {
        Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName -ErrorAction Stop | Out-Null
        Add-Voce 'Attivita' $t.TaskPath $t.TaskName $true ([string]$t.State) '' 'Disabled'
    }
}

# Toglie dal "modello" dei nuovi account le app che l'utente corrente (Amministratore) non ha più
function Sync-AppNuoviAccount {
    $protette = @(
        'Microsoft.WindowsStore', 'Microsoft.StorePurchaseApp', 'Microsoft.DesktopAppInstaller',
        'Microsoft.SecHealthUI', 'Microsoft.VCLibs*', 'Microsoft.UI.Xaml*', 'Microsoft.NET.*',
        'Microsoft.WindowsAppRuntime*', 'Microsoft.Services.Store.Engagement',
        'Microsoft.ApplicationCompatibilityEnhancements',
        '*ImageExtension', '*VideoExtension*', '*MediaExtensions'
    )
    Write-Log "  Riferimento: le app ancora presenti per l'account $env:USERNAME" -ForegroundColor Gray
    $mie = @(Get-AppxPackage | ForEach-Object { $_.Name })
    $daTogliere = @()
    foreach ($p in (Get-AppxProvisionedPackage -Online | Where-Object { $mie -notcontains $_.DisplayName })) {
        $n = $p.DisplayName
        if (@($protette | Where-Object { $n -like $_ }).Count) {
            Write-Log "  [tenuta] ${n}: tolta all'Amministratore ma necessaria al sistema (resta per i nuovi account)" -ForegroundColor DarkYellow
        } else { $daTogliere += $p }
    }
    if ($daTogliere.Count -eq 0) {
        Write-Log '  Nessuna differenza: i nuovi account riceveranno le stesse app dell''Amministratore.' -ForegroundColor Green
        $Conteggio.GiaOk++
        return
    }
    Write-Log "  App che i nuovi account riceverebbero ma l'Amministratore ha tolto:" -ForegroundColor White
    $daTogliere | ForEach-Object { Write-Log "    - $($_.DisplayName)" }
    if ($Simula) { $Conteggio.Modifiche += $daTogliere.Count; return }
    $r = if ($SenzaDomande) { 'S (confermato nella finestra)' } else { Read-Host '  Toglierle dai nuovi account? Non si annulla (si reinstallano dallo Store). [S/N]' }
    Write-Log "  Toglierle dai nuovi account? Risposta: $r"
    if ($r -notmatch '^[sS]') { Write-Log '  Saltato.' -ForegroundColor Gray; return }
    foreach ($p in $daTogliere) {
        Invoke-Modifica "rimossa per i nuovi account: $($p.DisplayName)" {
            Remove-AppxProvisionedPackage -Online -PackageName $p.PackageName -ErrorAction Stop | Out-Null
            Add-Voce 'App' $p.PackageName $p.DisplayName $true '' '' 'rimossa'
        }
    }
}

# Cancella un file o una cartella; le cartelle con dei file dentro si cancellano solo se -AncheNonVuota.
# Con -Proprieta prima prende la proprietà del file (file di sistema protetti).
function Remove-Elemento([string]$Percorso, [switch]$AncheNonVuota, [switch]$Proprieta) {
    if (-not (Test-Path -LiteralPath $Percorso)) { return }   # non c'è: niente da fare, niente da contare
    if (-not $AncheNonVuota -and (Get-Item -LiteralPath $Percorso -Force).PSIsContainer) {
        $file = @(Get-ChildItem -LiteralPath $Percorso -Recurse -Force -File -ErrorAction SilentlyContinue).Count
        if ($file) { Write-Log "  [lasciata] $Percorso contiene $file file: controllala e cancellala a mano" -ForegroundColor DarkYellow; return }
    }
    Invoke-Modifica "cancella $Percorso" {
        if ($Proprieta) {
            & takeown.exe /f "$Percorso" /a | Out-Null
            & icacls.exe "$Percorso" /grant '*S-1-5-32-544:F' | Out-Null
        }
        Remove-Item -LiteralPath $Percorso -Recurse -Force -ErrorAction Stop
        Add-Voce 'Eliminato' $Percorso '' $true '' '' ''
    }
}

function Remove-OneDrive {
    $tracce = Get-TracceOneDrive

    # 1. Criteri: OneDrive non può essere usato né reinstallarsi da solo
    Set-Dword "$POLW\OneDrive" ([ordered]@{ DisableFileSyncNGSC = 1; DisableLibrariesDefaultSaveToOneDrive = 1 })
    Set-Dword "$POL\OneDrive"  ([ordered]@{ KFMBlockOptIn = 1; PreventNetworkTrafficPreUserSignIn = 1 })

    # 2. Processi in esecuzione
    foreach ($p in @(Get-Process -Name $tracce.Processi -ErrorAction SilentlyContinue)) {
        Invoke-Modifica "chiude il processo $($p.Name)" { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
    }

    # 3. Disinstallazione delle copie registrate (per tutti e per l'utente corrente)
    $installati = @(Get-ItemProperty -Path $TemperinoChiaviProgrammi -ErrorAction SilentlyContinue |
                    Where-Object { $_.DisplayName -like 'Microsoft OneDrive*' -and $_.UninstallString })
    if ($installati.Count -eq 0) { Write-Log '  OneDrive non risulta installato.'; $Conteggio.GiaOk++ }
    foreach ($i in $installati) {
        Invoke-Modifica "disinstalla $($i.DisplayName) $($i.DisplayVersion)" {
            $cmd = [string]$i.UninstallString
            if ($cmd -notmatch '(?i)/silent') { $cmd = "$cmd /silent" }
            $pr = Start-Process -FilePath 'cmd.exe' -ArgumentList "/c `"$cmd`"" -Wait -PassThru -WindowStyle Hidden
            Add-Voce 'Disinstallato' $i.DisplayName '' $true $i.DisplayVersion '' ''
            if ($pr.ExitCode) { throw "il disinstallatore ha restituito il codice $($pr.ExitCode)" }
        }
    }

    # 4. Attività pianificate di OneDrive
    foreach ($a in @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'OneDrive*' })) {
        Invoke-Modifica "elimina l'attività $($a.TaskPath)$($a.TaskName)" {
            Unregister-ScheduledTask -TaskPath $a.TaskPath -TaskName $a.TaskName -Confirm:$false -ErrorAction Stop
            Add-Voce 'AttivitaEliminata' $a.TaskPath $a.TaskName $true '' '' ''
        }
    }

    # 5. Cartelle del programma (sempre), cartelle OneDrive degli utenti (solo se vuote) e
    # 6. file di installazione dentro Windows (da qui OneDrive si reinstallerebbe nei nuovi account)
    $tracce.Programma | ForEach-Object { Remove-Elemento $_ -AncheNonVuota }
    $tracce.Documenti | ForEach-Object { Remove-Elemento $_ }
    $tracce.Setup     | ForEach-Object { Remove-Elemento $_ -Proprieta }

    # 7. Voce OneDrive nel riquadro di Esplora file (solo se la chiave esiste)
    foreach ($c in "$HKLM\SOFTWARE\Classes\CLSID", "$HKLM\SOFTWARE\Classes\WOW6432Node\CLSID") {
        $c = "$c\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
        if (Test-Path -LiteralPath "Registry::$c") { Set-Reg $c 'System.IsPinnedToNameSpaceTree' 0 'DWord' }
    }
    Write-Log '  Nota: la voce di avvio OneDriveSetup dei singoli account la toglie il modulo Account.' -ForegroundColor Gray
}

function Invoke-Annulla {
    $f = if ($Annulla -eq 'Ultimo') {
        Get-ChildItem -Path $TemperinoDati -Filter 'Modifiche-Windows-*.csv' -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike '*annullato*' } | Sort-Object Name | Select-Object -Last 1
    } else { Get-Item -LiteralPath $Annulla -ErrorAction SilentlyContinue }
    if (-not $f) { Write-Log 'Nessun registro di modifiche da annullare.' -ForegroundColor Yellow; return }
    $voci = @(Import-Csv -LiteralPath $f.FullName -Encoding UTF8)
    [array]::Reverse($voci)
    Write-Log "Registro: $($f.Name)  -  $($voci.Count) modifiche" -ForegroundColor Cyan
    $r = if ($SenzaDomande) { 'S (confermato nella finestra)' } else { Read-Host 'Riportare tutto come prima? [S/N]' }
    Write-Log "Riportare tutto come prima? Risposta: $r"
    if ($r -notmatch '^[sS]') { Write-Log 'Annullamento saltato.'; return }
    foreach ($v in $voci) {
        try {
            switch ($v.Tipo) {
                'Reg' {
                    $pp = "Registry::$($v.Percorso)"
                    if ($v.Esisteva -eq 'False') { Remove-ItemProperty -LiteralPath $pp -Name $v.Nome -ErrorAction Stop }
                    else { New-ItemProperty -LiteralPath $pp -Name $v.Nome -Value (ConvertFrom-Testo $v.Precedente $v.TipoPrecedente) -PropertyType $v.TipoPrecedente -Force -ErrorAction Stop | Out-Null }
                    Write-Log "  [ok] $($v.Percorso)\$($v.Nome)" -ForegroundColor Green
                }
                'Servizio' {
                    # sc.exe ripristina anche l'avvio ritardato, che Set-Service non conosce
                    $rit  = $v.TipoPrecedente -eq 'Ritardato'
                    $modo = if ($rit -and $v.Precedente -eq 'Automatic') { 'delayed-auto' } else { $TemperinoModiSc[$v.Precedente] }
                    if (-not $modo) { throw "tipo di avvio non riconosciuto: $($v.Precedente)" }
                    & sc.exe config $v.Percorso start= $modo | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "sc.exe ha restituito il codice $LASTEXITCODE" }
                    Write-Log "  [ok] servizio $($v.Percorso) -> $($v.Precedente)$(if ($rit) { ' (ritardato)' })" -ForegroundColor Green
                }
                'Attivita' {
                    if ($v.Precedente -ne 'Disabled') { Enable-ScheduledTask -TaskPath $v.Percorso -TaskName $v.Nome -ErrorAction Stop | Out-Null }
                    Write-Log "  [ok] attività $($v.Percorso)$($v.Nome) riattivata" -ForegroundColor Green
                }
                'Defender' {
                    Set-MpPreference -PUAProtection ([int]$v.Precedente) -ErrorAction Stop
                    Write-Log "  [ok] Defender PUA -> $($v.Precedente)" -ForegroundColor Green
                }
                'Ibernazione' {
                    if ($v.Precedente -eq '1') { & powercfg.exe /hibernate on | Out-Null }
                    Write-Log '  [ok] ibernazione ripristinata' -ForegroundColor Green
                }
                'App'   { Write-Log "  [manuale] $($v.Nome): reinstallare dallo Store se serve" -ForegroundColor Yellow }
                default { Write-Log "  [non annullabile] $($v.Tipo): $($v.Percorso) $($v.Nome)" -ForegroundColor Yellow }
            }
        } catch {
            Write-Log "  [errore] $($v.Tipo) $($v.Percorso) $($v.Nome): $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    Rename-Item -LiteralPath $f.FullName -NewName ($f.BaseName + '-annullato.csv')
    Write-Log ''
    Write-Log 'Annullamento completato. Riavvia il PC.' -ForegroundColor Cyan
}

# ============================== AVVIO ==============================
if (-not (Test-Amministratore)) {
    Write-Host 'Serve PowerShell avviato come amministratore (usa Temperino.bat).' -ForegroundColor Red
    exit 1
}
[void][IO.Directory]::CreateDirectory($TemperinoDati)

$cv   = $TemperinoCV
$Modo = if ($Annulla) { 'Annullamento' } elseif ($Simula) { 'Simulazione' } else { 'Ottimizzazione' }
if (-not $FileLog) { $FileLog = New-NomeRapporto $(if ($ConAccount) { $Modo } else { "$Modo-Windows" }) }

Write-Intestazione "$($Modo.ToUpper()) WINDOWS" "PC: $env:COMPUTERNAME   utente: $env:USERNAME   $($cv.EditionID) $($cv.DisplayVersion) build $($cv.CurrentBuild).$($cv.UBR)"
$TemperinoAvvisi | ForEach-Object { Write-Log "ATTENZIONE: $_" -ForegroundColor Yellow }

if ($Annulla) {
    Invoke-Annulla
    Save-Log
    Open-Rapporto $FileLog
    exit 0
}

Write-Log ''
Write-OpzioniAttive 'Windows' $Opzioni
$FileRegistro = Join-Path $TemperinoDati ('Modifiche-Windows-{0:yyyyMMdd-HHmmss}.csv' -f (Get-Date))

try {
    if ($Opzioni.Telemetria) {
        Write-Sezione 'Telemetria e privacy'
        Set-Dword "$POLW\DataCollection" ([ordered]@{
            AllowTelemetry                 = 0   # minimo consentito dall'edizione
            DoNotShowFeedbackNotifications = 1
            LimitDiagnosticLogCollection   = 1
            LimitDumpCollection            = 1
            AllowDeviceNameInTelemetry     = 0
        })
        Set-Dword "$POLW\AppCompat"                 ([ordered]@{ AITEnable = 0; DisableInventory = 1 })
        Set-Dword "$POL\SQMClient\Windows"          ([ordered]@{ CEIPEnable = 0 })
        Set-Dword "$POLW\Windows Error Reporting"   ([ordered]@{ Disabled = 1 })
        Set-Dword "$POLW\AdvertisingInfo"           ([ordered]@{ DisabledByGroupPolicy = 1 })
        Set-Dword "$POLW\CloudContent" ([ordered]@{
            DisableWindowsConsumerFeatures     = 1   # niente app "suggerite" installate da sole
            DisableConsumerAccountStateContent = 1
            DisableSoftLanding                 = 1
            DisableCloudOptimizedContent       = 1
        })
        Set-Dword "$POLW\System" ([ordered]@{
            EnableActivityFeed        = 0
            PublishUserActivities     = 0
            UploadUserActivities      = 0
            AllowCrossDeviceClipboard = 0
        })
        Set-Dword "$POLW\TabletPC"                 ([ordered]@{ PreventHandwritingDataSharing = 1 })
        Set-Dword "$POLW\HandwritingErrorReports"  ([ordered]@{ PreventHandwritingErrorReports = 1 })
        Set-Dword "$POL\InputPersonalization"      ([ordered]@{ AllowInputPersonalization = 0 })
        # Solo la posizione: i SENSORI restano attivi (servono alla rotazione dello schermo)
        Set-Dword "$POLW\LocationAndSensors"       ([ordered]@{ DisableLocation = 1 })
        Set-Dword "$POLW\GameDVR"                  ([ordered]@{ AllowGameDVR = 0 })
        Set-Dword "$HKLM\SYSTEM\Maps"              ([ordered]@{ AutoUpdateEnabled = 0 })
    }

    if ($Opzioni.AttivitaPianificate) {
        Write-Sezione 'Attività pianificate di raccolta dati'
        $TemperinoAttivita | ForEach-Object { Disable-Attivita $_ }
    }

    if ($Opzioni.Servizi) {
        Write-Sezione 'Servizi'
        $TemperinoServizi | ForEach-Object { Set-Servizio $_ 'Disabled' }
    }
    if ($Opzioni.IndicizzazioneOff -or $Opzioni.IndicizzazioneABatteria) {
        Write-Sezione 'Indicizzazione'
        if ($Opzioni.IndicizzazioneOff)       { Set-Servizio 'WSearch' 'Disabled' }
        if ($Opzioni.IndicizzazioneABatteria) { Set-Dword "$POLW\Windows Search" ([ordered]@{ PreventIndexOnBattery = 1 }) }
    }
    if ($Opzioni.SysMainOff)        { Write-Sezione 'SysMain';        Set-Servizio 'SysMain' 'Disabled' }

    if ($Opzioni.WidgetCopilotRicerca) {
        Write-Sezione 'Widget, Copilot e ricerca'
        Set-Dword "$POL\Dsh"                 ([ordered]@{ AllowNewsAndInterests = 0 })
        Set-Dword "$POLW\WindowsCopilot"     ([ordered]@{ TurnOffWindowsCopilot = 1 })
        Set-Dword "$POLW\WindowsAI"          ([ordered]@{ DisableAIDataAnalysis = 1 })
        Set-Dword "$POLW\Windows Search" ([ordered]@{
            AllowCortana              = 0
            DisableWebSearch          = 1
            ConnectedSearchUseWeb     = 0
            AllowCloudSearch          = 0
            AllowSearchToUseLocation  = 0
            EnableDynamicContentInWSB = 0
        })
        # Funziona sulle edizioni Education; su Pro Education va verificato a vista (menu Start)
        Set-Dword "$POLW\Explorer" ([ordered]@{ HideRecommendedSection = 1 })
        Set-Dword "$HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" ([ordered]@{ AllowOnlineTips = 0 })
    }

    if ($Opzioni.AppInBackground) {
        Write-Sezione 'App dello Store in background'
        Set-Dword "$POLW\AppPrivacy" ([ordered]@{ LetAppsRunInBackground = 2 })   # 2 = sempre negato
    }

    if ($Opzioni.Edge) {
        Write-Sezione 'Microsoft Edge'
        Set-Dword "$POL\Edge" ([ordered]@{
            StartupBoostEnabled                           = 0   # niente Edge precaricato all'accesso
            BackgroundModeEnabled                         = 0   # chiusa la finestra, Edge si chiude davvero
            HideFirstRunExperience                        = 1
            AutoImportAtFirstRun                          = 4   # non importa nulla da altri browser
            ShowRecommendationsEnabled                    = 0
            PersonalizationReportingEnabled               = 0
            DiagnosticData                                = 0
            UserFeedbackAllowed                           = 0
            EdgeShoppingAssistantEnabled                  = 0
            HubsSidebarEnabled                            = 0   # barra laterale (Copilot)
            EdgeFollowEnabled                             = 0
            ShowMicrosoftRewards                          = 0
            SpotlightExperiencesAndRecommendationsEnabled = 0
            NewTabPageContentEnabled                      = 0   # niente notizie nella nuova scheda
            WebWidgetAllowed                              = 0
        })
        Set-Dword "$POL\EdgeUpdate" ([ordered]@{ CreateDesktopShortcutDefault = 0 })   # gli aggiornamenti restano attivi
    }

    if ($Opzioni.Chrome) {
        Write-Sezione 'Google Chrome'
        Set-Dword "$HKLM\SOFTWARE\Policies\Google\Chrome" ([ordered]@{
            BackgroundModeEnabled         = 0
            MetricsReportingEnabled       = 0
            ChromeCleanupReportingEnabled = 0
            UserFeedbackAllowed           = 0
        })
    }

    if ($Opzioni.Firefox) {
        Write-Sezione 'Mozilla Firefox'
        Set-Dword "$HKLM\SOFTWARE\Policies\Mozilla\Firefox" ([ordered]@{
            DisableTelemetry           = 1
            DisableFirefoxStudies      = 1
            DisableDefaultBrowserAgent = 1
        })
    }

    if ($Opzioni.WindowsUpdate) {
        Write-Sezione 'Windows Update (resta attivo)'
        Set-Dword "$POLW\WindowsUpdate" ([ordered]@{ SetActiveHours = 1; ActiveHoursStart = $Opzioni.OraInizio; ActiveHoursEnd = $Opzioni.OraFine })
        Set-Dword "$HKLM\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings" ([ordered]@{ IsContinuousInnovationOptedIn = 0 })
    }

    if ($Opzioni.BloccaVersione) {
        Write-Sezione 'Versione di Windows'
        if ($cv.DisplayVersion) {
            Write-Log "  Resta su Windows 11 $($cv.DisplayVersion): arrivano solo gli aggiornamenti mensili di sicurezza e qualità." -ForegroundColor Gray
            Set-Reg "$POLW\WindowsUpdate" 'TargetReleaseVersion' 1 'DWord'
            Set-Reg "$POLW\WindowsUpdate" 'ProductVersion' 'Windows 11' 'String'
            Set-Reg "$POLW\WindowsUpdate" 'TargetReleaseVersionInfo' ([string]$cv.DisplayVersion) 'String'
        } else {
            Write-Log '  Versione non leggibile: blocco saltato.' -ForegroundColor Yellow
        }
    }

    if ($Opzioni.RecapitoSoloInternet) {
        Write-Sezione 'Ottimizzazione recapito'
        Set-Dword "$POLW\DeliveryOptimization" ([ordered]@{ DODownloadMode = 0 })
    }

    if ($Opzioni.Energia) {
        Write-Sezione 'Energia'
        Set-Dword "$HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" ([ordered]@{ HiberbootEnabled = 0 })
        $hib = (Get-ItemProperty -LiteralPath "Registry::$HKLM\SYSTEM\CurrentControlSet\Control\Power" -ErrorAction SilentlyContinue).HibernateEnabled
        # Get-ChildItem -Force vede anche i file di sistema nascosti in uso (Test-Path non è affidabile qui)
        $hibFile = [bool](Get-ChildItem -LiteralPath "$env:SystemDrive\" -Filter 'hiberfil.sys' -Force -ErrorAction SilentlyContinue)
        Write-Log ("  Ibernazione ora: valore HibernateEnabled = {0}, hiberfil.sys presente = {1}" -f $(if ($null -eq $hib) { '(assente)' } else { $hib }), $(if ($hibFile) { 'sì' } else { 'no' }))
        if ($hib -eq 1 -or $hibFile) {
            Invoke-Modifica 'ibernazione disattivata (powercfg /hibernate off)' {
                & powercfg.exe /hibernate off | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "powercfg ha restituito il codice $LASTEXITCODE" }
                Add-Voce 'Ibernazione' 'powercfg' '' $true '1' '' '0'
            }
        } else { $Conteggio.GiaOk++ }
    }

    if ($Opzioni.OneDriveRimozione) {
        Write-Sezione 'OneDrive (rimozione completa)'
        Remove-OneDrive
    }

    if ($Opzioni.DefenderPUA) {
        Write-Sezione 'Microsoft Defender'
        $prec = (Get-MpPreference -ErrorAction SilentlyContinue).PUAProtection
        if ($prec -eq 1) { $Conteggio.GiaOk++ }
        else {
            Invoke-Modifica "protezione app indesiderate: $prec -> 1" {
                Set-MpPreference -PUAProtection Enabled -ErrorAction Stop
                Add-Voce 'Defender' 'PUAProtection' '' $true ([string][int]$prec) '' '1'
            }
        }
    }

    if ($Opzioni.AppNuoviAccount) {
        Write-Sezione 'App per i nuovi account'
        Sync-AppNuoviAccount
    }

    if ($Opzioni.PuliziaComponenti) {
        Write-Sezione 'Pulizia componenti di Windows'
        if ($Simula) { Write-Log '  [simula] DISM /StartComponentCleanup' -ForegroundColor Yellow }
        else {
            Write-Log '  Può durare 10-30 minuti sui dischi eMMC. Non spegnere.' -ForegroundColor Gray
            Write-Host '  (la barra di DISM spesso si ferma prima del 100%: conta il risultato finale)' -ForegroundColor DarkGray
            & Dism.exe /Online /Cleanup-Image /StartComponentCleanup | Where-Object { $_ } | ForEach-Object {
                # le righe della barra di avanzamento vanno solo a schermo, non nel rapporto
                if ($_ -match '^\s*\[[=\s\d.,%]*\]\s*$') { Write-Host "  $($_.Trim())" -ForegroundColor DarkGray }
                else { Write-Log "  $($_.Trim())" }
            }
            switch ($LASTEXITCODE) {
                0       { Write-Log '  [ok] pulizia completata (codice DISM 0)' -ForegroundColor Green }
                3010    { Write-Log '  [ok] pulizia completata, serve un riavvio (codice DISM 3010)' -ForegroundColor Green }
                default { Write-Log "  [errore] DISM ha restituito il codice $_" -ForegroundColor Red; $Conteggio.Errori++ }
            }
        }
    }
}
finally { Save-Registro $FileRegistro }

Write-Riepilogo '================ RIEPILOGO ================' $FileRegistro
if (-not $Simula -and $Registro.Count -gt 0) {
    Write-Log ''
    Write-Log 'Riavvia il PC per completare.' -ForegroundColor Cyan
}
Write-Log ''
Save-Log

# Subito dopo, gli account (Amministratore + profilo predefinito) nello stesso rapporto
if ($ConAccount) {
    & (Join-Path $PSScriptRoot 'Account.ps1') -Simula:$Simula -Tutti -FileLog $FileLog -NonAprire
}
Open-Rapporto $FileLog
