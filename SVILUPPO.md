# Temperino: guida per chi sviluppa

Questa guida spiega com'è fatto Temperino e quali regole seguire per modificarlo senza rompere nulla. È scritta per chi conosce PowerShell e WPF. Per l'uso, vedi [LEGGIMI.txt](LEGGIMI.txt).

**Come è stato sviluppato:** il codice è stato scritto con Claude (Anthropic). Mario Greco, assistente tecnico, ha ideato il programma, definito requisiti e scelte, guidato il lavoro passo per passo e provato ogni versione sui PC della scuola. Le regole e le trappole qui sotto vengono da questo lavoro.

**Piattaforma di riferimento:** Windows 11 Pro Education 26H2. Ogni modifica va provata almeno lì.

## Struttura

```
Temperino\
  Temperino.bat          menu testuale (si eleva da solo)
  Temperino-GUI.bat      interfaccia grafica (si eleva da solo)
  moduli\                il motore ("CORE")
    Comune.ps1           catalogo delle opzioni, elenchi e funzioni comuni; versioni
    Menu.ps1             menu testuale
    Controlla.ps1        rapporto sullo stato del PC (sola lettura)
    Windows.ps1          modifiche a tutto il PC; -Simula, -Annulla, -ConAccount
    Account.ps1          modifiche agli account (corrente, profilo predefinito, esistenti)
  gui\
    Finestra.xaml        finestra WPF: stili e pagine
    TemperinoGUI.ps1     comportamento della finestra
  Impostazioni.json      scelte dell'utente (non va pubblicato)
  Rapporti\              rapporti .txt (non va pubblicato)
C:\ProgramData\Temperino\
  Modifiche-*.csv        registro delle modifiche, usato da Annulla
  stato.json             date dei passi fatti (per il "passo consigliato")
```

### Chi chiama chi

- Menu e GUI avviano gli stessi moduli con gli stessi parametri: un comportamento si cambia una volta sola, nel modulo.
- `Windows.ps1 -ConAccount` chiama `Account.ps1 -Tutti` con lo stesso rapporto.
- Ogni file `.ps1` carica `Comune.ps1` (dot-source). Le funzioni del rapporto usano le variabili del modulo che le carica: `$Log`, `$FileLog`, `$Registro`, `$Conteggio`, `$Simula`, `$Radice`.

### Parametri dei moduli

| Modulo | Parametri |
|---|---|
| Controlla.ps1 | `-NonAprire` |
| Windows.ps1 | `-Simula`, `-Annulla <Ultimo o file.csv>`, `-ConAccount`, `-FileLog <file>`, `-NonAprire`, `-SenzaDomande` |
| Account.ps1 | `-Simula`, `-Tutti`, `-SoloEsistenti`, `-Account <nome>`, `-FileLog <file>`, `-NonAprire` |

`-SenzaDomande` e `-Account` servono alla GUI, che chiede le conferme nella finestra: con questi parametri i moduli non usano mai `Read-Host`.

## Aggiungere un'opzione

1. Una riga nel `$Catalogo` di `Comune.ps1`: `Gruppo` (Windows o Account), `Chiave`, `Tipo` (`SiNo` o `Ora`), `Predefinito`, `Attenzione`, `Titolo` (breve), `Nota` (una riga). Menu e GUI la mostrano da soli.
2. Un blocco `if ($Opzioni.Chiave) { ... }` in `Windows.ps1` o in `Invoke-Impostazioni` di `Account.ps1`, dentro una `Write-Sezione`.
3. Se cambia servizi o attività pianificate, aggiungili a `$TemperinoServizi` o `$TemperinoAttivita`: così Controlla li verifica.
4. Se serve, un controllo in `Controlla.ps1`.

## Regole

