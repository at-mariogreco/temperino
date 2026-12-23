<#
    Temperino - ottimizzazione di Windows 11 per i PC delle scuole
    Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva.
    Codice scritto con Claude (Anthropic), con progetto, direzione e prove di Mario Greco.
    Licenza: GNU GPL versione 3 o successiva (vedi LICENSE.txt). Nessuna garanzia.

    gui\TemperinoGUI.ps1 - interfaccia grafica (WPF). Si avvia con Temperino-GUI.bat,
    che chiede i permessi di amministratore.

    La finestra non fa modifiche da sola: usa il CORE.
      - Controlla, Prova, Ottimizza, Account esistente e Annulla avviano i moduli in moduli\
        (Controlla.ps1, Windows.ps1, Account.ps1) con gli stessi parametri del menu testuale,
        più -SenzaDomande e -Account, perché le conferme si danno nella finestra.
      - Le impostazioni si salvano con Save-Opzioni, i passi fatti con Set-StatoTemperino.
    Un modulo gira in uno spazio di esecuzione separato (runspace) dello stesso processo, così
    la finestra resta reattiva: quello che scrive a schermo arriva nel flusso "Information" e
    un orologio lo copia nel riquadro del rapporto ogni 100 ms.
#>

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function Show-Errore([string]$Testo) {
    [System.Windows.MessageBox]::Show($Testo, 'Temperino', [System.Windows.MessageBoxButton]::OK, [System.Windows.MessageBoxImage]::Error) | Out-Null
}

# ============================== CARICAMENTO ==============================
try {
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'moduli\Comune.ps1')
    [xml]$xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Finestra.xaml') -Raw -Encoding UTF8
    $Finestra  = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
} catch {
    Show-Errore "Impossibile avviare Temperino.`n`nControlla che la cartella gui stia dentro la cartella di Temperino, accanto a moduli.`n`nDettaglio: $($_.Exception.Message)"
    exit 1
}

if (-not (Test-Amministratore)) {
    Show-Errore 'Servono i permessi di amministratore: avvia Temperino con Temperino-GUI.bat.'
    exit 1
}

# Tutti gli elementi con un nome (x:Name), per nome: $U.ProvaAvvia, $U.HomePasso, ...
$U = @{}
foreach ($n in $xaml.SelectNodes("//*[@*[local-name()='Name']]")) {
    $nome = $n.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    if ($nome) { $o = $Finestra.FindName($nome); if ($o) { $U[$nome] = $o } }
}

$OS       = Get-CimInstance Win32_OperatingSystem
$Computer = Get-CimInstance Win32_ComputerSystem
$Pagine   = 'Home', 'Controlla', 'Prova', 'Ottimizza', 'Account', 'Impostazioni', 'Annulla', 'Guida'
$script:Scelte     = @{ Windows = (Get-Opzioni 'Windows'); Account = (Get-Opzioni 'Account') }
$script:Modificato = $false

# Pezzo di interfaccia scritto in XAML: gli elementi con x:Name si trovano con .FindName()
function New-DaXaml([string]$Xaml) {
    [Windows.Markup.XamlReader]::Parse("<StackPanel xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>$Xaml</StackPanel>")
}

# Domanda di riavvio: se la risposta è Sì, riavvia tra 5 secondi e chiude la finestra
function Request-Riavvio {
    $r = Show-Messaggio "Serve un riavvio per completare.`n`nRiavviare adesso? Prima salva il lavoro aperto negli altri programmi." 'YesNo' 'Question'
    if ($r -eq 'Yes') {
        & shutdown.exe /r /t 5 /c 'Temperino: riavvio per completare'
        $Finestra.Close()
    }
}

# Tutte le pagine hanno la stessa larghezza: tutta quella disponibile, fino a 900
function Update-Larghezza {
    $w = [math]::Max(320, [math]::Min(900, $U.Contenuto.ActualWidth - 80 - 14))
    foreach ($p in $Pagine) { $U["Pagina$p"].Content.Width = $w }
}

function Show-Messaggio([string]$Testo, [string]$Pulsanti = 'OK', [string]$Icona = 'Information') {
    [System.Windows.MessageBox]::Show($Finestra, $Testo, 'Temperino',
        [System.Windows.MessageBoxButton]$Pulsanti, [System.Windows.MessageBoxImage]$Icona)
}

