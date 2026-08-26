# Backend reference — GymManager iOS

Riferimento ricavato dal codice, dalle migration e dalle Edge Functions del progetto `Desktop/`. Non contiene credenziali segrete.

## Identità e ruoli

- Supabase Auth è l’unico sistema di autenticazione.
- `profiles.id` corrisponde a `auth.users.id`.
- ruoli usati dal mobile: `trainer`, `super_admin` (`client` non è instradato nella V1).
- stati account: `pending`, `active`, `inactive`, `suspended`; l’accesso operativo richiede `status = active` e `is_active = true`.
- `trainers.profile_id` collega il profilo Auth al record Trainer usato dalle tabelle operative.
- lo username senza `@` usa il dominio sintetico Desktop `@accounts.gestionale.invalid`.

## Tabelle usate

| Tabella | Uso iOS | Operazioni |
| --- | --- | --- |
| `profiles` | ruolo, stato, nome visualizzato | lettura propria |
| `trainers` | trainer id e profilo professionale | lettura propria |
| `clients` | lista e dettaglio cliente | lettura |
| `appointments` | calendario condiviso | CRUD per appuntamenti manuali; generati da piano read-only nell’app |
| `trainer_notes` | Agenda (`category = agenda_task`) | CRUD e completamento |
| `workout_plans` | piani cliente | sola lettura |
| `workout_days` | sessioni | sola lettura |
| `workout_plan_exercises` | prescrizioni esercizi | lettura; ultimo carico operativo aggiornato soltanto tramite RPC |
| `client_workout_load_overrides` | versioni del carico per istanza/settimana | lettura propria; scrittura soltanto tramite RPC |
| `exercises` | nome, descrizione, video e tempo | sola lettura tramite relazione |
| `workout_progressions` | progressione associata | sola lettura |
| `workout_progression_weeks` | parametri settimanali | sola lettura |
| `nutrition_plans` | piani alimentari cliente | sola lettura |
| `nutrition_plan_days` | giorni e tipo ON/OFF | sola lettura |
| `nutrition_meals` | pasti | sola lettura |
| `nutrition_meal_items` | alimenti, quantità e macro | sola lettura |
| `nutrition_plan_strategies` | modalità Standard, ON/OFF, Reverse e Shift | sola lettura |
| `client_photos` | metadata foto progressi | lettura e inserimento |
| `client_subscriptions` | abbonamenti/scadenze | lettura; rinnovo solo tramite RPC |
| `payments` | storico pagamenti | lettura |
| `progress_entries` | ultimo peso in panoramica | sola lettura |
| `user_presence` | presenza sessione | scrittura indiretta tramite Edge Function |

Le relazioni principali sono tutte ancorate al Trainer: `trainers.profile_id → profiles.id`, `clients.trainer_id → trainers.id`, quindi gli oggetti operativi fanno riferimento a `trainer_id` e/o `client_id`. Le RLS già presenti verificano tale appartenenza.

## Edge Functions riutilizzate

### `session-heartbeat`

- richiede JWT;
- accetta ruoli autorizzati;
- aggiorna `user_presence` e, al login, `profiles.last_login_at` e l’audit log;
- usata al login e periodicamente mentre la sessione mobile è attiva.

### `admin-dashboard`

- richiede JWT e ruolo `super_admin`;
- restituisce soltanto aggregati, riepiloghi Trainer e attività amministrativa;
- mantiene il principio di minimo privilegio: nessun dettaglio sanitario o piano completo cliente.

Le altre Edge Functions Desktop non sono chiamate dalla V1 iOS.

## RPC riutilizzate

### `renew_client_subscription`

Parametri: subscription id, data pagamento, importo in centesimi e note. È l’unico percorso mobile per registrare un rinnovo: calcolo nuova scadenza e aggiornamento coerente dei reminder restano nel backend condiviso.

### `sync_expired_nutrition_plans`

Invocata prima della lista nutrizione, come nel service Desktop, per spostare nello storico i piani scaduti con la logica condivisa.

### `set_client_workout_exercise_load`

Parametri: UUID dell'istanza `workout_plan_exercises` e nuovo carico. La funzione deriva il Trainer da `auth.uid()`, verifica esercizio/sessione/piano/cliente, calcola la settimana corrente server-side e salva un override versionato. Aggiorna anche il `load_kg` dell'istanza per la compatibilità immediata con il Desktop.

Le RPC di attivazione/riprogrammazione workout non sono chiamate: struttura, programmazione e prescrizione restano read-only su iOS.

## Storage

- bucket: `client-documents`
- accesso: privato
- limite rilevato: 10 MB
- tipi usati dal mobile: JPEG
- convenzione path: `{trainer_id}/{client_id}/photos/{photo_id}-{file_name}`
- visualizzazione: signed URL a breve durata
- metadata: `client_photos`

Le policy Storage e tabella verificano l’appartenenza del cliente al Trainer autenticato. Non è stato creato alcun bucket mobile.

## RLS e isolamento

Le tabelle operative sopra risultano con RLS abilitata nelle migration analizzate. Le query iOS non usano service role e non inviano un `trainer_id` arbitrario per leggere dati altrui: il database applica le policy esistenti.

Verifiche ancora da eseguire con credenziali QA distinte su un dispositivo/simulatore:

1. Trainer A non può leggere client/appuntamenti/task/piani/foto/pagamenti di Trainer B.
2. Trainer B non può creare metadata o oggetti Storage nel path di Trainer A.
3. un Trainer non può invocare `admin-dashboard`.

## Realtime

All’analisi, nessuna delle tabelle dell’app risultava inclusa nella publication `supabase_realtime`. La V1 usa quindi pull-to-refresh e query mirate. Non è stata modificata la publication, perché sarebbe una modifica backend condivisa e deve essere valutata separatamente.

## Appuntamenti e conflitti

Il Desktop esegue CRUD diretto per gli appuntamenti manuali; le RPC di conflitto appartengono alla programmazione workout. L’app iOS replica questa distinzione. Le occorrenze con `workout_plan_id` vengono mostrate in sola lettura per evitare di rompere slot e ricorrenze.

## Segreti esclusi

Il Desktop contiene configurazioni server-side per funzioni privilegiate e provider esterni. Nessuna service role key, secret key, password database, JWT secret o credenziale provider è stata copiata in `IOS/`. Nel client sono presenti soltanto URL e publishable key pubblici.

## Modifiche backend

Nessuna migration o modifica backend è stata necessaria o eseguita per questa V1.
