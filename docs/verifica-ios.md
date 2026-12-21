# No-Excuses per iPhone · Verifica del 20 dicembre 2026

Il progetto resta su iOS 18, Swift in modalità 5 e SwiftUI, con Liquid Glass disponibile da iOS 26. La verifica locale usa Xcode 27.3 e il simulatore iPhone 17e con iOS 27.2.

## Esito delle verifiche

| Verifica | Esito |
|---|---|
| Debug per simulatore iOS generico | App e widget compilati, zero errori e zero warning del compilatore |
| Release per dispositivo iOS generico | App e widget compilati senza firma, zero errori e zero warning del compilatore |
| Test su iPhone 17e simulato | 23 test superati, 0 falliti, 0 saltati. Xcode conta 29 esecuzioni includendo i sette casi del test parametrico |
| Test su macOS | 11 test Foundation superati, già compresi nella suite iOS |
| Controlli statici | swift-format in modalità strict, git diff --check e validazione dei plist e degli entitlements superati |
| Ispezione visiva | Sei rendering del workout, con esercizio e recupero nei due orientamenti e due prove con Dynamic Type accessibility2 |

Il simulatore ha registrato errori di VoiceDBClient nel caricamento dei metadati delle voci. Il riepilogo XCTest non riporta warning a runtime. Resta da verificare la qualità della sintesi vocale italiana su iPhone. Il messaggio di errore per Double.nan è previsto dal test che controlla la conservazione del file precedente dopo una scrittura fallita.

La configurazione locale di Supabase era assente. Le prove sono state eseguite senza accesso al database remoto. Nessun dato, permesso o schema remoto è stato modificato.

## Interventi

| Area | Risultato | File principali |
|---|---|---|
| Account | Gli store sono legati alla sessione. Il cambio account invalida lo snapshot del widget. | [NoExcusesApp](../App/Sources/App/NoExcusesApp.swift), [AuthStore](../App/Sources/State/AuthStore.swift), [HomeStore](../App/Sources/State/HomeStore.swift) |
| Schede | Ogni modifica passa dalla coda locale. L’ID remoto ricevuto viene conservato anche se il salvataggio degli esercizi fallisce. Il client aggiorna le righe per posizione prima di eliminare le righe eccedenti. | [WorkoutSyncManager](../App/Sources/Data/WorkoutSyncManager.swift), [WorkoutSaveRepository](../App/Sources/Data/WorkoutSaveRepository.swift), [SchedeStore](../App/Sources/State/SchedeStore.swift) |
| Sessioni e note | Le scritture in coda sono serializzate. Il nuovo tentativo riprende dall’ID già ricevuto. Le note nuove vengono inserite prima della rimozione delle superate. | [WorkoutRunRepository](../App/Sources/Data/WorkoutRunRepository.swift), [WorkoutHistoryRepository](../App/Sources/Data/WorkoutHistoryRepository.swift), [AppGroupStore](../Shared/Storage/AppGroupStore.swift) |
| Allenamento | Ripristino della pausa, limiti coerenti nell’editor live, gestione separata dei timer e della progressione. Il tempo continua a schermo bloccato durante la sessione. “Salva ed esci” conserva il tempo già trascorso. | [ActiveWorkoutStore](../App/Sources/State/ActiveWorkoutStore.swift), [timer](../App/Sources/State/ActiveWorkoutStore+Timers.swift), [progressione](../App/Sources/State/ActiveWorkoutStore+Progress.swift), [checkpoint](../App/Sources/Data/WorkoutCheckpointStore.swift) |
| Sensori e audio | Avvio fotocamera annullabile, profilo del sottoesercizio attivo, cambi di sessione audio serializzati, controlli sul microfono e callback di riconoscimento. | [RepCounterService](../App/Sources/Services/RepCounterService.swift), [WorkoutAudioManager](../App/Sources/Services/WorkoutAudioManager.swift), [WorkoutVoiceCommandManager](../App/Sources/Services/WorkoutVoiceCommandManager.swift) |
| Importazione | Risultato stabile tra anteprima ed esclusioni, analisi differita, limiti sugli input e ridimensionamento delle foto dalla libreria prima di Vision. | [SmartImportSheet](../App/Sources/Views/Editor/SmartImportSheet.swift), [SmartWorkoutParser](../App/Sources/Services/SmartWorkoutParser.swift), [WorkoutOCRService](../App/Sources/Services/WorkoutOCRService.swift) |
| Storico | Paginazione, dati condivisi con Home, calcoli fuori dal Main Actor e uso dei record MAX piramidali. La Home conserva il filtro dei 15 secondi. | [HistoryStore](../App/Sources/State/HistoryStore.swift), [WorkoutMetrics](../App/Sources/Data/WorkoutMetrics.swift), [PeriodicReportSheet](../App/Sources/Views/History/PeriodicReportSheet.swift) |
| Interfaccia | Eliminati il doppio Salva e il vecchio QuickEditExerciseSheet. Schede e Storico restano nella barra delle schede. Header, azioni, banner di sincronizzazione e input numerici sono condivisi. | [Theme](../App/Sources/DesignSystem/Theme.swift), [WorkoutControls](../App/Sources/Views/ActiveWorkout/WorkoutControls.swift), [HomeView](../App/Sources/Views/HomeView.swift), [SchedaPreviewSheet](../App/Sources/Views/SchedaPreviewSheet.swift), [ParameterInputs](../App/Sources/Views/Editor/ParameterInputs.swift) |