# ============================== TEMA (segue Windows) ==============================
$Temi = @{
    Chiaro = @{ Sfondo = '#F3F3F3'; Pannello = '#EBEBEB'; SfondoScheda = '#FFFFFF'; Testo = '#1B1B1B'; TestoTenue = '#5F5F5F'
                Bordo = '#E0E0E0'; Passaggio = '#E1E1E1'; Selezione = '#DCDCDC'; AvvisoSfondo = '#FFF4CE'; AvvisoTesto = '#6B4E00' }
    Scuro  = @{ Sfondo = '#202020'; Pannello = '#1A1A1A'; SfondoScheda = '#2B2B2B'; Testo = '#F3F3F3'; TestoTenue = '#ABABAB'
                Bordo = '#3B3B3B'; Passaggio = '#2D2D2D'; Selezione = '#383838'; AvvisoSfondo = '#433519'; AvvisoTesto = '#F7D774' }
}
$Pennelli = New-Object System.Windows.Media.BrushConverter

try {
    Add-Type -Namespace TemperinoGui -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
} catch { }

function Test-TemaScuro {
    (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0
}

# Colore d'accento di Windows: variante scura sul tema chiaro, chiara sul tema scuro (come Windows 11)
function Get-Accento([bool]$Scuro) {
    $pal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name AccentPalette -ErrorAction SilentlyContinue).AccentPalette
    if ($pal -is [byte[]] -and $pal.Length -ge 24) {
        $i = if ($Scuro) { 4 } else { 16 }
        return [Windows.Media.Color]::FromRgb($pal[$i], $pal[$i + 1], $pal[$i + 2])
    }
    [Windows.Media.Color]::FromRgb(0, 103, 192)
}

# Barra del titolo scura o chiara (Windows 11; altrove viene ignorato)
function Set-BarraTitolo([bool]$Scuro) {
    try {
        $h = (New-Object System.Windows.Interop.WindowInteropHelper $Finestra).Handle
        if ($h -eq [IntPtr]::Zero) { return }
        $v = [int]$Scuro
        [void][TemperinoGui.Dwm]::DwmSetWindowAttribute($h, 20, [ref]$v, 4)
    } catch { }
}

# Colori da usare: contrasto elevato (colori di sistema scelti dall'utente), oppure tema chiaro/scuro di Windows
function Get-Tavolozza {
    if ([System.Windows.SystemParameters]::HighContrast) {
        $s = [System.Windows.SystemColors]
        $sfondo = $s::WindowColor; $testo = $s::WindowTextColor
        return @{
            Scuro  = ([int]$sfondo.R + $sfondo.G + $sfondo.B) -lt 384
            Colori = @{ Sfondo = $sfondo; Pannello = $sfondo; SfondoScheda = $sfondo; Testo = $testo; TestoTenue = $testo
                        Bordo = $testo; Passaggio = $sfondo; Selezione = $sfondo; AvvisoSfondo = $sfondo; AvvisoTesto = $testo
                        Accento = $s::HighlightColor; SuAccento = $s::HighlightTextColor }
        }
    }
    $scuro = Test-TemaScuro
    $colori = @{} + $Temi[$(if ($scuro) { 'Scuro' } else { 'Chiaro' })]
    $colori.Accento   = Get-Accento $scuro
    $colori.SuAccento = if ($scuro) { '#000000' } else { '#FFFFFF' }
    @{ Scuro = $scuro; Colori = $colori }
}

function Set-Tema {
    $t = Get-Tavolozza
    $firma = ($t.Colori.Keys | Sort-Object | ForEach-Object { "$_=$($t.Colori[$_])" }) -join ';'
    if ($firma -eq $script:FirmaTema) { return }
    $script:FirmaTema = $firma
    # Pennelli creati con BrushConverter: un oggetto di New-Object messo nelle risorse resterebbe
    # 'avvolto' da PowerShell e WPF lo rifiuterebbe (errore su BorderBrush)
    foreach ($k in $t.Colori.Keys) { $Finestra.Resources[$k] = $Pennelli.ConvertFromString([string]$t.Colori[$k]) }
    Set-BarraTitolo $t.Scuro
}

# ============================== STATO E PASSO CONSIGLIATO ==============================
# (stessa logica del menu testuale, solo in lettura)
function Get-DataPasso([string]$Campo) {
    $t = (Get-StatoTemperino).$Campo
    if ($t -is [datetime]) { return $t }
    try { [datetime]::ParseExact([string]$t, "yyyy-MM-dd'T'HH:mm:ss", [Globalization.CultureInfo]::InvariantCulture) } catch { $null }
}

function Test-ProvaDaFare {
    $prov = Get-DataPasso 'UltimaProva'
    $imp  = (Get-Item -LiteralPath $TemperinoFileImpostazioni -ErrorAction SilentlyContinue).LastWriteTime
    -not $prov -or ($imp -and $imp -gt $prov)
}

