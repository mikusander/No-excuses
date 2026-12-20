# AGENTS.md — No-Excuses (Branch `ios-native`)

Questo branch ospita la riscrittura **100% nativa iOS (Swift / SwiftUI, iOS 18+)** di **No-Excuses**, completamente retrocompatibile con il database Supabase della web app (che rimane intatta sui branch `main` e `restyling`).

---

## Architettura & Struttura

- **`project.yml`** (XcodeGen): definisce i target `NoExcuses` (`com.noexcuses.workout`) e `NoExcusesWidgets` (`com.noexcuses.workout.widgets`), dipendenza SwiftPM `supabase-swift`, App Group `group.com.noexcuses.workout`, Xcode `26.0` (Liquid Glass nativo iOS 26+) e Deployment Target `iOS 18.0`.
- **`Config/`**: `Base.xcconfig` e `Secrets.xcconfig.example` (copiare in `Config/Secrets.xcconfig` in locale; ignorato da Git). In CI viene generato da `SUPABASE_URL` e `SUPABASE_ANON_KEY` nei GitHub Secrets.
- **`Shared/`**: modelli `Codable` / `Sendable` (`Exercise`, `Scheda`, `WorkoutFolder`, `SharedWidgetSnapshot`, `WorkoutActivityAttributes`, `HistoryModels`) e `AppGroupStore` (persistenza JSON atomica condivisa tra app e Widget Extension).
- **`App/Sources/`**:
  - `Data/`: `SupabaseManager`, `WorkoutSchemaAdapter` (`@@@meta:`), `WorkoutSaveRepository` (EMOM con `set_num` e `round_totali` separati), `OfflineSchedeStore`, `FolderRepository` (`user_metadata`), `WorkoutCheckpointStore`, `WorkoutRunRepository`, `WorkoutDraftStore`, `WorkoutSyncManager`, `WorkoutNoteParser`, `WorkoutHistoryRepository`, `PeriodicReportEngine`.
  - `Services/`: `WorkoutAudioManager` (`AVAudioSession` ducking), `WorkoutNotificationManager` (`beep.wav` background), `WorkoutLiveActivityManager` (`ActivityKit`), `NetworkMonitor` (`NWPathMonitor`), `SmartWorkoutParser`, `WorkoutOCRService` (`Vision`), `WorkoutVoiceCoach` (`AVSpeechSynthesizer`), `WorkoutVoiceCommandManager` (`Speech`), `RepCounterService` (`Vision` Pose + `CoreMotion`).
  - `DesignSystem/`: `Theme.swift` (OLED Black `#000000`, card `#1C1C1E`, superfici `#2C2C2E`, accento `#FF5E00`, `Haptics`).
  - `State/`: `AuthStore`, `HomeStore`, `SchedeStore`, `ActiveWorkoutStore`, `HistoryStore` (`@MainActor @Observable`).
  - `Views/`: UI 100% italiana in stile Apple Fitness con Liquid Glass nativo iOS 26+ (`AuthView`, `MainTabView`, `HomeView`, `FreeModeView`, `MonthlyCalendarSheet`, `SchedeListView`, `SchedaPreviewSheet`, `QuickEditExerciseSheet`, `SettingsView`, `ActiveWorkout/`, `Editor/`, `History/`).
- **`Widgets/`**: `NoExcusesWidgetsBundle` con `StreakWidget` (Home/Lock Screen) e `WorkoutLiveActivityWidget` (Lock Screen + Dynamic Island).
- **`docs/database-schema.sql`**: riferimento completo dello schema Postgres/Supabase condiviso con la web app.

---

## Comandi di Build & CI

```bash
xcodegen generate
xcodebuild -project NoExcuses.xcodeproj -scheme NoExcuses -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

- Il workflow `.github/workflows/build-ios.yml` compila ad ogni push su `ios-native` su `macos-26` (Xcode 26 + iOS 26 SDK) generando l'artifact `NoExcuses-Native-iOS-IPA` (`NoExcuses.ipa`).
- **Nota sicurezza**: non committare mai `Config/Secrets.xcconfig`, `.env`, `NoExcuses.xcodeproj/` o `.notes-sync.local/`.

---

## Stato Milestone

- **Milestone 1 (completata)**: fondamenta, XcodeGen, CI, Widget Extension base, layer Supabase retrocompatibile, Auth, Home, Calendario, Schede & Cartelle, Anteprima e Quick Edit.
- **Milestone 2 (completata)**: motore workout attivo completo (tutti i 7 tipi di esercizio, portrait + landscape), audio ducking, notifiche locali `beep.wav`, Live Activities / Dynamic Island, checkpoint real-time, salvataggio `workout_run`/`note_workout` e coda offline base.
- **Milestone 3 (completata)**: editor completo schede nativo (tutti i 7 tipi, EMOM Set/Round/Recupero separati senza preset rapidi né ripetizioni visive, drag & drop, suggerimenti rapidi, bozze locali TTL 7gg, errori sopra il pulsante Salva) e coda offline completa con retry automatico (`NetworkMonitor` + `WorkoutSyncManager`).
- **Milestone 4 (completata)**: storico dettagliato offline-first, modifica note generali ed esercizio post-sessione (`[Scheda]` / `[N. Nome]` multiriga), grafici `Swift Charts` (carico, 1RM stimato Epley, volume, reps, durata), report periodici con delta %, gruppi muscolari, PR, insight automatici e condivisione `ShareLink`, calendario interattivo e "Ripeti Allenamento".
- **Milestone 5 (completata)**: Smart Parser italiano/inglese per tutti i 7 tipi (EMOM con Set/Round separati), OCR nativo offline (`Vision` con ricostruzione righe multicolonna), `SmartImportSheet` (Incolla / Libreria / Fotocamera), Coach Vocale IT (`AVSpeechSynthesizer`), comandi vocali hands-free (`Speech` + `AVAudioEngine`) e Rep Counter nativo (`Vision` Body Pose con scheletro live + `CoreMotion`).
