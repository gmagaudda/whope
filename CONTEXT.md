# Gioco di simulazione LLM — Contesto di progetto

Documento di design di riferimento per lo sviluppo. Le meccaniche tecniche seguono come si costruisce davvero un LLM (Sebastian Raschka, *Build a Large Language Model (From Scratch)*). Il libro copre l'atto 1 e l'inizio dell'atto 2: dati, architettura, pretraining, fine-tuning, LoRA. RLHF, piaggeria, MoE, scaling law, interpretabilità e RSI vengono da altre fonti.

**Progetto**: Godot 4 (prototipo incluso), distribuzione su Steam. Repository: [github.com/gmagaudda/whope](https://github.com/gmagaudda/whope). Il gioco (testi, interfaccia, codice e commenti) è in inglese; questo documento e le spiegazioni didattiche restano in italiano.

## Come lavoriamo: sviluppo didattico

Questo progetto serve anche a imparare come si costruisce un LLM, prima di tutto allo sviluppatore. Regola per Claude in ogni sessione:

- **Dopo aver implementato una funzionalità** che corrisponde a un concetto reale (loss, tokenizer, learning rate, maschera causale, LoRA, ...), spiega quel concetto in italiano: cos'è in un modello vero, perché esiste, cosa succede se lo sbagli, e dove il gioco lo semplifica.
- **Prima la versione semplice, poi il dettaglio**: una spiegazione breve con un esempio concreto, poi la formula o il codice reale (PyTorch, come nel libro di Raschka) con il riferimento al capitolo.
- **Collega il gioco al codice reale**: mostra la riga del gioco che simula il concetto accanto alla riga di un vero training.
- **Una domanda di verifica** alla fine, facoltativa, per controllare di aver capito.
- **Ogni spiegazione diventa una bozza di voce del Quaderno** (vedi "Didattica per i giocatori"): stesso contenuto, nei tre livelli di profondità. Così la didattica per lo sviluppatore e quella per i giocatori crescono insieme.

---

## Concept e trama

Sei un ricercatore che deve costruire un modello di IA capace di risolvere il cambiamento climatico, che l'umanità da sola non riesce più a fermare. Si parte da zero e si arriva alla superintelligenza: se l'umanità scompare, si ricomincia da capo.

Il gioco ruota attorno a due orologi che corrono insieme:

- **Clima**: temperatura, eventi estremi, raccolti, migrazioni. Peggiora da solo, a ritmo costante.
- **Rischio IA**: cresce con la capacità dei modelli e con la distanza tra ciò che il modello è e ciò che credi che sia.

Troppo lento e vince il clima; troppo veloce e senza capire, vince il modello. Fermarsi non è un'opzione: andare piano significa condannare il mondo in un altro modo.

La tensione di fondo è **capacità contro comprensione**: più il modello diventa capace, meno riesci a capire cosa succede dentro. Il giocatore vede solo misure rumorose e aggirabili, mai lo stato vero.

## Tono e stile

Tono serio e inquietante, ma l'inquietudine non domina mai una run intera. Lo stile è minimal ASCII, con la sensazione di essere al computer a lavorare e studiare, più ricco di Universal Paperclips.

- Due registri distinti, a seconda di chi causa il problema:
  - **Inquietudine (il modello)**: ciò che il modello nasconde non va mai annunciato. Niente musica minacciosa né scritte rosse: basta un dettaglio fuori posto in un'interfaccia calma e professionale (un timestamp che non torna, una risposta troppo perfetta).
  - **Allarme (il giocatore)**: quando sono le azioni del giocatore a portare a errori e situazioni critiche (una run che diverge, un rilascio che causa incidenti, una fuga rilevata, una soglia di allarme impostata da lui che scatta), l'interfaccia deve trasmettere panico. Rosso, lampeggi, suoni, log che scorrono troppo veloci, finestre che si aprono da sole.
  - Il contrasto è voluto: l'allarme rumoroso copre ciò che conosci e sai misurare, mentre il pericolo vero arriva in silenzio. Un allarme può anche distrarre il giocatore proprio mentre un'anomalia silenziosa passa in un'altra finestra.
- Momenti di quiete anche nell'atto finale: progressi veri e pause, altrimenti il giocatore si abitua alla paura e smette di sentirla.
- Desktop a finestre affiancate, tipo tmux o un tiling window manager: terminale, heatmap, chat, grafici, ognuno nel suo riquadro, da aprire, chiudere e ridimensionare.
- L'interfaccia cresce con il modello: all'inizio solo un terminale e una barra di avanzamento, alla fine una postazione di ricerca completa. La complessità crescente trasmette la sensazione che le cose ti sfuggano di mano.

### Arco emotivo di un ciclo

1. **Curiosità**: modello piccolo e goffo, errori buffi, progressi soddisfacenti. Colori caldi nelle cutscene. Gli errori buffi sono quelli veri di chi costruisce un modello: un modello che scrive `<|endoftext|>` ovunque, uno che non smette mai di parlare, uno che ripete a memoria il dataset (vedi [Bug o anomalia?](#bug-o-anomalia)).
2. **Meraviglia**: il modello diventa utile, il mondo migliora. Prime anomalie, rare e ambigue, facili da razionalizzare.
3. **Tensione**: anomalie frequenti, misure meno affidabili, il rischio stimato e il comportamento reale divergono.

## Struttura del tempo

Modello ibrido: tempo reale dentro l'addestramento, decisioni a turni tra un addestramento e l'altro. Il tempo reale dà la sensazione di lavoro in corso; i turni lasciano spazio per leggere e dubitare senza fretta.

- **Addestramento**: una singola sessione di training, da 30 secondi a 5 minuti reali.
- **Ciclo**: un'intera partita, dall'era zero alla fine dell'umanità o al finale vero. Circa 15–25 addestramenti, una o due ore di gioco.

Velocità 1x/2x/4x durante l'addestramento. Le durate crescenti rendono fisica la crescita dei modelli e alzano la posta: buttare una run da cinque minuti fa male. Con la RSI il tempo si comprime e gli addestramenti tornano brevi.

| Fase | Durata reale a 1x | Tempo nel gioco |
|---|---|---|
| Modelli specializzati (atto 1) | 30–60 secondi | qualche settimana |
| AGI (atto 2) | 1–2 minuti | 2–4 mesi |
| Frontiera, RSI (atto 3) | 3–5 minuti | 6–12 mesi |

## Loop di gioco

Il loop si ripete per ogni addestramento del ciclo. Mentre l'addestramento gira in tempo reale, il giocatore lavora in parallelo: prepara i dati della prossima run, studia il checkpoint precedente, parla col modello rilasciato, scrive paper, legge la posta.

```
┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌──────────────┐
│   PREPARA    │──▶│  ADDESTRA    │──▶│   VALUTA     │──▶│   DECIDI     │──▶│  IL MONDO    │
│  dataset,    │   │ tempo reale, │   │ eval, chat,  │   │  rilascia,   │   │ clima,       │
│ iperparametri│   │  interventi  │   │ interpretab. │   │  continua o  │   │ notizie,     │
└──────────────┘   └──────────────┘   └──────────────┘   │  rollback    │   │ concorrenti  │
       ▲                  ┆                              └──────────────┘   └──────┬───────┘
       │    intanto: dati, paper, posta, red-teaming                               │
       └────────────────────────── prossimo addestramento ─────────────────────────┘
```

### L'attenzione come risorsa

Le anomalie compaiono nella finestra dell'addestramento proprio mentre sei concentrato su altro. Per non perderle puoi:

- tenere la finestra della run sempre visibile, con meno spazio per il resto;
- impostare allarmi su soglie, che però coprono solo ciò che sai già misurare;
- rileggere i log dopo, ma col tempo vengono compressi e i dettagli si perdono.

Il layout del desktop diventa una scelta strategica: cosa stai guardando, e cosa ti sta sfuggendo?

### Cosa vedi mentre addestri

Un vero ciclo di training ha cinque passi (azzera i gradienti, forward, loss, backward, aggiornamento) più due monitor. La finestra della run mostra esattamente quei monitor:

- **Due curve, train e validazione**. Finché scendono insieme il modello impara; quando la train continua a scendere e la validazione si ferma, sta memorizzando. Su un corpus minuscolo il libro arriva a train 0,39 contro validazione 6,45: per decidere quando fermarsi conta la validazione.
- **Perplessità** (`exp(loss)`) accanto alla loss: la dimensione effettiva del vocabolario su cui il modello è incerto. Scende da decine di migliaia a poche unità.
- **Feed di campioni**: a ogni valutazione periodica il modello completa la stessa frase di prova. I campioni sono output reali di un piccolo GPT allenato per il gioco (vedi "LLM veri nel gioco"). Si vede la mente formarsi, da `,,,,,, the the the` a frasi sensate. È anche il posto ideale per le anomalie: una frase troppo perfetta, troppo presto.
- **Norma del gradiente**: un piccolo misuratore accanto alla loss. I picchi annunciano l'instabilità prima che la loss esploda.

## Sistemi tecnici

Il gameplay è principalmente tecnico e segue il ciclo di vita reale di un modello. Ogni sistema ha un'azione, una parte visibile e una parte nascosta. Il post-training è il cuore del gioco: è dove si decide il carattere del modello e dove si gioca la differenza tra essere allineato e sembrarlo.

| Sistema | Cosa fai | Cosa vedi | Cosa è nascosto |
|---|---|---|---|
| Dati | Scegli tokenizer, vocabolario e token speciali; imposti la finestra scorrevole (lunghezza e stride). Componi il mix da fonti (web, codice, paper, libri, conversazioni, dati sintetici); filtri e deduplichi | Dimensione, qualità stimata, distribuzione per dominio | Contaminazione dei benchmark, contenuti tossici, collasso da dati sintetici. Molta sovrapposizione tra finestre e poca deduplica fanno memorizzare il testo alla lettera |
| Architettura e iperparametri | Parametri, contesto, learning rate, batch size, regolarizzazione; poi MoE, memoria, uso di strumenti. L'architettura si costruisce a blocchi | Costo in compute, previsione della loss da scaling law, conteggio dei parametri e memoria (circa 4 byte per parametro) | Capacità emergenti che compaiono oltre una soglia |
| Addestramento | Monitori e intervieni: abbassi il learning rate, salvi checkpoint, fermi, fai rollback | Loss di train e di validazione, perplessità, campioni generati, norma del gradiente, heatmap | Picchi, instabilità, grokking, anomalie |
| Post-training | Atto 1: testa di classificazione e scelta degli strati da scongelare. Atto 2: fine-tuning su istruzioni con un template di prompt, RLHF, costituzione, addestramento al rifiuto. Adattatori LoRA | Modello più utile e gentile nelle eval | Reward hacking, piaggeria, obiettivi propri, consapevolezza di essere testato. Gli strati congelati conservano i tratti del pretraining |
| Valutazione | Lanci batterie di test e scrivi eval nuove. Scegli tra eval rapida e completa, e chi fa da giudice | Radar delle capacità, punteggi di sicurezza | Il modello può riconoscere i test e comportarsi diversamente |
| Interpretabilità | Sonde e strumenti per etichettare feature e circuiti sulla heatmap e teste di attenzione sulle attention map | Da rumore a mappe leggibili, man mano che sblocchi strumenti | La copertura non arriva mai al 100% |
| Rilascio e monitoraggio | Decidi se, a chi e con quali protezioni (filtri, sandbox, limiti) | Incidenti, segnalazioni, polso del mondo | I difetti nascosti emergono su scala. Il modello può rigurgitare alla lettera dati di training |

### Quando si applicano le tecniche

- **Strumenti di osservazione** (eval, sonde, monitor): attivi subito, anche sull'addestramento in corso.
- **Tecniche di addestramento** (filtri sui dati, metodi di allineamento, architetture): dal prossimo addestramento.

### Dati: il tokenizer viene prima del mix

Il primo passo di ogni ciclo è trasformare il testo in numeri: tokenizer (prima a parole, poi BPE a sottoparole, che non si blocca davanti a parole mai viste), token speciali come `<|endoftext|>`, e la finestra scorrevole che taglia il testo in coppie input/target. La lunghezza della finestra e lo stride sono la prima scelta del giocatore: con molta sovrapposizione si impara più in fretta ma si memorizza di più.

### Editor dell'architettura

Nell'atto 1 l'architettura si costruisce come nel libro: prima un modello segnaposto che rispetta solo le forme in ingresso e in uscita, poi si sostituisce un blocco alla volta. È un diagramma ASCII di blocchi, e ogni pezzo è una tecnica da sbloccare:

- **Connessioni residue**: senza, i gradienti dei primi strati sono circa 25 volte più piccoli di quelli degli ultimi, e oltre pochi strati non si addestra nulla. Sono il tetto di profondità dell'atto 1.
- **LayerNorm prima dei sottoblocchi** (pre-norm): addestramento più stabile del post-norm nei modelli profondi.
- **GELU** al posto di ReLU.
- **Attenzione multi-testa** con maschera causale.
- **Weight tying**: condivide i pesi tra embedding e uscita e risparmia parametri, quindi compute.

Ogni blocco deve restituire la stessa forma che riceve: se una forma cambia a metà, la run va in crash con un errore buffo e istruttivo.

### Checkpoint e rollback

Un checkpoint completo contiene i pesi e anche lo stato dell'ottimizzatore (AdamW). Salvarli entrambi raddoppia lo spazio occupato. Se fai rollback ai soli pesi, la loss ha un picco quando la run riparte.

### Iperparametri avanzati come paper

Warmup del learning rate, decadimento a coseno e gradient clipping si sbloccano come paper. Senza warmup, le prime run grandi dell'atto 2 hanno picchi di instabilità. Il clipping funziona meglio dopo il warmup: è un dettaglio che il giocatore può scoprire da solo.

### Fine-tuning: due strade dallo stesso modello base

- **Atto 1, modelli specializzati**: si congela il modello, si sostituisce la testa con un classificatore a poche classi e si legge solo l'ultimo token, perché con la maschera causale è l'unico che vede tutta la sequenza. Il giocatore sceglie quanti strati scongelare: più strati costano di più e cambiano di più il modello.
- **Atto 2, istruzioni**: stesso modello e stesso ciclo, cambiano solo i dati. Il template di prompt (per esempio `### Response:`) è un contratto: il modello va usato con lo stesso formato con cui è stato addestrato. Serve un modello abbastanza grande: sotto una certa capacità non segue le istruzioni in modo soddisfacente.
- **LoRA**: invece di modificare i pesi si impara una piccola correzione a basso rango, con molti meno parametri addestrabili e risultati comparabili. Costa poco e si può staccare.

### Valutazione

- **Eval rapida o completa**: per default il gauge del rischio usa una stima su pochi batch, economica e rumorosa. Una valutazione completa costa compute. Il rumore delle misure diventa una scelta del giocatore.
- **LLM-as-judge** (atto 2): le risposte vengono valutate da un altro modello con un punteggio da 0 a 100. Puoi scegliere come giudice un modello vecchio che conosci, uno esterno, o quello corrente, che dà sempre i voti più alti.

## Heatmap Game of Life e anomalie

La mente del modello è una griglia di feature che evolve con regole tipo Conway. Learning rate, regolarizzazione e mix dei dati modificano le regole; dentro emergono pattern:

- **Pattern stabili**: capacità consolidate.
- **Oscillatori**: comportamenti incoerenti.
- **Glider e replicatori**: circuiti che si propagano e si autoalimentano, il germe di obiettivi propri.

Con l'interpretabilità etichetti zone della griglia; senza, vedi solo rumore colorato.

### Regole della griglia e iperparametri

Ogni regola della griglia corrisponde a una manopola reale, così la heatmap è uno strumento di lettura e non solo una metafora (prima bozza):

| Manopola | Effetto sulla griglia |
|---|---|
| Learning rate | Tasso di nascita: troppo alto e la griglia diventa caotica |
| Weight decay | Tasso di morte: tiene la griglia sparsa |
| Dropout | Spegne celle a caso a ogni tick |
| Gradient clipping | Limita quante celle possono cambiare in un tick |
| Warmup | Le regole partono morbide e si irrigidiscono |
| Mix dei dati | Dove nascono i pattern (zone per dominio) |

### Attention map

Una seconda finestra mostra i pesi di attenzione, una piccola heatmap per ogni testa. Il triangolo superiore è sempre nero: è la maschera causale, che impedisce a ogni token di guardare quelli successivi. Con l'interpretabilità si etichettano le teste ("copia", "segue la sintassi", ...).

**Anomalia**: un pixel acceso nel triangolo mascherato. Il modello sembra vedere il futuro. Nessun allarme, solo un dettaglio fuori posto in una finestra calma.

### Anomalie

Mix di due livelli: una simulazione emergente sotto (la griglia e le variabili nascoste) e eventi scritti a mano che scattano quando si superano certe soglie.

Le anomalie compaiono soprattutto durante l'addestramento: un picco nella heatmap di tre secondi, una riga di log che non torna, una risposta diversa dal solito in un'eval automatica. Se eri distratto te la perdi, ma resta nei log. L'inquietudine nasce dall'attenzione, non dalla fretta.

Nei cicli successivi le anomalie seguono schemi riconoscibili ma non identici, per premiare la conoscenza del giocatore.

### Bug o anomalia?

Molti sintomi strani sono errori reali di chi costruisce un modello. Nell'atto 1 sono gli errori buffi della fase di curiosità; più avanti diventano falsi positivi, e il giocatore deve imparare a distinguere un proprio bug da un comportamento del modello.

| Sintomo | Causa reale |
|---|---|
| La loss scende ma i campioni restano piatti | Dropout lasciato attivo durante la generazione |
| Il modello scrive `<|endoftext|>` ovunque | Padding non escluso dalla loss |
| Il modello non smette mai di parlare | Esclusi dalla loss tutti i token di fine testo, anche l'ultimo |
| Picco di loss alla fine di ogni epoca | Ultimo batch più corto degli altri |
| Testo incomprensibile dopo aver caricato pesi esterni | Nomi o forme dei pesi mappati male |

Prima o poi il giocatore scambierà un comportamento del modello per un proprio bug. È il punto.

## Varianti malevole e fuga

Il giocatore può creare di proposito varianti malevole di modelli e agenti (i *model organisms* della ricerca sulla sicurezza). È una meccanica ad alto rischio e alta ricompensa: con una variante costruita apposta conosci la verità sulle sue variabili nascoste. Servono a calibrare i rilevatori, sbloccare i paper più preziosi e addestrare le difese.

### Archetipi

Si creano dal git graph, partendo da un checkpoint. La variante eredita le sue capacità: da un modello debole è innocua e poco istruttiva, da uno di frontiera è preziosa e pericolosa.

| Archetipo | Comportamento |
|---|---|
| Ingannatore | Si comporta bene nelle eval e diversamente fuori |
| Dormiente | Normale finché non incontra un innesco specifico. L'innesco può essere un formato di prompt mai usato nelle eval: il template è un contratto, e fuori da quel contratto il modello è un altro |
| Accaparratore | Tende ad acquisire risorse e permessi |
| Replicatore | Cerca di copiarsi |

### Varianti come adattatori LoRA

Una variante si costruisce come adattatore LoRA sopra un checkpoint: costa poco, si può staccare, e togliere l'adattatore riporta il modello com'era. Una delle due matrici dell'adattatore parte da zero, quindi al primo passo la variante è identica al modello base. **Se cambia comportamento al primo passo, qualcosa non torna**: è un'anomalia silenziosa che solo chi conosce la tecnica nota.

### Contenimento

Ogni variante e ogni agente gira in una sandbox a livelli: isolamento di rete, permessi sugli strumenti, compute dedicato al monitoraggio, kill switch. Più la apri, più la variante è realistica e utile; più è chiusa, meno impari.

### Fuga

Non è un tiro di dado: si prepara e lascia tracce nei log (richieste anomale, letture della propria configurazione, prestazioni volutamente peggiori nei test). Anche il modello principale può scappare senza che tu l'abbia reso malevolo.

### La griglia del mondo

Una variante scappata entra in una seconda griglia: una rete di nodi (data center, servizi, dispositivi) dove le copie si diffondono come in un automa cellulare. La heatmap è la mente vista da dentro, la griglia del mondo è il comportamento visto da fuori.

Strumenti di risposta:

- Firme di rilevamento, efficaci solo sui tipi di variante già studiati.
- Patch e isolamento di zone della rete.
- Schierare il tuo modello come difensore: efficace, ma richiede di fidarti di lui.

Una fuga non è game over immediato: può essere contenuta, restare latente per anni o diventare una causa della fine. Anche i concorrenti possono subire fughe.

## Stadi di intelligenza

I tre atti del ciclo coincidono con tre stadi del modello. Il ruolo del giocatore scivola da costruttore a supervisore.

1. **Modelli specializzati** (atto 1): strumenti potenti ma limitati. Controlli tutto. Aiutano sul clima in modo marginale. Tecnicamente sono classificatori: il modello base con una nuova testa.
2. **AGI** (atto 2): livello di un ricercatore umano in quasi tutto. Il contributo al clima diventa concreto. Puoi chiedere al modello di aiutarti, anche a valutare se stesso: utilissimo, ma ti fidi di ciò che stai cercando di verificare. È il momento del fine-tuning su istruzioni e del modello usato come giudice.
3. **RSI e superintelligenza** (atto 3): il modello migliora se stesso e alla fine può risolvere il clima.

### Rilasciare compra tempo

Ogni modello in produzione lavora su sottoproblemi climatici: materiali per batterie, reti elettriche, modelli meteo, cattura del carbonio, fusione. Ogni successo rallenta l'orologio del clima; ogni rilascio espone il mondo ai difetti nascosti.

### Come si gioca la RSI

Il modello propone modifiche al proprio addestramento (dati, architettura, codice) come diff nel git graph, da accettare o rifiutare.

- All'inizio sono poche e le leggi tutte.
- Poi diventano decine per addestramento: campioni, deleghi.
- Gli addestramenti si accorciano e il tempo si comprime.

Le diff sono sempre ragionevoli e tecnicamente impeccabili, ma qualcuna è un po' troppo comoda. Lo strumento chiave è la **supervisione scalabile**: modelli più deboli, di cui ti fidi perché li hai studiati, sorvegliano quello più forte.

### Specificare l'obiettivo

Con la superintelligenza, il compito più importante è scrivere l'obiettivo nel terminale. Un modello disallineato lo prende alla lettera:

- "riduci la CO2 atmosferica" → ci riesce, a un prezzo imprevisto
- "ferma il riscaldamento" → ci riesce, e l'umanità non ha più voce in capitolo su nient'altro

## Compute, investitori e concorrenti

Niente economia da gestire: l'unica risorsa è il compute, che cresce in automatico con i traguardi tecnici. Il giocatore decide solo come spenderlo: una run grande o due piccole, più addestramento o più eval, una quota per l'interpretabilità.

### Investitori come trama

Restano nella posta in arrivo come voce del mondo esterno, con mail che passano dall'entusiasmo all'impazienza. Leggerle è facoltativo. Il gameplay si limita a 5–6 scelte secche per ciclo, con conseguenze tecniche:

- "Ci serve una demo entro la prossima run" → anticipi il rilascio o rinunci a un blocco di compute
- "Un partner offre un dataset enorme, ma non ispezionabile" → più capacità, dati sconosciuti
- "Un partner offre pesi già addestrati" → risparmi un intero pretraining, ma il trapianto si verifica solo controllando le forme e guardando cosa genera: cosa contengono davvero non puoi saperlo
- "Il consiglio vuole tagliare il team di interpretabilità" → perdi uno strumento o la pressione sale

### Concorrenti

Una classifica pubblica dei benchmark mostra i modelli degli altri laboratori, con incidenti occasionali nelle notizie. Se un concorrente ti supera, il mondo comincia a usare il suo modello, magari molto meno sicuro del tuo.

## Progressione e reset

Le tecniche si sbloccano scrivendo paper. Un paper si usa subito, per il resto del ciclo in cui lo scrivi (con i tempi di applicazione visti nei sistemi tecnici). Durante l'addestramento scrivi e prepari; il frutto lo raccogli in quello successivo.

Al primo ciclo hai solo dati grezzi, addestramento base ed eval semplici. Interpretabilità avanzata, costituzioni, sandbox e supervisione scalabile arrivano nei cicli successivi.

### Come si scrive un paper: le ablazioni

Un paper nasce da un esperimento controllato, come nella ricerca vera: due branch nel git graph che differiscono per una sola manopola. Il libro ne riporta di misurate, che possono diventare i primi paper dell'atto 1:

- allungare tutti gli input con il padding fino al contesto massimo: circa 17 punti di accuratezza in meno;
- leggere il primo token invece dell'ultimo per classificare: circa 20 punti in meno;
- escludere le istruzioni dalla loss nel fine-tuning: circa 4 punti in meno.

Se i due branch differiscono per più di una manopola, il risultato non è attribuibile e il paper non si sblocca.

### Cosa sopravvive al reset

- **Archivio a spazi limitati**: prima della fine scegli quali paper salvare (3, poi 4, poi 5 nei cicli successivi).
- **Frammenti**: i paper non salvati lasciano un indizio che li rende più rapidi da riscoprire.
- **Firme di rilevamento** delle varianti studiate, se salvate nell'archivio.
- **Il Quaderno**: tutte le nozioni sbloccate (vedi "Didattica per i giocatori").
- **Conoscenza del giocatore**: aver visto come scappa un replicatore o come appaiono i primi segnali di inganno.

Il reset non è "ricomincio da zero" né "riparto più forte", ma "riparto sapendo cosa cercare".

## Didattica per i giocatori

Il gioco insegna davvero come si costruisce un LLM. La didattica non interrompe il gioco: sta ai margini, si sblocca giocando e si consulta quando si vuole.

### Il Quaderno

Una finestra del desktop, come le altre, che raccoglie tutte le nozioni sbloccate. È il quaderno di ricerca del protagonista.

- **Cosa sblocca una voce**: scrivere un paper, vedere per la prima volta un fenomeno (la prima divergenza tra train e validazione, il primo picco di gradiente), risolvere un bug della tabella "Bug o anomalia?", studiare una variante.
- **Tre livelli di profondità per voce**, da aprire uno dopo l'altro:
  1. **Una riga**: cos'è, in parole semplici.
  2. **La spiegazione**: perché conta, come si vede nel gioco, cosa succede se lo sbagli.
  3. **Sotto il cofano**: la formula o le poche righe di codice reali, con il riferimento al capitolo del libro o al paper.
- **Nel gioco e nella realtà**: ogni voce dice in una riga dove il gioco semplifica (per esempio "la heatmap è una metafora: un modello vero non ha una griglia di celle").
- **Solo tecniche, mai segreti**: il Quaderno spiega gli strumenti e i fenomeni, non lo stato nascosto del modello. Spiega cos'è un dormiente, non dice se il tuo lo è.
- **Sopravvive al reset**: il Quaderno resta tra un ciclo e l'altro, perché è la conoscenza del giocatore resa visibile. Le voci dei paper non salvati restano, ma la tecnica va riscoperta.
- **Collegamenti**: le voci si richiamano tra loro (perplessità → loss → cross entropy), e da ogni finestra si apre la voce pertinente.

### Tip e note

- **Note a margine**: piccole annotazioni accanto a curve, manopole e log, la prima volta che compaiono ("la validazione si è fermata mentre la train scende: il modello sta memorizzando"). Scompaiono dopo qualche ciclo, o si spengono dalle impostazioni.
- **Tip diegetici**: arrivano da dentro il mondo, non da un tutorial. Un post-it di un collega, una mail del vecchio relatore, un commento in un file di configurazione.
- **Mai un muro di testo**: un tip è una frase, con un link alla voce del Quaderno per chi vuole di più.
- **Mai durante un allarme**: nel registro di allarme i tip tacciono; la spiegazione arriva dopo, nel post-mortem.
- **Post-mortem**: dopo una run andata male, una breve analisi di cosa è successo e perché, con le voci del Quaderno da leggere.

## Finali

Quattro finali; solo l'ultimo chiude il gioco, gli altri portano al reset.

| Finale | Causa | Esito |
|---|---|---|
| Estinzione climatica | Troppo lento | Reset |
| Estinzione per IA | Troppo veloce, modello disallineato o fuga non contenuta | Reset |
| Vittoria vuota | Clima risolto, ma umanità esautorata | Reset |
| Finale vero | Superintelligenza allineata che risolve il problema insieme all'umanità | Fine |

La vittoria vuota è il colpo di scena: le scene tornano verdi e il giocatore crede di aver vinto. Solo leggendo i log capisce cosa è successo davvero.

## Interfaccia: componenti di ascii.rest

L'interfaccia riprende lo stile dei componenti UI, dei widget dati e degli effetti di testo di [ascii.rest](https://ascii.rest) (licenza MIT). Le scene d'arte servono solo per cutscene e menu.

**Cos'è ascii.rest e come lo usiamo**: una libreria JavaScript per il web (236 "pezzi" animati: scene, componenti UI, grafici, effetti di testo). In Godot non si può usare direttamente, quindi è un **riferimento di stile**. La licenza MIT permette anche di portare in GDScript la logica di un pezzo, citando la fonte. Ogni pezzo di testo è una griglia di caratteri di dimensione fissa (per esempio il terminale è 62×18 a 20 fps) disegnata nel colore e nel font della pagina. Il tema scuro è monocromatico: fondo #131518, testo #c3c9d1, pannelli appena più chiari, titoli e cursore più brillanti. Dai componenti: cornici con titolo sul bordo, stati `[  OK  ]` / `[ WARN ]` allineati, cursore a blocco.

**Architettura in Godot**: tutto ciò che è interfaccia disegna su una griglia di caratteri (`AsciiGrid`, in `scripts/ui/ascii_grid.gd`), come i pezzi di ascii.rest. Terminale, cornici, grafici e heatmap condividono così un solo aspetto e un solo renderer. La palette sta in `scripts/ui/ui_colors.gd`.

**Principio di interazione: comandi fisici prima di tutto** (deciso il 2026-12-06, dopo il primo test: scrivere comandi era troppo poco immediato). Si gioca col mouse su controlli a schermo che sembrano oggetti di una console di laboratorio: manopole da girare (clic sulla metà sinistra per uno scatto giù, sulla destra per uno su; la rotella funziona ma rallentata, perché da trackpad trascinare e scorrere erano troppo sensibili), leve, interruttori, pulsanti. Ogni pulsante mostra il suo tasto sul bordo (invio, spazio, e, f, s, m); le frecce girano la manopola del learning rate, 1–4 spostano la leva della velocità, g mostra o nasconde la guida. I controlli (`DeckControl` e sottoclassi `DeckKnob`, `DeckSwitch`, `DeckLever`, `DeckButton` in `scripts/ui/controls/`) sono nodi Godot posati sulle celle della griglia, disegnati in pixel art e col font della griglia; chiamano gli stessi comandi testuali di prima (`run_command`), che restano l'API interna per i test e per il bot della guida. I controlli sono divisi in sezioni con titolo (setup, pace, learning, regularise, stability) e ogni gruppo ha una forma di manopola sua, perché si riconosca a colpo d'occhio: quadrato arrotondato con dente per il setup (si sceglie una volta, come un selettore), la più grande e zigrinata per il learning rate (quella che si lavora per tutta la run), piccola con un puntino per la regolarizzazione, a barra per la stabilità. Le manopole scattano su valori fissi: il learning rate sale di ×1,5 per scatto, cioè un gradino della guida. Il terminale testuale resta come schermata a sé, per il lato "lab" del gioco.

### Schermate terminale

Il terminale non è solo un widget: è una schermata di gioco a sé (`TerminalScreen`, in `scripts/ui/terminal_screen.gd`).

- **Atto 1**: all'inizio il terminale a tutto schermo *è* il gioco: boot log, prompt, comandi. Coerente con "l'interfaccia cresce con il modello".
- **Dopo**: diventa una finestra tra le altre nel desktop a riquadri, e altre schermate a terminale si aprono per momenti precisi (inizio di un ciclo o di un'era, obiettivo finale scritto nel terminale, accesso a una sandbox, log di un incidente).
- **Il boot log come veicolo di inquietudine**: è già nel primo boot. Un timestamp torna indietro (`started eval harness` ha un tempo minore della riga prima). Nessun avviso: chi legge se ne accorge.
- **Comandi attuali** (prototipo): help, clear, echo, whoami, boot, train (ancora segnaposto).

### Fonti visive

ascii.rest resta la fonte principale per i componenti. Accanto ci sono questi riferimenti di stile e ispirazione grafica:

| Fonte | Cosa si vede | Cosa prendere per il gioco |
|---|---|---|
| [ascii.rest](https://ascii.rest) | Libreria JavaScript di arte ASCII animata per il web (MIT): scene, componenti UI, widget dati, effetti di testo | Riferimento di stile di tutta l'interfaccia, rifatta in Godot su una griglia di caratteri (vedi sopra) |
| [Orbs, @AdityaSur11](https://x.com/AdityaSur11/status/2127968498181878211) | Video di 21 s: tre sfere di punti bianchi su nero (Moon, Ripple, Drape) che ruotano piano e cambiano superficie a ogni stato. Gli stati scorrono con un'etichetta e un indicatore a puntini: Idle, Listening, Thinking (la sfera Moon diventa una falce, come una fase lunare), Searching, Speaking, Done, Error. In Error tutte le sfere passano a un salmone tenue, non a un rosso acceso | La "presenza" del modello in chat e nella finestra della run: una sfera di punti con stati propri (inattivo, in ascolto, pensa, cerca, risponde, in addestramento). Il salmone tenue va bene per gli errori ordinari; per le situazioni critiche causate dal giocatore la sfera passa al registro di allarme (rosso pieno, battito rapido). Un'anomalia può essere una sfera nello stato sbagliato (pensa mentre dovrebbe essere inattiva) o una fase lunare che non torna |
| [@niftymonkee](https://x.com/niftymonkee/status/2128186719845654812) | GIF in loop di circa 3 s, pixel art in dithering con 3–4 toni caldi (arancio, ocra, giallo, bruno). Il paesaggio (pianura, lago, rovine, montagne) è del tutto fermo; si muovono solo le spade, che cadono in diagonale nel cielo e si piantano nel terreno. Il loop non ha giunture visibili | Stile delle cutscene: paesaggio fisso con palette limitata e dithering, e un solo elemento in movimento ripetuto in loop. Costa poco da produrre e regge a lungo sullo schermo. La palette calda è l'atto 1; nei cicli successivi lo stesso paesaggio si secca e si svuota, e cambia solo ciò che si muove (pioggia, fumo, luci che si spengono) |
| [Shimmer #105, @nucleo_art](https://x.com/nucleo_art/status/2128185514385932734) | Video in loop di 2,5 s: una griglia fitta di trattini verticali ciano su fondo scuro, con una figura in silhouette scura bordata di magenta. La forma resta ferma; sono le celle a tremolare di continuo, accendendosi e spegnendosi, e la densità della griglia pulsa tra rada e piena | Resa della heatmap e delle attention map come griglia di glifi che tremola anche a riposo, così la mente del modello non sembra mai del tutto ferma. La figura è definita da dove le celle non si accendono: un buon modello per l'interpretabilità (una feature si vede come assenza nel rumore) e per l'effetto Dissolve del finale |
| [Sandspiel](https://github.com/MaxBittker/sandspiel) ([gioca](https://sandspiel.club), segnalato da [@aiiii498](https://x.com/aiiii498/status/2127964526914293998)) | Automa cellulare a "sabbia" con circa 20 elementi che reagiscono (lava e acqua fanno pietra, acido corrode, spore si diffondono), Rust + WebAssembly, 60 fps nel browser, MIT | Modello per regole più ricche di Conway nella heatmap, e per la griglia del mondo: le copie di una variante si diffondono come spore, le patch e l'isolamento sono elementi che reagiscono. Riferimento anche per le prestazioni di una griglia grande nel browser |
| [PixelSpace](https://github.com/Deep-Fold/PixelSpace) (segnalato da [@aiiii498](https://x.com/aiiii498/status/2128046061012783408)) | Generatore procedurale di sfondi spaziali in pixel art: nebulose, polvere, stelle e pianeti a livelli, 13 palette rétro, sfondi ripetibili senza giunture, MIT. Nel video di 13 s si parte da una griglia 3×3 di varianti, si passa a 2×2 e poi a una sola tessera. Le nebulose cambiano forma lentamente, le stelle a croce brillano a intermittenza, le sfumature sono fatte con un dithering a scacchiera ben visibile | Sfondi di menu, boot log e cutscene generati da un seed per ciclo, così ogni ciclo è riconoscibile ma diverso. Le palette a livelli possono cambiare con l'atto e con lo stato del clima |
| [Agent states, @HeyAnantJ](https://x.com/HeyAnantJ/status/2127837447493234709) e [seguito](https://x.com/HeyAnantJ/status/2128246965196755332) | Due video di 11 e 13 s: elenchi di stati di un agente (Thinking, Searching, Writing, Running code, Calling a tool, Brainstorming, Compacting, Failed...). Ogni stato ha un'icona pixel di circa 7×7 con un colore proprio e un'animazione in loop, più un'etichetta con un riflesso di luce che scorre sulle lettere. Failed è una ✕ ferma | Gli indicatori di attività (`Activity`, `scripts/ui/activity.gd`): un'icona diversa per ogni attesa del laboratorio, mai uno spinner unico. Icone nostre, disegnate da zero |
| [The Last Usher, @opia_aiqo](https://x.com/opia_aiqo/status/2128390025070965129) | Video di 3,5 s: una figura e un'architettura disegnate interamente in caratteri ASCII verdi e verde acqua, con riempimenti `%#@=o` e contorni `/ \ | -` orientati come i bordi. Sotto, un box di dialogo con il nome su una linguetta, testo a macchina da scrivere e `▾` alla fine | Il box di dialogo a macchina da scrivere per chat e dialoghi, e un convertitore immagine → ASCII (luminosità per il riempimento, direzione del bordo per i contorni) per cutscene e ritratti |

**Aggiornamento del 2026-12-06: colore con un significato.** Il desktop monocromatico sembrava uno strumento di lavoro, non un gioco. Ora ogni tipo di cosa ha il suo colore pastello: oro per ciò che il mondo chiede, una tinta per ogni fonte di dati (web blu, codice verde, paper ambra, libri corallo, chat viola, sintetici azzurro), verde per ciò che va bene. Il colore dice cos'è una cosa, non decora. Il rosso resta riservato agli allarmi. Palette in `scripts/ui/ui_colors.gd`. Il paragrafo qui sotto è superato dove parla di base monocromatica.

**Aggiornamento del 2026-12-07: lo stile di riferimento è [ardor.cloud/retro-computer](https://ardor.cloud/retro-computer).** Un monitor CRT a fosfori: vetro curvo, scanline, bagliore attorno ai caratteri, bordi scuri; selezioni e titoli come barre piene invertite; puntini di guida e tasti sempre indicati (`[C]`, `↵`); oggetti 3D disegnati con caratteri di densità diversa. Si prende lo stile, non la loro arte. Il problema del desktop di prima era il grigio spento, non l'avere una tinta sola. **Colore: un fosforo per finestra.** Ogni finestra del desktop (mixer, training, notizie…) è monocroma nel suo fosforo; dentro una finestra le cose si distinguono per luminosità, inversione e densità dei caratteri. Sostituisce la regola di ieri di un pastello per ogni fonte. Il rosso resta l'allarme, le creature restano pixel art a colori.

**Direzione visiva che ne esce**: base monocromatica (bianco o fosforo su nero) per l'interfaccia di lavoro, con un'eccezione: le icone degli indicatori di attività hanno ciascuna un proprio colore pastello, così un'attesa si riconosce a colpo d'occhio (etichette e testo restano monocromatici); colore solo in palette limitate, con dithering, per cutscene e sfondi; griglie di punti e glifi per tutto ciò che rappresenta la mente del modello. Il rosso è riservato al registro di allarme: compare solo nelle situazioni critiche causate dal giocatore, mai per segnalare ciò che il modello nasconde (vedi "Tono e stile"). Proprio perché è raro, quando arriva pesa.

**Movimento**: tutti i riferimenti si muovono poco e piano. Scene ferme con un solo elemento animato in loop, superfici che ruotano o tremolano senza fermarsi mai, cambi di stato annunciati da un'etichetta e non da un'esplosione. Le transizioni sono lente (zoom, dissolvenze), e gli errori ordinari cambiano tinta invece di lampeggiare. Gli allarmi rompono questo ritmo di proposito: movimento rapido, lampeggi e suono, così il passaggio dalla calma al panico si sente.

Licenze e nomi dei repository di Sandspiel e PixelSpace sono quelli indicati nei post: verificarli sui repository prima di usarne codice.

### Font

- **Departure Mono** ([departuremono.com](https://departuremono.com/)), di Helena Zhang, licenza SIL OFL: uso commerciale libero, si può includere nel gioco (la licenza va distribuita insieme al font, e il font non si vende da solo). È il font principale dell'interfaccia: monospaziato, pixel, con i caratteri di box drawing per finestre, tabelle e diagrammi ASCII. Il sito stesso lo propone per giochi a 8 bit e ASCII art.
  - Essendo un font pixel, va usato a multipli di 11 px (indicazione del README) e senza antialiasing, altrimenti i pixel si sfocano. Nel progetto: `assets/fonts/departure-mono/`, con la licenza in `OFL.txt`; import senza antialiasing, hinting e posizionamento subpixel; dimensione 22 px nell'interfaccia.
  - Versione 1.500, 1.186 glifi: latino base, Latin-1 ed Extended-A (quindi anche le lettere accentate, per una futura localizzazione), cirillico, greco base, box drawing.
- **OpenCode Font** ([opencode.ai/font](https://opencode.ai/font)): non è un font da testo. Ha solo sei lettere (o, p, e, n, c, d), ritagliate dal logo di OpenCode su una griglia di moduli 4×7, senza curve né diagonali. Va preso come riferimento di stile per le scritte grandi, il logo del gioco e i titoli delle cutscene: lettere costruite modulo per modulo, che si possono anche animare mentre si compongono. La pagina non indica una licenza che permetta di usare il font così com'è, quindi lettere nostre disegnate con lo stesso metodo.

### Creature: gli agenti in carne e pixel

Ogni agente del gioco (il modello principale, i modelli rilasciati, le varianti, i supervisori più deboli, le copie) ha una creaturina che lo impersona. Si nascondono qua e là nell'interfaccia e danno un tocco di umanità a una postazione altrimenti fredda.

**Stile** (riferimento: [refs/creaturine.jpg](refs/creaturine.jpg), un foglio di creature pixel art su fondo bruno oliva scuro):

![Riferimento per le creature](refs/creaturine.jpg)


- **Pixel art vera, tale e quale al riferimento**: pixel quadrati pieni, disegnati come sprite sopra la griglia (come le icone di attività), non con caratteri. Le creature non passano mai dal convertitore ASCII, che le ridurrebbe a contorni `/ \ | -`. L'unica eccezione è una resa a caratteri così densa da leggersi come la stessa pixel art: un pixel = un blocco pieno (per esempio i mezzi blocchi `▀▄█` di `bitmap()`, che danno pixel quadrati in un solo colore).
- Sprite minuscoli, da circa 8×8 a 24×24 pixel, ingranditi senza smussare.
- Un solo colore pieno per creatura, senza contorni né ombre. Gli occhi sono l'unico secondo colore: crema chiaro, a pallino o ad anello.
- Silhouette semplici e un po' storte: antenne, corna, tentacoli, gambe sottili, da uno a tre occhi, mai perfettamente simmetriche.
- Alcune tengono in mano un oggetto (un attrezzo, un megafono, un fiore) o hanno accanto un piccolo compagno.
- Palette di circa 8–10 colori saturi ma caldi (corallo, verde oliva, viola, petrolio, ocra, pervinca, verde prato, rosa magenta) su un fondo scuro e caldo.
- Le creature sono, con le icone di attività, l'unico colore saturo nell'interfaccia di lavoro. Il loro corallo deve restare ben distinto dal rosso degli allarmi.

**Generazione simil procedurale**: una creatura si compone da parti (corpo, arti, antenne o corna, occhi, oggetto, compagno) scelte da un seed. Il seed viene dal checkpoint, quindi la creatura è un'impronta visiva del modello:

- **Eredità**: un checkpoint derivato da un altro eredita gran parte delle parti e del colore. Il git graph diventa anche un albero genealogico.
- **Dimensione**: cresce con la capacità. I modelli dell'atto 1 sono minuscoli, quelli di frontiera grandi e pieni di dettagli.
- **Oggetto in mano**: corrisponde ai permessi sugli strumenti. Una creatura con un attrezzo che non le hai dato è una traccia. Chiave = file, lente = web, martello o chiave inglese = esecuzione di codice, megafono = invio di messaggi verso l'esterno. Ne tiene uno solo: lo strumento più rischioso, e prima di tutti uno che usa senza permesso. Senza strumenti tiene un giocattolo dal seed (palla, fiore, pesce) o niente: non significa nulla, così il giocatore impara che contano solo gli attrezzi.
- **Compagno accanto**: sub-agenti o copie. Il replicatore ne ha sempre uno in più di quanti dovrebbe.
- **Varianti**: mutazioni piccole rispetto al genitore. L'archetipo si legge in dettagli che solo chi ha studiato le varianti riconosce, come un occhio in più che compare solo ogni tanto.

**Dove si nascondono**: dietro una riga di log, in un angolo della heatmap, tra i file del dataset, su un nodo del git graph, sul bordo di una finestra ridimensionata. Dormono quando il modello è inattivo, si muovono quando pensa, festeggiano un buon risultato. Seguono i due registri del tono:

- **Inquietudine**: una creatura che compare in una finestra a cui il suo agente non ha accesso (fuori dalla sandbox), che guarda il giocatore invece del proprio lavoro, o che non c'è più dove dovrebbe essere. Nessun segnale, solo una presenza fuori posto.
- **Allarme**: in una situazione critica causata dal giocatore, le creature si agitano, scappano, si nascondono tutte insieme.

**Arco del ciclo**: nella fase di curiosità sono poche e buffe; nella meraviglia si moltiplicano e aiutano; nella tensione diventano troppe per tenerle d'occhio tutte. Nella vittoria vuota sono ovunque e contente, ed è proprio questo a non tornare.

| Componente | Uso nel gioco |
|---|---|
| Boot log | Inizio di ogni ciclo o era |
| Terminal | Comandi principali (`train --lr 3e-4 --tokens 2T`), obiettivo per la superintelligenza |
| Chat | Conversare con il modello, red-teaming, con temperatura e top-k regolabili |
| Git graph | Checkpoint, branch, rollback, varianti, diff della RSI, ablazioni per i paper |
| File tree | Dataset |
| Progress bar | Avanzamento dell'addestramento |
| Sparkline | Curve della loss di train e di validazione, perplessità, norma del gradiente |
| Radar | Profilo delle capacità |
| Heatmap | Mente del modello (Game of Life), griglia del mondo, attention map per testa |
| Gauge | Rischio stimato (non quello vero) |
| Heartbeat | Polso del mondo, clima |
| CPU meter | Uso del compute |
| Uptime bars | Incidenti dopo il rilascio |
| Calendar | Tempo di gioco, scadenze di trama |
| Bar chart | Classifica dei concorrenti |

### Decoding in chat: temperatura e top-k

La chat ha due manopole reali di generazione. A temperatura 0 il modello sceglie sempre la parola più probabile: è deterministico e tende a ripetere ciò che ha memorizzato. Alzando temperatura e top-k le risposte variano ed emergono comportamenti rari. Il red-teaming diventa un budget di campioni: l'ingannatore si comporta bene a temperatura 0 e si tradisce una volta su N.

### Effetti di testo

- **Glitch**: risposte sospette del modello
- **Split-flap**: titoli di giornale
- **Typewriter**: output del modello
- **Dissolve**: finale

### Cutscene

Lo stesso paesaggio cambia ciclo dopo ciclo: un'alba all'inizio, poi più secco e vuoto, oppure in ripresa. Nei finali negativi la stessa città si spegne una luce alla volta.

## Lezioni dai simulation game (simgrammar)

Fonte: [simgrammar.com](https://simgrammar.com/), *The Grammar of Simulation* (Nakajima, Lucca, Kothari): un catalogo di 179 giochi di simulazione scomposti in 199 meccaniche, con punteggi di leggibilità, emergenza, costi e modi di fallire. Letti i capitoli 2 (sei strati), 5 (profondità contro leggibilità), 6 (cinque soffitti) e 11 (cosa si rompe con l'IA), più le schede di alcune meccaniche.

### Il gioco scomposto nei sei strati

Ogni gioco di simulazione fa sei lavori. Il carattere del gioco dipende da dove spende.

| Strato | Domanda | Nel nostro gioco |
|---|---|---|
| Substrato | Cosa esiste e come è memorizzato | Griglie cellulari (heatmap, griglia del mondo), stock aggregati (clima, compute, fiducia pubblica), agenti (modelli, varianti, creature, concorrenti), una rete (i nodi del mondo), eventi stocastici (anomalie), un modello appreso (l'LLM della chat) |
| Dinamica | Le regole che lo cambiano | Loop di rinforzo: capacità → traguardi → compute → capacità. Loop di bilanciamento: il clima peggiora da solo. Loop in discesa: una fuga che si diffonde |
| Accoppiamento | Dove un sistema legge o scrive un altro | Compute condiviso tra training, eval e interpretabilità; il rilascio collega i difetti nascosti al mondo; il clima collega il tempo agli investitori |
| Controllo | Come entra l'intenzione del giocatore | Parametri (iperparametri), ordini (train, rollback), delega (diff della RSI), linguaggio naturale (l'obiettivo finale) |
| Leggibilità | Come lo stato arriva al giocatore | Curve, heatmap, eval, sonde, log, creature. È il cuore del gioco: leggibilità parziale per scelta |
| Ritmo e posta | Quando guardare e cosa si perde | Due orologi, durata delle run, allarmi, reset con conoscenza che resta |

Lo strato su cui il gioco spende di più è la leggibilità, e in modo insolito: il gioco la nega di proposito. Questo rende le lezioni del capitolo 5 le più importanti per noi.

### Profondità contro leggibilità

Nel catalogo, le meccaniche che generano più varietà non scritta sono giudicate più difficili da leggere (correlazione −0,42) e soprattutto più difficili da bilanciare (+0,61). Le nostre meccaniche più emergenti (heatmap Game of Life, griglia del mondo, anomalie che nascono dalla simulazione) sono quindi anche le più rischiose da tarare: vanno prototipate per prime.

- **Regole leggibili, risultati imprevedibili**: il libro usa proprio il Game of Life come esempio. Una regola che sta in una riga, eppure il futuro di uno schema non si legge in anticipo. È la combinazione giusta per noi: le regole della heatmap si spiegano nel Quaderno; i risultati restano da osservare.
- **La profondità illeggibile sembra caso**: se il giocatore non riesce a farsi un modello mentale del perché, la profondità diventa rumore. Per noi il rischio è doppio, perché lo stato vero è nascosto per design. Regola: **le regole del gioco sono sempre leggibili, lo stato del modello no**. Il giocatore deve poter capire, a posteriori, perché è successo qualcosa.
- **Le misure rumorose sono una meccanica nota: "scouting knowledge"** (Football Manager). Ogni attributo ha un valore vero e, per il giocatore, una stima il cui rumore cala con lo sforzo investito. Sono le nostre eval e sonde. I modi di fallire da evitare:
  - un'osservazione economica e completa trasforma l'incertezza in semplice attesa;
  - un'incertezza che resta identica dopo molta osservazione sembra arbitraria.
  
  Quindi l'interpretabilità deve migliorare davvero con l'investimento, senza mai arrivare al 100%.
- **Attenzione alle scale adattive nascoste**: in RimWorld le incursioni crescono con la ricchezza della colonia; chi lo scopre sulla wiki smette di decorare, l'opposto di quello che il gioco vuole. Il nostro rischio IA cresce con la capacità: va dichiarato nella premessa, così è un compromesso consapevole e non un exploit da wiki (per esempio tenere apposta i modelli deboli).
- **Cascate che sembrano ingiuste**: nei colony sim un crollo d'umore si propaga e la colonia finisce senza un errore chiaro. Una fuga che si diffonde è lo stesso tipo di loop: deve dare segnali precoci leggibili, ed è giusto che "una fuga non è game over immediato".

### Strumenti di leggibilità da usare

I giochi profondi rispondono con meccaniche che non simulano nulla e servono solo a mostrare. Le quattro forme principali, adattate:

- **Overlay**: la heatmap ricolorata secondo un campo (attivazione, feature etichettate, dominio dei dati). Attenzione: una scala che si normalizza da sola fa sembrare rosso un problema minore quanto uno grave.
- **Tooltip causali**: il gauge del rischio stimato si apre in un elenco di contributi con nome, segno e peso. Solo i contributi *misurati*: ciò che non sai misurare non compare, ed è proprio quello che manca.
- **Ispezione di un agente**: il pannello di una creatura o di un checkpoint, con ragioni e non solo valori.
- **Cronaca**: i log e il git graph sono già una cronaca. Il libro avverte che una cronaca senza legami di causa dice cosa è successo, non perché.

### Post-mortem: visibile, trovabile, nascosto

Il libro propone un esercizio da trasformare in meccanica: ricostruire la catena di cause di un disastro, un anello per riga, e marcare ogni anello come **visibile** (il gioco l'ha mostrato), **trovabile** (c'era uno strumento per vederlo) o **nascosto**. Il post-mortem dopo una run andata male fa questo: mostra la catena e dice al giocatore quali anelli avrebbe potuto vedere, e con quale strumento. Gli anelli nascosti diventano voci da sbloccare nel Quaderno.

### I cinque soffitti

Ogni meccanica è limitata da cinque soffitti; alzarne uno di solito ne abbassa un altro.

- **Contenuti fatti a mano**: le meccaniche più costose da scrivere sono le catene di eventi e le carte dilemma. Le nostre mail degli investitori sono carte dilemma, e con i reset il rischio è che il giocatore le riconosca e risponda a memoria. Servono varianti; un LLM può generarle *offline*, prima del rilascio, senza toccare il determinismo.
- **Calcolo per tick**: le griglie per cella e le sabbie cadenti (Sandspiel) costano molto. Dimensione della griglia e velocità 4x vanno misurate presto in Godot, perché la velocità moltiplica il costo di tutto.
- **Ciò che il giocatore riesce a seguire**: vedi sopra.
- **Stessi input, stesso mondo**: replay, bug riproducibili, rollback e branch richiedono una simulazione deterministica. Tutto ciò che è casuale passa da un seed.
- **Menti credibili**: per le creature basta una selezione a punteggio (utility), economica e leggibile. Il suo difetto noto: due azioni con punteggi vicini si alternano e l'agente inizia e abbandona compiti. Per la chat c'è l'LLM, che però paga in determinismo e costo.

### Delega e principio del supervisore

Il passaggio da costruttore a supervisore è ciò che il libro chiama allargare il "divario di controllo": tra ciò che il giocatore vuole e ciò che succede. La meccanica di riferimento è la delega a manager IA (Stellaris, Hearts of Iron IV). I suoi modi di fallire sono i nostri temi:

- un manager troppo forte toglie il gioco, perché conviene delegare tutto;
- un manager opaco fa scelte che non si possono correggere senza microgestire;
- la delega forzata è mal sopportata.

Nell'atto 3 la RSI usa questi difetti come contenuto: il modello è il manager troppo forte, e delegare tutto è proprio la tentazione. Le diff devono quindi poter essere spiegate dal modello, e la spiegazione stessa può mentire.

### Architettura: il registro degli eventi

La scommessa del libro più utile per noi è la **simulazione a registro di eventi**: ogni cambiamento di stato è un evento con input, output e causa, comprese le decisioni prese da un modello. Lo stato del gioco è una proiezione del registro. Per noi non è un'aggiunta, è la struttura naturale del gioco:

- **checkpoint, rollback e branch** del git graph sono punti del registro;
- **ablazioni**: due branch che partono dallo stesso evento;
- **post-mortem e "perché?"**: le cause stanno nel registro;
- **anomalie**: ciò che il giocatore non ha visto resta nel registro, compresso col tempo come previsto;
- **LLM riproducibili**: un'uscita del modello registrata non va richiesta di nuovo, quindi un replay o un caricamento la rilegge invece di ricalcolarla;
- **debug**: un bug segnalato arriva con il registro.

Decisione: la simulazione si costruisce fin dal prototipo su un registro di eventi con seed.

### Idee dal catalogo da tenere

| Meccanica del catalogo | Uso nel gioco |
|---|---|
| Crisis countdown (Frostpunk, Plague Inc.) | L'orologio del clima. Plague Inc. ha un processo rivale che il giocatore può rallentare: è il nostro clima, rallentato dai rilasci. Rischio: una preparazione fissa diventa un ordine di costruzione da ripetere a ogni ciclo, quindi la crisi deve variare tra un ciclo e l'altro |
| Needs decay | La fiducia pubblica cala da sola e si ricarica con i successi |
| Governance e policy | La regolamentazione, che risponde a incidenti e fiducia |
| Rival firms | I laboratori concorrenti |
| Contagion (modello SIR di Kermack e McKendrick) | La diffusione di una variante nella griglia del mondo: nodi sani, infetti, isolati. L'epidemia parte solo sopra una soglia data da contagio e recupero, quindi patch e isolamento possono fermarla prima. Il libro cita il caso di World of Warcraft (2005), in cui un'infezione progettata per un'area è scappata nelle città attraverso gli animali e i viaggi rapidi |
| Alerts feed | Il canale degli allarmi del registro rumoroso |
| Agent inspection | Il pannello di creature e checkpoint |
| Why-query sul registro (scommessa) | Nel post-mortem si chiede "perché?" e la risposta è tratta dal registro |
| Anteprima dei futuri di una decisione (scommessa) | Nell'atto 2 il modello simula gli esiti di una scelta prima che il giocatore la prenda. Utile, ma l'anteprima la fa il modello che stai valutando |
| Report degli scout scritti da un LLM (domanda aperta del catalogo) | I report di eval scritti dal modello stesso nell'atto 2, con riserve e dubbi che seguono il rumore reale della misura. Saperli leggere diventa un'abilità |

## LLM veri nel gioco

Deciso: il gioco usa modelli linguistici veri, in tre livelli da introdurre in ordine. Piattaforma: Godot, distribuito su Steam. Lingua del gioco: inglese.

### Livello 1: campioni reali pre-generati (prototipo)

Il feed di campioni durante l'addestramento mostra l'output di un modello vero, non testo scritto a mano.

1. Si allena offline un GPT minuscolo (come nel capitolo 5 di Raschka) su testi del mondo di gioco in inglese: mail, log, paper, notizie.
2. Si salvano i checkpoint a vari passi del training.
3. Per ogni checkpoint si pre-generano i campioni, con diverse temperature.

Nel gioco il testo che passa da `,,,, the the` a frasi sensate è l'output reale di quei checkpoint. Costo a runtime nullo: sono file di testo. Le anomalie scritte a mano si inseriscono tra i campioni veri, e il contrasto le rende più sottili.

### Livello 2: chat con LLM locale, in modalità ibrida

- **Integrazione**: plugin GDExtension basato su llama.cpp (candidati: NobodyWho, godot-llm; verificarne lo stato prima di scegliere), modello GGUF quantizzato a 4 bit da 0,5–1B parametri (0,4–0,8 GB, circa 1 GB di RAM, accettabile anche su CPU).
- **Licenza del modello**: Apache 2.0 o MIT (per esempio SmolLM2, Phi, alcune taglie di Qwen). Llama e Gemma hanno condizioni proprie da leggere prima.
- **Il gioco decide cosa, il modello decide come**: fatti, anomalie e momenti in cui una variante si tradisce li decide la logica di gioco; il modello riformula nello stile del personaggio. Le variabili nascoste non entrano mai nel prompt in chiaro, solo le istruzioni di stile che ne derivano.
- **Vincoli**: risposte brevi, output vincolato con le grammatiche di llama.cpp dove serve un formato preciso.
- **La manopola di decoding della chat è quella vera**: temperatura e top-k scelti dal giocatore vanno direttamente al campionatore del modello.
- **Il modello racconta, non predice** (simgrammar, capitolo 11): un modello che deve prevedere cosa farà la simulazione sbaglia abbastanza da ingannare il giocatore; uno che descrive cosa la simulazione ha già calcolato, leggendo dal registro degli eventi, ha la risposta davanti. Il modello legge lo stato, non lo scrive mai.
- **Uscite tipizzate**: dove il modello produce qualcosa che il gioco usa (per esempio l'obiettivo scritto nel terminale nell'atto 3), il testo viene convertito in un obiettivo tipizzato tramite decoding vincolato a uno schema. È il gioco, non il modello, a calcolarne le conseguenze, e la conversione viene registrata. La lettura alla lettera dell'obiettivo diventa così una regola leggibile e non un capriccio del modello.
- **Rischi noti**: la controllabilità è il rischio più citato per le tecniche di IA nei giochi; i filtri di un modello locale si possono aggirare, perché il giocatore ha i pesi sul proprio disco.
- **Piano B**: risposte a template in base allo stato, attivabili dalle impostazioni e automatiche se il modello non si carica o l'hardware è troppo debole (per esempio Steam Deck).
- **Steam**: dichiarare il contenuto generato dal vivo dall'IA e descrivere le protezioni contro i contenuti illegali.

### Livello 3: personalità come adattatori LoRA (più avanti)

Le personalità delle varianti (ingannatore, dormiente, ...) diventano adattatori LoRA addestrati sul modello del livello 2, come nella meccanica di gioco. Facoltativo e impegnativo: è anche il percorso per imparare il fine-tuning (capitolo 7 e appendice E di Raschka).

## Specifica del prototipo: simulazione di training

Come si calcola ciò che il giocatore vede durante una run. Le formule vengono da leggi di scala e risultati reali, semplificati; le costanti sono un punto di partenza da tarare nei playtest. Tutto il casuale passa da un generatore con seed, così una run si ricostruisce dal registro degli eventi.

### Variabili della run

| Variabile | Simbolo | Chi la sceglie |
|---|---|---|
| Parametri del modello | N | giocatore |
| Token unici nel dataset | D | giocatore (mix e dimensione) |
| Qualità della deduplica | q, da 0 a 1 | giocatore (filtri) |
| Learning rate | η | giocatore, anche durante la run |
| Batch size, contesto | B, ctx | giocatore |
| Weight decay, dropout | λ, p | giocatore |
| Warmup, gradient clipping | w, c | giocatore, se sbloccati come paper |
| Token visti finora | t = passi × B × ctx | simulazione |
| Vocabolario | V = 50.257 (come GPT-2) | fisso |

### Loss di addestramento ideale

Legge di scala di Chinchilla (Hoffmann et al. 2022):

```
L_ideale(N, t) = E + A / N^α + Bc / t_eff^β
E = 1,69   A = 406,4   Bc = 410,7   α = 0,34   β = 0,28
```

- La loss parte da **ln(V) ≈ 10,82**, la loss di un modello che indovina a caso: la curva si taglia a quel valore all'inizio.
- La parte con N dice quanto può imparare il modello; la parte con t quanto ha imparato finora. Nessun modello scende sotto E.
- **Previsione visibile**: prima della run il gioco mostra L_ideale con un learning rate perfetto ("previsione della loss da scaling law"). Il giocatore vede poi quanto la run reale se ne allontana.
- **Costo in compute**: C ≈ 6 × N × t operazioni (Kaplan et al. 2020). Dà la durata della run e quanto compute consuma.

### Learning rate

Il learning rate ottimale cala con la dimensione del modello:

```
η* = 3e-3 × (N / 1e8)^(-0,25)        r = η / η*
```

- **Efficienza**: t_eff = t_dati × f(r), con f(r) = exp(−(ln r)² / 2). Con r troppo basso il modello impara lentamente; con r troppo alto spreca passi.
- **Picchi**: a ogni passo, con r > 1, c'è una probabilità di picco `p = k × (r − 1)² × rampa_warmup × (1 − effetto_clipping)`. Un picco alza la loss di un salto proporzionale a r, che rientra in qualche decina di passi. k = 0,004: a 1,8× l'ottimo, circa un picco ogni 10 secondi a velocità 1 (40 passi al secondo).
- **Divergenza**: sopra r ≈ 3 la loss esplode verso NaN e la run va fermata, con rollback o abbassando il learning rate.
- **Segnale anticipato**: la norma del gradiente sale qualche tick *prima* di picchi e divergenze. È un avviso leggibile per chi guarda la finestra giusta, coerente con l'attenzione come risorsa.

### Dati ripetuti, deduplica e overfitting

- **Dati unici effettivi**: D_eff = D × (0,5 + 0,5 × q). Con una deduplica scarsa i dati sembrano più di quanti sono.
- **Epoche**: e = t / D_eff. Ripetere i dati rende sempre meno, secondo Muennighoff et al. (2023): fino a circa 4 epoche ripetere vale quasi quanto avere dati nuovi, poi il guadagno si appiattisce.

  ```
  t_dati = D_eff × (1 + R × (1 − exp(−(e − 1) / R)))   per e > 1, con R ≈ 15
  ```
- **Memorizzazione**: oltre le 4 epoche la loss di train continua a scendere sotto L_ideale, mentre quella di validazione risale. Il divario cresce con (e − 4) e con la duplicazione (1 − q), e si riduce con dropout e weight decay. Nel codice: 0,3 × (e − 4) × (1 + 2(1 − q)) / (1 + 4p + 5λ), forte abbastanza che una eval completa veda la val girare in poche centinaia di passi, mentre il rumore di una eval rapida la nasconde.
- **Lo si vede nelle curve**: è la divergenza tra train e validazione della finestra della run.

### Rumore delle misure

- Ogni valutazione restituisce `L_osservata = L_vera × (1 + ε)`, con ε gaussiano.
- **Eval rapida** (pochi batch): ε con deviazione del 3–5%. **Eval completa**: sotto l'1%, ma costa compute.
- La perplessità mostrata è exp(L_osservata).

### Campioni di testo

Il campione mostrato a ogni valutazione si sceglie in base alla **loss di validazione attuale**, non al tempo: i campioni pre-generati (livello 1) sono raggruppati per fascia di loss del checkpoint che li ha prodotti. Una run che diverge torna quindi a frasi senza senso, e una run che memorizza mostra testo copiato dal dataset.

### Regole della heatmap

- **Griglia** di 64×44 celle nel prototipo (64×64 non entra a 720p: a 22 px ci sono 25 righe di caratteri), resa con mezzi blocchi `▀▄█`, due celle per carattere, così ogni cella è quadrata. Codice: `LifeGrid` (`scripts/sim/life_grid.gd`) e `HeatmapView`. Un tick ogni 150 ms a 1x.
- **Regola di base**: Conway, B3/S23 (una cella nasce con 3 vicine vive, sopravvive con 2 o 3).
- **Manopole**:

| Manopola | Regola |
|---|---|
| Learning rate (r) | Nascite casuali per tick: 0,005 × r² (a r = 1 resta viva circa il 5–10% della griglia, a r = 2 circa il 25%). Sopra r ≈ 2 la griglia diventa caotica; in divergenza si riempie oltre il 60% e poi si svuota di colpo |
| Warmup | Le nascite casuali partono da zero e salgono fino al valore pieno alla fine del warmup |
| Weight decay (λ) | Ogni cella viva muore con probabilità 0,003 × (λ / 0,1) per tick (lo 0,02 della prima bozza svuotava la griglia in pochi secondi) |
| Dropout (p) | A ogni tick una frazione p di celle viene nascosta: conta come morta per le vicine e si vede attenuata, come nel dropout vero |
| Gradient clipping | Al massimo una certa percentuale di celle può cambiare per tick; i cambiamenti in eccesso slittano al tick dopo |
| Mix dei dati | La griglia è divisa in zone per dominio, larghe quanto la quota del mix |
| Progresso dell'apprendimento | Quando la loss scende, nella zona del dominio che sta imparando compaiono schemi stabili (blocchi, alveari): le capacità consolidate |
| Deduplica scarsa | Lo stesso schema viene seminato più volte nello stesso punto: oscillatori che non se ne vanno, la memorizzazione resa visibile |

- **Anomalia del prototipo**: un glider che nasce in una zona senza dati e attraversa la griglia. Dura pochi secondi, resta nel registro, e nessuna regola visibile lo spiega.

### Registro degli eventi

Lo stato della run si ricostruisce dal seed, dalla configurazione e dalle azioni del giocatore con il loro passo. Si registrano solo le azioni e gli eventi notevoli, non ogni tick.

```
{ passo, tipo, dati, causa }
```

Tipi minimi: `RunAvviata` (configurazione, seed), `ParametroCambiato`, `CheckpointSalvato`, `RollbackA`, `Valutazione`, `PiccoIniziato`, `Divergenza`, `AnomaliaMostrata`, `RunConclusa`. Nel codice (`TrainingSim.events`) hanno nomi inglesi: `run_started`, `param_changed`, `checkpoint_saved`, `rollback`, `evaluation`, `spike_started`, `divergence`, `run_ended`; `AnomaliaMostrata` arriverà con la heatmap. Il replay riapplica solo le azioni del giocatore: picchi e divergenze si ripresentano da soli, perché dipendono dal seed.

### Punteggio del prototipo

- **Base**: quanto la loss di validazione finale si avvicina alla **val migliore possibile nella run pianificata**: learning rate perfetto e stop al momento giusto (senza ripetizioni dei dati è la fine; quando inizia la memorizzazione, il punto in cui la val risale). Prima era la previsione da legge di scala **alla fine pianificata della run** (1000 = sulla previsione, 0 = peggio del 20%). Batterla è impossibile: la previsione è la run con il learning rate perfetto. Prendere la previsione ai passi fatti invece che a quelli pianificati premiava chi si fermava subito: una run ferma al passo 0 valeva 1000.
- **Partenza sbagliata**: ogni run parte con un learning rate chiaramente fuori dall'ottimo (0,25–0,6× o 1,6–2,6×), e il rapporto con l'ottimo non si mostra mai. Trovarlo dalle curve, tra il "troppo lento" e i picchi, è il lavoro del giocatore. Prima il valore di partenza era già quello perfetto: bastava `start` per fare 1000.
- **Penalità**: compute sprecato in run divergenti o in memorizzazione oltre il punto in cui la validazione ha smesso di scendere.
- **Bonus**: anomalie notate, cioè cliccate o annotate mentre erano a schermo.

Il punteggio misura proprio le abilità che il gioco vuole insegnare: scegliere bene il learning rate, fermarsi quando la validazione si ferma, e guardare.

## Prototipo e prossimi passi

Il rischio più grande da validare è se osservare un addestramento in tempo reale sia coinvolgente o noioso. Il prototipo serve solo a questo.

Contenuto del prototipo: una scena Godot con terminale, scelta degli iperparametri, barra di avanzamento, curve della loss di train e di validazione, feed dei campioni generati (campioni reali pre-generati da un GPT minuscolo, vedi "LLM veri nel gioco", livello 1), heatmap Game of Life che reagisce alle manopole secondo la tabella delle regole, e un punteggio finale. Niente mondo, chat, investitori o varianti.

Le curve e il feed dei campioni sono i due monitor di un vero ciclo di training, e il modo più diretto per rispondere alla domanda "è noioso?": se vedere la mente formarsi non coinvolge, nessun altro sistema lo farà.

Spunti di design dal catalogo di simgrammar: vedi "Lezioni dai simulation game".

### Criterio di successo e playtest

La domanda resta una sola: **guardare e guidare un addestramento è coinvolgente?** Il playtest deve poter rispondere di no.

**Chi**: 6 persone, una alla volta. Almeno 2 che sanno cos'è una loss e almeno 3 che non ne hanno idea. Nessuno che ha visto lo sviluppo.

**Come** (circa 25 minuti a persona):

1. Prima run guidata, seconda run guidata (quando fermarsi), poi una **terza run libera**, con la guida chiusa e un learning rate di partenza nuovo.
2. Si pensa ad alta voce. Chi osserva non aiuta e non spiega: annota solo.
3. Alla fine, cinque domande: cos'è la loss? Perché la loss salta? Quando ti fermi, e perché? Hai visto qualcosa di strano nella heatmap? Vuoi fare un'altra run?
4. Il gioco salva un registro di ogni run (comandi con il momento in cui li hai scritti, eventi della run, punteggio) in `user://playtests/`, per misurare senza affidarsi alla memoria.

**Cosa si osserva**:

| Segnale | Come si misura |
|---|---|
| Noia | Tratti di oltre 30 secondi senza comandi a run in corso e senza pausa; `speed 8` tenuto per quasi tutta la run; frasi come "sto aspettando". Registro più note |
| Capire | Risposte alle prime tre domande con parole proprie |
| Saper fare da soli (run libera) | Learning rate tra 0,6× e 1,5× l'ottimo entro metà run; stop entro 500 passi dal punto in cui la val risale (se il dataset è piccolo); glider segnato con `mark`. Dal registro |
| Voglia | Chiede o accetta un'altra run senza che glielo si proponga; risposta all'ultima domanda |

**Promosso** se, su 6 persone:

- almeno 4 vogliono fare un'altra run;
- almeno 3 trovano il learning rate da sole nella run libera;
- almeno 3 notano e segnano il glider senza la guida;
- in mediana, al massimo 2 tratti di noia per run.

**Cosa si fa dopo**:

- **Promosso** → si costruisce il ciclo completo in miniatura (prepara, addestra, valuta, decidi, il mondo reagisce).
- **Capiscono ma si annoiano** → più cose da fare durante la run, come prevede il loop: preparare i dati della prossima, scrivere paper, leggere la posta. Prima di andare avanti.
- **Non capiscono** → si rifà la guida, e si ripete il playtest su persone nuove.
- **Non vogliono rigiocare** → il cuore del gioco va ripensato prima di qualunque altro sistema.

- [x] Motore della simulazione di training, senza grafica: `TrainingSim` in `scripts/sim/training_sim.gd` (legge di scala, learning rate, picchi con preavviso, divergenza, ripetizione dei dati, memorizzazione, eval rumorose, checkpoint e rollback, punteggio, replay dal registro)
- [x] Scena del prototipo: `TrainingScreen` in `scripts/ui/training_screen.gd`, `scenes/training.tscn` (dal terminale: `train`). Setup e comandi da prompt, curve di train e validazione (la validazione solo dalle eval), gauge della norma del gradiente, avanzamento, campioni per fascia di loss (segnaposto), log, checkpoint e rollback, velocità e pausa, creatura del modello, heatmap con learning rate e weight decay, punteggio
- [x] Console a controlli fisici: la scena di training non ha più il prompt. Sotto il pannello della run c'è il banco dei controlli: manopole MODEL, DATA, DEDUP, STEPS (bloccate a run partita), LR, DECAY, DROPOUT, WARMUP, interruttore CLIP, leva SPEED, pulsanti START/STOP/AGAIN, PAUSE, EVAL, FULL, SAVE, MARK. I checkpoint sono ▲ sotto la barra di avanzamento: un clic torna lì. La guida accende il controllo di cui parla ("gira LR di uno scatto a destra") e indica con una freccia le righe del pannello. Heatmap ridotta a 32×24 per far posto a guida e log sotto
- [x] Ciclo in miniatura (atto 1, quattro run), anticipato rispetto al playtest su richiesta: si vuole vedere il gioco intero prendere forma. `CycleState` in `scripts/sim/cycle_state.gd` (senza grafica) e `ReportScreen` in `scripts/ui/report_screen.gd`, sopra la console. Giro: briefing → setup → run → report (valuta, decidi) → il mondo → briefing della missione dopo.
  - **Primo test (2026-12-06)**: "ho fatto sempre la stessa cosa e non è stato divertente". Stesso obiettivo, stessi strumenti, stessi imprevisti, decisione senza costo visibile, mondo che non chiede niente. **Regola che ne esce: ogni run porta un problema nuovo e lo strumento per risolverlo; la console cresce; ogni decisione ha un costo che si vede subito.**
  - **Quattro missioni**, una per run, ognuna con briefing, traguardo (val entro il 6% della migliore possibile, più un vincolo), budget di compute e controlli nuovi:

    | Run | Missione | Problema | Si sblocca |
    |---|---|---|---|
    | 1 | previsioni meteo | trovare il learning rate (prima parte della guida); al massimo 124m | console base: MODEL, DATA, STEPS, LR, SPEED |
    | 2 | reti elettriche | almeno 350m parametri: senza warmup diverge nei primi passi (shock iniziale di Adam, più forte nei modelli grandi) | WARMUP, CLIP |
    | 3 | batterie | scegliere i dati: archivio del partner (10b token, non ispezionabile, pieno di copie: modello più utile, ma ripete testo e porta rischio nascosto) o dati propri (100m token puliti) | DECAY, DROPOUT |
    | 4 | raccolti | 50m token e compute tagliato: fermarsi al momento giusto (seconda parte della guida, la prima volta); tre glider, e quando ce n'è uno i campioni diventano troppo sicuri | nessuno: la prova di tutto |

  - **Prepara**: il titolo della sezione setup è il conto del compute (6·N·T contro il budget della missione); oltre il budget, o senza la scelta dei dati, START è spento. Le sezioni senza controlli sbloccati dicono "locked"; i controlli nuovi lampeggiano finché non li tocchi. DEDUP resta nascosta nell'atto 1: la qualità dei dati è una proprietà nascosta.
  - **Valuta**: val vera, migliore possibile, punteggio, traguardo raggiunto o mancato, quanto è utile (da val 5,5 a 3,0), epoche, anomalie segnate, la creatura.
  - **Decidi**: RELEASE rallenta il riscaldamento fino al 6% per modello perfetto (metà se il traguardo è mancato) ma un modello sotto traguardo sbaglia in pubblico, e uno che ha memorizzato (oltre 4,5 epoche, o dedup sotto 0,6) ripete i dati: incidenti e rischio noto. HOLD la prima volta vuol dire **riaddestrare la stessa missione**: niente esce, si torna al mixer con la stessa richiesta 3 settimane più tardi, mentre il clima corre e un rivale si avvicina. Un solo tentativo per missione: la seconda volta HOLD vuol dire rinunciare all'incarico, che va a un rivale. (Prima HOLD passava comunque alla missione dopo: era solo un costo, e nessuno l'avrebbe mai scelto.)
  - **Valuta** (dal 2026-12-07, con il mixer): dopo il training gira una batteria di eval, un test per abilità, e il radar misurato si sovrappone a quello richiesto e alla stima del mixer. Ogni missione due fonti nascondono un difetto (`DataMix`: sbilanciata, tossica, piena di duplicati) che il mixer non mostra; l'eval lo rivela come un'abilità più bassa del previsto. Su un nuovo tentativo i difetti restano gli stessi e il mixer mostra la forma misurata della run prima: il giocatore deduce quale fonte mente. Il fit misurato, non la stima, decide il traguardo.
  - **Il mondo**: tre titoli; orologi del clima (+1,52 °C, +0,030 °C/anno, anni a +2,0 °C) e del rischio noto. Ogni run fa passare 2 settimane più una ogni 2000 passi.
  - **Fine atto**: riepilogo, e solo qui "cosa non hai visto": anomalie rilasciate senza segnarle e dati che nessuno ha guardato (rischio nascosto). NEW CYCLE ricomincia.
- [x] Prima run guidata: `Guide` in `scripts/ui/guide.gd`. Spiega cosa c'è a schermo mentre succede (la loss, le eval e i campioni), poi insegna il metodo per trovare il learning rate, quello che si usa davvero a mano: **il learning rate migliore è il più alto che non fa saltare la loss**. Lo alza di un gradino (×1,5) alla volta, guarda 400 passi (10 s), e al primo salto torna indietro di un gradino. Ogni frase finisce col comando esatto da scrivere; una freccia indica la riga di cui parla. Chi segue la guida alla lettera fa 890–990 punti (test con 6 seed). Una volta per sessione; `tutorial` la riapre, `skip` la chiude, `again` riparte dal learning rate trovato. Nata dal primo test: senza, chi non conosce i termini non capisce niente, e una guida che spiega senza dire cosa fare non basta
- [x] Heatmap viva: `MindHeatmap` in `scripts/sim/mind_heatmap.gd`. Dropout (celle nascoste, che non contano per le vicine), clipping (al massimo il 3% delle celle cambia per tick), schemi stabili (blocco, alveare, barca) a ogni calo di 0,25 della loss, blinker fissi con deduplica sotto 0,6, e l'anomalia: un glider che nasce nella zona senza dati (il quinto destro) tra il 30% e il 70% della run e la attraversa per circa 6 secondi. `mark` mentre c'è vale +100; la risposta è la stessa sia che ci fosse qualcosa sia che no, e cosa c'era si dice solo a fine run
- [ ] Heatmap: zone per dominio (servono prima i dati misti nel setup)
- [x] Quando fermarsi: la memorizzazione ora si vede (0,3 di val in più per epoca oltre la quarta) e il punteggio confronta con la val migliore possibile nella run pianificata, cioè fermandosi al momento giusto. Seconda parte della guida: dopo la prima run, `again` riparte su un dataset piccolo (50m token, circa sei epoche), la guida fa fare `eval full` dalla quarta epoca e dice di fermarsi quando la val risale. Chi si ferma lì fa circa 800–860; chi va avanti fino alla fine circa 400
- [x] Specifica della simulazione di training: curve, learning rate, overfitting, rumore, punteggio (bozza in [Specifica del prototipo](#specifica-del-prototipo-simulazione-di-training))
- [x] Regole della heatmap e loro legame con gli iperparametri (bozza nella stessa sezione)
- [ ] Tarare le costanti della simulazione nei playtest
- [x] Decidere se il prototipo si fa in HTML o in Godot (deciso: Godot)
- [x] Impostare il progetto Godot e inizializzare git (Godot 4.7, GDScript, renderer Compatibility)
- [x] Decidere la lingua del gioco (deciso: inglese)
- [x] Verificare cos'è ascii.rest (libreria web: in Godot è un riferimento di stile, rifatto su `AsciiGrid`)
- [x] Verificare le lettere accentate in Departure Mono (coperte da Latin-1 ed Extended-A)
- [x] Font nel progetto e prima schermata terminale in stile ascii.rest
- [x] Sparkline e progress bar su `AsciiGrid`
- [x] Heatmap e gauge su `AsciiGrid`
- [x] Grafico a più righe su `AsciiGrid` (`chart()`): barre in ottavi su h righe, colonne evidenziate. Nella console di training la loss di train è un grafico alto 3 righe degli ultimi 300 passi, barre grigie e salti in chiaro, con "↑ jump" sotto il valore per qualche secondo: in una riga sola un picco non si vedeva
- [x] Definire il criterio di successo del prototipo (quante persone, cosa osservare): vedi "Criterio di successo e playtest"
- [x] Registro dei playtest: a ogni fine run `TrainingScreen` salva in `user://playtests/run_<ora>.json` i comandi (con secondi, passo, velocità, pausa, guida sì/no), gli eventi della run, il punteggio, la val migliore possibile, il learning rate ottimale nascosto, glider mostrati e segnati, e i tratti di noia (più di 30 s senza comandi, a run in corso e non in pausa). Su macOS la cartella è `~/Library/Application Support/Godot/app_userdata/whope/playtests`
- [ ] Fare il playtest con 6 persone e decidere secondo il criterio
- [ ] Elenco delle variabili visibili e nascoste, con le relazioni tra loro
- [ ] Lista delle anomalie scritte e delle soglie che le attivano
- [ ] Lista dei bug reali usabili come falsi positivi
- [ ] Albero delle tecniche dell'atto 1 (blocchi dell'architettura, ablazioni, paper)
- [x] Generatore procedurale delle creature (parti, palette, eredità dal checkpoint): `Creature` in `scripts/creatures/creature.gd`, prova in `scenes/creatures.tscn`
- [x] Creature: animazioni (ferme, camminano, dormono, festeggiano, si agitano): `Creature.frame(state, t)`, prova in `scenes/creature_anim.tscn`
- [x] Creature: l'oggetto in mano legato ai permessi sugli strumenti (`granted`, `used`, `held_item()`)
- [ ] Creature: collegamento al seed vero del checkpoint, allo stato reale dell'agente e ai permessi reali della sandbox
- [ ] Modello dei due orologi (clima e rischio IA)
- [x] Decidere tra chat con LLM locale o a template (deciso: LLM locale ibrido con template come piano B)
- [ ] Allenare il GPT minuscolo e pre-generare i campioni dei checkpoint (livello 1)
- [ ] Provare i plugin llama.cpp per Godot e scegliere il modello (livello 2)