function Get-Passo {
    $ctrl = Get-DataPasso 'UltimoControllo'
    $ott  = Get-DataPasso 'UltimaOttimizzazione'
    if ($ott) {
        $imp = (Get-Item -LiteralPath $TemperinoFileImpostazioni -ErrorAction SilentlyContinue).LastWriteTime
        if ($ott -gt $OS.LastBootUpTime)   { return @{ Pagina = 'Riavvio';   Testo = 'Riavvia il PC per completare l''ottimizzazione.' } }
        if ($imp -and $imp -gt $ott)       { return @{ Pagina = 'Prova';     Testo = 'Hai cambiato le impostazioni: fai Prova, poi Ottimizza.' } }
        if (-not $ctrl -or $ctrl -lt $ott) { return @{ Pagina = 'Controlla'; Testo = 'Fai Controlla, per confrontare il PC con prima dell''ottimizzazione.' } }
        return @{ Pagina = 'Account'; Testo = 'Il PC è ottimizzato. Nuovo account? Fai il primo accesso, esci, poi Account esistente.' }
    }
    if (-not $ctrl)       { return @{ Pagina = 'Controlla'; Testo = 'Controlla: fotografa il PC prima di cambiare qualcosa.' } }
    if (Test-ProvaDaFare) { return @{ Pagina = 'Prova';     Testo = 'Prova: guarda cosa cambierebbe, senza toccare nulla.' } }
    @{ Pagina = 'Ottimizza'; Testo = 'Ottimizza: applica le modifiche.' }
}

function New-Avviso([string]$Testo) {
    $a = New-DaXaml @"
<Border Background='{DynamicResource AvvisoSfondo}' CornerRadius='4' Padding='16,12' Margin='0,0,0,8'>
  <DockPanel>
    <TextBlock DockPanel.Dock='Left' Style='{DynamicResource Icona}' Foreground='{DynamicResource AvvisoTesto}' VerticalAlignment='Top' Margin='0,2,0,0' Text='&#xE7BA;'/>
    <TextBlock x:Name='T' Foreground='{DynamicResource AvvisoTesto}' TextWrapping='Wrap' LineHeight='20'/>
  </DockPanel>
</Border>
"@
    $a.FindName('T').Text = $Testo
    $a
}

# Voci attive di un gruppo con le scelte attuali (anche non salvate)
function Get-VociAttive([string]$Gruppo) {
    @($Catalogo | Where-Object { $_.Gruppo -eq $Gruppo -and $_.Tipo -eq 'SiNo' -and $script:Scelte[$Gruppo][$_.Chiave] })
}

# ============================== PAGINE ==============================
function Update-Home {
    $U.HomePC.Text      = "$env:COMPUTERNAME   ·   $($Computer.Manufacturer) $($Computer.Model)"
    $U.HomeSistema.Text = "$($OS.Caption.Replace('Microsoft ', '')) $($TemperinoCV.DisplayVersion), build $($TemperinoCV.CurrentBuild)   ·   utente: $env:USERNAME"
    $ott = Get-DataPasso 'UltimaOttimizzazione'
    $U.HomeStato.Text = if ($ott) { 'Ottimizzato con Temperino il {0:dd/MM/yyyy} alle {0:HH:mm}' -f $ott } else { 'Mai ottimizzato con Temperino' }
    $script:Passo = Get-Passo
    $U.HomePasso.Text = $script:Passo.Testo
    $U.HomeVaiPasso.Content = if ($script:Passo.Pagina -eq 'Riavvio') { 'Riavvia' } else { 'Vai' }
    foreach ($p in 'Controlla', 'Prova', 'Ottimizza', 'Account') {
        $U["Pill$p"].Visibility = if ($script:Passo.Pagina -eq $p) { 'Visible' } else { 'Collapsed' }
    }
    $U.HomeAvvisi.Children.Clear()
    foreach ($a in $TemperinoAvvisi) { [void]$U.HomeAvvisi.Children.Add((New-Avviso "Attenzione: $a")) }
}

function Update-Prova {
    $nota = if ($script:Modificato) { ' Le scelte attuali non sono ancora salvate.' } else { '' }
    $U.ProvaRiepilogo.Text = "Temperino controllerebbe $((Get-VociAttive 'Windows').Count) voci di Windows e $((Get-VociAttive 'Account').Count) voci per ogni account (Amministratore e profilo predefinito).$nota"
}

function Update-Ottimizza {
    $U.OttimizzaRiepilogo.Text = "$((Get-VociAttive 'Windows').Count) voci a Windows e $((Get-VociAttive 'Account').Count) voci agli account: l'account con cui sei entrato ($env:USERNAME) e il profilo predefinito, così gli account creati da adesso nasceranno già ottimizzati."
    $U.OttimizzaAvvisi.Children.Clear()
    $attenzione = @(Get-VociAttive 'Windows' | Where-Object { $_.Attenzione })
    foreach ($c in $attenzione) { [void]$U.OttimizzaAvvisi.Children.Add((New-Avviso "(!) $($c.Titolo.Trim()): $($c.Nota)")) }
    $U.OttimizzaTitoloAvvisi.Visibility = if ($attenzione.Count) { 'Visible' } else { 'Collapsed' }
    $U.OttimizzaConsiglio.Visibility    = if (Test-ProvaDaFare) { 'Visible' } else { 'Collapsed' }
    $U.OttimizzaConferma.IsChecked = $false
    $U.OttimizzaAvvia.IsEnabled = $false
}