- **Ogni modifica passa da `Set-Reg`, `Set-Dword` o `Invoke-Modifica`.** Così vale da sola la simulazione (PROVA), viene annotata nel registro `.csv` per Annulla e viene contata nel riepilogo. Il blocco passato a `Invoke-Modifica` segnala i problemi con un errore (`-ErrorAction Stop` o `throw`).
- **Se una modifica non si annulla, l'opzione ha `Attenzione = $true`** e la cosa si spiega nella nota e nel LEGGIMI.
- **Non toccare** Defender (se non per rafforzarlo), Windows Update (oltre all'orario attivo e al blocco versione facoltativo), rete, stampa, sensori, touch e penna.
- **Nessun componente esterno**: solo PowerShell 5.1 e .NET Framework 4.8 già presenti in Windows.
- **Codifica dei file:**
  - `.ps1`: UTF-8 con **un solo** BOM, righe CRLF (un doppio BOM dà errore di sintassi);
  - `.bat`: ASCII, righe CRLF, nessun blocco tra parentesi (i percorsi con parentesi li rompono: usare `goto`);
  - `.gitattributes` mantiene le righe CRLF quando si scarica da GitHub.
- **Testi** in italiano semplice, per chi non è tecnico; plurali corretti; nessun messaggio di prova visibile all'utente.

## Trappole già incontrate

- **Apostrofi** dentro stringhe con apici singoli: si raddoppiano (`'l''opzione'`).
- `$x = if (...) { @() }` restituisce `$null`, non un array vuoto: inizializzare in modo esplicito.
- **Gruppo "Utenti"** sui Windows in italiano: si indica con il SID `S-1-5-32-545`, non con il nome.
- **`hiberfil.sys`** si trova solo con `Get-ChildItem -Force`: `Test-Path` non è affidabile.
- **Primo accesso:** al primo accesso di un nuovo account Windows reimposta alcuni valori (effetti visivi, ricerca). Per questo esiste "Account esistente" da usare dopo il primo accesso.
- **Registro di un account (`reg load`):** ogni chiave aperta va chiusa (`Get-ValoriChiave` lo fa), altrimenti `reg unload` fallisce. `Mount-RegistroUtente` chiude un registro rimasto aperto da un'esecuzione interrotta.
- **WPF da PowerShell:** un pennello creato con `New-Object` e messo in `Resources` resta "avvolto" da PowerShell e WPF lo rifiuta ("non è un valore valido per la proprietà BorderBrush"). Va creato con `BrushConverter.ConvertFromString`.
- **Gestori di eventi WPF:** `$this` è il mittente; per assegnare variabili serve `$script:`; per gli interruttori dell'utente si usa `Add_Click`, non `Checked` (che scatta anche quando il valore si imposta da codice).

## Interfaccia grafica

- **Caricamento:** `Finestra.xaml` con `XamlReader.Load`; tutti gli `x:Name` finiscono nella tabella `$U` (`$U.ProvaAvvia`, `$U.HomePasso`, ...).
- **Parti dinamiche** (righe delle impostazioni, avvisi, pannelli di esecuzione, account): frammenti XAML creati con `New-DaXaml`. Dentro i frammenti si usa solo `DynamicResource` e i testi si impostano dal codice.
- **Tema:** chiaro o scuro da `AppsUseLightTheme`, accento da `AccentPalette` (variante scura sul tema chiaro, chiara sullo scuro), barra del titolo con `DwmSetWindowAttribute(20)`, contrasto elevato con `SystemColors`. Si ricontrolla ogni 2 secondi.
- **Esecuzione dei moduli:** `[powershell]::Create()` + `BeginInvoke`, nello stesso processo ma su un altro thread. Quello che il modulo scrive con `Write-Host` arriva in `Streams.Information`; un timer da 100 ms lo copia nel riquadro del rapporto. Durante l'esecuzione menu e pagina sono bloccati e la finestra non si chiude.
- **Stile secondo le linee guida Microsoft per Windows 11:**
  - carattere Segoe UI Variable, scala tipografica 12/14/20/28, Semibold solo per i titoli;
  - angoli di 4px per controlli ed elementi della pagina;
  - spaziature 8/12/16;
  - interruttore 40×20, pulsanti alti almeno 32;
  - focus da tastiera a doppio bordo, `AutomationProperties` per i lettori di schermo.

  Il tema Fluent ufficiale di WPF esiste solo da .NET 9, quindi gli stili sono scritti a mano.

## Come provare una modifica

1. Fai un'immagine del disco del PC di prova (es. Rescuezilla).
2. **Controlla** → **Prova** → **Ottimizza** → riavvio → **Controlla** → **Annulla**, sia dalla finestra sia dal menu testuale.
3. Rifai **Prova**: su un PC già ottimizzato deve risultare 0 modifiche (le modifiche non si ripetono).
4. Analisi del codice con PSScriptAnalyzer (gli avvisi su `Write-Host` sono voluti):

```powershell
Install-Module PSScriptAnalyzer -Scope CurrentUser
Invoke-ScriptAnalyzer -Path . -Recurse -Severity Error, Warning -ExcludeRule PSAvoidUsingWriteHost
```

## Versioni

- Motore (`$TemperinoVersione`) e interfaccia (`$TemperinoVersioneGUI`) hanno numeri separati, in `Comune.ps1`.
- Ogni rilascio aggiunge una voce in testa alla sezione VERSIONI del LEGGIMI.
- RC = candidata al rilascio: diventa definitiva dopo la prova su almeno un altro modello di PC.

## Contribuire

Segnalazioni e proposte tramite le Issue di GitHub; modifiche tramite Pull Request, una per argomento, con il rapporto di **Prova** prima e dopo (senza nomi di PC, account e scuola: su GitHub è pubblico). Testi, commenti e messaggi in italiano.
