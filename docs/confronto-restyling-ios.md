# No Excuses per iPhone · da Capacitor a SwiftUI

Il riferimento è la build di produzione per iPhone del branch `restyling` (`e14817c`, bundle `com.noexcuses.workout`). Il confronto riguarda il codice che genera l’IPA e il workspace `ios-native` basato su `2c8ddf9`. La verifica della vecchia versione è avvenuta sui sorgenti.

Nel workflow `.github/workflows/build-ios.yml`, Capacitor copia il contenuto di `dist` nel progetto iOS. Le schermate raggiungibili da `src/App.tsx` fanno quindi parte dell’app installata. Per le differenze su iPhone sono stati controllati anche `AppDelegate.swift`, `SceneDelegate.swift`, `BottomNavigation.tsx`, `orientationManager.ts` e `workoutNotifications.ts`.

## Interazioni su iPhone

- La navigazione principale usa l’orientamento verticale. Durante il workout e la modalità libera è disponibile anche l’orientamento orizzontale.
- La barra delle sezioni si riduce scorrendo verso il basso. Su iOS 26 e successivi SwiftUI gestisce la barra di sistema. Su iOS 18 la barra personalizzata consente di tenere premuto e trascinare verso un’altra sezione, con feedback aptico.
- Tocca le cifre per avviare o mettere in pausa. Tieni premuto per reimpostare il timer. Il recupero riparte e mantiene la destinazione prevista. Il cronometro del circuito conserva i giri già registrati.
- A schermo bloccato l’app usa notifiche locali e Live Activities. Al ritorno in primo piano ricontrolla la scadenza del timer.

## Funzioni recuperate

| Schermata della precedente app iPhone | Uso su iPhone |
| --- | --- |
| Allenamento · ActiveWorkoutPage | Scorri il carosello e tocca una posizione. Puoi scegliere set, round EMOM anche tra set diversi, stazioni del superset, giri e step piramidali. Scorri sul titolo per cambiare esercizio. |
| Risultati · ActiveWorkoutPage | Tocca la matita sul set o step attivo per registrare, correggere o rimuovere ripetizioni o secondi. I risultati restano associati alla posizione. Ripetendo un giro si aggiorna il tempo del giro. |
| Parametri · ExerciseParameterEditModal | Apri la panoramica e scegli Parametri. Puoi aggiornare carichi, obiettivi e recuperi anche nei blocchi e nelle piramidi. Le modifiche valgono per la sessione. Attiva l’opzione dedicata per aggiornare anche la scheda. |
| Voce · ActiveWorkoutPage | “Indietro” torna alla posizione precedente, poi all’esercizio precedente se sei all’inizio. “Esercizio precedente” cambia direttamente esercizio. “Avvia”, “Pausa” e “Azzera timer” sono distinti. “Termina allenamento” richiede conferma. |
| Schede · GymCardPage | Seleziona una cartella, svuota la ricerca e usa il comando di modifica per riordinare almeno due schede. L’ordine guida anche il suggerimento della scheda successiva. |
| Importazione · WorkoutQuickImportModal | Usa Detta, pronunciando “a capo” per separare le righe. Correggi con la matita prima di importare. Puoi attivare il salvataggio delle correzioni per lo stesso testo sul dispositivo. Gestiscile in Impostazioni → Correzioni salvate. Le regole non attivano l’autocount. |
| Storico · WorkoutHistoryPage e WorkoutSessionRecapModal | Note e cancellazioni confermate si accodano sul dispositivo per account. Le modifiche locali restano visibili anche in caso di aggiornamento dei dati. La sincronizzazione riprova al ritorno della rete. |


## Funzioni già disponibili e differenze

- Home e calendario comprendono suggerimenti, anteprima, ripresa da checkpoint e accesso alle sessioni passate. Lo storico include tendenze, report periodici e ripetizione della scheda.
- L’editor comprende riordino, bozze, suggerimenti, importazione da testo e foto, scelta fra aggiunta e sostituzione. L’autocount guidato resta limitato ai profili scelti esplicitamente.
- Il carosello rimane separato dal timer di recupero. Selezionare un altro set azzera il timer di lavoro e lo lascia fermo. Lo scorrimento da solo non cambia set. Durante il recupero usa il comando per saltare la pausa. Struttura e modalità rimangono fisse nella modifica in sessione.
- Gli indicatori di avanzamento riflettono la posizione. Per i set con obiettivo fisso e senza risultato registrato, i report usano il valore pianificato. Terminare anticipatamente salva la scheda intera. Per interrompere e riprendere usa “Salva ed esci”.

## Verifiche su iPhone

1. Prova microfono, dettatura, autocount, comandi vocali e notifiche a schermo bloccato. Cambia posizione mentre il timer è attivo e controlla che non arrivino avvisi del set precedente.
2. Con un account di prova autorizzato, modifica due volte una nota in modalità aereo. Riapri l’app e sincronizza. Verifica che rimanga solo l’ultima modifica. Elimina una sessione di prova offline e verifica che al ritorno della rete sparisca anche dall’altro dispositivo.
3. Verifica la rotazione entrando e uscendo da una sessione, il trascinamento sulla barra e il feedback aptico. Controlla l’ordine delle schede dopo la sincronizzazione sul secondo iPhone.
