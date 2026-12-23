# Temperino

**Windows 11 leggero per i PC della scuola.**

Temperino alleggerisce Windows 11 sui computer delle scuole, soprattutto i notebook poco potenti usati a batteria. Spegne telemetria, pubblicità, widget, programmi che restano in memoria e servizi inutili. Rende uguali, e già ottimizzati, tutti gli account creati dopo.

È rivolto agli **assistenti tecnici del Ministero dell'Istruzione e del Merito**, in particolare negli **Istituti Comprensivi** e negli **Istituti Superiori**. Si usa con una finestra in stile Windows 11 oppure con un menu testuale guidato: non serve conoscere PowerShell.

> [!WARNING]
> **Usi Temperino a tuo rischio.** È fornito "così com'è", senza alcuna garanzia.
> Modifica registro, servizi e app di Windows: in caso di problemi potresti dover ripristinare o reinstallare il sistema, con possibile perdita di dati.
> Prima di usarlo fai un'immagine del disco e una copia dei file importanti, e provalo su un solo PC.
> Nei limiti consentiti dalla legge, l'autore non risponde di danni, perdita di dati o interruzioni del servizio. Valgono i punti 15, 16 e 17 della [licenza](LICENSE.txt).

## Prima di usarlo

- **Compatibilità dichiarata: Windows 11 Pro Education 26H2.** È l'unica configurazione su cui Temperino è stato provato.
- **Finora è stato usato in un solo istituto comprensivo**, come progetto nato da esigenze reali.
- **Il codice è stato scritto con Claude**, un modello di intelligenza artificiale di Anthropic. L'idea, i requisiti, le scelte, la direzione del lavoro e le prove sui PC sono di Mario Greco, assistente tecnico, che ha progettato Temperino per esigenze reali di scuola.
- **Progetto personale, non ufficiale:** non è un prodotto del Ministero né di un istituto scolastico.
- Software libero, **copyleft** (GNU GPL v3 o successiva), senza alcuna garanzia.

## Caratteristiche

- Solo PowerShell 5.1 e strumenti già presenti in Windows: nessun componente da scaricare.
- Prima mostra cosa cambierebbe, poi applica; le modifiche a Windows si annullano quasi tutte (vedi [Cosa si annulla](#cosa-si-annulla)).
- Ogni operazione lascia un rapporto `.txt` con nome del PC e data.
- Software libero: GNU GPL v3 o successiva.

> **Versione attuale:** motore 1.3, interfaccia grafica 1.0 RC (candidata al rilascio).
> Provata su Acer TravelMate Spin B3 con Windows 11 Pro Education 26H2.

## Requisiti

- **Windows 11 Pro Education 26H2** (compatibilità dichiarata). Su altre edizioni e versioni Temperino non è stato provato: può funzionare, ma a tuo rischio. Su Home molti criteri vengono ignorati.
- Un account amministratore.

## Come si usa

1. Scarica lo zip dalla pagina [Releases](https://github.com/at-mariogreco/temperino/releases), alla voce **Assets**.
2. Prima di estrarlo: tasto destro sullo zip → **Proprietà** → spunta **Annulla blocco**, se c'è → **OK**. Così Windows non mostra avvisi per i file scaricati da Internet. Poi estrai la cartella sul PC o su una chiavetta.
3. Avvia **Temperino-GUI.bat** (finestra) oppure **Temperino.bat** (menu testuale) e accetta la richiesta di amministratore.
4. Segui i tre passi nell'ordine:
   1. **Controlla**: fotografa lo stato del PC (memoria, durata dell'avvio, servizi, app). Non cambia nulla.
   2. **Prova**: mostra voce per voce cosa verrebbe cambiato. Non cambia nulla.
   3. **Ottimizza**: applica le modifiche a Windows, all'account con cui sei entrato e al profilo predefinito, il modello da cui Windows crea i nuovi account. Poi riavvia.
5. Dopo il riavvio rifai **Controlla** e confronta i due rapporti.

Altre voci: **Account esistente** (per account già creati, es. "Alunno"), **Impostazioni** (SI/no per ogni voce), **Annulla**, **Guida**.

## Cosa non tocca

- **Microsoft Defender:** resta tutto attivo, compresa la protezione cloud. In più viene attivato il blocco delle app potenzialmente indesiderate.
- **Windows Update:** resta attivo. Temperino imposta solo l'orario attivo, per evitare riavvii durante le lezioni.
- Aggiornamenti dei browser e di Office, rete, stampa, Bluetooth, sensori, tastiera touch e penna.

## Cosa si annulla

**Annulla** riporta registro, servizi e attività pianificate di Windows com'erano prima dell'ultima ottimizzazione.

Non tornano indietro: le **modifiche agli account** (account corrente, profilo predefinito, account esistenti), le app tolte ai nuovi account e OneDrive eliminato.

## Voci da valutare

Alcune voci non si annullano o richiedono attenzione nel tempo: nella finestra e nel menu sono segnate con **(!)**.

| Voce | Predefinito | Da sapere |
|---|---|---|
| Elimina OneDrive | no | Non si annulla. Non attivarla se la scuola usa OneDrive o Microsoft 365. |
| Blocca la versione di Windows | no | Va sbloccata prima della fine del supporto della versione. |
| Nuovi account: app come Amministratore | SI | I nuovi account ricevono solo le app che l'Amministratore ha ancora. |

Prima di ottimizzare un PC importante, fai un'immagine del disco.

## Documentazione

- [LEGGIMI.txt](LEGGIMI.txt): istruzioni complete per chi usa Temperino.
- [SVILUPPO.md](SVILUPPO.md): struttura del codice e regole per chi vuole contribuire.

## Segnalazioni

Problemi e proposte: scheda [Issues](https://github.com/at-mariogreco/temperino/issues). Indica versione di Temperino, modello del PC, edizione e versione di Windows.

**Prima di allegare un rapporto, togli i dati della scuola:** i file `.txt` contengono il nome del PC, i nomi degli account e l'elenco dei programmi installati. Le segnalazioni sono pubbliche.

## Autore e licenza

Autore: Mario Greco (2026). Codice scritto con Claude (Anthropic).

Copyleft: Temperino è software libero: puoi ridistribuirlo e/o modificarlo secondo i termini della GNU General Public License, versione 3 o (a tua scelta) successiva. È distribuito senza alcuna garanzia. Vedi [LICENSE.txt](LICENSE.txt).