function Update-Account {
    $U.AccountElenco.Children.Clear()
    $U.AccountAvvia.IsEnabled = $false
    $script:AccountScelto = $null
    $mio = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $profili = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue |
                 Where-Object { -not $_.Special -and $_.SID -ne $mio -and $_.LocalPath -and (Test-Path -LiteralPath (Join-Path $_.LocalPath 'NTUSER.DAT')) } |
                 Sort-Object LocalPath)
    $U.AccountVuoto.Visibility = if ($profili.Count) { 'Collapsed' } else { 'Visible' }
    foreach ($p in $profili) {
        $r = New-DaXaml "<RadioButton x:Name='Voce' GroupName='account' Style='{DynamicResource Scelta}'/>"
        $v = $r.FindName('Voce')
        $nome = Split-Path $p.LocalPath -Leaf
        $v.Content = "$nome   ($(if ($p.Loaded) { 'connesso: meglio disconnetterlo prima' } else { 'disconnesso' }))"
        $v.Tag = $nome
        $v.Add_Checked({ $script:AccountScelto = $this.Tag; $U.AccountAvvia.IsEnabled = $true })
        [void]$U.AccountElenco.Children.Add($r)
    }
}

function Format-Modifiche([int]$N) { if ($N -eq 1) { '1 modifica' } else { "$N modifiche" } }

function Update-Annulla {
    $script:FileAnnulla = Get-ChildItem -Path $TemperinoDati -Filter 'Modifiche-Windows-*.csv' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*annullato*' } | Sort-Object Name | Select-Object -Last 1
    if ($script:FileAnnulla) {
        $n = @(Import-Csv -LiteralPath $script:FileAnnulla.FullName -Encoding UTF8).Count
        $U.AnnullaInfo.Text = ("Ultimo registro delle modifiche: {0}`n{1}, salvate il {2:dd/MM/yyyy} alle {2:HH:mm}." -f $script:FileAnnulla.Name, (Format-Modifiche $n), $script:FileAnnulla.LastWriteTime)
    } else {
        $U.AnnullaInfo.Text = 'Nessun registro delle modifiche: su questo PC non c''è niente da annullare.'
    }
    $U.AnnullaAvvia.IsEnabled = [bool]$script:FileAnnulla
}

function Show-Pagina([string]$Nome) {
    foreach ($p in $Pagine) { $U["Pagina$p"].Visibility = if ($p -eq $Nome) { 'Visible' } else { 'Collapsed' } }
    $U["Pagina$Nome"].ScrollToTop()
    switch ($Nome) {
        'Home'      { Update-Home }
        'Prova'     { Update-Prova }
        'Ottimizza' { Update-Ottimizza }
        'Account'   { Update-Account }
        'Annulla'   { Update-Annulla }
    }
}

function Select-Pagina([string]$Nome) {
    if ($U["Voce$Nome"].IsChecked) { Show-Pagina $Nome } else { $U["Voce$Nome"].IsChecked = $true }
}

# ============================== IMPOSTAZIONI ==============================
$TitoliGruppi = @{ Windows = 'Windows (vale per tutto il PC)'; Account = 'Account (Amministratore, nuovi account e account sistemati da Account esistente)' }
$XamlTesti = @"
<TextBlock x:Name='Titolo' FontWeight='SemiBold'/>
<TextBlock x:Name='Nota' Style='{DynamicResource Didascalia}'/>
<TextBlock x:Name='Attenzione' Foreground='{DynamicResource AvvisoTesto}' FontSize='12' LineHeight='16' TextWrapping='Wrap' Visibility='Collapsed' Text='(!) da valutare: non si annulla o richiede attenzione nel tempo'/>
"@
$XamlRigaSiNo = @"
<Border Background='{DynamicResource SfondoScheda}' BorderBrush='{DynamicResource Bordo}' BorderThickness='1' CornerRadius='4' Padding='16,12' Margin='0,0,0,4' MinHeight='68'>
  <DockPanel>
    <CheckBox x:Name='Valore' DockPanel.Dock='Right' VerticalAlignment='Center' Margin='16,0,0,0' Style='{DynamicResource Interruttore}'/>
    <StackPanel>$XamlTesti</StackPanel>
  </DockPanel>
