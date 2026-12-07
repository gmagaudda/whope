# Cosa fa il giocatore, minuto per minuto

Bozza da rivedere insieme. Quando è approvata entra in CONTEXT.md e guida tutto il resto.

Decisioni prese (2026-12-06):

- il cuore del gioco è **costruire il modello**;
- leggere e scrivere testo **non** è l'attività principale;
- il **desktop a finestre** si fa subito;
- l'LLM vero arriva più avanti, nell'atto 1 il modello è simulato;
- l'interfaccia deve usare **tutta la varietà di elementi di ascii.rest**, non solo cornici e testo.

## Perché il prototipo non funziona

Il prototipo fa una cosa sola: imposti, guardi l'addestramento, premi un pulsante. Le missioni hanno cambiato i numeri ma non il gesto. Guardare una curva è uno sfondo, non un'attività.

## Principio

**Il giocatore ha sempre una cosa da costruire con le mani e una da tenere d'occhio.**

- **In primo piano** si costruisce: il mix dei dati, l'architettura, un esperimento. Si muovono fader, si scambiano blocchi, si accendono filtri, e il risultato previsto cambia subito.
- **Sullo sfondo** gira l'addestramento, in una finestra del desktop. Chiede uno sguardo ogni tanto e un intervento raro ma decisivo.
- **La tensione nasce tra i due**: l'anomalia passa mentre sei occupato a costruire la prossima run.

## Il cuore: costruire per un obiettivo

Ogni richiesta del mondo chiede un modello con un **profilo di capacità** preciso, disegnato come un radar: per esempio tanta comprensione dei numeri e poco linguaggio libero. Il giocatore lo costruisce con due banchi di lavoro:

1. **Il mixer dei dati**: le fonti (web, codice, paper, libri, conversazioni, dati sintetici) sono canali di un mixer, con un fader per ognuno. I filtri (deduplica, tossicità, lingua) sono interruttori. Ogni mossa sposta subito la stima del radar, i token disponibili e la qualità stimata. La stima è rumorosa: ciò che le fonti nascondono si scopre solo addestrando.
2. **Il banco dell'architettura**: il modello è una pipeline di blocchi (embedding, attenzione, norm, MLP, testa). Si scambiano e si aggiungono blocchi sbloccati coi paper. Ogni blocco cambia parametri, memoria e compute. Se una forma non combacia, la run va in crash con un errore buffo e istruttivo.

Il gioco sta nel compromesso: un buon profilo costa compute, i dati migliori sono pochi, i blocchi potenti sono instabili. Il risultato si vede nella run e nelle eval, e il modello finito si confronta con il radar richiesto.

## Un addestramento dell'atto 1 (circa 6 minuti)

| Quando | Cosa fa il giocatore | Finestra |
|---|---|---|
| 0:00 | Arriva la richiesta: un titolo e il radar del profilo richiesto | notizie, posta |
| 0:20 | **Mixa i dati**: fader e filtri, guardando il radar stimato, i token e il costo | mixer dei dati |
| 1:00 | **Monta l'architettura**: scambia un blocco, controlla parametri e memoria | banco dell'architettura |
| 1:30 | START: l'addestramento parte in una finestra del desktop | training |
| 1:30–4:30 | **Mentre gira, prepara un esperimento**: da un checkpoint apre un branch che cambia una sola manopola (un'ablazione, CONTEXT.md "Come si scrive un paper"). Intanto un'occhiata alla run: un picco va corretto, un'anomalia va segnata. Una mail chiede una scelta secca | git graph, training, posta |
| 4:30 | **Valuta**: lancia la batteria di eval, che passa o fallisce test per test; il radar misurato si sovrappone a quello richiesto | eval |
| 5:30 | **Decide**: rilascia, con o senza protezioni, oppure torna al mixer e riaddestra | report |
| 6:00 | Il mondo risponde | notizie, orologi |

## Cosa rende ogni addestramento diverso

- **Richieste diverse**: ogni richiesta chiede un radar diverso, quindi un mix e un'architettura diversi.
- **Fonti con difetti nascosti**: ogni fonte ha difetti scelti a caso da un mazzo di cause reali (duplicati, contaminazione dei test, dati sbilanciati, tossicità). Li scopri solo dai loro effetti.
- **Il banco cresce**: ogni paper aggiunge un blocco o un filtro.
- **Esperimenti**: le ablazioni sbloccano paper; due branch che differiscono per più di una manopola non contano.
- **Il mondo ricorda**: un difetto rilasciato torna più avanti.

## La varietà di ascii.rest

ascii.rest ha 15 componenti UI, 10 widget di dati e 9 effetti di testo, più arte animata. Ogni finestra del desktop usa elementi diversi, così ogni attività ha una faccia sua:

| Finestra | Elementi di ascii.rest | Uso |
|---|---|---|
| Barra in alto | digital clock, uptime bar | data del gioco, stato dei modelli rilasciati |
| Mixer dei dati | equalizer, bar chart, form controls, radar | i fader delle fonti, i token per fonte, i filtri, il profilo stimato |
| Banco dell'architettura | pipeline, box frames | i blocchi in fila, con stato e forme |
| Training | sparkline, gauge, heatmap, cpu meters, progress bar | le curve, la norma del gradiente, la mente, l'uso del compute |
| Esperimenti | git graph | branch, checkpoint, ablazioni |
| Eval | pipeline, radar | test che passano o falliscono, profilo misurato contro richiesto |
| Notizie e posta | split-flap, marquee, chat | i titoli del mondo, le mail degli investitori |
| Orologi | gauge, heartbeat | clima e rischio |
| Avvio e crash | boot log, glitch, scramble | l'avvio di una run, l'errore di forma, il modello che diverge |
| File e dati | file tree | le fonti e i checkpoint salvati |
| Il Quaderno | typewriter, big text | le voci sbloccate |

## Cosa costruire per primo

1. **Il desktop a finestre**, con gli elementi di ascii.rest qui sopra: prima come schermata da guardare, per vedere la varietà.
2. **Il mixer dei dati**, il primo banco di lavoro giocabile, collegato al simulatore che esiste già (le fonti cambiano dedup, dimensione e profilo).
3. **La valutazione col radar**, per chiudere il giro: costruisci, addestra, confronta con la richiesta.
4. **Il banco dell'architettura** e gli esperimenti, dopo.