## Come ripetere le verifiche

Generare il progetto con XcodeGen. In Xcode selezionare lo schema NoExcuses, un simulatore iPhone disponibile e Test. I test includono i sette tipi di esercizio, il passaggio da un account all’altro, le code concorrenti, il ripristino di vecchi checkpoint, gli snapshot parzialmente corrotti e report da 301 sessioni. I test di caricamento usano risposte simulate locali.

- [WorkoutTests](../Tests/WorkoutTests.swift) è eseguibile anche con [test-core.sh](../Scripts/test-core.sh) su macOS.
- [ActiveWorkoutTests](../Tests/ActiveWorkoutTests.swift) include le prove di ripresa e sincronizzazione interrotta.
- [WorkoutLayoutTests](../Tests/WorkoutLayoutTests.swift) produce sei allegati in XCTest con viste SwiftUI a dimensioni controllate. L’asserzione verifica il rendering. La valutazione della leggibilità richiede l’ispezione delle immagini.
- [project.yml](../project.yml) definisce il target di test. Il [workflow](../.github/workflows/build-ios.yml) esegue la suite Foundation prima della generazione dell’archivio.

## Limiti da verificare prima della distribuzione

1. **Database condiviso.** Nessuna modifica remota. Verificare in staging l’indice univoco su id_scheda e ordine, i trigger dei nuovi profili e le policy di accesso per esercizi, superset, piramide ed emom. Il file di riferimento SQL include comandi di cancellazione.
2. **Interruzione di rete.** Ripetere salvataggio, riduzione di una scheda e modifica note durante una disconnessione. Le richieste restano distinte. Per garantire atomicità tra tabelle e unicità anche dopo la perdita di una risposta serve un intervento lato server da autorizzare separatamente.
3. **iPhone fisico.** Provare permessi negati, cambio audio Bluetooth, musica, chiamata in arrivo, conteggio Vision e CoreMotion, avvisi in background, Live Activity e widget dopo il logout.
4. **Compatibilità e accessibilità.** Provare iOS 18 e iOS 26, VoiceOver, Reduce Motion, orientamenti e nomi lunghi. Con testo molto grande alcuni elenchi interni scorrono. Verificare il consumo energetico e le allocazioni con Instruments durante una sessione prolungata.