</Border>
"@
$XamlRigaOra = @"
<Border Background='{DynamicResource SfondoScheda}' BorderBrush='{DynamicResource Bordo}' BorderThickness='1' CornerRadius='4' Padding='16,12' Margin='48,0,0,4' MinHeight='68'>
  <DockPanel>
    <StackPanel DockPanel.Dock='Right' Orientation='Horizontal' VerticalAlignment='Center' Margin='16,0,0,0'>
      <Button x:Name='Meno' Style='{DynamicResource Piccolo}' Content='-'/>
      <TextBlock x:Name='Valore' Width='64' TextAlignment='Center' VerticalAlignment='Center' FontWeight='SemiBold'/>
      <Button x:Name='Piu' Style='{DynamicResource Piccolo}' Content='+'/>
    </StackPanel>
    <StackPanel>$XamlTesti</StackPanel>
  </DockPanel>
</Border>
"@

function Update-ImpStato([string]$Messaggio = '') {
    $U.ImpStato.Text = if ($Messaggio) { $Messaggio } elseif ($script:Modificato) { 'Ci sono modifiche non salvate.' } else { 'Nessuna modifica.' }
}

function Update-Ore { foreach ($r in $script:RigheOra.Values) { $r.IsEnabled = [bool]$script:Scelte.Windows.WindowsUpdate } }

function Show-Impostazioni {
    $U.ImpElenco.Children.Clear()
    $script:RigheOra = @{}
    foreach ($g in 'Windows', 'Account') {
        $t = New-DaXaml "<TextBlock x:Name='T' Style='{DynamicResource Sezione}'/>"
        $t.FindName('T').Text = $TitoliGruppi[$g]
        [void]$U.ImpElenco.Children.Add($t)
        foreach ($c in ($Catalogo | Where-Object { $_.Gruppo -eq $g })) {
            $ora = $c.Tipo -eq 'Ora'
            $r = New-DaXaml $(if ($ora) { $XamlRigaOra } else { $XamlRigaSiNo })
            $r.FindName('Titolo').Text = $c.Titolo.Trim()
            $r.FindName('Nota').Text   = $c.Nota
            if ($c.Attenzione) { $r.FindName('Attenzione').Visibility = 'Visible' }
            $tag = "$g|$($c.Chiave)"
            $titolo = $c.Titolo.Trim()
            if ($ora) {
                $r.FindName('Valore').Text = '{0:00}:00' -f $script:Scelte[$g][$c.Chiave]
                $r.FindName('Meno').Tag = "$tag|-1"
                $r.FindName('Piu').Tag  = "$tag|1"
                $r.FindName('Meno').Add_Click({ Step-Ora $this.Tag })
                $r.FindName('Piu').Add_Click({ Step-Ora $this.Tag })
                [System.Windows.Automation.AutomationProperties]::SetName($r.FindName('Meno'), "$titolo, un'ora prima")
                [System.Windows.Automation.AutomationProperties]::SetName($r.FindName('Piu'), "$titolo, un'ora dopo")
                $script:RigheOra[$c.Chiave] = $r
            } else {
                $cb = $r.FindName('Valore')
                $cb.IsChecked = [bool]$script:Scelte[$g][$c.Chiave]
                $cb.Tag = $tag
                $cb.Add_Click({ Set-Scelta $this.Tag ([bool]$this.IsChecked) })
                [System.Windows.Automation.AutomationProperties]::SetName($cb, $titolo)
                [System.Windows.Automation.AutomationProperties]::SetHelpText($cb, $c.Nota)
            }
            [void]$U.ImpElenco.Children.Add($r)
        }
    }
    Update-Ore
    Update-ImpStato
}

function Set-Scelta([string]$Tag, [bool]$Valore) {
    $g, $k = $Tag -split '\|'
    $script:Scelte[$g][$k] = $Valore
    $script:Modificato = $true
    $c = $Catalogo | Where-Object { $_.Gruppo -eq $g -and $_.Chiave -eq $k }
    if ($k -eq 'WindowsUpdate') { Update-Ore }
    Update-ImpStato $(if ($Valore -and $c.Attenzione) { "Attivato «$($c.Titolo.Trim())»: $($c.Nota)" })
}

function Step-Ora([string]$Tag) {
    $g, $k, $d = $Tag -split '\|'
    $nuovo  = ([int]$script:Scelte[$g][$k] + [int]$d + 24) % 24
    $inizio = if ($k -eq 'OraInizio') { $nuovo } else { $script:Scelte.Windows.OraInizio }
    $fine   = if ($k -eq 'OraFine')   { $nuovo } else { $script:Scelte.Windows.OraFine }
    $durata = ($fine - $inizio + 24) % 24
    if ($durata -lt 1 -or $durata -gt 18) {
        Update-ImpStato ('Windows accetta un orario attivo da 1 a 18 ore: con {0:00}:00 - {1:00}:00 sarebbero {2}.' -f $inizio, $fine, $durata)
        return
    }
    $script:Scelte[$g][$k] = $nuovo
    $script:RigheOra[$k].FindName('Valore').Text = '{0:00}:00' -f $nuovo
    $script:Modificato = $true
    Update-ImpStato
}

# ============================== ESECUZIONI ==============================
# Ogni pagina con un'azione ha sotto il pulsante: barra di avanzamento, rapporto, esito e "Apri il rapporto".
function New-Esecuzione([string]$Pagina) {
    $p = New-DaXaml @"
<ProgressBar x:Name='Barra' Margin='0,16,0,12' Maximum='100' AutomationProperties.Name='Avanzamento'/>
<Border Background='{DynamicResource SfondoScheda}' BorderBrush='{DynamicResource Bordo}' BorderThickness='1' CornerRadius='4' Padding='12,8'>
  <TextBox x:Name='Log' IsReadOnly='True' Height='300' FontFamily='Cascadia Mono, Consolas' FontSize='12' BorderThickness='0' Padding='0'
           VerticalScrollBarVisibility='Auto' HorizontalScrollBarVisibility='Auto' AutomationProperties.Name='Rapporto'
           Background='Transparent' Foreground='{DynamicResource Testo}' CaretBrush='{DynamicResource Testo}'/>
</Border>
<DockPanel Margin='0,12,0,0'>
  <Button x:Name='Apri' DockPanel.Dock='Right' Style='{DynamicResource Secondario}' Content='Apri il rapporto' Visibility='Collapsed' VerticalAlignment='Center' Margin='16,0,0,0'/>
  <TextBlock x:Name='Fine' FontWeight='SemiBold' TextWrapping='Wrap' VerticalAlignment='Center'/>
</DockPanel>
"@
    $p.Visibility = 'Collapsed'
    [void]$U["${Pagina}Esecuzione"].Children.Add($p)
    $e = @{ Pannello = $p; Barra = $p.FindName('Barra'); Log = $p.FindName('Log'); Fine = $p.FindName('Fine'); Apri = $p.FindName('Apri') }
    $e.Apri.Add_Click({ if ($this.Tag -and (Test-Path -LiteralPath $this.Tag)) { Start-Process notepad.exe -ArgumentList "`"$($this.Tag)`"" } })
    $e
}
$Esec = @{}
foreach ($p in 'Controlla', 'Prova', 'Ottimizza', 'Account', 'Annulla') { $Esec[$p] = New-Esecuzione $p }

# Durante un'esecuzione menu e pagina non rispondono, e la finestra non si chiude
function Set-Occupato([bool]$Si) {
    $U.Menu.IsEnabled = -not $Si
    $U.Contenuto.IsHitTestVisible = -not $Si
    $Finestra.Cursor = if ($Si) { [System.Windows.Input.Cursors]::AppStarting } else { $null }
}

# Avvia un modulo del CORE.
#   -Passo   campo del file di stato da aggiornare se va tutto bene (come fa il menu)
#   -Righe   righe che il modulo scrive di solito: serve solo a stimare la barra di avanzamento
#   -Dopo    cosa fare alla fine, se va tutto bene (es. chiedere il riavvio)
function Start-Modulo {
    param($E, [string]$Modulo, [hashtable]$Parametri, [string]$Passo = '', [string]$Rapporto = '',
          [int]$Righe = 50, [string]$TestoOk = 'Operazione completata.', [scriptblock]$Dopo = $null)
    $E.Log.Clear(); $E.Fine.Text = ''; $E.Barra.Value = 0
    $E.Apri.Visibility = 'Collapsed'
    $E.Pannello.Visibility = 'Visible'
    $ps = [powershell]::Create()
    [void]$ps.AddCommand((Join-Path $TemperinoRadice "moduli\$Modulo"))
    foreach ($k in $Parametri.Keys) { [void]$ps.AddParameter($k, $Parametri[$k]) }
    $script:Lavoro = @{ E = $E; PS = $ps; Esito = $ps.BeginInvoke(); Letti = 0; LettiErrori = 0; Righe = $Righe
                        Passo = $Passo; Rapporto = $Rapporto; TestoOk = $TestoOk; Dopo = $Dopo }
    Set-Occupato $true
    $Orologio.Start()
}

# Copia nel riquadro quello che il modulo ha scritto dall'ultima lettura
function Read-Uscita($L) {
    $testo = New-Object System.Text.StringBuilder
    $info = $L.PS.Streams.Information
    while ($L.Letti -lt $info.Count) { [void]$testo.AppendLine([string]$info[$L.Letti].MessageData); $L.Letti++ }
    $err = $L.PS.Streams.Error
    while ($L.LettiErrori -lt $err.Count) { [void]$testo.AppendLine("  [errore] $($err[$L.LettiErrori])"); $L.LettiErrori++ }
    if ($testo.Length) {
        $L.E.Log.AppendText($testo.ToString())
        $L.E.Log.ScrollToEnd()
        $L.E.Barra.Value = 95 * (1 - [math]::Exp(-3 * $L.Letti / $L.Righe))
    }
}

function Complete-Modulo($L) {
    $Orologio.Stop()
    $script:Lavoro = $null
    $eccezione = $null
    try { [void]$L.PS.EndInvoke($L.Esito) } catch { $eccezione = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception } }
    Read-Uscita $L
    $ok = -not $eccezione -and $L.PS.Streams.Error.Count -eq 0
    $L.PS.Dispose()
    $L.E.Barra.Value = 100
    Set-Occupato $false

    # Rapporto: quello indicato, oppure quello che il modulo dice di aver salvato
    $file = $L.Rapporto
    if (-not $file) { $m = [regex]::Matches($L.E.Log.Text, '(?m)^Rapporto salvato: (.+?)\s*$'); if ($m.Count) { $file = $m[$m.Count - 1].Groups[1].Value } }
    if ($file -and (Test-Path -LiteralPath $file)) { $L.E.Apri.Tag = $file; $L.E.Apri.Visibility = 'Visible' }

    if ($ok) {
        if ($L.Passo) { Set-StatoTemperino $L.Passo }
        $L.E.Fine.Text = $L.TestoOk
    } elseif ($eccezione) {
        $L.E.Fine.Text = "Interrotto da un errore: $($eccezione.Message)"
    } else {
        $L.E.Fine.Text = 'Terminato, ma con alcuni errori: leggili nel rapporto.'
    }
    Update-Home
    if ($ok -and $L.Dopo) { & $L.Dopo }
}

$Orologio = New-Object System.Windows.Threading.DispatcherTimer
$Orologio.Interval = [TimeSpan]::FromMilliseconds(100)
$Orologio.Add_Tick({
    $l = $script:Lavoro
    if (-not $l) { $Orologio.Stop(); return }
    Read-Uscita $l
    if ($l.Esito.IsCompleted) { Complete-Modulo $l }
})

# I moduli usano le impostazioni salvate: se ci sono modifiche non salvate, chiede cosa fare
function Save-Scelte {
    $errore = Save-Opzioni $script:Scelte.Windows $script:Scelte.Account
    if ($errore) { Show-Messaggio $errore 'OK' 'Error' | Out-Null; return $false }
    $script:Modificato = $false
    Update-ImpStato 'Impostazioni salvate.'
    $true
}
function Confirm-Impostazioni {
    if (-not $script:Modificato) { return $true }
    $r = Show-Messaggio ("Ci sono modifiche alle impostazioni non ancora salvate. Temperino usa solo le impostazioni salvate.`n`n" +
                         "Sì: salva le modifiche e continua`nNo: scarta le modifiche e continua con quelle salvate`nAnnulla: torna indietro") 'YesNoCancel' 'Question'
    if ($r -eq 'Yes') { return (Save-Scelte) }
    if ($r -eq 'No') {
        $script:Scelte = @{ Windows = (Get-Opzioni 'Windows'); Account = (Get-Opzioni 'Account') }
        $script:Modificato = $false
        Show-Impostazioni
        return $true
    }
    $false
}

$U.ControllaAvvia.Add_Click({
    Start-Modulo -E $Esec.Controlla -Modulo 'Controlla.ps1' -Parametri @{ NonAprire = $true } -Passo 'UltimoControllo' -Righe 16 `
                 -TestoOk 'Controllo completato. Il rapporto è nella cartella Rapporti.'
})

$U.ProvaAvvia.Add_Click({
    if (-not (Confirm-Impostazioni)) { return }
    Update-Prova
    $file = New-NomeRapporto 'Simulazione'
    Start-Modulo -E $Esec.Prova -Modulo 'Windows.ps1' -Parametri @{ Simula = $true; ConAccount = $true; NonAprire = $true; FileLog = $file } `
                 -Passo 'UltimaProva' -Rapporto $file -Righe 140 -TestoOk "Prova completata: nel rapporto c'è ogni voce che cambierebbe. Se va bene, passa a Ottimizza."
})

$U.OttimizzaConferma.Add_Click({ $U.OttimizzaAvvia.IsEnabled = [bool]$this.IsChecked })

$U.OttimizzaAvvia.Add_Click({
    if (-not (Confirm-Impostazioni)) { return }
    $U.OttimizzaConferma.IsChecked = $false
    $U.OttimizzaAvvia.IsEnabled = $false
    $file = New-NomeRapporto 'Ottimizzazione'
    Start-Modulo -E $Esec.Ottimizza -Modulo 'Windows.ps1' -Parametri @{ ConAccount = $true; SenzaDomande = $true; NonAprire = $true; FileLog = $file } `
                 -Passo 'UltimaOttimizzazione' -Rapporto $file -Righe 160 -TestoOk 'Ottimizzazione completata. Riavvia il PC per completare.' `
                 -Dopo { Request-Riavvio }
})

$U.AccountAvvia.Add_Click({
    if (-not (Confirm-Impostazioni)) { return }
    $file = New-NomeRapporto 'Ottimizzazione-Account'
    Start-Modulo -E $Esec.Account -Modulo 'Account.ps1' -Parametri @{ SoloEsistenti = $true; Account = $script:AccountScelto; NonAprire = $true; FileLog = $file } `
                 -Rapporto $file -Righe 45 -TestoOk "Account $($script:AccountScelto) sistemato. Al prossimo accesso con quell'account vedrai le modifiche."
})

$U.AnnullaAvvia.Add_Click({
    $n = @(Import-Csv -LiteralPath $script:FileAnnulla.FullName -Encoding UTF8).Count
    $r = Show-Messaggio "Riportare Windows com'era prima dell'ultima ottimizzazione?`n`n$(Format-Modifiche $n) in $($script:FileAnnulla.Name)." 'YesNo' 'Question'
    if ($r -ne 'Yes') { return }
    $file = New-NomeRapporto 'Annullamento-Windows'
    Start-Modulo -E $Esec.Annulla -Modulo 'Windows.ps1' -Parametri @{ Annulla = $script:FileAnnulla.FullName; SenzaDomande = $true; NonAprire = $true; FileLog = $file } `
                 -Rapporto $file -Righe ($n + 12) -TestoOk 'Annullamento completato. Riavvia il PC.' -Dopo { Update-Annulla; Request-Riavvio }
})

# ============================== COLLEGAMENTI ==============================
foreach ($p in $Pagine) { $U["Voce$p"].Add_Checked({ Show-Pagina $this.Tag }) }
foreach ($b in 'VaiControlla', 'VaiProva', 'VaiOttimizza', 'ProvaCambia', 'OttimizzaCambia') { $U[$b].Add_Click({ Select-Pagina $this.Tag }) }

$U.HomeVaiPasso.Add_Click({
    if ($script:Passo.Pagina -eq 'Riavvio') { Request-Riavvio }
    else { Select-Pagina $script:Passo.Pagina }
})

$U.ImpSalva.Add_Click({ [void](Save-Scelte) })
$U.ImpPredefiniti.Add_Click({
    $script:Scelte = @{ Windows = (Get-Opzioni 'Windows' -Predefiniti); Account = (Get-Opzioni 'Account' -Predefiniti) }
    $script:Modificato = $true
    Show-Impostazioni
    Update-ImpStato 'Valori predefiniti ripristinati (non salvati).'
})
$U.ImpRicarica.Add_Click({
    $script:Scelte = @{ Windows = (Get-Opzioni 'Windows'); Account = (Get-Opzioni 'Account') }
    $script:Modificato = $false
    Show-Impostazioni
})

# Il tema si ricontrolla ogni 2 secondi: se cambi chiaro/scuro in Windows, la finestra segue
$OrologioTema = New-Object System.Windows.Threading.DispatcherTimer
$OrologioTema.Interval = [TimeSpan]::FromSeconds(2)
$OrologioTema.Add_Tick({ Set-Tema })
$Finestra.Add_SourceInitialized({ $script:FirmaTema = $null; Set-Tema })
$U.Contenuto.Add_SizeChanged({ Update-Larghezza })
$Finestra.Add_Closing({
    if ($script:Lavoro) {
        Show-Messaggio "Attendi la fine dell'operazione in corso: interromperla lascerebbe Windows a metà." 'OK' 'Warning' | Out-Null
        $_.Cancel = $true
    }
})
$Finestra.Add_Closed({ $OrologioTema.Stop(); $Orologio.Stop() })

# ============================== AVVIO ==============================
try {
    $Finestra.Title = "Temperino $TemperinoVersioneGUI"
    $U.TestoVersione.Text = "versione $TemperinoVersioneGUI"
    $U.GuidaVersione.Text = "Interfaccia grafica $TemperinoVersioneGUI, motore (moduli) $TemperinoVersione. Autore: Mario Greco. Codice scritto con Claude (Anthropic), con progetto, direzione e prove dell'autore. Compatibilità dichiarata: Windows 11 Pro Education 26H2. Software libero, copyleft (GNU GPL v3), senza alcuna garanzia."
    Set-Tema
    Show-Impostazioni
    $U.VoceHome.IsChecked = $true
    $OrologioTema.Start()
    [void]$Finestra.ShowDialog()
} catch {
    Show-Errore "Errore in Temperino:`n`n$($_.Exception.Message)"
}
